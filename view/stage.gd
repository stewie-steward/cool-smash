extends Node2D
## Runs a match: collects the orders, steps the rules and keeps what the picture needs. It never changes the state of the rules.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Bot := preload("res://rules/bot.gd")
const Look := preload("res://view/look.gd")
const Figure := preload("res://view/figure.gd")
const Devices := preload("res://view/devices.gd")
const Settings := preload("res://view/settings.gd")
const Sounds := preload("res://view/sounds.gd")
const HELP_TIME := 60.0                  ## seconds the controls stay on the screen, per art
signal finished

var cfg: Settings
var snd: Sounds
var dev := Devices.new()
var link                                 ## view/online.gd while a match over the network runs: it moves everything, the stage draws
var seat := 0                            ## the side of the only player at this screen
var m: Match
var g: Sim
var humans := 1
var skill := "normal"
var bots: Array[Bot] = []
var figs: Array[Figure] = []
var on := false
var paused := false
var ready_wait := 0.0
var alpha := 1.0
var freeze := 0.0
var shake := 0.0
var clock := 0.0
var turbo := 1.0                         ## tests run faster
var robot: Callable                      ## tests: called before every step
var art_time: Array[float] = [0.0, 0.0, 0.0]
var debug := false
var served: Array = [[false, false, false], [false, false, false]]     ## per side and art: a serve has worked
## why player 1 lost points in this match, for the hint on the end screen
var lost := {}
var _mine := false                       ## player 1 has touched the ball since it came over
## between two steps
var ball0 := Vector2.ZERO
var ball1 := Vector2.ZERO
var ball := Vector2.ZERO
var feet0: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var feet1: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var orders: Array[Sim.Order] = [Sim.Order.new(), Sim.Order.new()]
var fx: Array = []                       ## [kind, place, age, life, colour, size, speed]
var trail: Array = []                    ## [place, age]
var land_x := 0.0
var land_t := 0
var land_len := 1
var land_ok := false
var replay: Match.Player
var replay_done: Callable                ## what comes after it, otherwise the match goes on
var last: Match.Record
var quick := 0.0                         ## the last touch was a jump hit
## measured
var step_ms := 0.0
var step_worst := 0.0
var _sum := 0
var _cnt := 0
var _max := 0
var _since := 0.0
var _acc := 0.0
var _loose := Vector2.ZERO
var _fall: Array[float] = [0.0, 0.0]
var _done_wait := 0.0
var _rnd := RandomNumberGenerator.new()


func start(setup: Match.Setup, p_humans: int, p_skill: String, server: int) -> void:
	humans = p_humans
	skill = p_skill
	link = null
	seat = 0
	dev.seat = 0
	dev.raw = false
	dev.humans = humans
	dev.help = cfg.v.aim_help
	dev.mouse_aims = false
	m = Match.new(setup, server)
	figs = [Figure.new(0, setup.fighters[0]), Figure.new(1, setup.fighters[1])]
	bots = []
	for i in 2:
		bots.append(Bot.new(i, skill, (Time.get_ticks_usec() + i * 7919) if turbo == 1.0 else 11 + i, m.g.f[i]))
	on = true
	paused = false
	replay = null
	replay_done = Callable()
	last = null
	_done_wait = 1.8
	ready_wait = 1.8
	lost = {"untouched": 0, "short": 0, "late": 0, "touches": 0, "missed": 0}
	_new_rally()


## a match over the network, also when it starts again after the connection was gone
func join(p_link: Node) -> void:
	link = p_link
	seat = link.see.me
	humans = 1
	dev.humans = 1
	dev.seat = seat
	dev.raw = true
	dev.help = 1.0                       # the same help for both
	dev.reset()
	m = link.see.real.m
	g = link.shown
	figs = [Figure.new(0, m.setup.fighters[0]), Figure.new(1, m.setup.fighters[1])]
	bots = []
	on = true
	paused = false
	replay = null
	last = null
	lost = {"untouched": 0, "short": 0, "late": 0, "touches": 0, "missed": 0}
	fx = []
	_place()


## practice: the next of the three arts
func next_art() -> void:
	m.next_art()
	last = null
	ready_wait = 1.8
	_new_rally()


func stop() -> void:
	on = false
	replay = null
	m = null
	g = null


