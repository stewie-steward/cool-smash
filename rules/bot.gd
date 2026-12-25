extends RefCounted
## The computer opponent. It sees only the ball and the two fighters, needs time to react and is off by a little.
## It uses the same orders as a person. Planning is cut into small pieces, so that no step waits for it.
const Sim := preload("res://rules/sim.gd")
const DT := Sim.DT
const STEP := 4                          ## the look-ahead stores every 4th step
const SPREAD := 8                        ## planning takes this many steps; they count as time to react

## react, spread of it, metres off, steps off, degrees off, taste, joy in setting up the own attack, how much it wants to attack
const SKILL := {
	"easy": [44.0, 9.0, 0.21, 4.0, 7.5, 0.9, 0.2, 0.35],
	"normal": [33.0, 8.0, 0.15, 2.8, 5.0, 0.5, 0.7, 0.8],
	"hard": [24.0, 5.0, 0.085, 1.6, 3.0, 0.35, 0.9, 1.1],
}


class Plan:
	var kind := 0                        ## 0 body, 1 cut, 2 shot, 3 only stand there
	var x := 0.0
	var h := 0.0
	var tick := 0
	var jump := -1.0
	var cut := 0
	var press := 0
	var pw := 1.0
	var from := 0.0
	var loose := 0.0
	var fly := 0.0
	var off := 0.0


var i := 0
var dir := 1
var k: Array[float] = []
var f: Sim.Fighter
var seed_state := 1
var seen := -1
var cross := -1
var wait := 0
var plan: Plan = null
var out := Sim.Order.new()
## the work in progress
var _busy := false
var _todo := 0
var _count := 0
var _used := 0
var _path := PackedFloat64Array()
var _o_t := 0
var _o_x := 0.0
var _o_side := 0
var _o_cross := -1
var _best := -9.0
var _plan: Plan = null
var _t0 := 0
var _px := 0.0
var _py := 0.0
var _opp := 0.0
var _left := 0
## result of the last _land()
var r_t := 0.0
var r_x := 0.0
var r_side := 0
var r_clear := 9.0
var r_cross := false
var r_top := 0.0


func _init(slot: int, skill: String, p_seed: int, fighter: Sim.Fighter) -> void:
	i = slot
	dir = -1 if slot == 1 else 1
	k.assign(SKILL[skill])
	f = fighter
	seed_state = p_seed & 0xFFFFFFFF


func reset() -> void:
	seen = -1
	cross = -1
	wait = 0
	plan = null
	_busy = false


func rnd() -> float:
	seed_state = (seed_state + 0x6D2B79F5) & 0xFFFFFFFF
	var a := seed_state
	var t := ((a ^ (a >> 15)) * (1 | a)) & 0xFFFFFFFF
	t = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xFFFFFFFF)) & 0xFFFFFFFF) ^ t
	return (t ^ (t >> 14)) / 4294967296.0


func gauss() -> float:
	return (rnd() + rnd() + rnd() + rnd() - 2.0) * 1.73


func _to_height(h: float) -> float:
	var q := Sim.JUMP * Sim.JUMP - 2.0 * Sim.G_HOLD * h
	return -1.0 if q < 0.0 else (Sim.JUMP - sqrt(q)) / Sim.G_HOLD


