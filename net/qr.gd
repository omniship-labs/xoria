class_name XoriaQr
extends RefCounted
## A small QR code maker for "Can't find them?": the link to the game the app
## serves, so a friend without the app opens it in their browser. Byte mode,
## error correction level M, versions 1 to 6 (up to 106 bytes), which is
## plenty for a local link. Follows ISO/IEC 18004.
##
##     var modules := XoriaQr.encode("http://192.168.1.23:47865/")
##     # modules[y][x] is true for a dark square; size is modules.size().

## Per version 1-6 at level M: [error correction codewords per block,
## number of blocks, data codewords per block].
const BLOCKS := [[], [10, 1, 16], [16, 1, 28], [26, 1, 44], [18, 2, 32], [24, 2, 43], [16, 4, 27]]
## Where alignment patterns sit, per version.
const ALIGN := [[], [], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34]]
const MAX_VERSION := 6
## Format bits for level M.
const LEVEL_M := 0

var size := 0
var _modules: Array = []
var _function: Array = []


## The modules for text, picking the smallest version and the best mask. An
## empty array when the text is too long. mask -1 picks the best; 0 to 7
## forces one (tests).
static func encode(text: String, mask: int = -1) -> Array:
	var data := text.to_utf8_buffer()
	for v in range(1, MAX_VERSION + 1):
		var b: Array = BLOCKS[v]
		if 4 + 8 + data.size() * 8 <= b[1] * b[2] * 8:
			var q := XoriaQr.new()
			return q._build(v, data, mask)
	return []


func _build(version: int, data: PackedByteArray, mask: int) -> Array:
	size = version * 4 + 17
	_modules = []
	_function = []
	for y in size:
		var row := []
		row.resize(size)
		row.fill(false)
		_modules.append(row)
		_function.append(row.duplicate())
	_draw_function_patterns(version)
	var codewords := _add_error_correction(version, _data_codewords(version, data))
	_draw_codewords(codewords)
	if mask < 0:
		var best := 0
		var best_penalty := -1
		for m in 8:
			_apply_mask(m)
			_draw_format(m)
			var p := _penalty()
			if best_penalty < 0 or p < best_penalty:
				best = m
				best_penalty = p
			_apply_mask(m) # undo: masks are their own inverse
		mask = best
	_apply_mask(mask)
	_draw_format(mask)
	return _modules


# --- Data -------------------------------------------------------------------------

func _data_codewords(version: int, data: PackedByteArray) -> PackedByteArray:
	var b: Array = BLOCKS[version]
	var capacity: int = b[1] * b[2]
	var bits: Array[int] = []
	_append_bits(bits, 0b0100, 4)
	_append_bits(bits, data.size(), 8)
	for byte in data:
		_append_bits(bits, byte, 8)
	_append_bits(bits, 0, mini(4, capacity * 8 - bits.size()))
	_append_bits(bits, 0, (8 - bits.size() % 8) % 8)
	var out := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var v := 0
		for j in 8:
			v = (v << 1) | bits[i + j]
		out.append(v)
	var pad := 0xEC
	while out.size() < capacity:
		out.append(pad)
		pad = 0x11 if pad == 0xEC else 0xEC
	return out


