// Online codes (Technical design, Online play, Codes): 6 characters in the
// same Crockford base 32 alphabet as nearby codes (no I, L, O or U), made at
// random by the relay. A code stands for a game, not a device.

export const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
export const LENGTH = 6;

// A fresh code from random bytes (crypto.getRandomValues in the Worker).
export function randomCode(bytes: Uint8Array): string {
  let out = "";
  for (let i = 0; i < LENGTH; i++) out += ALPHABET[bytes[i] & 31];
  return out;
}

// Upper case, spaces and dashes gone, and the letters people mix up read as
// the digits they look like. "" when it can't be a code.
export function clean(code: string): string {
  const c = code.trim().toUpperCase().replace(/[\s-]/g, "")
    .replace(/O/g, "0").replace(/[IL]/g, "1");
  if (c.length !== LENGTH) return "";
  for (const ch of c) if (!ALPHABET.includes(ch)) return "";
  return c;
}