## not a player at this screen
func is_bot(i: int) -> bool:
	if link != null:
		return i != seat
	return humans == 0 or (humans == 1 and i == 1)


func who(i: int) -> String:
	if link != null:
		return link.names[i].to_upper()
	return Look.NAMES[m.setup.fighters[i]]


func _new_rally() -> void:
	g = m.g
	for i in 2:
		bots[i].f = g.f[i]
		bots[i].reset()
	dev.reset()
	_mine = false
	_place()


func _place() -> void:
	ball1 = Vector2(g.bx, g.by)
	ball0 = ball1
	for i in 2:
		feet1[i] = Vector2(g.p[i].x, g.p[i].y)
		feet0[i] = feet1[i]
		figs[i].mood = 0
		figs[i].trail.clear()
		_fall[i] = 0.0
	trail.clear()
	land_ok = false
	quick = 0.0
	orders = [Sim.Order.new(), Sim.Order.new()]


func can_replay() -> bool:
	return last != null and replay == null


## plays the last point again: at most the final seven seconds of it
func start_replay() -> void:
	if not can_replay():
		return
	replay = Match.Player.new(last)
	g = last.start()
	_place()
	while replay.at < last.steps - 840 and replay.next():
		g.step(replay.o[0], replay.o[1])
	_place()
	if g.live != 0:
		_predict()
	paused = false
	freeze = 0.0


func end_replay() -> void:
	replay = null
	g = m.g
	_place()
	if g.over != 0:
		_mood()
	if replay_done.is_valid():
		var c := replay_done
		replay_done = Callable()
		c.call()


func speed_now() -> float:
	return cfg.v.speed * turbo * (0.65 if replay != null else 1.0)


func _process(dt: float) -> void:
	if not on:
		return
	if link != null:
		_linked(dt)
		return
	var real := minf(dt, 0.1)
	if paused:
		return
	clock += real
	shake = maxf(0.0, shake - real * 5.0)
	quick = maxf(0.0, quick - real)
	if replay == null and m.state == Match.RALLY:
		art_time[g.mode] += real
	if freeze > 0.0:
		freeze -= real
	elif ready_wait > 0.0 and replay == null:
		ready_wait -= real * minf(turbo, 4.0)
	else:
		_acc += real * speed_now()
		var n := 0
		while _acc >= Sim.DT and freeze <= 0.0 and on:
			_acc -= Sim.DT
			var t0 := Time.get_ticks_usec()
			_one_step()
			t0 = Time.get_ticks_usec() - t0
			_sum += t0
			_max = maxi(_max, t0)
			_cnt += 1
			n += 1
			if n >= 16 * turbo:
				_acc = 0.0
				break
		if m != null and m.state == Match.DONE and replay == null and _done_wait > 0.0:
			_done_wait -= real * turbo
			if _done_wait <= 0.0:
				finished.emit()
	if not on:
		return
	_since += real
	if _since > 0.5 and _cnt > 0:
		step_ms = _sum / 1000.0 / _cnt
		step_worst = _max / 1000.0
		_sum = 0
		_cnt = 0
		_max = 0
		_since = 0.0
	alpha = clampf(_acc / Sim.DT, 0.0, 1.0)
	ball = ball0.lerp(ball1, alpha)
	for i in 2:
		feet[i] = feet0[i].lerp(feet1[i], alpha)
	if freeze <= 0.0:
		_figures(real * clampf(speed_now(), 0.3, 3.0))
	_traces(real)


## what the ball and the effects leave behind
func _traces(real: float) -> void:
	for t in trail:
		t[1] += real
	while not trail.is_empty() and trail[0][1] > 0.16:
		trail.pop_front()
	if g.live != 0:
		trail.append([ball, 0.0])
	for e in fx:
		e[2] += real
	fx = fx.filter(func(e: Array) -> bool: return e[2] < e[3])


## a match over the network on a phone: small letters are drawn bigger
func phone() -> bool:
	return link != null and dev.touch != null and dev.touch.enabled


