extends RefCounted
## What one player sees of a match over the network.
## The own fighter answers at once: a copy of the match (`soon`) runs ahead of the one the server has confirmed (`real`), by just
## the time an input needs to come back. The other fighter is shown as confirmed, so it never has to be corrected.
## The ball belongs to the side it is on: here it is as far ahead as the own fighter, over there as late as the other one,
## and on its way it changes over smoothly. Points and rounds come from `real` alone.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Versus := preload("res://rules/versus.gd")
const N := 255                           ## the last 256 ticks are kept
const MOST := 90                         ## ticks the copy may run ahead (0.75 s); then the picture waits for the server
const GAP := 0.045                       ## seconds between two messages: one per turn
const SPARE := 1.0                       ## ticks an input should arrive early
const CATCH := 14.0                      ## how softly a ball that comes over catches up, in ticks
const FASTEST := 2.5
const SLOWEST := 0.4

var real: Versus
var soon: Versus
var me := 0
var sample: Callable                     ## func(v: Versus) -> [keys, x, y]: what the player holds now
var send: Callable                       ## func(data) -> bool
var plain := false                       ## tests: the ball always as far ahead as the own fighter
var behind := 0.0                        ## seconds of the match that are known but not played yet, set before every frame
var clock := 0.0                         ## ticks of the copy, between two whole numbers
var events: Array = []                   ## for picture and sound: [what, slot, ..], emptied by whoever draws
var stats := {}

var _flying: Array = []                  # own inputs that have not come back: [data, _shift]
var _fresh: Array = []                   # own changes that are not sent yet: [tick, keys, x, y]
var _held := Versus.NONE
var _since := 0.0
var _dirty := true
var _shift := 0.0                        # how far the clock was moved against the time that has passed
var _lead := 24.0                        # the last good distance between the two, kept when the connection is gone
var _early: Array[float] = []            # how early the last inputs came, less _shift
# per tick, after it was played
var _bx := PackedFloat64Array()
var _by := PackedFloat64Array()
var _bvx := PackedFloat64Array()
var _bvy := PackedFloat64Array()
var _bg := PackedFloat64Array()
var _x: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
var _y: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
var _what := PackedInt64Array()          # events of the ball
var _info := PackedInt64Array()          # touches, side, crossings, ..
var _phase := PackedInt64Array()         # odd: a rally runs, even: the pause after it
var _keys := PackedInt64Array()
# what is shown
var mine_t := 0.0                        ## the time the own fighter, the other one and the ball are shown at
var your_t := 0.0
var ball_t := 0.0
var feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var ball := Vector2.ZERO
var info := 0
var phase := 1
var land_x := 0.0
var land_t := 0
var land_len := 1
var _touch_t := 0.0                      # when the other one could reach the ball
var _path_hits := -1
var _fired := 0
var _fix_me := Vector2.ZERO
var _fix_ball := Vector2.ZERO
var _raw_me := Vector2.ZERO
var _raw_ball := Vector2.ZERO
var _probe: Sim


func _init() -> void:
	for a: Variant in [_bx, _by, _bvx, _bvy, _bg, _x[0], _x[1], _y[0], _y[1], _what, _info, _phase, _keys]:
		a.resize(N + 1)
	stats = {"frames": 0, "again": 0, "inputs": 0, "late": 0, "latest": 0, "lead": 0.0, "me_fixes": 0, "me_far": 0.0, "ball_fixes": 0, "ball_far": 0.0, "ball_jump": 0.0, "jumps": 0, "usec": 0, "usec_most": 0}


## a new match, or the same one from its beginning after the connection was gone
func start(st: Dictionary) -> void:
	real = Versus.new(st)
	soon = Versus.new(st)
	me = maxi(0, int(st.get("you", 0)))
	_probe = Sim.new(0, 0, real.m.g.f[0], real.m.g.f[1], real.m.setup.tune)
	_flying.clear()
	_fresh.clear()
	events.clear()
	_early.clear()
	_shift = 0.0
	_since = 0.0
	_held = Versus.NONE
	_dirty = true
	_write(real, true)
	clock = _lead
	mine_t = 0.0
	your_t = 0.0
	ball_t = 0.0
	_fired = 0
	_path_hits = -1
	_fix_me = Vector2.ZERO
	_fix_ball = Vector2.ZERO


# ---------------------------------------------------------------- what comes from the server

