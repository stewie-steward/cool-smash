extends RefCounted
## The rules of a match over the network: copies, inputs, waiting, leaving. Runs with --selftest.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Bot := preload("res://rules/bot.gd")
const Versus := preload("res://rules/versus.gd")

static var _bad := 0


static func check(what: String, good: bool) -> void:
	if not good:
		_bad += 1
		print("SELFTEST FAIL: ", what)


static func state(art := "classic", seed_ := 1, bots := [null, null]) -> Dictionary:
	return {"seed": seed_, "options": {"art": art}, "players": [{"slot": 0, "pick": {}, "bot": bots[0]}, {"slot": 1, "pick": {"fighter": "iwao"}, "bot": bots[1]}]}


## every value of an object and of the objects in it as text
static func dump(o: Variant, deep := 0) -> String:
	if o is Array:
		return "[" + ",".join((o as Array).map(func(x: Variant) -> String: return dump(x, deep + 1))) + "]"
	if not o is Object or deep > 5:
		return var_to_str(o)
	var out: Array[String] = []
	for p: Dictionary in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["rec", "record", "bots"]:
			out.append("%s=%s" % [p.name, dump(o.get(p.name), deep + 1)])
	return "{" + " ".join(out) + "}"


## two people played by computer players: inputs as they would come over the network
class Pair:
	var v: Versus
	var minds: Array[Bot] = []
	var g: Sim
	var last := [-1, -1]

	static func mask(o: Sim.Order) -> int:
		return (o.mx + 1) | (4 if o.up else 0) | (8 if o.down else 0) | (16 if o.act else 0)


	## the wish of a computer player as an input of a person
	static func input(at: int, o: Sim.Order) -> Array:
		var x := roundi(o.ax * 1000)
		var y := roundi(o.ay * 1000)
		return [at, [0, mask(o), x, y] if x != 0 or y != 0 else [0, mask(o)]]

	func _init(st: Dictionary, skill := "hard") -> void:
		v = Versus.new(st)
		for i in 2:
			minds.append(Bot.new(i, skill, 77 + i + int(st.seed) * 31, v.m.g.f[i]))

	func step() -> void:
		if v.m.g != g:
			g = v.m.g
			for i in 2:
				minds[i].f = g.f[i]
				minds[i].reset()
		for i in 2:
			var o := minds[i].play(g) if v.m.state == Match.RALLY and v.ready <= 0 and v.back <= 0 else Sim.Order.new()
			var k := mask(o)
			if k != last[i] or v.t % 60 == 0:
				last[i] = k
				v.apply(i, input(v.t, o))
		v.tick()


static func run() -> bool:
	_bad = 0
	_copies()
	_inputs()
	_people()
	_whole()
	print("SELFTEST versus: ", "OK" if _bad == 0 else "%d FAILED" % _bad)
	return _bad == 0


## a copy has every value, goes the same way, and leaves the original alone
static func _copies() -> void:
	var copy := Versus.new(state("three"))
	for art: String in Versus.ARTS:
		var p := Pair.new(state(art, 5))
		var rnd := 1
		for n in 9000:
			p.step()
			rnd = (rnd * 1103515245 + 12345) & 0x7FFFFFFF
			if (rnd >> 8) % 400 != 0:
				continue
			copy.take(p.v)
			var before := p.v.state_hash()
			check("%s, tick %d: the copy has the same number" % [art, n], copy.state_hash() == before)
			check("%s, tick %d: and every value" % [art, n], dump(copy.m) == dump(p.v.m) and dump(copy) == dump(p.v))
			var other := Versus.new(state(art))
			other.take(copy)
			for k in 90:
				copy.plan(0, copy.t, (rnd >> (k % 20)) & 2 | 4, 0, 0)
				copy.tick()
			check("%s, tick %d: the original stays as it was" % [art, n], p.v.state_hash() == before and other.state_hash() == before)
			for k in 60:
				other.tick()
			copy.take(p.v)
			for k in 60:
				copy.tick()
			check("%s, tick %d: two copies go the same way" % [art, n], other.state_hash() == copy.state_hash())