## over the network: the link moves everything, here it gets its sound, its effects and its poses
func _linked(dt: float) -> void:
	var real := minf(dt, 0.1)
	clock += real
	shake = maxf(0.0, shake - real * 5.0)
	quick = maxf(0.0, quick - real)
	link.step(dt)
	if not on:
		return
	var see: Object = link.see
	ready_wait = see.soon.ready / 120.0
	alpha = 1.0
	if m.state == Match.RALLY and ready_wait <= 0.0:
		art_time[g.mode] += real
	for i in 2:
		feet[i] = see.feet[i]
		feet1[i] = feet[i]
		var v: Object = see.soon if i == seat else see.real
		figs[i].mood = 0 if v.m.state == Match.RALLY or m.state == Match.RALLY or v.m.g.p[i].vx != 0.0 else (1 if i == m.g.winner else -1)
	if g.over == 0:
		ball1 = see.ball
	for e: Array in see.events:
		_link_event(e)
	see.events.clear()
	if g.over != 0:                          # it rolls out until the next rally begins
		_acc = minf(_acc + real, 0.1)
		while _acc >= Sim.DT:
			_acc -= Sim.DT
			ball0 = ball1
			_loose_ball()
	ball = ball1
	land_x = see.land_x
	land_ok = g.over == 0 and g.live != 0
	land_t = g.t + int(see.land_t - see.ball_t)
	land_len = see.land_len
	step_ms = see.stats.usec / 1000.0 / maxf(1.0, see.stats.frames)
	step_worst = see.stats.usec_most / 1000.0
	_figures(real)
	_traces(real)


func _link_event(e: Array) -> void:
	match e[0]:
		"ball":                              # 1: a rally begins, 0: the ball is down
			trail.clear()
			quick = 0.0
			if e[1] == 0:
				_loose = link.see.push()
				_acc = 0.0
		"point":
			snd.play("drum", 1.0, 0.8 if m.state == Match.DONE else (1.0 if m.state == Match.ROUND else 1.25))
		"jump":
			snd.play("jump", 0.35)
		"land":
			snd.play("land", 0.35)
			figs[e[1]].landed()
		"swing":
			snd.play("swing", 0.8)
		"miss":
			snd.play("miss", 0.8)
		"shot":
			snd.play("shot", 0.8)
		"hit", "":
			if e[2] & Sim.N_CROSS and e[5] == 1:
				served[g.server][g.mode] = true
			_ball_events(e[2], e[3], e[1], e[4] != 0, e[6], e[5])


func _figures(dt: float) -> void:
	for i in 2:
		var q := g.p[i]
		if g.mode == Sim.ARCHER and q.draw > 0:
			var o := orders[i]
			var a := Vector2(o.ax, o.ay)
			if a == Vector2.ZERO:            # the computer aims only when it lets go: show where it will
				var l := Bot.lead(g, i, 1.0)
				a = Vector2(l[0], l[1])
			figs[i].aim = figs[i].aim.lerp(Vector2(a.x * figs[i].dir, a.y), 0.5)
		figs[i].update(g, feet[i].x, feet[i].y, ball, dt)


func _one_step() -> void:
	ball0 = ball1
	feet0[0] = feet1[0]
	feet0[1] = feet1[1]
	if replay != null:
		if replay.next():
			orders = replay.o
			g.step(replay.o[0], replay.o[1])
			_after_step()
		elif _loose_step() > 1.2:
			end_replay()
		return
	if m.state == Match.RALLY:
		if robot.is_valid():
			robot.call()
		for i in 2:
			orders[i] = dev.order(i, g) if not is_bot(i) else (Sim.Order.new() if g.solo else bots[i].play(g))
		m.step(orders[0], orders[1])
		_after_step()
		if g.over != 0:
			last = m.rec
	else:
		_loose_step()
		var round_before := m.round_no
		m.step(orders[0], orders[1])
		if m.state == Match.RALLY:
			if m.round_no != round_before:
				ready_wait = 1.8
			_new_rally()


var _loose_time := 0.0


## after the point the ball rolls out and everybody comes down. Picture only
func _loose_step() -> float:
	_loose_time += Sim.DT
	_loose_ball()
	for i in 2:
		if feet1[i].y > 0.0:
			_fall[i] -= 40.0 * Sim.DT
			feet1[i].y = maxf(0.0, feet1[i].y + _fall[i] * Sim.DT)
			if feet1[i].y == 0.0:
				figs[i].landed()
	return _loose_time


