//! How messages go over Bluetooth, the same as on the phones (XoriaBle in
//! addons/xoria_native/ios/XoriaNative.swift and android/XoriaBleWire.kt).
//! Nothing here touches a radio.

use uuid::Uuid;

pub const SERVICE: Uuid = Uuid::from_u128(0x8F3A1C20_6B5E_4D7A_9C41_2E7B0D5A6F10);
/// Written to by the side that connected: this one.
pub const INBOX: Uuid = Uuid::from_u128(0x8F3A1C21_6B5E_4D7A_9C41_2E7B0D5A6F10);
/// Notifies the side that connected.
pub const OUTBOX: Uuid = Uuid::from_u128(0x8F3A1C22_6B5E_4D7A_9C41_2E7B0D5A6F10);
/// A message longer than this (put together from its chunks) is dropped.
pub const MAX_MESSAGE: usize = 64 * 1024;
/// The longest value Bluetooth allows, whatever the link can carry.
const MAX_VALUE: usize = 512;

/// A message in pieces that fit the link. Each starts with one byte: 1 when
/// more of the message follows, 0 on its last piece.
pub fn chunks(message: &[u8], mtu: u16) -> Vec<Vec<u8>> {
    // Three bytes of every packet are Bluetooth's own.
    let size = usize::from(mtu).saturating_sub(3).clamp(20, MAX_VALUE) - 1;
    let mut out = Vec::new();
    let mut start = 0;
    loop {
        let end = message.len().min(start + size);
        let mut chunk = vec![u8::from(end < message.len())];
        chunk.extend_from_slice(&message[start..end]);
        out.push(chunk);
        start = end;
        if start >= message.len() {
            return out;
        }
    }
}

/// The phone's short token in what it advertises, or "". An iPhone can only
/// advertise a name, "X" and the token cut short to what fits; an Android
/// phone puts the token in the service's data.
pub fn token(name: Option<&str>, service_data: Option<&[u8]>) -> String {
    if let Some(data) = service_data.filter(|d| !d.is_empty()) {
        return String::from_utf8_lossy(data).into_owned();
    }
    name.and_then(|n| n.strip_prefix('X')).unwrap_or("").to_owned()
}

/// Puts the pieces of one link's messages back together.
#[derive(Default)]
pub struct Joiner {
    partial: Vec<u8>,
    too_long: bool,
}

impl Joiner {
    /// The whole message once its last piece is in.
    pub fn add(&mut self, chunk: &[u8]) -> Option<Vec<u8>> {
        let (&more, body) = chunk.split_first()?;
        if self.partial.len() + body.len() > MAX_MESSAGE {
            self.too_long = true;
            self.partial.clear();
        }
        if !self.too_long {
            self.partial.extend_from_slice(body);
        }
        if more != 0 {
            return None;
        }
        let whole = std::mem::take(&mut self.partial);
        (!std::mem::take(&mut self.too_long)).then_some(whole)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_message_comes_back_whole_whatever_the_link_carries() {
        for mtu in [0, 23, 24, 185, 517, 65535] {
            for len in [0, 1, 18, 19, 20, 38, 511, 512, 5000] {
                let message: Vec<u8> = (0..len).map(|i| i as u8).collect();
                let pieces = chunks(&message, mtu);
                let most = usize::from(mtu).saturating_sub(3).clamp(20, 512);
                assert!(pieces.iter().all(|p| p.len() <= most), "mtu {mtu}, {len} bytes");
                let mut joiner = Joiner::default();
                let (last, first) = pieces.split_last().unwrap();
                assert!(first.iter().all(|p| joiner.add(p).is_none()));
                assert_eq!(joiner.add(last), Some(message));
            }
        }
    }

    #[test]
    fn pieces_look_as_the_phones_make_them() {
        // tests/android/XoriaNativeTest.kt cuts at the same places.
        let pieces = chunks(&[7; 40], 23);
        assert_eq!(pieces.iter().map(|p| (p[0], p.len())).collect::<Vec<_>>(), [(1, 20), (1, 20), (0, 3)]);
    }

    #[test]
    fn a_message_with_no_end_is_dropped_and_the_next_one_arrives() {
        let mut joiner = Joiner::default();
        let mut piece = vec![0; 512];
        piece[0] = 1;
        for _ in 0..200 {
            assert_eq!(joiner.add(&piece), None);
        }
        assert_eq!(joiner.add(&[0, 1]), None);
        assert_eq!(joiner.add(&[0, 1, 2]), Some(vec![1, 2]));
        assert_eq!(joiner.add(&[]), None);
    }

    #[test]
    fn reads_the_token_of_both_kinds_of_phone() {
        assert_eq!(token(Some("Xab12cd34"), None), "ab12cd34");
        assert_eq!(token(Some("Pixel 9"), Some(b"ab12cd34ef56")), "ab12cd34ef56");
        assert_eq!(token(Some("Xab12"), Some(b"")), "ab12");
        assert_eq!(token(Some("Pixel 9"), None), "");
        assert_eq!(token(None, None), "");
    }
}