static func _append_bits(bits: Array[int], value: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		bits.append((value >> i) & 1)


func _add_error_correction(version: int, data: PackedByteArray) -> PackedByteArray:
	var b: Array = BLOCKS[version]
	var ec_len: int = b[0]
	var n_blocks: int = b[1]
	var per: int = b[2]
	var divisor := _rs_divisor(ec_len)
	var blocks: Array = []
	var ecs: Array = []
	for i in n_blocks:
		var block := data.slice(i * per, (i + 1) * per)
		blocks.append(block)
		ecs.append(_rs_remainder(block, divisor))
	var out := PackedByteArray()
	for i in per:
		for block in blocks:
			out.append(block[i])
	for i in ec_len:
		for ec in ecs:
			out.append(ec[i])
	return out


static func _gf_mul(x: int, y: int) -> int:
	var z := 0
	for i in range(7, -1, -1):
		z = (z << 1) ^ ((z >> 7) * 0x11D)
		z ^= ((y >> i) & 1) * x
	return z & 0xFF


static func _rs_divisor(degree: int) -> PackedByteArray:
	var result := PackedByteArray()
	result.resize(degree)
	result.fill(0)
	result[degree - 1] = 1
	var root := 1
	for i in degree:
		for j in degree:
			result[j] = _gf_mul(result[j], root)
			if j + 1 < degree:
				result[j] ^= result[j + 1]
		root = _gf_mul(root, 0x02)
	return result


static func _rs_remainder(data: PackedByteArray, divisor: PackedByteArray) -> PackedByteArray:
	var result := PackedByteArray()
	result.resize(divisor.size())
	result.fill(0)
	for b in data:
		var factor := b ^ result[0]
		result.remove_at(0)
		result.append(0)
		for i in divisor.size():
			result[i] ^= _gf_mul(divisor[i], factor)
	return result


# --- Drawing ----------------------------------------------------------------------

func _set_function(x: int, y: int, dark: bool) -> void:
	_modules[y][x] = dark
	_function[y][x] = true


func _draw_function_patterns(version: int) -> void:
	for i in size:
		_set_function(6, i, i % 2 == 0)
		_set_function(i, 6, i % 2 == 0)
	_draw_finder(3, 3)
	_draw_finder(size - 4, 3)
	_draw_finder(3, size - 4)
	var pos: Array = ALIGN[version]
	for i in pos.size():
		for j in pos.size():
			var corner := (i == 0 and j == 0) or (i == 0 and j == pos.size() - 1) \
				or (i == pos.size() - 1 and j == 0)
			if not corner:
				_draw_alignment(pos[i], pos[j])
	_draw_format(0) # reserves the format areas; drawn for real after masking


func _draw_finder(cx: int, cy: int) -> void:
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var x := cx + dx
			var y := cy + dy
			if x < 0 or x >= size or y < 0 or y >= size:
				continue
			var d := maxi(absi(dx), absi(dy))
			_set_function(x, y, d != 2 and d != 4)


func _draw_alignment(cx: int, cy: int) -> void:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			_set_function(cx + dx, cy + dy, maxi(absi(dx), absi(dy)) != 1)


func _draw_format(mask: int) -> void:
	var data := (LEVEL_M << 3) | mask
	var rem := data
	for i in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	var bits := ((data << 10) | rem) ^ 0x5412
	for i in range(0, 6):
		_set_function(8, i, _bit(bits, i))
	_set_function(8, 7, _bit(bits, 6))
	_set_function(8, 8, _bit(bits, 7))
	_set_function(7, 8, _bit(bits, 8))
	for i in range(9, 15):
		_set_function(14 - i, 8, _bit(bits, i))
	for i in range(0, 8):
		_set_function(size - 1 - i, 8, _bit(bits, i))
	for i in range(8, 15):
		_set_function(8, size - 15 + i, _bit(bits, i))
	_set_function(8, size - 8, true)


static func _bit(x: int, i: int) -> bool:
	return (x >> i) & 1 != 0


func _draw_codewords(data: PackedByteArray) -> void:
	var i := 0
	var right := size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x := right - j
				var upward := ((right + 1) & 2) == 0
				var y := size - 1 - vert if upward else vert
				if not _function[y][x] and i < data.size() * 8:
					_modules[y][x] = _bit(data[i >> 3], 7 - (i & 7))
					i += 1
		right -= 2


func _apply_mask(mask: int) -> void:
	for y in size:
		for x in size:
			if _function[y][x]:
				continue
			var flip := false
			match mask:
				0: flip = (x + y) % 2 == 0
				1: flip = y % 2 == 0
				2: flip = x % 3 == 0
				3: flip = (x + y) % 3 == 0
				4: flip = (x / 3 + y / 2) % 2 == 0
				5: flip = x * y % 2 + x * y % 3 == 0
				6: flip = (x * y % 2 + x * y % 3) % 2 == 0
				7: flip = ((x + y) % 2 + x * y % 3) % 2 == 0
			if flip:
				_modules[y][x] = not _modules[y][x]


## How hard the code is to read (lower is better), from the standard's four
## rules: long runs, 2 by 2 blocks, finder-like patterns, dark balance.
func _penalty() -> int:
	var p := 0
	for pass_ in 2:
		for a in size:
			var run := 1
			var line: Array = []
			for b in size:
				line.append(_modules[a][b] if pass_ == 0 else _modules[b][a])
			for b in range(1, size + 1):
				if b < size and line[b] == line[b - 1]:
					run += 1
				else:
					if run >= 5:
						p += 3 + run - 5
					run = 1
			for b in range(0, size - 6):
				if line[b] and not line[b + 1] and line[b + 2] and line[b + 3] and line[b + 4] \
						and not line[b + 5] and line[b + 6]:
					var before: bool = b >= 4 and not (line[b - 1] or line[b - 2] or line[b - 3] or line[b - 4])
					var after: bool = b + 10 < size and not (line[b + 7] or line[b + 8] or line[b + 9] or line[b + 10])
					if before or after:
						p += 40
	var dark := 0
	for y in size:
		for x in size:
			if _modules[y][x]:
				dark += 1
			if x < size - 1 and y < size - 1:
				var c: bool = _modules[y][x]
				if _modules[y][x + 1] == c and _modules[y + 1][x] == c and _modules[y + 1][x + 1] == c:
					p += 3
	var percent := dark * 100 / (size * size)
	p += absi(percent - 50) / 5 * 10
	return p
