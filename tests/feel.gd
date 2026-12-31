extends RefCounted
## Two players on a made-up line, in made-up time: the real network part, the real look ahead, a small stand-in for the hub.
## --feel prints what a delay does to the picture; a short run belongs to --selftest.
const Net := preload("res://net/net.gd")
const Ahead := preload("res://view/ahead.gd")
const Versus := preload("res://rules/versus.gd")
const Match := preload("res://rules/match.gd")
const Sim := preload("res://rules/sim.gd")
const Bot := preload("res://rules/bot.gd")
const VersusTest := preload("res://tests/versus.gd")


## delay and jitter in seconds, order kept
class Line:
	var delay := 0.0
	var jitter := 0.0
	var rnd: RandomNumberGenerator
	var _q: Array = []
	var _last := 0.0

	func put(now: float, m: Dictionary) -> void:
		_last = maxf(_last, now + delay + rnd.randf() * jitter)
		_q.append([_last, JSON.stringify(m)])

	func due(now: float) -> Array:
		var out := []
		while not _q.is_empty() and _q[0][0] <= now:
			out.append(JSON.parse_string(_q.pop_front()[1]))
		return out

	func cut() -> void:
		_q.clear()


class Wire extends "res://net/net.gd":
	var up: Line
	var now := 0.0
	var linked := true
	var sent := 0

	func _send(m: Dictionary) -> bool:
		if linked:
			up.put(now, m)
			sent += 1
		return linked


class Client:
	var net := Wire.new()
	var down := Line.new()
	var see := Ahead.new()
	var mind: Bot
	var g: Sim
	var hashes := {}
	var drawn := Vector2.ZERO
	var phase := 0
	var steps: Array[float] = []             ## how far the drawn ball moved from picture to picture
	var wild := 0                            ## tests: keys without sense, this many changes per second
	var rnd: RandomNumberGenerator
	var _keys := 1

	func _init(delay: float, jitter: float, p_rnd: RandomNumberGenerator, plain: bool) -> void:
		rnd = p_rnd
		net.up = Line.new()
		for l: Line in [net.up, down]:
			l.delay = delay
			l.jitter = jitter
			l.rnd = rnd
		see.plain = plain
		see.send = func(d: Variant) -> bool: return net.input(d)
		see.sample = _sample
		net.on_init = func(st: Dictionary) -> int:
			see.start(st)
			mind = Bot.new(see.me, "hard", 5 + see.me, see.soon.m.g.f[see.me])
			return roundi(st.turnMs / 1000.0 / Sim.DT)
		net.on_input = see.confirm
		net.on_tick = func() -> void:
			see.step_real()
			if see.real.t % 300 == 0:
				hashes[see.real.t] = see.real.state_hash()
		net.on_hash = func() -> String: return str(see.real.state_hash())

	func _sample(v: Versus) -> Array:
		if wild > 0:
			if rnd.randf() < wild / 120.0:
				_keys = rnd.randi_range(0, 2) | (rnd.randi_range(0, 7) << 2)
			return [_keys, rnd.randi_range(-900, 900), rnd.randi_range(1, 900)]
		if v.m.g != g:
			g = v.m.g
			mind.f = g.f[see.me]
			mind.reset()
		if v.m.state != Match.RALLY or v.ready > 0 or v.back > 0:
			return [Versus.NONE, 0, 0]
		var o := mind.play(g)
		return [VersusTest.Pair.mask(o), roundi(o.ax * 1000), roundi(o.ay * 1000)]

	func frame(now: float, dt: float) -> void:
		net.now = now
		for m: Dictionary in down.due(now):
			if net.linked:
				net._receive(m)
		if net.st.is_empty():
			return
		see.behind = net.behind()
		net.pump(dt)
		see.frame(dt, net.alpha())
		if see.phase == phase and phase % 2 == 1:
			steps.append(see.ball.distance_to(drawn))
		phase = see.phase
		drawn = see.ball
		see.events.clear()


class Hub:
	var st := {}
	var turn := 0
	var log_ := {}
	var waiting := []

	func beat(now: float, all: Array) -> void:
		var i := waiting
		waiting = []
		if not i.is_empty():
			log_[str(turn)] = i
		for c: Client in all:
			if c.net.linked:
				c.down.put(now, {"type": "turn", "n": turn, "i": i})
		turn += 1

	func state(you: int) -> Dictionary:
		var m := st.duplicate(true)
		m.merge({"type": "match.state", "you": you, "turn": turn, "log": log_, "turnMs": 50, "started": true, "ended": false, "online": [0, 1]}, true)
		return m


