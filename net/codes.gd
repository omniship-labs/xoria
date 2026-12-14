class_name XoriaCodes
extends RefCounted
## The 4-character code behind "Can't find them?" (Technical design, Nearby
## play, Codes), such as K7RM. It stands for this device's local address: the
## last two parts of its IPv4 address (16 bits) and a 4-bit check, written in
## Crockford's base 32 (no I, L, O or U; read O as 0 and I or L as 1). A friend
## on the same network shares the first two parts, so their device fills those
## in from its own address.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LENGTH := 4


## The code for an IPv4 address, or "" for anything else.
static func encode(ip: String) -> String:
	var parts := _octets(ip)
	if parts.is_empty():
		return ""
	var low := (parts[2] << 8) | parts[3]
	var value := (low << 4) | _check(low)
	var out := ""
	for i in LENGTH:
		out = ALPHABET[value & 31] + out
		value >>= 5
	return out


## The address a code stands for, given this device's own address for the
## first two parts. "" when the code is mistyped.
static func decode(code: String, my_ip: String) -> String:
	var mine := _octets(my_ip)
	var c := clean(code)
	if mine.is_empty() or c.length() != LENGTH:
		return ""
	var value := 0
	for ch in c:
		var d := ALPHABET.find(ch)
		if d < 0:
			return ""
		value = (value << 5) | d
	var low := value >> 4
	if value & 15 != _check(low):
		return ""
	return "%d.%d.%d.%d" % [mine[0], mine[1], low >> 8, low & 255]


## Upper case, spaces and dashes gone, and the letters people mix up read as
## the digits they look like.
static func clean(code: String) -> String:
	var c := code.strip_edges().to_upper().replace(" ", "").replace("-", "")
	return c.replace("O", "0").replace("I", "1").replace("L", "1")


## This device's address on the local network: the first private IPv4 one,
## or "" when there is none (no Wi-Fi).
static func local_ip() -> String:
	for ip in IP.get_local_addresses():
		if is_private(ip):
			return ip
	return ""


static func is_private(ip: String) -> bool:
	var p := _octets(ip)
	if p.is_empty():
		return false
	return p[0] == 10 or (p[0] == 192 and p[1] == 168) or (p[0] == 172 and p[1] >= 16 and p[1] <= 31)


static func _check(low: int) -> int:
	return ((low >> 12) ^ (low >> 8) ^ (low >> 4) ^ low ^ 0x5) & 15


static func _octets(ip: String) -> PackedInt32Array:
	var bits := ip.split(".")
	if bits.size() != 4:
		return PackedInt32Array()
	var out := PackedInt32Array()
	for b in bits:
		if not b.is_valid_int() or int(b) < 0 or int(b) > 255:
			return PackedInt32Array()
		out.append(int(b))
	return out