func _loose_ball() -> void:
	_loose.y -= 17.0 * Sim.DT
	ball1 += _loose * Sim.DT
	if ball1.y < Sim.BALL_R:
		ball1.y = Sim.BALL_R
		_loose.y = absf(_loose.y) * 0.45 if absf(_loose.y) > 0.8 else 0.0
		_loose.x *= 0.72
	if ball1.x < Sim.BALL_R or ball1.x > Sim.WIDTH - Sim.BALL_R:
		_loose.x = -_loose.x * 0.6
		ball1.x = clampf(ball1.x, Sim.BALL_R, Sim.WIDTH - Sim.BALL_R)
	if absf(ball1.x - Sim.NET) < Sim.BALL_R + Sim.NET_R and ball1.y < Sim.NET_TOP:
		_loose.x = -_loose.x * 0.5
		ball1.x = Sim.NET + (Sim.BALL_R + Sim.NET_R) * (1.0 if ball0.x > Sim.NET else -1.0)


func _mood() -> void:
	for i in 2:
		figs[i].mood = 1 if i == g.winner else -1


func _after_step() -> void:
	ball1 = Vector2(g.bx, g.by)
	for i in 2:
		feet1[i] = Vector2(g.p[i].x, g.p[i].y)
	var n := g.note
	if replay == null:
		_count(n)
	if n != 0:
		_events(n)
	if g.over != 0:
		_loose = Vector2(g.bvx, absf(g.bvy) * 0.45 if g.why == Sim.WHY_GROUND else g.bvy)
		_loose_time = 0.0
		for i in 2:
			_fall[i] = minf(0.0, g.p[i].vy)
		_mood()
		if replay == null and g.solo and g.winner == 0:
			snd.play("pick")
		if replay == null and m.state != Match.POINT:
			snd.play("drum", 1.0, 0.8 if m.state == Match.DONE else 1.0)


func _count(n: int) -> void:
	if n & Sim.N_HIT:
		_mine = _mine or g.last_who == 0
	if n & Sim.N_CROSS:
		if g.crossings == 1:                 # the serve is learnt once it has crossed the net
			served[g.server][g.mode] = true
		_mine = false
	var q := g.p[0]
	if n & Sim.N_MISS and q.sw == 0 and q.rec_miss == 1 and q.rec == Sim.SW_AFTER_MISS + g.f[0].miss:
		lost.missed += 1
	if g.over != 0 and g.winner == 1:
		var k := "short" if _mine else "untouched"
		if g.why == Sim.WHY_CLOCK:
			k = "late"
		elif g.why == Sim.WHY_TOUCHES:
			k = "touches"
		lost[k] += 1


## the most frequent reason, as one line for player 1
func advice() -> String:
	var top := "untouched"
	for k: String in lost:
		if lost[k] > lost[top]:
			top = k
	return {
		"untouched": "%d BALLS FELL ON YOUR SIDE UNTOUCHED. RUN TO THE MARK ON THE FLOOR FIRST.",
		"short": "%d TIMES THE BALL STAYED ON YOUR SIDE. GET BEHIND IT, SO THAT IT FLIES TO THE NET.",
		"late": "%d SERVES CAME TOO LATE. TRY THE SERVE WITHOUT AN OPPONENT: PLAYERS, PRACTICE.",
		"touches": "%d TIMES YOU TOUCHED THE BALL FOUR TIMES. THE THIRD TOUCH HAS TO SEND IT OVER.",
		"missed": "%d CUTS MISSED. LET THE BALL COME CLOSER, THEN CUT ONCE.",
	}[top] % lost[top]


func _stop_for(sec: float) -> void:
	if turbo == 1.0 and link == null:
		freeze = maxf(freeze, sec * (0.5 if cfg.v.calm else 1.0))


func _shake(s: float) -> void:
	if not cfg.v.calm:
		shake = maxf(shake, s)


func _events(n: int) -> void:
	_ball_events(n, g.last_kind, g.last_who, g.last_quick, ball1, g.crossings)
	if n & Sim.N_SWING:
		snd.play("swing", 0.8)
	if n & Sim.N_MISS:
		snd.play("miss", 0.8)
	if n & Sim.N_SHOT:
		snd.play("shot", 0.8)
	if n & Sim.N_JUMP:
		snd.play("jump", 0.35)
	if n & Sim.N_LAND:
		snd.play("land", 0.35)
		for i in 2:
			if feet1[i].y == 0.0 and feet0[i].y > 0.0:
				figs[i].landed()