## where a ball comes down: exact for free flight and walls. A ball into the net counts as falling on this side
func _land(x: float, y: float, vx: float, vy: float, g: float, wall: float) -> void:
	var t := (vy + sqrt(maxf(0.0, vy * vy + 2.0 * g * (y - Sim.BALL_R)))) / g
	var from := 0 if x < Sim.NET else 1
	var x1 := x + vx * t
	var v := vx
	var x0 := x
	var t0 := 0.0
	r_top = y + (vy * vy / (2.0 * g) if vy > 0.0 else 0.0)
	r_clear = 9.0
	r_cross = false
	for bounce in 3:
		if (x0 - Sim.NET) * (x1 - Sim.NET) <= 0.0 and v != 0.0:       # over the net or into it
			var tc := t0 + (Sim.NET - x0) / v
			var c := y + vy * tc - 0.5 * g * tc * tc - Sim.NET_TOP - Sim.BALL_R
			var near := t0 + (Sim.NET - (0.38 if v > 0.0 else -0.38) - x0) / v
			if near > t0:
				c = minf(c, y + vy * near - 0.5 * g * near * near - Sim.NET_TOP - 0.1)
			if c < 0.0:
				r_side = 0 if v > 0.0 else 1
				r_clear = c
				var rest := maxf(0.0, t - tc)
				r_x = Sim.NET + (-0.42 if v > 0.0 else 0.42) - v * 0.8 * rest
				r_x = clampf(r_x, Sim.BALL_R, Sim.WIDTH - Sim.BALL_R)
				r_t = t
				r_cross = r_side != from
				return
			r_cross = true
			r_clear = minf(r_clear, c)
		if x1 < Sim.BALL_R and v < 0.0:
			t0 += (Sim.BALL_R - x0) / v
			x0 = Sim.BALL_R
			v = -v * wall
		elif x1 > Sim.WIDTH - Sim.BALL_R and v > 0.0:
			t0 += (Sim.WIDTH - Sim.BALL_R - x0) / v
			x0 = Sim.WIDTH - Sim.BALL_R
			v = -v * wall
		else:
			break
		x1 = x0 + v * (t - t0)
	r_t = t
	r_x = x1
	r_side = 0 if x1 < Sim.NET else 1


## how good is a ball that leaves with these values (after _land)
func _value() -> float:
	if r_side != i and r_cross:
		var run := absf(r_x - _opp) - 0.6
		var need := (run if run > 0.0 else 0.0) / Sim.RUN + 0.25
		var v := 2.0 + (need - r_t) * k[7]
		if r_clear < 0.35:
			v -= (0.35 - r_clear) * 4.0
		return v
	if r_side == i and _left > 0:        # a set for myself: high and near the net is good
		if r_t < 0.55 or r_cross or r_clear < 0.0:
			return -3.0
		return k[6] + (0.5 if r_top > 3.3 else 0.0) - absf(absf(r_x - Sim.NET) - 1.4) * 0.22 - (0.25 if _left < 2 else 0.0)
	return -5.0


## spare steps to be at x with the feet at h when the look-ahead is at tick, or -1
func _reach(x: float, h: float, tick: float) -> float:
	var half := Sim.LOWER_R + Sim.NET_R
	if i == 0 and (x < 0.3 or x > Sim.NET - half) or i == 1 and (x < Sim.NET + half or x > Sim.WIDTH - 0.3):
		return -1.0
	var run := absf(x - _px) / (Sim.RUN * f.speed) / DT
	var up := 0.0
	if h > 0.0:
		up = _to_height(h)
		if up < 0.0:
			return -1.0
		up = up / DT + (14.0 if _py > 0.0 else 0.0)
	return tick - (run if run > up else up) - 2.0


## the ball's way until it lands
func _look(g: Sim) -> void:
	_path.clear()
	_o_cross = -1
	if g.live == 0:
		for q in 90:
			_path.append_array(PackedFloat64Array([g.bx, g.by, 0.0, 0.0]))
		_o_t = 360
		_o_side = i
		_o_x = g.bx
		return
	var x := g.bx
	var y := g.by
	var vx := g.bvx
	var vy := g.bvy
	var bg := g.bg
	var wall := Sim.ARCHER_WALL if g.mode == Sim.ARCHER else 1.0
	var s := Sim.new(g.mode, 0, f, f, g.tune)          # only its ball is used
	s.bx = x; s.by = y; s.bvx = vx; s.bvy = vy; s.bg = bg
	var t := 0
	while t < 480:
		if t % STEP == 0:
			_path.push_back(s.bx)
			_path.push_back(s.by)
			_path.push_back(s.bvx)
			_path.push_back(s.bvy)
		var before := s.bx
		var down := s._ball_step(wall)
		if _o_cross < 0 and (before - Sim.NET) * (s.bx - Sim.NET) <= 0.0 and before != s.bx:
			_o_cross = t
		t += 1
		if down:
			break
	_o_t = t
	_o_x = s.bx
	_o_side = 0 if s.bx < Sim.NET else 1


