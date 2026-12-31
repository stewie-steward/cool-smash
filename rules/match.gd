extends RefCounted
## A match: rounds, points, who serves, and the record of every rally. The picture calls step() 120 times a second.
const Sim := preload("res://rules/sim.gd")
const PAUSE_POINT := 190                 ## steps after a point, about 1.6 s
const PAUSE_ROUND := 540
const PAUSE_TRY := 100                   ## practice: steps until the ball is back
enum { RALLY, POINT, ROUND, DONE }

## what kind of match
class Setup:
	var arts: Array[int] = [Sim.CLASSIC, Sim.KATANA, Sim.ARCHER]
	var duel := false                    ## one round per art, else best of three rounds in arts[0]
	var pure := false                    ## no heat, no jump hit, one round to 15
	var fighters: Array[String] = ["renji", "iwao"]
	var equal := false
	var practice := false                ## no opponent, no end: points[0] counts the tries that came down on the other side
	var tune := Sim.Tune.new()


## one recorded rally: enough to play it again
class Record:
	var mode := 0
	var server := 0
	var fighters: Array[String] = []
	var tune: Sim.Tune
	var keys: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	var aim: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]     ## three numbers per change: step, ax, ay
	var end_hash := 0
	var steps := 0
	var solo := false

	func add(slot: int, o: Sim.Order) -> void:
		keys[slot].append((o.mx + 1) | (4 if o.up else 0) | (8 if o.down else 0) | (16 if o.act else 0))
		var a := aim[slot]
		var n := a.size()
		if (n == 0 and (o.ax != 0.0 or o.ay != 0.0)) or (n > 0 and (a[n - 2] != o.ax or a[n - 1] != o.ay)):
			a.append_array(PackedFloat64Array([keys[slot].size() - 1, o.ax, o.ay]))

	func start() -> Sim:
		var s := Sim.new(mode, server, Sim.fighter(fighters[0]), Sim.fighter(fighters[1]), tune)
		s.solo = solo
		return s


## plays a record: next() gives both orders of the next step
class Player:
	var r: Record
	var at := 0
	var n: Array[int] = [0, 0]
	var o: Array[Sim.Order] = [Sim.Order.new(), Sim.Order.new()]

	func _init(rec: Record) -> void:
		r = rec

	func next() -> bool:
		if at >= r.steps:
			return false
		for s in 2:
			var k := r.keys[s][at]
			var q := o[s]
			q.mx = (k & 3) - 1
			q.up = k & 4 != 0
			q.down = k & 8 != 0
			q.act = k & 16 != 0
			var a := r.aim[s]
			if n[s] < a.size() and int(a[n[s]]) == at:
				q.ax = a[n[s] + 1]
				q.ay = a[n[s] + 2]
				n[s] += 3
		at += 1
		return true


var setup: Setup
var g: Sim
var rec: Record
var state := RALLY
var wait := 0
var points: Array[int] = [0, 0]
var rounds: Array[int] = [0, 0]
var round_no := 0
var server := 0
var history: Array = []                  ## per finished round: [art, points left, points right]
var steps := 0
var rallies := 0
var longest := 0
var hits: Array[int] = [0, 0]
var record := true                       ## off in a match over the network: no replay of a point


func _init(p: Setup, first_server: int) -> void:
	setup = p
	server = first_server
	if p.pure:
		p.tune = p.tune.copy()
		p.tune.heat = 0.0
		p.tune.jump_hit = 1.0
	_rally()


## becomes a copy of another match. The copy keeps no record
func take(o: RefCounted) -> void:
	setup = o.setup; state = o.state; wait = o.wait; round_no = o.round_no; server = o.server
	steps = o.steps; rallies = o.rallies; longest = o.longest
	points.assign(o.points)
	rounds.assign(o.rounds)
	hits.assign(o.hits)
	history = o.history.duplicate(true)
	record = false
	g.take(o.g)


func art() -> int:
	return setup.arts[round_no % setup.arts.size()] if setup.duel else setup.arts[0]


func round_points() -> int:
	return 15 if setup.pure and not setup.duel else 9


func rounds_to_win() -> int:
	return 1 if setup.pure and not setup.duel else 2


func _over(who: int) -> bool:
	var a := points[who]
	var b := points[1 - who]
	return (a >= round_points() and a - b >= 2) or a >= (99 if round_points() == 15 else 12)


## would this side win the round, or the match, with the next point?
func round_point(who: int) -> bool:
	points[who] += 1
	var w := _over(who)
	points[who] -= 1
	return w


func match_point(who: int) -> bool:
	return round_point(who) and rounds[who] + 1 >= rounds_to_win()


func _rally() -> void:
	rec = Record.new()
	rec.mode = art()
	rec.server = server
	rec.fighters.assign(["even", "even"] if setup.equal else setup.fighters)
	rec.tune = setup.tune.copy()
	rec.solo = setup.practice
	g = rec.start()
	state = RALLY


func step(a: Sim.Order, b: Sim.Order) -> void:
	if state == RALLY:
		if record:
			rec.add(0, a)
			rec.add(1, b)
		g.step(a, b)
		steps += 1
		if g.over != 0:
			if record:
				rec.steps = g.t
				rec.end_hash = g.state_hash()
			rallies += 1
			longest = maxi(longest, g.t)
			for w in g.log_who:
				hits[w] += 1
			if setup.practice:
				points[0] += 1 if g.winner == 0 else 0
				state = POINT
				wait = PAUSE_TRY
				return
			points[g.winner] += 1
			server = g.winner
			state = POINT
			wait = PAUSE_POINT
			if _over(g.winner):
				rounds[g.winner] += 1
				history.append([art(), points[0], points[1]])
				state = DONE if rounds[g.winner] >= rounds_to_win() else ROUND
				wait = PAUSE_ROUND
		return
	g.note = 0
	if state == DONE:
		return
	wait -= 1
	if wait <= 0:
		if state == ROUND:
			server = 1 - g.winner            # the loser of a round serves first in the next one
			points = [0, 0]
			round_no += 1
		_rally()


## practice: on to the next art, and the count starts again
func next_art() -> void:
	round_no += 1
	points = [0, 0]
	rallies = 0
	_rally()


func winner() -> int:
	return -1 if state != DONE else (0 if rounds[0] > rounds[1] else 1)


func skip_pause() -> void:
	if state == POINT or state == ROUND:
		wait = mini(wait, 1)
