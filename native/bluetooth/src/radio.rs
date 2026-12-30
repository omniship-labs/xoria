//! The radio: looks for phones that have Xoria's nearby screen open and
//! connects to each. A computer only ever connects. Phones always advertise,
//! so every pair with a phone in it works; two computers don't find each
//! other here (they have Wi-Fi and the network).

use crate::wire;
use btleplug::api::{
    Central, CentralEvent, CentralState, Characteristic, Manager as _, Peripheral as _, ScanFilter,
    WriteType,
};
use btleplug::platform::{Adapter, Manager, Peripheral, PeripheralId};
use futures::StreamExt;
use std::collections::HashMap;
use std::time::{Duration, Instant};
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver, UnboundedSender};
use tokio::time::timeout;

const CONNECT: Duration = Duration::from_secs(12);
const HANG_UP: Duration = Duration::from_secs(3);
/// How long a phone a connection to just failed is left alone.
const RECONNECT: Duration = Duration::from_secs(2);
/// How long to wait for the part of an advert that has the token.
const TOKEN_WAIT: Duration = Duration::from_millis(1500);
/// More phones than this at once is more than a radio keeps up with.
const MAX_LINKS: usize = 7;

/// What happened, for the loop in main.rs to pass back to Radio::on.
pub enum Event {
    Central(CentralEvent),
    Up(String),
    Data(String, Vec<u8>),
    Down(String),
}

/// What the game is told.
#[derive(Debug, PartialEq)]
pub enum Say {
    State(&'static str),
    Up(String),
    Data(String, Vec<u8>),
    Down(String),
}

struct Link {
    id: PeripheralId,
    /// Which phone, as well as its advert says.
    who: String,
    /// Messages for it. Dropping this hangs up.
    messages: UnboundedSender<Vec<u8>>,
    up: bool,
}

pub struct Radio {
    events: UnboundedSender<Event>,
    adapter: Option<Adapter>,
    /// The game's nearby screen is open.
    wanted: bool,
    state: &'static str,
    made: u64,
    links: HashMap<String, Link>,
    /// Phones to leave alone until then.
    later: HashMap<String, Instant>,
    /// Phones whose token hasn't come yet, since when.
    nameless: HashMap<PeripheralId, Instant>,
}

impl Radio {
    pub fn new(events: UnboundedSender<Event>) -> Self {
        Radio {
            events,
            adapter: None,
            wanted: false,
            state: "",
            made: 0,
            links: HashMap::new(),
            later: HashMap::new(),
            nameless: HashMap::new(),
        }
    }

    pub async fn start(&mut self) -> Vec<Say> {
        self.wanted = true;
        if self.adapter.is_none() {
            self.adapter = self.find_adapter().await;
        }
        let Some(adapter) = self.adapter.clone() else {
            return self.report("unsupported");
        };
        if matches!(adapter.adapter_state().await, Ok(CentralState::PoweredOff)) {
            return self.report("off");
        }
        self.scan(&adapter).await
    }

    /// Stops looking. Games already under way keep their links.
    pub async fn stop(&mut self) {
        self.wanted = false;
        if let Some(adapter) = &self.adapter {
            let _ = adapter.stop_scan().await;
        }
    }

    pub async fn close(&mut self) -> Vec<Say> {
        self.stop().await;
        self.drop_links()
    }

    pub fn send(&self, link: &str, message: Vec<u8>) {
        if let Some(link) = self.links.get(link).filter(|l| l.up) {
            let _ = link.messages.send(message);
        }
    }

    pub async fn on(&mut self, event: Event) -> Vec<Say> {
        match event {
            Event::Central(CentralEvent::StateUpdate(CentralState::PoweredOff)) => {
                let mut said = self.drop_links();
                said.extend(self.report("off"));
                said
            }
            Event::Central(CentralEvent::StateUpdate(CentralState::PoweredOn)) => {
                // Starting a scan can itself say "on" again: nothing new then.
                match self.adapter.clone().filter(|_| self.wanted && self.state != "on") {
                    Some(adapter) => self.scan(&adapter).await,
                    None => vec![],
                }
            }
            Event::Central(CentralEvent::DeviceDisconnected(id)) => {
                let gone: Vec<String> =
                    self.links.iter().filter(|(_, l)| l.id == id && l.up).map(|(k, _)| k.clone()).collect();
                gone.iter().flat_map(|key| self.forget(key)).collect()
            }
            Event::Central(
                CentralEvent::DeviceDiscovered(id)
                | CentralEvent::DeviceUpdated(id)
                // All that Linux says of a phone it has seen before.
                | CentralEvent::RssiUpdate { id, .. }
                | CentralEvent::ServicesAdvertisement { id, .. }
                | CentralEvent::ServiceDataAdvertisement { id, .. },
            ) => {
                self.seen(id).await;
                vec![]
            }
            Event::Central(_) => vec![],
            Event::Up(key) => match self.links.get_mut(&key) {
                Some(link) => {
                    link.up = true;
                    vec![Say::Up(key)]
                }
                None => vec![],
            },
            Event::Data(key, message) if self.links.contains_key(&key) => vec![Say::Data(key, message)],
            Event::Data(..) => vec![],
            Event::Down(key) => self.forget(&key),
        }
    }

    fn report(&mut self, state: &'static str) -> Vec<Say> {
        if self.state == state {
            return vec![];
        }
        self.state = state;
        vec![Say::State(state)]
    }

