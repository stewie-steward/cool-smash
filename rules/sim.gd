extends RefCounted
## The rules of one rally: no drawing, no randomness, fixed step of 1/120 s.
## Metres and seconds, x to the right, y up. The state changes only through + - * / and square roots of 64-bit numbers,
## so the same inputs give the same state on every machine.

const DT := 1.0 / 120.0
const WIDTH := 12.0
const NET := 6.0
const NET_TOP := 2.5
const NET_R := 0.06
const BALL_R := 0.36
const BALL_SPEED := 12.5
const BALL_G := 17.0
const BUMP_SPEED := 9.5
const UPPER_Y := 1.42
const UPPER_R := 0.46
const LOWER_Y := 0.55
const LOWER_R := 0.42
const RUN := 4.6
const JUMP := 9.5
const G_HOLD := 22.7
const G_FALL := 40.0
const HIT_LOCK := 18
const SW_START := 12
const SW_ACTIVE := 10
const SW_AFTER_HIT := 18
const SW_AFTER_MISS := 48
const SW_REACH := 1.30
const SW_PIVOT_X := 0.10
const SW_PIVOT_Y := 1.35
const SW_OVER := 0.4
const QUIVER := 3
const DRAW_MIN := 14
const DRAW_FULL := 66.0
const RELOAD := 24
const BOW_X := 0.35
const BOW_Y := 1.5
const ARROW_SPEED := 24.0
const ARROW_PLUS := 12.0
const ARROW_G := 4.0
const PUSH := 9.5
const KEEP := 0.25
const WEIGHT := 0.06
const ARCHER_G := 6.5
const ARCHER_FALL := 0.04
const ARCHER_WALL := 0.9
const SERVE_CLOCK := 720
## online only: steps the ball stands still after a hit of each kind. The single game stops the picture instead
const STOPS: Array[int] = [0, 0, 7, 5, 11, 3, 2, 4]
enum { CLASSIC, KATANA, ARCHER }
enum { NO_CUT, RISE, LEVEL, DOWN }
enum { HIT_BODY, HIT_AIR, HIT_JUMP, HIT_CUT, HIT_SWEET, HIT_TIP, HIT_WEAK, HIT_ARROW }
enum { WHY_NONE, WHY_GROUND, WHY_TOUCHES, WHY_CLOCK }
## what happened in this step, for picture and sound only
const N_WALL := 1
const N_NET := 2
const N_CROSS := 4
const N_GROUND := 8
const N_HIT := 16
const N_SWING := 32
const N_MISS := 64
const N_SHOT := 128
const N_JUMP := 256
const N_LAND := 512

## angles in 1/256 turns: 0 = towards the net, 64 = straight up. [from, to, ideal, out, k, speed]
const CUT_FROM: Array[float] = [0.0, -14.0, 56.0, 92.0]
const CUT_TO: Array[float] = [0.0, 78.0, -10.0, 10.0]
const CUT_IDEAL: Array[float] = [0.0, 36.0, 25.0, 43.0]
const CUT_OUT: Array[float] = [0.0, 48.0, 20.0, -13.0]
const CUT_K: Array[float] = [0.0, 0.5, 0.5, 0.6]
const CUT_SPEED: Array[float] = [0.0, 12.0, 15.0, 17.0]


## The numbers that may change between matches. A replay carries them.
class Tune:
	var heat := 0.03            ## tempo per pass over the net
	var jump_hit := 1.25        ## tempo of a touch high in the air (Classic)
	var jump_min := 1.0         ## how high the feet must be for it
	var land := 0               ## steps a landing costs (Classic)

	func copy() -> Tune:
		var t := Tune.new()
		t.heat = heat; t.jump_hit = jump_hit; t.jump_min = jump_min; t.land = land
		return t


class Fighter:
	var id := "even"
	var speed := 1.0
	var reach := 1.0
	var power := 1.0
	var startup := 0
	var miss := 0
	var draw := 1.0
	var arrow := 1.0


class Player:
	var x := 0.0
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var lock := 0
	var sw := 0
	var sw_t := 0
	var sw_hit := 0
	var rec := 0
	var rec_miss := 0
	var arrows := QUIVER
	var draw := 0
	var reload := 0
	var act := 0
	var land := 0

	func take(o: Player) -> void:
		x = o.x; y = o.y; vx = o.vx; vy = o.vy
		lock = o.lock; sw = o.sw; sw_t = o.sw_t; sw_hit = o.sw_hit; rec = o.rec; rec_miss = o.rec_miss
		arrows = o.arrows; draw = o.draw; reload = o.reload; act = o.act; land = o.land


