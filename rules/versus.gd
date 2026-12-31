extends RefCounted
## A match between two people over the network: the rules of the match, and what the network adds to them.
## Every program runs the same copy. It changes only through apply(), in the order the server gives, and through tick().
## An input says for which tick it is meant. One that comes too late counts from now on, with the same gaps between its changes.
##
##   [tick, [after, keys], [after, keys, x, y], ..]   changes of the keys, `after` ticks after `tick`; x, y: the way the bow points
##   "leave"                                          gives up
##   "claim"                                          takes the win, when the other one has been silent for 20 s
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Bot := preload("res://rules/bot.gd")
const ARTS := {"classic": [Sim.CLASSIC], "katana": [Sim.KATANA], "archer": [Sim.ARCHER], "three": [Sim.CLASSIC, Sim.KATANA, Sim.ARCHER]}
const FIGHTERS: Array[String] = ["renji", "iwao"]
const FIRST := 420                       ## ticks before the first rally: time to find your side
const READY := 216                       ## ticks the card of a new round stays
const FAR := 240                         ## an input for a tick further ahead is refused
const MOST := 64                         ## changes that may wait, per player
const SILENT := 240                      ## ticks without a sign of life: the match waits for this player
const BACK := 180                        ## ticks between coming back and going on
const CLAIM := 2400                      ## ticks without a sign of life: the other one may take the win
const EARLY := 10                        ## a cut pressed up to 10 steps too early still counts
const NONE := 1                          ## no key: the bits of a record, (run + 1) | up 4 | down 8 | act 16
enum { PLAYED, LEFT, CLAIMED }

var m: Match
var t := 0                               ## ticks played, and so the number of the next one
var ready := FIRST                       ## ticks until the fighters may move
var back := 0                            ## above 0: the match waits for somebody
var how := PLAYED
var by := -1                             ## who won, if not by points
var keys: Array[int] = [NONE, NONE]
var orders: Array[Sim.Order] = [Sim.Order.new(), Sim.Order.new()]
var todo: Array[PackedInt64Array] = [PackedInt64Array(), PackedInt64Array()]      ## changes to come: tick, keys, x, y
var seen: Array[int] = [0, 0]            ## tick of the last sign of life
var early: Array[int] = [0, 0]
var was: Array[int] = [0, 0]
var bots: Array[Bot] = [null, null]      ## computer seats, only in the confirmed match


## from the match.state of the hub. Everything in it is checked, whatever is missing gets a default
func _init(st: Dictionary) -> void:
	var p := Match.Setup.new()
	var options: Dictionary = st.options if st.get("options") is Dictionary else {}
	var art := str(options.get("art", "classic"))
	p.arts.assign(ARTS.get(art, [Sim.CLASSIC]))
	p.duel = p.arts.size() > 1
	var players: Array = st.players if st.get("players") is Array else []
	for i in 2:
		var q: Dictionary = players[i] if i < players.size() and players[i] is Dictionary else {}
		var pick: Dictionary = q.pick if q.get("pick") is Dictionary else {}
		var id := str(pick.get("fighter", ""))
		p.fighters[i] = id if id in FIGHTERS else FIGHTERS[i]
	var seed_ := int(st.get("seed", 1))
	m = Match.new(p, seed_ & 1)
	m.record = false
	m.g.stops = true
	for i in 2:
		var level: Variant = players[i].get("bot") if i < players.size() and players[i] is Dictionary else null
		if level is String:
			bots[i] = Bot.new(i, level if Bot.SKILL.has(level) else "normal", seed_ + i * 7919, m.g.f[i])


## becomes a copy of another match, to look ahead. A copy has no computer seats: they keep their last keys
func take(o: RefCounted) -> void:
	t = o.t; ready = o.ready; back = o.back; how = o.how; by = o.by
	for i in 2:
		keys[i] = o.keys[i]
		orders[i].take(o.orders[i])
		todo[i] = o.todo[i].duplicate()
		seen[i] = o.seen[i]
		early[i] = o.early[i]
		was[i] = o.was[i]
	bots = [null, null]
	m.take(o.m)


func over() -> bool:
	return m.state == Match.DONE


func winner() -> int:
	return by if by >= 0 else m.winner()


## ticks since the last sign of life
func silence(slot: int) -> int:
	return t - seen[slot]


func can_claim(slot: int) -> bool:
	return not over() and bots[1 - slot] == null and silence(1 - slot) >= CLAIM


# ---------------------------------------------------------------- inputs

static func _int(v: Variant, lo: int, hi: int) -> bool:
	return v is int and v >= lo and v <= hi


func _valid(slot: int, d: Variant) -> bool:
	if not d is Array or d.size() < 2 or d.size() > 13 or not _int(d[0], 0, t + FAR) or todo[slot].size() / 4 + d.size() > MOST:
		return false
	var before := -1
	for n in range(1, d.size()):
		var c: Variant = d[n]
		if not c is Array or not (c.size() == 2 or c.size() == 4) or not _int(c[0], before + 1, 120) or not _int(c[1], 0, 31) or c[1] & 3 == 3:
			return false
		if c.size() == 4 and (not _int(c[2], -1000, 1000) or not _int(c[3], -1000, 1000) or (c[2] == 0 and c[3] == 0)):
			return false
		before = c[0]
	return true