func _begin(g: Sim) -> void:
	_busy = false
	if g.live == 0 and g.server != i:
		return
	_t0 = g.t
	_px = g.p[i].x + g.p[i].vx * DT * SPREAD * 0.5
	_py = g.p[i].y
	_opp = g.p[1 - i].x
	_best = -9.0
	_plan = null
	_look(g)
	if g.mode == Sim.ARCHER:
		if g.p[i].arrows < 1:
			return
		_best = -9.0 if _o_side == i else 1.3          # the ball is going over already: shoot only to finish the point
		_todo = 1
	else:
		if _o_side != i and g.side != i and _o_cross < 0:
			return
		_used = g.touches if g.side == i else 0
		_left = 3 - _used - 1
		if _left < 0:
			return
		_todo = 0
	_count = _path.size() / 4
	_busy = true


## one piece of the plan. Pieces are spread evenly over SPREAD steps
func _work(g: Sim, last: bool) -> void:
	var n := _count if last else ceili(_count / 2.0 / SPREAD) * 2
	for c in range(0, n, 2):
		if _todo >= _count:
			break
		if g.mode == Sim.ARCHER:
			_try_bow(g, _todo)
		else:
			_try_body(g, _todo)
		_todo += 2
	if last:
		_busy = false
		plan = null
		if _plan != null and (_best > -2.0 or g.mode == Sim.ARCHER):
			_commit(g, _plan)
		elif _o_side == i and g.mode != Sim.ARCHER and g.live != 0:
			plan = Plan.new()
			plan.kind = 3
			plan.x = _o_x - dir * 0.35
			plan.tick = _t0 + _o_t


func _try_body(g: Sim, q: int) -> void:
	var tick := q * STEP
	if tick < SPREAD or (g.live == 0 and tick < 60):
		return
	var x0 := _path[q * 4]
	var y0 := _path[q * 4 + 1]
	if (x0 < Sim.NET + 0.1 if i == 1 else x0 > Sim.NET - 0.1) or y0 > 4.3:
		return
	var vx0 := _path[q * 4 + 2]
	var vy0 := _path[q * 4 + 3]
	var kat := g.mode == Sim.KATANA
	var tp := g.tempo()
	var grav := Sim.BALL_G * tp * tp
	var rr := Sim.UPPER_R + Sim.BALL_R
	if not kat or q % 4 == 0:
		var a := 44 if kat else 5
		var a1 := 84 if kat else 100
		while a <= a1:                   # body: direction from body to ball
			var nx := Sim.dir_c[a] * dir
			var ny := Sim.dir_s[a]
			a += 10 if kat else 7
			var x := x0 - nx * rr
			var h := y0 - ny * rr - Sim.UPPER_Y
			if h < -0.07 or h > 1.75:
				continue
			var up := 0.0 if h < 0.07 else sqrt(maxf(0.0, Sim.JUMP * Sim.JUMP - 2.0 * Sim.G_HOLD * h))
			if vx0 * nx + (vy0 - up) * ny > -2.5:      # the ball must come towards the body
				continue
			var spare := _reach(x, h if h >= 0.07 else 0.0, tick)
			if spare < 0.0:
				continue
			var bonus := (-0.2 if spare < 8.0 else 0.0) + rnd() * k[5]
			if kat:
				var ux := nx * 0.7
				var uy := ny + 0.5
				var l := sqrt(ux * ux + uy * uy)
				_land(x0, y0, ux / l * Sim.BUMP_SPEED * tp, uy / l * Sim.BUMP_SPEED * tp, grav, 1.0)
				bonus -= 0.35
			else:
				var qk := g.tune.jump_hit if h > g.tune.jump_min + 0.05 else 1.0
				_land(x0, y0, nx * Sim.BALL_SPEED * tp * qk, ny * Sim.BALL_SPEED * tp * qk, grav * qk * qk, 1.0)
			var v := _value() + bonus
			if v > _best:
				_best = v
				_plan = Plan.new()
				_plan.x = x
				_plan.h = 0.0 if h < 0.07 else h
				_plan.tick = _t0 + tick
	var lead := Sim.SW_START + f.startup
	if not kat or tick < lead + 6 + SPREAD:
		return
	for c in range(1, 4):
		for da: int in [-14, 0, 14]:
			var phi: float = Sim.CUT_IDEAL[c] + da
			var d := Sim.SW_REACH * f.reach * 0.86
			var at := Sim.wrap_dir(phi)
			var x := x0 - dir * (Sim.dir_c[at] * d + Sim.SW_PIVOT_X)
			var h := y0 - Sim.dir_s[at] * d - Sim.SW_PIVOT_Y
			if h < -0.12 or h > 1.75:
				continue
			if h < 0.12:
				h = 0.0
			var spare := _reach(x, h, tick)
			if spare < 0.0:
				continue
			var wide := 256.0 / 6.2832 * Sim.BALL_R / d
			var turn := 1.0 if Sim.CUT_TO[c] > Sim.CUT_FROM[c] else -1.0
			var edge := (phi - turn * wide - Sim.CUT_FROM[c]) / (Sim.CUT_TO[c] - Sim.CUT_FROM[c]) * Sim.SW_ACTIVE
			var to := Sim.wrap_dir(Sim.CUT_OUT[c] + Sim.CUT_K[c] * da)
			var sp := Sim.CUT_SPEED[c] * 1.2 * f.power * tp
			_land(x0, y0, Sim.dir_c[to] * dir * sp, Sim.dir_s[to] * sp, grav, 1.0)
			var v := _value() + (-0.2 if spare < 8.0 else 0.0) + rnd() * k[5]
			if v > _best:
				_best = v
				_plan = Plan.new()
				_plan.kind = 1
				_plan.x = x
				_plan.h = h
				_plan.tick = _t0 + tick
				_plan.cut = c
				_plan.press = _t0 + tick - lead - roundi(clampf(edge, 1.0, Sim.SW_ACTIVE))