## plays `sec` seconds. cut: second at which the line of player 2 is gone for three seconds
static func play(art: String, delay: float, jitter: float, sec: float, seed_: int, plain := false, cut := -1.0, wild := 0) -> Dictionary:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = seed_
	var hub := Hub.new()
	hub.st = VersusTest.state(art, seed_)
	var all: Array[Client] = []
	for i in 2:
		all.append(Client.new(delay, jitter, rnd, plain))
		all[i].wild = wild
		all[i].down.put(0.0, hub.state(i))
	var beat := 0.05
	for n in int(sec * 240.0):
		var now := n / 240.0
		if cut > 0.0 and n == int(cut * 240.0):
			all[1].net.linked = false
			all[1].net.up.cut()
			all[1].down.cut()
		if cut > 0.0 and n == int((cut + 3.0) * 240.0):
			all[1].net.linked = true
			all[1].down.put(now, hub.state(1))
		for i in 2:
			for m: Dictionary in all[i].net.up.due(now):
				if m.type == "match.input":
					hub.waiting.append([i, m.d])
				elif m.type == "match.join":
					all[i].down.put(now, hub.state(i))
		if now >= beat:
			beat += 0.05
			hub.beat(now, all)
		for i in 2:
			if n % 4 == i * 2:
				all[i].frame(now, 1.0 / 60.0)
	var same := 0
	var other := 0
	for k: int in all[0].hashes:
		if all[1].hashes.has(k):
			same += int(all[0].hashes[k] == all[1].hashes[k])
			other += int(all[0].hashes[k] != all[1].hashes[k])
	var out := {"same": same, "other": other, "ticks": all[0].see.real.t, "all": all, "messages": (all[0].net.sent + all[1].net.sent) / 2.0 / sec}
	for c in all:
		c.net.free()
	return out


## one line of numbers for both players together
static func line(r: Dictionary) -> String:
	var a: Dictionary = r.all[0].see.stats
	var b: Dictionary = r.all[1].see.stats
	var sum := func(k: String) -> float: return float(a[k]) + float(b[k])
	var most := func(k: String) -> float: return maxf(a[k], b[k])
	var steps: Array[float] = []
	for c: Client in r.all:
		steps.append_array(c.steps)
	steps.sort()
	var jumps := steps.filter(func(x: float) -> bool: return x > 0.8).size()
	var minutes: float = r.ticks / 7200.0
	return "ahead %3.0f ms, late inputs %4.1f %% (at most %d ms), own fighter put right %.1f a minute (at most %.2f m), ball %.1f a minute (at most %.2f m), ball jumps over 0.8 m %.1f a minute, largest %.2f m, %.1f messages/s, again %.1f/s, %.3f ms a frame (at most %.2f)" % [
		sum.call("lead") / sum.call("frames") / 0.12, 100.0 * sum.call("late") / maxf(1.0, sum.call("inputs")), roundi(most.call("latest") / 0.12), sum.call("me_fixes") / 2.0 / minutes, most.call("me_far"),
		sum.call("ball_fixes") / 2.0 / minutes, most.call("ball_far"), jumps / 2.0 / minutes, steps[-1] if not steps.is_empty() else 0.0, r.messages, sum.call("again") * 60.0 / sum.call("frames"), sum.call("usec") / 1000.0 / sum.call("frames"), most.call("usec_most") / 1000.0]


static func run(sec: float) -> bool:
	var ok := true
	for art: String in ["classic", "katana", "archer"]:
		for d: Array in [[0.005, 0.005], [0.06, 0.03], [0.12, 0.04], [0.2, 0.06]]:
			for plain: bool in [false, true]:
				var r := play(art, d[0], d[1], sec, 3, plain)
				ok = ok and r.other == 0 and r.same > 0
				print("FEEL %s %3d +%2d ms %s: %s %s" % [art, d[0] * 1000, d[1] * 1000, "plain" if plain else "ball by side", line(r), "" if r.other == 0 else "DIFFERENT"])
	for d: Array in [[0.02, 0.01], [0.06, 0.04]]:
		var r := play("katana", d[0], d[1], sec, 3, false, sec * 0.3)
		ok = ok and r.other == 0 and r.same > 0
		print("FEEL katana %d ms, player 2 gone for 3 s: %s" % [d[0] * 1000, line({"all": [r.all[1], r.all[1]], "ticks": r.ticks, "messages": 0})])
	print("FEEL ", "OK" if ok else "FAILED")
	return ok


## the short run of the self test
static func check() -> bool:
	var ok := true
	for a: Array in [["classic", 0.06, 0.03, -1.0, 0], ["katana", 0.03, 0.0, 12.0, 0], ["archer", 0.06, 0.03, 15.0, 0], ["three", 0.1, 0.05, 10.0, 9], ["katana", 0.05, 0.05, -1.0, 14]]:
		var r := play(a[0], a[1], a[2], 32.0, 11, false, a[3], a[4])
		var good: bool = r.other == 0 and r.same >= 8 and r.ticks > 3400
		if a[3] < 0.0 and a[4] == 0:
			good = good and r.all[0].see.stats.me_far < 0.5
		for c: Client in r.all:                  # what runs ahead is what a fresh copy would be
			var before := c.see.soon.state_hash()
			c.see._again()
			good = good and c.see.soon.state_hash() == before
		if not good:
			print("SELFTEST FAIL: two on a line, %s: same %d, other %d, ticks %d, %s" % [str(a), r.same, r.other, r.ticks, line(r)])
			ok = false
	print("SELFTEST two on a line: ", "OK" if ok else "FAILED")
	return ok