func confirm(slot: int, data: Variant) -> void:
	var own := slot == me and data is Array and not _flying.is_empty()
	if own:
		var early := int(data[0]) - real.t
		var then: float = _flying.pop_front()[1]
		if behind < 0.2:                     # while it catches up, the time an input takes says nothing
			_early.append(early - then)
		if _early.size() > 24:
			_early.pop_front()
		_dirty = _dirty or early < 0
		if real.ready <= 0:
			stats.inputs += 1
			stats.late += int(early < 0)
			stats.latest = maxi(stats.latest, -early)
	var q := real.todo[slot] if slot == 0 or slot == 1 else PackedInt64Array()
	var known: int = real.keys[slot] if q.is_empty() else q[q.size() - 3]
	if real.apply(slot, data) and not own:
		_dirty = _dirty or not data is Array or data.size() > 2 or data[1][1] != known
		soon.seen[slot] = maxi(soon.seen[slot], real.seen[slot])


func step_real() -> void:
	var before := _body(real, 1 - me)
	real.tick()
	_body_events(real, 1 - me, before)
	var j := real.t & N
	var g := real.m.g
	if real.t > soon.t:
		_dirty = true
	elif _keys[j] != _key(real) or _bx[j] != g.bx or _by[j] != g.by or _x[me][j] != g.p[me].x or _y[me][j] != g.p[me].y or _phase[j] != _phase_of(real):
		_dirty = true
	var old := _what[j]
	_write(real, true)
	if real.t <= _fired and _what[j] & Sim.N_HIT and not old & Sim.N_HIT and _phase[j] == phase:
		_fire(real.t)                        # a hit nobody could foresee, on a ball that is already shown later
	if _phase[j] != _phase[(real.t - 1) & N]:
		events.append(["rally", g.server] if _phase[j] % 2 == 1 else ["point", g.winner])


# ---------------------------------------------------------------- the copy that runs ahead

static func _phase_of(v: Versus) -> int:
	return v.m.rallies * 2 + (1 if v.m.state == Match.RALLY else 0)


static func _key(v: Versus) -> int:
	return v.keys[0] | v.keys[1] << 5 | (1024 if v.back > 0 else 0) | (2048 if v.ready > 0 else 0) | (4096 if v.over() else 0)


func _write(v: Versus, sure: bool) -> void:
	var j := v.t & N
	var g := v.m.g
	_bx[j] = g.bx
	_by[j] = g.by
	_bvx[j] = g.bvx
	_bvy[j] = g.bvy
	_bg[j] = g.bg
	_x[me][j] = g.p[me].x
	_y[me][j] = g.p[me].y
	if sure:
		_x[1 - me][j] = g.p[1 - me].x
		_y[1 - me][j] = g.p[1 - me].y
	var k := g.note & (Sim.N_HIT | Sim.N_NET | Sim.N_WALL | Sim.N_CROSS | Sim.N_GROUND)
	_what[j] = k | (g.last_kind << 12 | g.last_who << 16 | (1 << 18 if g.last_quick else 0) if k & Sim.N_HIT else 0)
	_info[j] = g.live | g.side << 1 | g.touches << 2 | (1 << 5 if g.stop > 0 else 0) | g.crossings << 8 | g.stuck << 20 | g.hits << 32
	_phase[j] = _phase_of(v)
	_keys[j] = _key(v)


## the copy again from the confirmed state, with everything that is known by now
func _again() -> void:
	var to := maxi(soon.t, real.t)
	soon.take(real)
	_dirty = false
	stats.again += 1
	for f: Array in _flying:
		soon.apply(me, f[0])
	for c: Array in _fresh:
		soon.plan(me, maxi(c[0], soon.t), c[1], c[2], c[3])
	while soon.t < to:
		soon.seen[me] = soon.t
		soon.tick()
		_write(soon, false)


func _new_tick() -> void:
	var o: Array = sample.call(soon)
	if o[0] != _held:
		_held = o[0]
		_fresh.append([soon.t, o[0], o[1], o[2]])
		if _fresh.size() > 12:               # no connection
			_fresh.pop_front()
		soon.plan(me, soon.t, o[0], o[1], o[2])
	var before := _body(soon, me)
	soon.seen[me] = soon.t
	soon.tick()
	_write(soon, false)
	_body_events(soon, me, before)