class Shot:
	var x := 0.0
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var pw := 0.0
	var who := 0
	var age := 0

	func take(o: Shot) -> void:
		x = o.x; y = o.y; vx = o.vx; vy = o.vy; pw = o.pw; who = o.who; age = o.age


## What one player holds during one step. ax, ay: direction of the bow, length 1.
class Order:
	var mx := 0
	var up := false
	var down := false
	var act := false
	var ax := 0.0
	var ay := 0.0

	func take(o: Order) -> void:
		mx = o.mx; up = o.up; down = o.down; act = o.act; ax = o.ax; ay = o.ay


static var dir_c := PackedFloat64Array()
static var dir_s := PackedFloat64Array()

var mode := CLASSIC
var server := 0
var tune: Tune
var solo := false                    ## practice: nobody on the right side, no clock for the serve
var stops := false                   ## online: a hard hit holds the ball for a moment, the fighters go on
var stop := 0                        ## steps it is still held
var f: Array[Fighter] = []
var p: Array[Player] = []
var shots: Array[Shot] = []
var t := 0
var live := 0
var over := 0
var winner := -1
var why := WHY_NONE
var side := 0
var touches := 0
var crossings := 0
var stuck := 0
var events := 0
var hits := 0
var bx := 0.0
var by := 0.0
var bvx := 0.0
var bvy := 0.0
var bg := 0.0
## for picture, sound and statistics, not part of the state number
var note := 0
var last_kind := HIT_BODY
var last_who := -1
var last_quick := false
var stick: Array[Vector2] = []      ## directions of the arrows in the ball
var log_t := PackedInt32Array()
var log_who := PackedInt32Array()
var log_kind := PackedInt32Array()
var log_x := PackedFloat64Array()   ## ball x, then x of the other player


## 256 directions from square roots only (half-angle formula)
static func _static_init() -> void:
	dir_c.resize(256)
	dir_s.resize(256)
	dir_c[0] = 1.0
	dir_s[64] = 1.0
	dir_c[128] = -1.0
	dir_s[192] = -1.0
	var st := 64
	while st > 1:
		var half := st >> 1
		for i in range(0, 256, st):
			var j := (i + st) % 256
			var x: float = dir_c[i] + dir_c[j]
			var y: float = dir_s[i] + dir_s[j]
			var l := sqrt(x * x + y * y)
			dir_c[i + half] = x / l
			dir_s[i + half] = y / l
		st = half


static func wrap_dir(a: float) -> int:
	return ((int(floor(a + 0.5)) % 256) + 256) % 256


static func angle_of(x: float, y: float) -> int:
	var best := -9.0
	var at := 0
	for i in 256:
		var d := x * dir_c[i] + y * dir_s[i]
		if d > best:
			best = d
			at = i
	return at


static func fighter(id: String) -> Fighter:
	var a := Fighter.new()
	a.id = id
	match id:
		"iwao":
			a.speed = 0.97; a.startup = -2; a.miss = -10; a.draw = 1.01; a.arrow = 1.10
		"shiori":
			a.speed = 1.08; a.reach = 0.97; a.power = 0.98; a.startup = 1; a.arrow = 0.94
		"renji":
			a.reach = 1.03; a.miss = 6; a.draw = 1.01
		"kaede":
			a.power = 0.97; a.startup = 1; a.miss = -4; a.draw = 0.98; a.arrow = 1.05
	return a


func _init(p_mode: int, p_server: int, f0: Fighter, f1: Fighter, p_tune: Tune) -> void:
	mode = p_mode
	server = p_server
	side = p_server
	tune = p_tune
	if mode == CLASSIC:                  # all bodies are equal here
		f = [fighter("even"), fighter("even")]
	else:
		f = [f0, f1]
	var a := Player.new()
	var b := Player.new()
	a.x = 3.0
	b.x = 9.0
	p = [a, b]
	bx = WIDTH - 3.0 if server == 1 else 3.0
	by = 3.4 if mode == ARCHER else 2.95