const BOW_DX: Array[float] = [-2.4, -1.4, -0.6, 0.0, 0.6, 1.4, 2.3, 3.2]


func _try_bow(g: Sim, q: int) -> void:
	var tick := q * STEP + (50 if g.live == 0 else 0)
	if tick > 220 or tick < SPREAD:
		return
	var x0 := _path[q * 4]
	var y0 := _path[q * 4 + 1]
	if y0 < 0.6:
		return
	var vx0 := _path[q * 4 + 2]
	var vy0 := _path[q * 4 + 3]
	var here := 0 if x0 < Sim.NET else 1
	var me := g.p[i]
	var full := Sim.DRAW_FULL * f.draw
	for dx in BOW_DX:
		var x := me.x + dx * dir
		for up in 2:
			var h := 1.5 * up
			if _reach(x, h, tick * (1.0 if up == 1 else 0.6)) < 0.0:
				continue
			var sx := x + dir * Sim.BOW_X
			var sy := h + Sim.BOW_Y
			var ex := x0 - sx
			var ey := y0 - sy
			var d := sqrt(ex * ex + ey * ey)
			if d < 0.8 or ex * dir < -1.5:
				continue
			var can := tick - SPREAD - me.reload - d / 32.0 / DT - 2.0
			var w := (can - Sim.DRAW_MIN) / (full - Sim.DRAW_MIN)
			if w < 0.0:
				continue
			if (sx - Sim.NET) * (x0 - Sim.NET) < 0.0:
				var yn := sy + ey * (Sim.NET - sx) / ex
				if yn < Sim.NET_TOP + 0.15:
					continue
			var m := 1.0 + Sim.WEIGHT * g.stuck
			for n in (2 if w >= 1.0 else 1):
				var pw := (1.0 if n == 0 else 0.72) if w >= 1.0 else 0.5 + 0.5 * w
				var v := Sim.PUSH * pw / m
				_land(x0, y0, vx0 * Sim.KEEP + ex / d * v, vy0 * Sim.KEEP + ey / d * v, Sim.ARCHER_G * (1.0 + Sim.ARCHER_FALL * (g.stuck + 1)), Sim.ARCHER_WALL)
				var val := 0.0
				if r_side != i:
					val = 2.6 - r_t - ((0.3 - r_clear) * 4.0 if r_clear < 0.3 and here == i else 0.0)
				else:
					val = 0.1 + 0.25 * r_t if me.arrows > 1 and r_t > 0.8 else -5.0 + r_t
				val += rnd() * k[5] - d * 0.03
				if val > _best:
					_best = val
					_plan = Plan.new()
					_plan.kind = 2
					_plan.x = x
					_plan.h = h
					_plan.tick = _t0 + tick
					_plan.pw = pw
					_plan.fly = d / (Sim.ARROW_SPEED + Sim.ARROW_PLUS * pw) / f.arrow / DT