func _post(dt: float) -> void:
	_since += dt
	if _since < GAP:
		return
	var d: Array
	if _fresh.is_empty():                    # a sign of life; it also shows how long an input takes
		if _since < (0.1 if real.ready > 0 or real.back > 0 or _early.size() < 8 else 0.5):
			return
		d = [maxi(0, soon.t - 1), [0, _held]]
	else:
		var t0: int = _fresh[0][0]
		d = [t0]
		for c: Array in _fresh:
			d.append([c[0] - t0, c[1], c[2], c[3]] if c[2] != 0 or c[3] != 0 else [c[0] - t0, c[1]])
	if send.call(d):
		_flying.append([d, _shift])
		_fresh.clear()
		_since = 0.0


## keeps the clock so far ahead that nine of ten inputs arrive in time, and not further
func _steer(dt: float) -> void:
	clock += dt * 120.0
	var by := 0.0
	var known := behind * 120.0
	if behind >= 0.2 or clock < real.t + 3:  # catching up, or the page was asleep: back to the last good distance
		by = maxf(0.0, real.t + known + _lead - clock)
		if by > 12.0:
			_early.clear()
	elif _early.size() >= 4:
		var a := _early.duplicate()
		a.sort()
		by = SPARE - (a[a.size() / 10] + _shift)
		var still := soon.ready > 0 or soon.back > 0
		var most := dt * 120.0 * (1.0 if still else 0.4 if soon.m.state != Match.RALLY else 0.25 if by > 5.0 else 0.06)
		by = clampf(by, -most, most)
		if clock < real.t + MOST - 6:
			_lead = lerpf(_lead, clock - real.t, 0.02)
	by = minf(by, real.t + MOST - clock)
	clock += by
	_shift += by


# ---------------------------------------------------------------- the picture

func _at(t: float) -> Vector2:
	return _between(_bx, _by, t)


func _between(xs: PackedFloat64Array, ys: PackedFloat64Array, t: float) -> Vector2:
	var a := int(floor(t))
	var k := t - a
	var i := maxi(0, a) & N
	var j := (maxi(0, a) + 1) & N
	if k <= 0.0:
		return Vector2(xs[i], ys[i])
	if _phase[i] != _phase[j] and _phase[j] % 2 == 1:        # everybody is back at the start
		return Vector2(xs[j], ys[j])
	return Vector2(xs[i] + (xs[j] - xs[i]) * k, ys[i] + (ys[j] - ys[i]) * k)


## every frame, after the ticks of the server have been played. alpha: how far it is to the next of them
func frame(dt: float, alpha: float) -> void:
	var t0 := Time.get_ticks_usec()
	if _dirty:
		_again()
	if stats.frames > 0:                     # what was shown and turned out differently fades away
		_correct()
	_steer(dt)
	while soon.t < int(clock):
		_new_tick()
	_post(dt)
	your_t = maxf(your_t, real.t - 1 + alpha)
	mine_t = maxf(clampf(clock - 1.0, soon.t - 1.0, soon.t), your_t)
	_move_ball(dt * 120.0)
	var fade := exp(-dt * 14.0)
	_fix_me *= fade
	_fix_ball *= fade
	_raw_me = _between(_x[me], _y[me], mine_t)
	feet[me] = _raw_me + _fix_me
	feet[me].y = maxf(0.0, feet[me].y)
	feet[1 - me] = _between(_x[1 - me], _y[1 - me], your_t)
	_raw_ball = _at(ball_t)
	ball = _raw_ball + _fix_ball
	t0 = Time.get_ticks_usec() - t0
	stats.frames += 1
	stats.lead += mine_t - your_t
	stats.usec += t0
	stats.usec_most = maxi(stats.usec_most, t0)


func _correct() -> void:
	var a := _raw_me - _between(_x[me], _y[me], mine_t)
	if a != Vector2.ZERO:
		_fix_me = _fix_me + a if a.length() < 3.0 else Vector2.ZERO
		if a.length() > 0.05:
			stats.me_fixes += 1
			stats.me_far = maxf(stats.me_far, a.length())
	var b := _raw_ball - _at(ball_t)
	if b != Vector2.ZERO and phase % 2 == 1:
		_fix_ball = _fix_ball + b if _phase[int(ball_t) & N] == phase else Vector2.ZERO
		_path_hits = -1
		if b.length() > 0.1:
			stats.ball_fixes += 1
			stats.ball_far = maxf(stats.ball_far, b.length())