static func _inputs() -> void:
	var v := Versus.new(state())
	var before := v.state_hash()
	for d: Variant in [null, 5, "x", "claim", {}, [], [0], [0, 5], [0, []], [0, [0]], [0, [0, 3]], [0, [0, 32]], [0, [0, -1]], [0, [-1, 1]], [0, [0, 1.5]], [0.5, [0, 1]],
			["0", [0, 1]], [-1, [0, 1]], [9999, [0, 1]], [0, [0, 1, 0, 0]], [0, [0, 1, 2000, 0]], [0, [0, 1, 5]], [0, [5, 1], [5, 2]], [0, [0, "1"]], range(40), [0, [0, 1, null, 1]]]:
		check("refused: %s" % str(d), not v.apply(0, d) and v.state_hash() == before)
	check("nobody has slot 2 or -1", not v.apply(2, [0, [0, 2]]) and not v.apply(-1, "leave") and v.state_hash() == before)
	for n in 200:
		v.apply(1, [v.t + 100, [0, 1]])
	check("not more than %d changes wait" % Versus.MOST, v.todo[1].size() / 4 <= Versus.MOST)
	# a change counts at its tick, a late one at once, and a tap keeps its length
	v = Versus.new(state())
	v.ready = 0
	v.apply(0, [10, [0, 2], [7, 1]])
	var run := []
	for n in 40:
		if n == 30:
			v.apply(0, [12, [0, 0], [3, 1]])
		v.tick()
		if v.orders[0].mx != 0:
			run.append([n, v.orders[0].mx])
	check("keys count at their ticks: %s" % str(run), run == [[10, 1], [11, 1], [12, 1], [13, 1], [14, 1], [15, 1], [16, 1], [30, -1], [31, -1], [32, -1]])
	v = Versus.new(state("katana"))          # press and let go in one message that comes much too late
	v.ready = 0
	for n in 50:
		v.tick()
	v.apply(0, [3, [0, 17], [1, 1]])
	v.apply(0, [4, [0, 17], [1, 1]])
	v.tick()
	check("a late tap still cuts", v.m.g.p[0].sw != 0)
	check("two messages for the same tick keep their order", v.todo[0].size() == 12 and v.todo[0][0] < v.todo[0][4] and v.todo[0][4] < v.todo[0][8])


static func _people() -> void:
	var v := Versus.new(state())
	v.ready = 0
	for n in Versus.CLAIM - 1:
		if n % 60 == 0:
			v.apply(0, [v.t, [0, 2]])
			v.apply(0, "claim")
		v.tick()
	check("the match waits for somebody who is silent", v.back > 0 and v.m.steps <= Versus.SILENT + 1 and not v.over())
	check("no claim before 20 seconds", not v.can_claim(0))
	v.tick()
	check("nobody claims against somebody who is there", not v.can_claim(1))
	var w := Versus.new(state())
	w.take(v)
	v.apply(0, "claim")
	check("the claim ends the match", v.over() and v.winner() == 0 and v.how == Versus.CLAIMED)
	w.apply(1, [w.t, [0, 1]])
	var steps := w.m.steps
	for n in Versus.BACK + 10:
		if n % 60 == 0:
			w.apply(0, [w.t, [0, 1]])
			w.apply(1, [w.t, [0, 1]])
		w.tick()
	check("after coming back it goes on, a moment later", w.back == 0 and w.m.steps > steps and w.m.steps - steps < 15)
	w.apply(1, "leave")
	check("who leaves loses", w.over() and w.winner() == 0 and w.how == Versus.LEFT)
	var h := w.state_hash()
	check("nothing counts after the end", not w.apply(0, "leave") and not w.apply(0, [w.t, [0, 2]]) and w.state_hash() == h and w.winner() == 0)


## whole matches: every art comes to an end, twice the same, also with a computer seat
static func _whole() -> void:
	for art: String in Versus.ARTS:
		var ends := []
		for again in 2:
			var p := Pair.new(state(art, 3, [null, "normal"] if art == "classic" else [null, null]))
			while not p.v.over() and p.v.t < 150000:
				p.step()
			ends.append(p.v.state_hash())
			check("%s ends: %s" % [art, p.v.m.history], p.v.over() and p.v.m.history.size() >= 2 and p.v.how == Versus.PLAYED and p.v.winner() >= 0)
		check("%s: the same match twice" % art, ends[0] == ends[1])
