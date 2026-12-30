//! Xoria's Bluetooth on Windows and Linux (README.md). The game starts this
//! program with XORIA_BLUETOOTH="<port> <token>" set, listens on that port of
//! this computer, and takes only a caller that knows the token. After that
//! the two speak the same lines as the game and the phones' native code (one
//! JSON object each, listed in addons/xoria_native/ios/XoriaNative.swift).
//! The program ends when the game does: the line between them closes.

// No console window on Windows.
#![cfg_attr(not(test), windows_subsystem = "windows")]

mod radio;
mod wire;

use base64::{engine::general_purpose::STANDARD as BASE64, Engine};
use radio::{Radio, Say};
use serde_json::{json, Value};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{tcp::OwnedWriteHalf, TcpStream};
use tokio::sync::mpsc::unbounded_channel;

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let asked = std::env::var("XORIA_BLUETOOTH").unwrap_or_default();
    let Some((port, token)) = address(&asked) else {
        eprintln!("Xoria starts this program itself, for Bluetooth play.");
        std::process::exit(2);
    };
    if let Err(error) = run(port, token).await {
        eprintln!("Lost the game: {error}");
        std::process::exit(1);
    }
}

fn address(text: &str) -> Option<(u16, &str)> {
    let (port, token) = text.trim().split_once(' ')?;
    let port = port.parse().ok().filter(|&p| p != 0)?;
    (!token.is_empty()).then_some((port, token))
}

async fn run(port: u16, token: &str) -> std::io::Result<()> {
    let stream = TcpStream::connect(("127.0.0.1", port)).await?;
    stream.set_nodelay(true)?;
    let (read, mut game) = stream.into_split();
    let mut lines = BufReader::new(read).lines();
    write(&mut game, json!({"op": "hello", "token": token})).await?;
    let (tell, mut events) = unbounded_channel();
    let mut radio = Radio::new(tell);
    loop {
        let said = tokio::select! {
            line = lines.next_line() => {
                let Some(line) = line? else {
                    radio.close().await;
                    return Ok(());
                };
                let Ok(msg) = serde_json::from_str::<Value>(&line) else { continue };
                match msg["op"].as_str().unwrap_or("") {
                    "hello" => {
                        write(&mut game, json!({"op": "ready", "features": ["ble"]})).await?;
                        vec![]
                    }
                    "ble_start" => radio.start().await,
                    "ble_stop" => { radio.stop().await; vec![] }
                    "ble_close" => radio.close().await,
                    "ble_send" => {
                        if let (Some(link), Some(Ok(data))) =
                            (msg["link"].as_str(), msg["data"].as_str().map(|d| BASE64.decode(d)))
                        {
                            radio.send(link, data);
                        }
                        vec![]
                    }
                    _ => vec![],
                }
            }
            Some(event) = events.recv() => radio.on(event).await,
        };
        for say in said {
            write(&mut game, line(say)).await?;
        }
    }
}

fn line(say: Say) -> Value {
    match say {
        Say::State(state) => json!({"op": "ble_state", "state": state}),
        Say::Up(link) => json!({"op": "ble_up", "link": link}),
        Say::Data(link, data) => json!({"op": "ble_data", "link": link, "data": BASE64.encode(data)}),
        Say::Down(link) => json!({"op": "ble_down", "link": link}),
    }
}

async fn write(game: &mut OwnedWriteHalf, msg: Value) -> std::io::Result<()> {
    game.write_all(format!("{msg}\n").as_bytes()).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_where_the_game_listens() {
        assert_eq!(address("4711 abcdefgh"), Some((4711, "abcdefgh")));
        for wrong in ["", "4711", "4711 ", "0 abcdefgh", "x abcdefgh", "70000 abcdefgh"] {
            assert_eq!(address(wrong), None, "{wrong:?}");
        }
    }

    #[test]
    fn says_what_the_phones_say() {
        assert_eq!(line(Say::State("on")), json!({"op": "ble_state", "state": "on"}));
        assert_eq!(
            line(Say::Data("c1".into(), b"hi".to_vec())),
            json!({"op": "ble_data", "link": "c1", "data": "aGk="})
        );
    }
}