    async fn find_adapter(&self) -> Option<Adapter> {
        let adapter = Manager::new().await.ok()?.adapters().await.ok()?.into_iter().next()?;
        let mut events = adapter.events().await.ok()?;
        let tell = self.events.clone();
        tokio::spawn(async move {
            while let Some(event) = events.next().await {
                if tell.send(Event::Central(event)).is_err() {
                    return;
                }
            }
        });
        Some(adapter)
    }

    async fn scan(&mut self, adapter: &Adapter) -> Vec<Say> {
        // Asking twice is an error on some systems.
        let _ = adapter.stop_scan().await;
        match adapter.start_scan(ScanFilter { services: vec![wire::SERVICE] }).await {
            Ok(()) => self.report("on"),
            Err(error) => {
                eprintln!("Can't look for phones: {error}");
                self.report("off")
            }
        }
    }

    async fn seen(&mut self, id: PeripheralId) {
        if !self.wanted || self.links.len() >= MAX_LINKS || self.links.values().any(|l| l.id == id) {
            return;
        }
        let Some(adapter) = &self.adapter else { return };
        let Ok(phone) = adapter.peripheral(&id).await else { return };
        let Ok(Some(advert)) = phone.properties().await else { return };
        let data = advert.service_data.get(&wire::SERVICE);
        if data.is_none() && !advert.services.contains(&wire::SERVICE) {
            return;
        }
        let name = advert.advertisement_name.as_deref().or(advert.local_name.as_deref());
        let token = wire::token(name, data.map(Vec::as_slice));
        // A phone changes its address now and then, so its token says whether
        // there is a link to it already. Some systems replace the name with
        // the phone's own, and then its address has to do.
        let who = if token.is_empty() {
            let since = *self.nameless.entry(id.clone()).or_insert_with(Instant::now);
            if since.elapsed() < TOKEN_WAIT {
                return;
            }
            id.to_string()
        } else {
            token
        };
        if self.links.values().any(|l| l.who == who) || self.later.get(&who).is_some_and(|&t| Instant::now() < t) {
            return;
        }
        self.nameless.remove(&id);
        self.made += 1;
        let key = format!("c{}", self.made);
        let (messages, inbox) = unbounded_channel();
        self.links.insert(key.clone(), Link { id, who, messages, up: false });
        tokio::spawn(link(phone, key, inbox, self.events.clone()));
    }

    fn forget(&mut self, key: &str) -> Vec<Say> {
        let Some(link) = self.links.remove(key) else {
            return vec![];
        };
        let now = Instant::now();
        self.later.retain(|_, until| *until > now);
        self.later.insert(link.who, now + RECONNECT);
        if link.up { vec![Say::Down(key.to_owned())] } else { vec![] }
    }

    fn drop_links(&mut self) -> Vec<Say> {
        let keys: Vec<String> = self.links.keys().cloned().collect();
        let said = keys.iter().flat_map(|key| self.forget(key)).collect();
        self.later.clear();
        said
    }
}

/// One phone, from connecting to hanging up.
async fn link(phone: Peripheral, key: String, mut messages: UnboundedReceiver<Vec<u8>>, events: UnboundedSender<Event>) {
    let opened = tokio::select! {
        opened = timeout(CONNECT, open(&phone)) => opened,
        // Nobody sends before the link is up, so this is the game hanging up.
        _ = messages.recv() => { hang_up(&phone).await; return }
    };
    match opened {
        Ok(Ok((inbox, mut heard))) => {
            let _ = events.send(Event::Up(key.clone()));
            let listen = async {
                let mut joiner = wire::Joiner::default();
                while let Some(said) = heard.next().await {
                    if said.uuid == wire::OUTBOX {
                        if let Some(whole) = joiner.add(&said.value) {
                            let _ = events.send(Event::Data(key.clone(), whole));
                        }
                    }
                }
            };
            let speak = async {
                while let Some(message) = messages.recv().await {
                    for chunk in wire::chunks(&message, phone.mtu()) {
                        if let Err(error) = phone.write(&inbox, &chunk, WriteType::WithResponse).await {
                            eprintln!("Can't send to a phone: {error}");
                            return;
                        }
                    }
                }
            };
            tokio::select! { _ = listen => {}, _ = speak => {} }
        }
        Ok(Err(error)) => eprintln!("Can't connect to a phone: {error}"),
        Err(_) => eprintln!("A phone didn't answer in time"),
    }
    hang_up(&phone).await;
    let _ = events.send(Event::Down(key));
}

async fn hang_up(phone: &Peripheral) {
    let _ = timeout(HANG_UP, phone.disconnect()).await;
}

type Heard = std::pin::Pin<Box<dyn futures::Stream<Item = btleplug::api::ValueNotification> + Send>>;

/// Connects and asks to be told what the phone says.
async fn open(phone: &Peripheral) -> btleplug::Result<(Characteristic, Heard)> {
    phone.connect().await?;
    phone.discover_services().await?;
    let find = |uuid| {
        phone
            .characteristics()
            .into_iter()
            .find(|c| c.uuid == uuid && c.service_uuid == wire::SERVICE)
            .ok_or(btleplug::Error::NoSuchCharacteristic)
    };
    let (inbox, outbox) = (find(wire::INBOX)?, find(wire::OUTBOX)?);
    let heard = phone.notifications().await?;
    phone.subscribe(&outbox).await?;
    Ok((inbox, heard))
}