## becomes a copy of another rally, down to the last value: the two share nothing that changes
func take(o: RefCounted) -> void:
	mode = o.mode; server = o.server; tune = o.tune; solo = o.solo; stops = o.stops; stop = o.stop; f = o.f
	p[0].take(o.p[0])
	p[1].take(o.p[1])
	while shots.size() > o.shots.size():
		shots.pop_back()
	while shots.size() < o.shots.size():
		shots.append(Shot.new())
	for n in shots.size():
		shots[n].take(o.shots[n])
	t = o.t; live = o.live; over = o.over; winner = o.winner; why = o.why; side = o.side; touches = o.touches
	crossings = o.crossings; stuck = o.stuck; events = o.events; hits = o.hits
	bx = o.bx; by = o.by; bvx = o.bvx; bvy = o.bvy; bg = o.bg
	note = o.note; last_kind = o.last_kind; last_who = o.last_who; last_quick = o.last_quick
	stick = o.stick.duplicate()
	log_t = o.log_t.duplicate()
	log_who = o.log_who.duplicate()
	log_kind = o.log_kind.duplicate()
	log_x = o.log_x.duplicate()


func tempo() -> float:
	return 1.0 + tune.heat * crossings


func _lose(who: int, reason: int) -> void:
	if over == 0:
		over = 1
		winner = 1 - who
		why = reason


func _hit_done(who: int, kind: int) -> void:
	live = 1
	events += 1
	hits += 1
	if stops:
		stop = STOPS[kind] if kind != HIT_JUMP or last_quick else 0
	note |= N_HIT
	last_kind = kind
	last_who = who
	log_t.append(t)
	log_who.append(who)
	log_kind.append(kind)
	log_x.append(bx)
	log_x.append(p[1 - who].x)


## the same path in less time when quick is above 1
func _launch(who: int, dx: float, dy: float, speed: float, kind: int, quick: float) -> void:
	var k := tempo() * quick
	bvx = dx * speed * k
	bvy = dy * speed * k
	bg = BALL_G * k * k
	last_quick = quick > 1.0
	_hit_done(who, kind)


func _count_touch(who: int) -> bool:
	if side != who:                      # reached over the net: allowed for the blade, counts for nobody
		return true
	touches += 1
	if touches > 3:
		_lose(who, WHY_TOUCHES)
		return false
	return true


## flight, walls, net. True when the ball is on the ground
func _ball_step(wall: float) -> bool:
	bx += bvx * DT
	by += bvy * DT - 0.5 * bg * DT * DT
	bvy -= bg * DT
	if bx < BALL_R and bvx < 0.0:
		bx = BALL_R
		bvx = -bvx * wall
		note |= N_WALL
	elif bx > WIDTH - BALL_R and bvx > 0.0:
		bx = WIDTH - BALL_R
		bvx = -bvx * wall
		note |= N_WALL
	var dx := bx - NET
	var reach := BALL_R + NET_R
	if by < NET_TOP:
		if dx > -reach and dx < reach:
			var right := dx > 0.0
			if (bvx < 0.0) if right else (bvx > 0.0):
				bvx = -bvx * 0.8
				note |= N_NET
			bx = NET + (reach if right else -reach)
	else:
		var dy := by - NET_TOP
		var d2 := dx * dx + dy * dy
		if d2 < reach * reach:
			var d := sqrt(d2)
			if d == 0.0:
				d = 1.0
			var nx := dx / d
			var ny := dy / d
			var vn := bvx * nx + bvy * ny
			if vn < 0.0:
				var tx := bvx - vn * nx
				var ty := bvy - vn * ny
				bvx = tx * 0.95 - vn * nx * 0.84
				bvy = ty * 0.95 - vn * ny * 0.84
				note |= N_NET
			bx = NET + nx * reach
			by = NET_TOP + ny * reach
	return by <= BALL_R


func _move(i: int, o: Order) -> void:
	var q := p[i]
	var sp := RUN * f[i].speed
	var air := q.y > 0.0
	var stiff := mode == CLASSIC and q.land > 0
	if q.land > 0:
		q.land -= 1
	if not air:
		if stiff:
			sp *= 0.45
		if q.sw != 0:
			sp *= 0.45
		elif q.rec > 0:
			sp *= 0.25 if q.rec_miss != 0 else 0.45
		elif q.draw != 0:
			sp *= 0.5
		if o.up and not stiff and q.draw == 0 and not (q.rec > 0 and q.rec_miss != 0):
			q.vy = JUMP
			note |= N_JUMP
	q.vx = o.mx * sp
	var gr := G_HOLD if o.up else (G_FALL if q.vy > 0.0 else G_HOLD)
	q.x += q.vx * DT
	q.y += q.vy * DT - 0.5 * gr * DT * DT
	q.vy -= gr * DT
	if q.y <= 0.0:
		if air:
			q.land = tune.land
			note |= N_LAND
		q.y = 0.0
		q.vy = 0.0
	var half := LOWER_R + NET_R
	if i == 0:
		if q.x > NET - half:
			q.x = NET - half
		if q.x < 0.3:
			q.x = 0.3
	else:
		if q.x < NET + half:
			q.x = NET + half
		if q.x > WIDTH - 0.3:
			q.x = WIDTH - 0.3
	if q.lock > 0:
		q.lock -= 1


