extends RefCounted
## A recorded point as one line of text, to send it to somebody else.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Look := preload("res://view/look.gd")
const VERSION := 1
const LONGEST := 60000                   ## bytes and steps a code may have
const NAMES: Array[String] = ["even", "renji", "iwao", "shiori", "kaede"]


static func write(r: Match.Record) -> String:
	var b := StreamPeerBuffer.new()
	b.put_u8(VERSION)
	b.put_u8(r.mode)
	b.put_u8(r.server)
	for n in r.fighters:
		b.put_u8(maxi(0, NAMES.find(n)))
	b.put_double(r.tune.heat)
	b.put_double(r.tune.jump_hit)
	b.put_double(r.tune.jump_min)
	b.put_u16(r.tune.land)
	b.put_u16(r.steps)
	b.put_u32(r.end_hash)
	for s in 2:
		var k := r.keys[s]
		var i := 0
		while i < r.steps:
			var n := 1
			while i + n < r.steps and k[i + n] == k[i] and n < 60000:
				n += 1
			b.put_u16(n)
			b.put_u8(k[i])
			i += n
		b.put_u16(r.aim[s].size() / 3)
		for x in r.aim[s]:
			b.put_double(x)
	var raw := b.data_array
	var text := Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	return "%s%d-%d-%08x-%s" % [Look.CODE, VERSION, raw.size(), text.hash(), text]


## the record, or null when the text is not a valid code
static func read(text: String) -> Match.Record:
	var part := text.strip_edges().split("-", true, 3)
	if part.size() != 4 or part[0] != "%s%d" % [Look.CODE, VERSION] or not part[1].is_valid_int() or part[3].length() > 400000 or part[2] != "%08x" % part[3].hash():
		return null
	var size := int(part[1])
	if size < 40 or size > 2000000 or RegEx.create_from_string("^[A-Za-z0-9+/=]+$").search(part[3]) == null:
		return null
	var raw := Marshalls.base64_to_raw(part[3]).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != size:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = raw
	var r := Match.Record.new()
	if b.get_u8() != VERSION:
		return null
	r.mode = b.get_u8()
	r.server = b.get_u8()
	for i in 2:
		var f := b.get_u8()
		if f >= NAMES.size():
			return null
		r.fighters.append(NAMES[f])
	r.tune = Sim.Tune.new()
	r.tune.heat = clampf(b.get_double(), 0.0, 1.0)
	r.tune.jump_hit = clampf(b.get_double(), 0.5, 3.0)
	r.tune.jump_min = clampf(b.get_double(), 0.0, 3.0)
	r.tune.land = mini(b.get_u16(), 120)
	r.steps = b.get_u16()
	r.end_hash = b.get_u32()
	if r.mode > 2 or r.server > 1 or r.steps < 1 or r.steps > LONGEST:
		return null
	for s in 2:
		while r.keys[s].size() < r.steps:
			if b.get_available_bytes() < 3:
				return null
			var n := b.get_u16()
			var k := b.get_u8()
			if n < 1 or r.keys[s].size() + n > r.steps or (k & 3) == 3:
				return null
			var run := PackedByteArray()
			run.resize(n)
			run.fill(k)
			r.keys[s].append_array(run)
		if b.get_available_bytes() < 2:
			return null
		var m := b.get_u16()
		if b.get_available_bytes() < m * 24:
			return null
		for i in m * 3:
			r.aim[s].append(b.get_double())
	var p := Match.Player.new(r)             # it must end in the state it promises
	var g := r.start()
	while p.next():
		g.step(p.o[0], p.o[1])
	return r if g.state_hash() == r.end_hash else null