## what happened to the ball: who and kind belong to a hit, b is the place
func _ball_events(n: int, kind: int, i: int, hard: bool, b: Vector2, crossings: int) -> void:
	if n & Sim.N_HIT:
		var c: Color = Look.side_colors(i).light
		var body := feet1[i] + Vector2(0, Sim.UPPER_Y)
		match kind:
			Sim.HIT_JUMP:
				if hard:
					snd.play("jump_hit")
					_stop_for(0.055)
					_shake(0.5)
					quick = 1.2
					_sparks(b, Look.GOLD, 10)
				else:
					snd.play("body", 0.9)
				_ring(b, Look.GOLD if hard else c, 1.0)
			Sim.HIT_SWEET:
				snd.play("sweet")
				_stop_for(0.095)
				_shake(0.7)
				quick = 1.2
				_ring(b, Look.GOLD, 1.5)
				_sparks(b, Look.GOLD, 16)
			Sim.HIT_CUT, Sim.HIT_WEAK:
				snd.play("cut", 0.9 if kind == Sim.HIT_CUT else 0.6, 1.0 if kind == Sim.HIT_CUT else 0.8)
				_stop_for(0.045 if kind == Sim.HIT_CUT else 0.02)
				_ring(b, c, 1.0)
				_sparks(b, c, 7)
			Sim.HIT_TIP:
				snd.play("tip")
				_stop_for(0.025)
				_ring(b, c, 0.6)
			Sim.HIT_ARROW:
				snd.play("stick")
				_stop_for(0.03)
				_ring(b, c, 0.8)
				_sparks(b, c, 6)
			_:
				snd.play("body", 0.8 if kind == Sim.HIT_AIR else 0.7)
				_ring(b, c, 0.7)
		if kind == Sim.HIT_BODY or kind == Sim.HIT_AIR or kind == Sim.HIT_JUMP:
			figs[i].touched(b - body, b.y - feet1[i].y < 0.95)
		if link == null:
			_predict()
	if n & Sim.N_NET:
		snd.play("net", 0.9)
		_ring(Vector2(Sim.NET, b.y), Look.ACCENT, 0.6)
	if n & Sim.N_WALL:
		snd.play("wall", 0.5)
		fx.append([2, Vector2(0.0 if b.x < Sim.NET else Sim.WIDTH, b.y), 0.0, 0.3, Look.ACCENT, 1.0, Vector2.ZERO])
	if n & Sim.N_CROSS and g.mode != Sim.ARCHER and crossings > 0:
		snd.play("over", 0.4, 1.0 + 0.04 * mini(crossings, 16))
	if n & Sim.N_GROUND:
		snd.play("ground")
		_shake(1.0)
		_ring(Vector2(b.x, 0.05), Look.heat_color(crossings), 2.0)
		_sparks(Vector2(b.x, 0.1), Look.heat_color(crossings), 18)


func _ring(at: Vector2, c: Color, size: float) -> void:
	fx.append([0, at, 0.0, 0.28, c, size, Vector2.ZERO])


func _sparks(at: Vector2, c: Color, n: int) -> void:
	for i in (n / 2 if cfg.v.calm else n):
		fx.append([1, at, 0.0, _rnd.randf_range(0.18, 0.42), c, _rnd.randf_range(0.6, 1.2), Vector2.from_angle(_rnd.randf() * TAU) * _rnd.randf_range(1.5, 6.5)])


## where the ball will come down
func _predict() -> void:
	var s := Sim.new(g.mode, 0, g.f[0], g.f[1], g.tune)
	s.bx = g.bx
	s.by = g.by
	s.bvx = g.bvx
	s.bvy = g.bvy
	s.bg = g.bg
	var wall := Sim.ARCHER_WALL if g.mode == Sim.ARCHER else 1.0
	var n := 0
	while n < 600:
		n += 1
		if s._ball_step(wall):
			break
	land_x = s.bx
	land_t = g.t + n
	land_len = maxi(1, n)
	land_ok = true