func _body_hit(i: int) -> void:
	var q := p[i]
	if q.lock > 0:
		return
	var cy := q.y + UPPER_Y
	var r := UPPER_R + BALL_R
	var dx := bx - q.x
	var dy := by - cy
	var d2 := dx * dx + dy * dy
	if d2 >= r * r:
		cy = q.y + LOWER_Y
		r = LOWER_R + BALL_R
		dy = by - cy
		d2 = dx * dx + dy * dy
		if d2 >= r * r:
			return
	var d := sqrt(d2)
	if d == 0.0:
		d = 1.0
	q.lock = HIT_LOCK
	if not _count_touch(i):
		return
	bx = q.x + dx / d * r
	by = cy + dy / d * r
	if mode == CLASSIC:
		var high := q.y > tune.jump_min
		_launch(i, dx / d, dy / d, BALL_SPEED, HIT_JUMP if high else (HIT_AIR if q.y > 0.0 else HIT_BODY), tune.jump_hit if high else 1.0)
	else:
		var ny := dy / d + 0.5
		var nx := dx / d * 0.7
		var l := sqrt(nx * nx + ny * ny)
		if l == 0.0:
			l = 1.0
		_launch(i, nx / l, ny / l, BUMP_SPEED, HIT_BODY, 1.0)


func _swing(i: int, o: Order) -> void:
	var q := p[i]
	var s := -1 if i == 1 else 1
	var press := o.act and q.act == 0
	q.act = 1 if o.act else 0
	if q.rec > 0:
		q.rec -= 1
	if q.sw == 0:
		if press and q.rec <= 0:
			q.sw = DOWN if o.down else (LEVEL if o.mx == s else RISE)
			q.sw_t = 0
			q.sw_hit = 0
			note |= N_SWING
		return
	q.sw_t += 1
	var c := q.sw
	var k := q.sw_t - (SW_START + f[i].startup)
	if k > 0 and k <= SW_ACTIVE and q.sw_hit == 0:
		var dx := (bx - q.x) * s - SW_PIVOT_X
		var dy := by - (q.y + SW_PIVOT_Y)
		var d := sqrt(dx * dx + dy * dy)
		if d == 0.0:
			d = 0.01
		var reach := SW_REACH * f[i].reach
		var own := bx < NET + SW_OVER if i == 0 else bx > NET - SW_OVER
		if own and d < reach + BALL_R * 0.6 and d > 0.25:
			var from := CUT_FROM[c]
			var to := CUT_TO[c]
			var a0 := from + (to - from) * (k - 1) / 10.0
			var a1 := from + (to - from) * k / 10.0
			var g := angle_of(dx, dy)
			var phi := float(g - 256 if g > 128 else g)
			var wide := 256.0 / 6.2832 * BALL_R / (d if d > 0.5 else 0.5)
			var lo := (a0 if a0 < a1 else a1) - wide
			var hi := (a1 if a0 < a1 else a0) + wide
			if phi >= lo and phi <= hi:
				q.sw_hit = 1
				q.lock = HIT_LOCK
				if not _count_touch(i):
					return
				var u := d / reach
				var tip := u > 1.0
				var power := 0.75 if u < 0.45 else (1.0 if u < 0.7 else (0.8 if tip else 1.2))
				var a := wrap_dir(CUT_OUT[c] + CUT_K[c] * (phi - CUT_IDEAL[c]) + (-6.0 if tip else 0.0))
				_launch(i, dir_c[a] * s, dir_s[a], CUT_SPEED[c] * power * f[i].power, HIT_TIP if tip else (HIT_SWEET if u >= 0.7 else (HIT_WEAK if u < 0.45 else HIT_CUT)), 1.0)
	if k >= SW_ACTIVE:
		q.rec_miss = 0 if q.sw_hit != 0 else 1
		q.rec = SW_AFTER_HIT if q.sw_hit != 0 else SW_AFTER_MISS + f[i].miss
		if q.sw_hit == 0:
			note |= N_MISS
		q.sw = 0