func _commit(g: Sim, q: Plan) -> void:
	q.x += gauss() * k[2]
	var late: float = gauss() * k[3]
	q.jump = q.tick - _to_height(q.h) / DT + late if q.h > 0.0 else -1.0
	if q.kind == 1:
		q.press += roundi(gauss() * k[3])
	if q.kind == 2:
		var full := Sim.DRAW_FULL * f.draw
		q.loose = q.tick - q.fly
		q.from = q.loose - (Sim.DRAW_MIN + (q.pw - 0.5) * 2.0 * (full - Sim.DRAW_MIN))
		q.off = gauss() * k[4]
	plan = q


func play(g: Sim) -> Sim.Order:
	var p := g.p[i]
	out = Sim.Order.new()
	if g.events != seen or (g.mode == Sim.ARCHER and g.crossings != cross):
		seen = g.events
		cross = g.crossings
		_busy = false
		wait = maxi(SPREAD + 1, roundi(k[0] + gauss() * k[1]))
	if wait > 0:
		wait -= 1
		if wait == SPREAD:
			_begin(g)
		elif wait < SPREAD and _busy:
			_work(g, wait == 0)
		elif wait == 0:
			plan = null
	var goal := 8.7 if i == 1 else 3.3   # no plan: back to the middle
	if g.mode == Sim.ARCHER:
		goal = 9.6 if i == 1 else 2.4
	if g.live == 0 and g.server == i and plan == null:
		goal = p.x
	var q := plan
	if q != null:
		goal = q.x
	var dx := goal - p.x
	if absf(dx) > 0.03:
		out.mx = 1 if dx > 0.0 else -1
	if q == null:
		return out
	if q.jump >= 0.0 and g.t >= q.jump and g.t < q.jump + 5.0:
		out.up = true
	if p.y > 0.0:
		out.up = true
	if q.kind == 1 and g.t >= q.press and g.t < q.press + 3:
		out.act = true
		out.down = q.cut == Sim.DOWN
		out.mx = dir if q.cut == Sim.LEVEL else 0
	if q.kind == 2:
		if g.t >= q.from and g.t < q.loose:
			out.act = true
		elif p.draw > 0:
			_aim(g, q)
		if g.t > q.loose + 2.0:          # look again: a miss makes no event
			plan = null
			wait = maxi(SPREAD + 1, roundi(k[0] * 0.5))
	elif g.t > q.tick + 20:
		plan = null
		if wait == 0:
			wait = maxi(SPREAD + 1, roundi(k[0] * 0.5))
	return out


## towards the place where the ball will be, with an error
func _aim(g: Sim, q: Plan) -> void:
	var a := lead(g, i, q.pw)
	var e := q.off * 0.01745
	var x: float = a[0] - a[1] * e
	var y: float = a[1] + a[0] * e
	var l := sqrt(x * x + y * y)
	out.ax = x / l
	out.ay = y / l


## direction in which an arrow shot now meets the ball: [x, y, steps, ball x, ball y]
static func lead(g: Sim, who: int, pw: float) -> Array[float]:
	var p := g.p[who]
	var sx := p.x + (-1 if who == 1 else 1) * Sim.BOW_X
	var sy := p.y + Sim.BOW_Y
	var v := (Sim.ARROW_SPEED + Sim.ARROW_PLUS * pw) * g.f[who].arrow
	var x := g.bx
	var y := g.by
	var vx := g.bvx
	var vy := g.bvy
	var t := 0
	while t < 80:
		var ex := x - sx
		var ey := y - sy
		if sqrt(ex * ex + ey * ey) <= v * t * DT:
			break
		if g.live != 0:
			x += vx * DT
			y += vy * DT
			vy -= g.bg * DT
			if x < Sim.BALL_R and vx < 0.0 or x > Sim.WIDTH - Sim.BALL_R and vx > 0.0:
				vx = -vx * Sim.ARCHER_WALL
			y = maxf(y, Sim.BALL_R)
		t += 1
	var dx := x - sx
	var dy := y - sy + 0.5 * Sim.ARROW_G * t * DT * t * DT
	var l := sqrt(dx * dx + dy * dy)
	if l == 0.0:
		l = 1.0
	return [dx / l, dy / l, float(t), x, y]