func _move_ball(step: float) -> void:
	var p := _phase[int(ball_t) & N]
	if p % 2 == 0:                           # it lies still: the next rally starts at the time of whoever serves
		var next := _phase[int(mine_t) & N]
		ball_t = mine_t if next % 2 == 1 and next > p and soon.m.g.server == me else maxf(ball_t, your_t)
	elif plain:
		ball_t = mine_t
	else:
		var i := int(ball_t) & N
		var s := soon.m.g
		if _info[i] >> 32 != _path_hits:
			_look_on(int(ball_t))
		var speed := 1.0
		var here := land_x < Sim.NET if me == 0 else land_x > Sim.NET
		if _info[i] & 1 == 0:                # it waits for the serve
			here = (_bx[i] < Sim.NET) == (me == 0)
			ball_t = mine_t if here else your_t
			step = 0.0
		elif here or (s.mode == Sim.ARCHER and (s.p[me].draw > 0 or s.shots.any(func(q: Sim.Shot) -> bool: return q.who == me))):
			speed = minf(1.0 + (mine_t - ball_t) / CATCH, FASTEST)
		else:
			var left := _touch_t - your_t
			speed = clampf((_touch_t - ball_t) / left, SLOWEST, 1.0) if left > 1.0 else SLOWEST
		ball_t += step * speed
	ball_t = clampf(ball_t, your_t, mine_t)
	for n in range(maxi(_fired + 1, int(ball_t) - 60), int(ball_t) + 1):
		_fire(n)
	_fired = maxi(_fired, int(ball_t))
	info = _info[int(ball_t) & N]
	var now := _phase[int(ball_t) & N]
	if now != phase:
		phase = now
		_path_hits = -1
		_fix_ball = Vector2.ZERO
		events.append(["ball", now % 2])


## how the ball rolls on after a point
func push() -> Vector2:
	var i := int(ball_t) & N
	return Vector2(_bvx[i], absf(_bvy[i]) * 0.45 if _by[i] <= Sim.BALL_R + 0.02 else _bvy[i])


func _fire(n: int) -> void:
	var k := _what[n & N]
	if k != 0:
		events.append(["hit" if k & Sim.N_HIT else "", k >> 16 & 3, k & 0xFFF, k >> 12 & 15, k >> 18 & 1, _info[n & N] >> 8 & 0xFFF, Vector2(_bx[n & N], _by[n & N])])


## where the ball comes down from here, and when the other one could touch it first
func _look_on(n: int) -> void:
	var i := n & N
	_path_hits = _info[i] >> 32
	var s := _probe
	s.mode = real.m.g.mode
	s.bx = _bx[i]
	s.by = _by[i]
	s.bvx = _bvx[i]
	s.bvy = _bvy[i]
	s.bg = _bg[i]
	var wall := Sim.ARCHER_WALL if s.mode == Sim.ARCHER else 1.0
	var q := real.m.g.p[1 - me]
	var k := 0
	_touch_t = 0.0
	while k < 600:
		k += 1
		var down := s._ball_step(wall)
		if _touch_t == 0.0 and (s.bx < Sim.NET + 0.4 if me == 1 else s.bx > Sim.NET - 0.4):
			var up := minf(2.0, k * Sim.DT * 7.0)
			if s.by < Sim.UPPER_Y + 0.82 + up and absf(s.bx - q.x) < 0.8 + k * Sim.DT * Sim.RUN:
				_touch_t = n + k
		if down:
			break
	land_x = s.bx
	land_t = n + k
	land_len = maxi(1, k)
	if _touch_t == 0.0:
		_touch_t = land_t


# ---------------------------------------------------------------- what a fighter does, for sound and picture

func _body(v: Versus, s: int) -> Array:
	var q := v.m.g.p[s]
	return [q.y > 0.0, q.sw, q.arrows, q.draw, _phase_of(v)]


func _body_events(v: Versus, s: int, b: Array) -> void:
	var q := v.m.g.p[s]
	if b[4] % 2 == 0 and _phase_of(v) % 2 == 1:
		return
	if (q.y > 0.0) != b[0]:
		events.append(["land" if b[0] else "jump", s])
	if q.sw != 0 and b[1] == 0:
		events.append(["swing", s])
	if q.sw == 0 and b[1] != 0 and q.rec_miss != 0:
		events.append(["miss", s])
	if b[3] > 0 and q.draw == 0 and q.arrows == b[2] - 1:
		events.append(["shot", s])