func _bow(i: int, o: Order) -> void:
	var q := p[i]
	var s := -1 if i == 1 else 1
	var full := DRAW_FULL * f[i].draw
	if q.reload > 0:
		q.reload -= 1
	if o.act and q.reload <= 0 and q.arrows > 0:
		if q.draw < full:
			q.draw += 1
		return
	if not o.act and q.draw > 0:
		if q.draw >= DRAW_MIN:
			var w := (q.draw - DRAW_MIN) / (full - DRAW_MIN)
			var pw := 0.5 + 0.5 * (1.0 if w > 1.0 else w)
			var v := (ARROW_SPEED + ARROW_PLUS * pw) * f[i].arrow
			var a := Shot.new()
			a.x = q.x + s * BOW_X
			a.y = q.y + BOW_Y
			a.vx = o.ax * v
			a.vy = o.ay * v
			a.pw = pw
			a.who = i
			shots.append(a)
			q.arrows -= 1
			q.reload = RELOAD
			note |= N_SHOT
		q.draw = 0


func _arrows() -> void:
	var k := 0
	while k < shots.size():
		var s := shots[k]
		var x0 := s.x
		var y0 := s.y
		var gone := false
		s.x += s.vx * DT
		s.y += s.vy * DT
		s.vy -= ARROW_G * DT
		s.age += 1
		if (x0 - NET) * (s.x - NET) < 0.0 and s.y < NET_TOP:
			gone = true
		if not gone:                     # nearest point of this step's path to the ball
			var ex := s.x - x0
			var ey := s.y - y0
			var l2 := ex * ex + ey * ey
			var u := ((bx - x0) * ex + (by - y0) * ey) / l2
			u = 0.0 if u < 0.0 else (1.0 if u > 1.0 else u)
			var px := bx - (x0 + ex * u)
			var py := by - (y0 + ey * u)
			var d2 := px * px + py * py
			if d2 < BALL_R * BALL_R:
				var l := sqrt(l2)
				var ax := ex / l
				var ay := ey / l
				var d := sqrt(d2)
				var dx := 0.8 * ax + 0.6 * (px / BALL_R)
				var dy := 0.8 * ay + 0.6 * (py / BALL_R)
				var m := sqrt(dx * dx + dy * dy)
				if m == 0.0:
					m = 1.0
				stuck += 1
				var w := 1.0 + WEIGHT * (stuck - 1)
				var v := PUSH * s.pw / w * (1.0 - 0.25 * d / BALL_R)
				bvx = bvx * KEEP + dx / m * v
				bvy = bvy * KEEP + dy / m * v
				bg = ARCHER_G * (1.0 + ARCHER_FALL * stuck)
				last_quick = false
				stick.append(Vector2(ax, ay))
				_hit_done(s.who, HIT_ARROW)
				gone = true
			elif s.y < 0.0 or s.x < 0.0 or s.x > WIDTH or s.age > 120:
				gone = true
		if gone:
			shots.remove_at(k)
		else:
			k += 1


func step(a: Order, b: Order) -> void:
	note = 0
	if over != 0:
		return
	t += 1
	_move(0, a)
	_move(1, b)
	if mode == ARCHER:
		_bow(0, a)
		_bow(1, b)
		_arrows()
	else:
		if mode == KATANA:
			_swing(0, a)
			_swing(1, b)
		if over == 0:
			_body_hit(0)
		if over == 0 and not solo:
			_body_hit(1)
	if over != 0:
		return
	if live == 0:
		if t > SERVE_CLOCK and not solo:
			_lose(server, WHY_CLOCK)
		return
	if stop > 0:
		stop -= 1
		return
	var down := _ball_step(ARCHER_WALL if mode == ARCHER else 1.0)
	var sd := 0 if bx < NET else 1
	if sd != side:
		side = sd
		touches = 0
		crossings += 1
		p[sd].arrows = QUIVER
		note |= N_CROSS
	if down:
		note |= N_GROUND
		_lose(sd, WHY_GROUND)


## number of the whole state (FNV over the bits), to compare two machines
func state_hash() -> int:
	var v := PackedFloat64Array([t, live, over, side, touches, crossings, bx, by, bvx, bvy, bg, stuck])
	for q in p:
		v.append_array(PackedFloat64Array([q.x, q.y, q.vx, q.vy, q.lock, q.sw, q.sw_t, q.sw_hit, q.rec, q.rec_miss, q.arrows, q.draw, q.reload, q.act]))
	if tune.land > 0:
		v.append_array(PackedFloat64Array([p[0].land, p[1].land]))
	if stops:
		v.append(stop)
	for s in shots:
		v.append_array(PackedFloat64Array([s.x, s.y, s.vx, s.vy, s.pw, s.who, s.age]))
	var h := 2166136261
	for w in v.to_byte_array().to_int32_array():
		h = ((h ^ (w & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
	return h