## an input as it comes from the server. A wrong one does nothing. True if it changed what is known
func apply(slot: int, data: Variant) -> bool:
	if slot < 0 or slot > 1 or bots[slot] != null or over():
		return false
	if data is String:
		if data == "leave":
			_finish(1 - slot, LEFT)
			return true
		if data == "claim" and can_claim(slot):
			_finish(slot, CLAIMED)
			return true
		return false
	if not _valid(slot, data):
		return false
	seen[slot] = t
	var late := maxi(0, t - int(data[0]))
	for n in range(1, data.size()):
		var c: Array = data[n]
		plan(slot, data[0] + c[0] + late, c[1], c[2] if c.size() == 4 else 0, c[3] if c.size() == 4 else 0)
	return true


## one change of the keys. Two changes never share a tick, so the shortest tap is not lost
func plan(slot: int, at: int, k: int, x: int, y: int) -> void:
	var q := todo[slot]
	if not q.is_empty():
		at = maxi(at, q[q.size() - 4] + 1)
	q.append_array(PackedInt64Array([at, k, x, y]))
	todo[slot] = q


func _finish(who: int, how_: int) -> void:
	by = who
	how = how_
	m.state = Match.DONE


# ---------------------------------------------------------------- one tick

## the changes that are due; `all`: nothing runs, only the last one matters
func _due(s: int, all: bool) -> void:
	var q := todo[s]
	var n := 0
	while n < q.size() and q[n] <= t:
		keys[s] = q[n + 1]
		var x := float(q[n + 2])
		var y := float(q[n + 3])
		if x != 0.0 or y != 0.0:
			var l := sqrt(x * x + y * y)
			orders[s].ax = x / l
			orders[s].ay = y / l
		n += 4
		if not all:
			break
	if n > 0:
		todo[s] = q.slice(n)


func _order(s: int) -> void:
	var o := orders[s]
	var k := keys[s]
	var act := k >> 4 & 1
	o.mx = (k & 3) - 1
	o.up = k & 4 != 0
	o.down = k & 8 != 0
	o.act = act != 0
	if m.g.mode == Sim.KATANA:               # the blade follows the press, not the key that is held
		if act != 0 and was[s] == 0:
			early[s] = EARLY
		o.act = false
		if early[s] > 0:
			var q := m.g.p[s]
			if q.sw == 0 and q.rec <= 1 and q.act == 0:
				o.act = true
				early[s] = 0
			else:
				early[s] -= 1
	was[s] = act


## while the ball lies still both may go on running: nobody has to stop before the point is certain
func _stroll(s: int) -> void:
	var g := m.g
	var q := g.p[s]
	q.draw = 0
	if q.rec > 0:
		q.rec -= 1
	if q.sw != 0:
		q.sw_t += 1
		if q.sw_t >= Sim.SW_START + g.f[s].startup + Sim.SW_ACTIVE:
			q.sw = 0
	g._move(s, orders[s])


func _wait_for_people() -> bool:
	for s in 2:
		if bots[s] == null and silence(s) > SILENT:
			back = BACK
	if back <= 0:
		return false
	back -= 1
	return true


func tick() -> void:
	var g := m.g
	g.note = 0
	if over():
		_due(0, true)
		_due(1, true)
	elif _wait_for_people() or ready > 0:
		_due(0, true)
		_due(1, true)
		if back <= 0 and ready > 0:
			ready -= 1
	elif m.state == Match.RALLY:
		for s in 2:
			if bots[s] != null:
				orders[s].take(bots[s].play(g))
				keys[s] = (orders[s].mx + 1) | (4 if orders[s].up else 0) | (8 if orders[s].down else 0) | (16 if orders[s].act else 0)
			else:
				_due(s, false)
				_order(s)
		m.step(orders[0], orders[1])
	else:
		for s in 2:
			_due(s, true)
			_order(s)
			_stroll(s)
		var round_no := m.round_no
		g.note = 0
		m.step(orders[0], orders[1])
		if m.state == Match.RALLY:
			m.g.stops = true
			early = [0, 0]
			if m.round_no != round_no:
				ready = READY
			for s in 2:
				if bots[s] != null:
					bots[s].f = m.g.f[s]
					bots[s].reset()
	t += 1


## number of the whole state, to compare the programs
func state_hash() -> int:
	var g := m.g
	var v := PackedInt64Array([t, ready, back, how, by, m.state, m.wait, m.round_no, m.server, m.steps, m.rallies, m.longest,
		g.state_hash(), g.t, g.mode, g.server, g.winner, g.why, g.events, g.hits])
	v.append_array(PackedInt64Array(m.points + m.rounds + m.hits + keys + seen + early + was))
	for s in 2:
		v.append_array(todo[s])
		if bots[s] != null:
			v.append(bots[s].seed_state)
		v.append_array(PackedFloat64Array([orders[s].ax, orders[s].ay]).to_byte_array().to_int64_array())
	var h := 2166136261
	for w in v.to_byte_array().to_int32_array():
		h = ((h ^ (w & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
	return h
