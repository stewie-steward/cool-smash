extends RefCounted
## One fighter drawn from joints. The blade stands exactly where the rules have it; everything else follows softly.
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const Pen := preload("res://view/pen.gd")
const THIGH := 0.47
const SHIN := 0.47
const UPPER := 0.31
const FORE := 0.31

var slot := 0
var id := "renji"
var dir := 1
var c := {}
var big := 1.0
## pose in metres, x towards the net, from the point between the feet
var hip := Vector2(0, 0.86)
var lean := 0.1
var foot_a := Vector2(-0.25, 0)
var foot_b := Vector2(0.25, 0)
var hand_a := Vector2(0.2, 1.1)
var hand_b := Vector2(0.3, 1.2)
var head := Vector2(0, 0)
var blade := 0.7
var pivot := Vector2(0.02, 1.0)
var phase := 0.0
var time := 0.0
var land := 0.0
var hit := 0.0
var hit_dir := Vector2.UP
var low_hit := false
var trail: Array = []                    ## [angle, pivot, age] of the last cuts
var aim := Vector2(0.7, 0.7)
var draw_part := 0.0
var bow_out := 0.0
var skirt := 0.0
var mood := 0                            ## 1 won, -1 lost
var _mode := 0
var _p: Sim.Player
var _f: Sim.Fighter
var _at := Vector2.ZERO
var _zoom := 1.0


func _init(p_slot: int, p_id: String) -> void:
	slot = p_slot
	id = p_id
	dir = -1 if slot == 1 else 1
	c = Look.side_colors(slot)
	big = 1.28 if id == "iwao" else 1.0


func touched(to_ball: Vector2, low: bool) -> void:
	hit = 1.0
	hit_dir = Vector2(to_ball.x * dir, to_ball.y).normalized()
	low_hit = low


func landed() -> void:
	land = 1.0


static func _turn(v: Vector2, a: float) -> Vector2:      # a leans towards the net
	return Vector2(v.x * cos(a) + v.y * sin(a), v.y * cos(a) - v.x * sin(a))


## x, y: feet in metres (already between two steps); ball in metres
func update(g: Sim, x: float, y: float, ball: Vector2, dt: float) -> void:
	_mode = g.mode
	_p = g.p[slot]
	_f = g.f[slot]
	_at = Vector2(x, y)
	time += dt
	var vx := _p.vx * dir
	var air := y > 0.001
	var soft := 1.0 - exp(-dt * 22.0)
	land = maxf(0.0, land - dt * 6.0)
	hit = maxf(0.0, hit - dt * 5.0)
	var t_hip := Vector2(0, 0.87 + 0.012 * sin(time * 2.6))
	var t_lean := 0.10
	var fa := Vector2(-0.27, 0)
	var fb := Vector2(0.27, 0)
	if air:
		if _p.vy > 0.0:
			fa = Vector2(-0.34, 0.10)
			fb = Vector2(0.16, 0.42)
		else:
			fa = Vector2(-0.20, 0.02)
			fb = Vector2(0.24, 0.16)
		t_hip.y = 0.90
		t_lean = 0.06 + vx * 0.02
	elif absf(vx) > 0.4:
		phase += vx * dt * TAU / 1.75
		fa = Vector2(cos(phase) * 0.42, maxf(0.0, -sin(phase)) * 0.30)
		fb = Vector2(-cos(phase) * 0.42, maxf(0.0, sin(phase)) * 0.30)
		t_hip.y = 0.86 + 0.035 * absf(sin(phase))
		t_lean = clampf(0.05 + vx * 0.055, -0.12, 0.32)
	t_hip.y -= land * 0.20
	t_lean += land * 0.12
	if mood == 1 and not air:
		t_lean = -0.08
	elif mood == -1 and not air:
		t_hip.y = 0.62
		t_lean = 0.45
	if _mode == Sim.CLASSIC and hit > 0.0 and low_hit:
		fb = Vector2(0.42, 0.55).lerp(fb, 1.0 - hit)
	hip = hip.lerp(t_hip, soft)
	lean = lerpf(lean, t_lean, soft)
	var step_soft := 1.0 - exp(-dt * (40.0 if absf(vx) > 0.4 else 18.0))
	foot_a = foot_a.lerp(fa, step_soft)
	foot_b = foot_b.lerp(fb, step_soft)
	skirt = lerpf(skirt, clampf(-vx * 0.05 - (_p.vy * 0.02 if air else 0.0), -0.3, 0.3), soft * 0.6)
	var chest := hip + _turn(Vector2(0, 0.55), lean)
	head = chest + _turn(Vector2(0.05, 0.27), lean * 0.4)
	for t in trail:
		t[2] += dt
	while not trail.is_empty() and trail[0][2] > 0.13:
		trail.pop_front()
	if _mode == Sim.KATANA:
		_sword(vx, dt, soft)
	elif _mode == Sim.ARCHER:
		_bow(chest, soft)
	else:
		_free_hands(chest, ball, vx, soft)


func _free_hands(chest: Vector2, ball: Vector2, vx: float, soft: float) -> void:
	var swing := sin(phase) * clampf(absf(vx) / 4.6, 0.0, 1.0)
	var ha := chest + Vector2(0.16 + swing * 0.30, -0.36 + absf(swing) * 0.08)
	var hb := chest + Vector2(0.28 - swing * 0.30, -0.28 + absf(swing) * 0.08)
	var to := Vector2((ball.x - _at.x) * dir, ball.y - _at.y) - chest
	var near := clampf(1.0 - (to.length() - 0.95) / 0.8, 0.0, 1.0)
	var d := to.normalized()
	if near > 0.0 and d.y > -0.75:           # towards the ball: arms in front of it, or spread below a header
		var top := clampf((d.y - 0.80) / 0.15, 0.0, 1.0)
		var side := Vector2(-d.y, d.x) * 0.10
		var ga := (chest + d * 0.52 + side).lerp(chest + Vector2(-0.42, 0.05), top)
		var gb := (chest + d * 0.56 - side).lerp(chest + Vector2(0.46, 0.08), top)
		ha = ha.lerp(ga, near)
		hb = hb.lerp(gb, near)
	if hit > 0.0 and not low_hit:
		head += hit_dir * 0.07 * hit
	if mood == 1:
		ha = chest + Vector2(-0.22, 0.52)
		hb = chest + Vector2(0.24, 0.56)
	elif mood == -1:
		ha = chest + Vector2(0.10, -0.50)
		hb = chest + Vector2(0.22, -0.48)
	hand_a = hand_a.lerp(ha, soft * 1.2)
	hand_b = hand_b.lerp(hb, soft * 1.2)


func _sword(vx: float, dt: float, soft: float) -> void:
	var unit := TAU / 256.0
	var guard := 40.0 * unit
	var rest := Vector2(0.06, 1.02)
	var true_pivot := Vector2(Sim.SW_PIVOT_X, Sim.SW_PIVOT_Y)
	var exact := false
	if mood == 1:
		guard = 70.0 * unit
		rest = Vector2(0.12, 1.45)
	elif mood == -1:
		guard = -30.0 * unit
		rest = Vector2(0.20, 0.75)
	var angle := guard + sin(time * 2.6) * 0.03
	var goal := rest
	if _p.sw != 0:
		var start := Sim.SW_START + _f.startup
		var from: float = Sim.CUT_FROM[_p.sw] * unit
		var to: float = Sim.CUT_TO[_p.sw] * unit
		var k := _p.sw_t - start
		if k <= 0:                           # winding up
			var w := float(_p.sw_t) / start
			angle = lerpf(blade, from + (from - to) * 0.12, clampf(w * 1.3, 0.0, 1.0) * 0.6)
			goal = pivot.lerp(true_pivot, 0.5)
		else:
			angle = from + (to - from) * clampf(float(k) / Sim.SW_ACTIVE, 0.0, 1.0)
			goal = true_pivot
		exact = true
		if k >= 0:
			trail.append([angle, _at + Vector2(true_pivot.x * dir, true_pivot.y), 0.0, _p.sw_hit])
		lean += 0.10 * dt * 22.0
	elif _p.rec > 0:
		var long := float(Sim.SW_AFTER_MISS + _f.miss) if _p.rec_miss else float(Sim.SW_AFTER_HIT)
		var part := _p.rec / long
		if part > 0.45:
			angle = blade
			goal = pivot
			if _p.rec_miss:
				goal = Vector2(0.28, 0.92)
				hip.y = lerpf(hip.y, 0.74, soft)
				lean = lerpf(lean, 0.42, soft)
	if exact:
		blade = angle
		pivot = goal
	else:
		blade = lerpf(blade, angle, soft * 0.8)
		pivot = pivot.lerp(goal, soft * 0.8)
	var d := Vector2.from_angle(blade)
	hand_b = pivot + d * 0.42
	hand_a = pivot + d * 0.28


func _bow(chest: Vector2, soft: float) -> void:
	var full := Sim.DRAW_FULL * _f.draw
	draw_part = clampf(_p.draw / full, 0.0, 1.0)
	bow_out = move_toward(bow_out, 1.0 if _p.draw > 0 or _p.reload > 6 else 0.0, 0.12)
	var d := aim.normalized() if bow_out > 0.05 else Vector2(0.8, 0.6)
	var hb := (chest + Vector2(0.24, -0.34)).lerp(chest + d * 0.58, bow_out)
	var ha := (chest + Vector2(0.10, -0.42)).lerp(chest + d * (0.42 - 0.50 * draw_part), bow_out)
	if mood == 1:
		hb = chest + Vector2(0.2, 0.58)
	hand_a = hand_a.lerp(ha, minf(1.0, soft * 2.0))
	hand_b = hand_b.lerp(hb, minf(1.0, soft * 2.0))


# ---------------------------------------------------------------- drawing

func _s(v: Vector2) -> Vector2:
	return Look.at(_at.x + v.x * dir, _at.y + v.y)


func _bone(ci: Pen, a: Vector2, b: Vector2, wa: float, wb: float, col: Color) -> void:
	var p := _s(a)
	var q := _s(b)
	var ra := wa * Look.M * 0.5
	var rb := wb * Look.M * 0.5
	var line: Color = c.line
	ci.draw_circle(p, ra + 2.0, line, true, -1.0, true)
	ci.draw_circle(q, rb + 2.0, line, true, -1.0, true)
	ci.bar(p, q, ra + 2.4, rb + 2.4, line)
	ci.draw_circle(p, ra, col, true, -1.0, true)
	ci.draw_circle(q, rb, col, true, -1.0, true)
	ci.bar(p, q, ra + 0.4, rb + 0.4, col)


func _shape(ci: Pen, pts: Array[Vector2], col: Color) -> void:
	var out := PackedVector2Array()
	for v in pts:
		out.append(_s(v))
	ci.draw_colored_polygon(out, col)
	out.append(out[0])
	ci.draw_polyline(out, c.line, 3.0, true)


func _light(ci: Pen, a: Vector2, b: Vector2, w := 3.0) -> void:
	var col: Color = c.light
	ci.draw_line(_s(a), _s(b), Color(col, 0.25), w * 3.2, true)
	ci.draw_line(_s(a), _s(b), col, w, true)


static func joint(a: Vector2, b: Vector2, l1: float, l2: float, bend: float) -> Vector2:
	var d := b - a
	var l := clampf(d.length(), 0.05, l1 + l2 - 0.005)
	var k := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var h := sqrt(maxf(0.0, l1 * l1 - k * k))
	var u := d.normalized()
	return a + u * k + Vector2(-u.y, u.x) * h * bend


static func reach(a: Vector2, b: Vector2, l: float) -> Vector2:
	return b if a.distance_to(b) <= l else a + (b - a).normalized() * l


func _leg(ci: Pen, foot: Vector2, far: bool) -> void:
	var h := hip + Vector2(-0.05 if far else 0.05, 0)
	var ankle := reach(h, foot + Vector2(0, 0.09), THIGH + SHIN - 0.01)
	var knee := joint(h, ankle, THIGH, SHIN, 1.0)
	var cloth: Color = c.cloth
	var plate: Color = c.plate2 if far else c.plate
	if far:
		cloth = cloth.darkened(0.25)
		plate = plate.darkened(0.25)
	var w := 0.5 + 0.5 * big
	_bone(ci, h, knee, 0.25 * w, 0.21 * w, cloth)
	_bone(ci, knee, ankle, 0.17 * w, 0.11 * w, plate)
	if not far:
		_light(ci, knee + (ankle - knee) * 0.2 + Vector2(0.05, 0), knee + (ankle - knee) * 0.75 + Vector2(0.03, 0), 2.0)
	_bone(ci, ankle + Vector2(-0.03, -0.045), ankle + Vector2(0.14, -0.055), 0.10, 0.07, cloth.darkened(0.2))


func _arm(ci: Pen, shoulder: Vector2, hand: Vector2, far: bool) -> void:
	var h := reach(shoulder, hand, UPPER + FORE - 0.01)
	var elbow := joint(shoulder, h, UPPER, FORE, -1.0)
	var cloth: Color = c.cloth
	var plate: Color = c.plate2 if far else c.plate
	if far:
		cloth = cloth.darkened(0.25)
		plate = plate.darkened(0.25)
	var w := 0.55 + 0.45 * big
	_bone(ci, shoulder, elbow, 0.17 * w, 0.13 * w, cloth)
	_bone(ci, elbow, h, 0.13 * w, 0.10 * w, plate)
	ci.draw_circle(_s(h), 0.055 * Look.M * w + 2.0, c.line, true, -1.0, true)
	ci.draw_circle(_s(h), 0.055 * Look.M * w, Color("d8a27c").darkened(0.25 if far else 0.0), true, -1.0, true)


func draw(ci: Pen) -> void:
	if _p == null:
		return
	var chest := hip + _turn(Vector2(0, 0.55), lean)
	var back := _turn(Vector2(-1, 0), lean)
	var up := _turn(Vector2(0, 1), lean)
	var sho_a := chest + back * 0.02 - up * 0.02
	var sho_b := chest - back * 0.05 - up * 0.04
	if _mode == Sim.KATANA:
		_draw_trail(ci)
	_arm(ci, sho_a, hand_a, true)
	_leg(ci, foot_a, true)
	if _mode != Sim.KATANA:                  # sword stays in the scabbard
		ci.draw_line(_s(hip + Vector2(0.20, 0.12)), _s(hip + Vector2(-0.62, -0.22)), c.line, 11.0, true)
		ci.draw_line(_s(hip + Vector2(0.18, 0.11)), _s(hip + Vector2(-0.60, -0.21)), Color("20242c"), 7.0, true)
		ci.draw_line(_s(hip + Vector2(0.20, 0.12)), _s(hip + Vector2(0.36, 0.19)), c.sash, 7.0, true)
	_leg(ci, foot_b, false)
	var w := 0.19 * big
	# body
	_shape(ci, [chest + back * (w + 0.02) + up * 0.05, chest - back * (w + 0.02) + up * 0.05, chest - back * (w + 0.06) - up * 0.14, hip - back * (w - 0.02) + up * 0.05, hip + back * (w - 0.02) + up * 0.05, chest + back * (w + 0.05) - up * 0.16], c.plate)
	for i in 3:
		var a := chest - up * (0.12 + i * 0.12)
		ci.draw_line(_s(a + back * w), _s(a - back * (w + 0.02)), c.plate2, 3.0, true)
	_light(ci, chest - back * (w * 0.55) - up * 0.06, chest - back * (w * 0.55) - up * 0.40, 2.5)
	# skirt of plates, swings against the run
	for i in 3:
		var a := hip + back * (w * (1.0 - i * 0.72)) + up * 0.04
		var b := hip + back * (w * (1.0 - (i + 1) * 0.72)) + up * 0.04
		var low := Vector2(skirt * 1.2 + (i - 1) * 0.07, -0.30)
		_shape(ci, [a, b, b + low, a + low], c.plate if i != 1 else c.plate2)
	ci.draw_line(_s(hip + back * w + up * 0.05), _s(hip - back * w + up * 0.05), c.sash, 10.0, true)
	_draw_head(ci, chest)
	if _mode == Sim.KATANA:
		_draw_blade(ci)
	elif _mode == Sim.ARCHER:
		_draw_bow(ci, chest)
	_arm(ci, sho_b, hand_b, false)
	# shoulder plate: one big one for the duelist, two wide ones for the wall
	var sw := 0.17 if big == 1.0 else 0.25
	_shape(ci, [chest + back * (sw * 0.7) + up * 0.10, chest - back * (sw * 1.0) + up * 0.07, chest - back * (sw * 1.15) - up * 0.17, chest + back * (sw * 0.75) - up * 0.19], c.plate)
	ci.draw_line(_s(chest + back * (sw * 0.7) - up * 0.01), _s(chest - back * (sw * 1.05) - up * 0.03), c.plate2, 3.0, true)
	ci.draw_line(_s(chest + back * (sw * 0.72) - up * 0.10), _s(chest - back * (sw * 1.1) - up * 0.11), c.plate2, 3.0, true)
	_light(ci, chest + back * (sw * 0.75) - up * 0.18, chest - back * (sw * 1.1) - up * 0.165, 2.5)


func _draw_head(ci: Pen, chest: Vector2) -> void:
	var skin := Color("d8a27c")
	_bone(ci, chest + Vector2(0.01, 0.02), head - Vector2(0.01, 0.08), 0.11 * big, 0.11 * big, skin.darkened(0.15))
	var r := 0.125 if big == 1.0 else 0.135
	var h := _s(head)
	ci.draw_circle(h, r * Look.M + 2.0, c.line, true, -1.0, true)
	ci.draw_circle(h, r * Look.M, skin, true, -1.0, true)
	var m := Look.M
	var x := func(px: float, py: float) -> Vector2: return h + Vector2(px * m * dir, -py * m)
	if id == "iwao":                         # bald, grey beard
		ci.draw_colored_polygon(PackedVector2Array([x.call(-0.02, -0.04), x.call(0.125, -0.02), x.call(0.12, -0.12), x.call(0.05, -0.20), x.call(-0.04, -0.12)]), Color("8d9298"))
		ci.draw_line(x.call(0.04, 0.045), x.call(0.12, 0.03), Color("5c6066"), 4.0, true)
	else:                                    # topknot
		var hair := Color("15171c")
		ci.draw_colored_polygon(PackedVector2Array([x.call(0.10, 0.09), x.call(0.02, 0.135), x.call(-0.08, 0.12), x.call(-0.14, 0.02), x.call(-0.12, -0.08), x.call(-0.05, -0.05), x.call(-0.03, 0.05)]), hair)
		ci.draw_line(x.call(-0.05, 0.12), x.call(-0.07, 0.22), c.sash, 5.0, true)
		ci.draw_circle(x.call(-0.075, 0.225), 0.05 * m, hair, true, -1.0, true)
		ci.draw_line(x.call(-0.09, 0.23), x.call(-0.20 + skirt * 0.3, 0.17), hair, 7.0, true)
		ci.draw_line(x.call(0.04, 0.04), x.call(0.12, 0.02), hair, 4.0, true)
	ci.draw_circle(x.call(0.075, 0.0), 2.6, Color("15171c"), true, -1.0, true)


func _draw_blade(ci: Pen) -> void:
	var d := Vector2.from_angle(blade)
	var n := Vector2(-d.y, d.x)
	var edge := -1.0 if _p.sw == Sim.RISE else 1.0
	var tip: float = Sim.SW_REACH * _f.reach
	ci.draw_line(_s(pivot + d * 0.18), _s(pivot + d * 0.46), Color("0d0f14"), 9.0, true)
	ci.draw_line(_s(pivot + d * 0.46 - n * 0.06), _s(pivot + d * 0.46 + n * 0.06), Look.GOLD, 6.0, true)
	var tired := _p.rec > 0 and _p.rec_miss != 0
	var light: Color = c.light
	if tired:
		light = light.darkened(0.55)
	var spine := PackedVector2Array()
	var cut := PackedVector2Array()
	for i in 9:
		var t := i / 8.0
		var bow := 0.028 * 4.0 * t * (1.0 - t) * edge
		var a := pivot + d * lerpf(0.47, tip, t) - n * bow
		var wide := 0.030 * (1.0 if t < 0.86 else (1.0 - t) / 0.14)
		spine.append(_s(a + n * wide * edge))
		cut.append(_s(a - n * wide * edge))
	ci.draw_polyline(cut, Color(light, 0.30), 15.0, true)
	var poly := spine.duplicate()
	var rev := cut.duplicate()
	rev.reverse()
	poly.append_array(rev)
	ci.draw_colored_polygon(poly, Color("2c3440"))
	ci.draw_polyline(cut, light, 4.0, true)
	ci.draw_polyline(cut, Color(1, 1, 1, 0.3 if tired else 0.9), 1.5, true)


func _draw_trail(ci: Pen) -> void:
	var light: Color = c.light
	var tip: float = Sim.SW_REACH * _f.reach
	for i in range(1, trail.size()):
		var a: Array = trail[i - 1]
		var b: Array = trail[i]
		if absf(a[0] - b[0]) > 0.8 or absf(a[0] - b[0]) < 0.0005:
			continue
		var da := Vector2.from_angle(a[0])
		var db := Vector2.from_angle(b[0])
		da.x *= dir
		db.x *= dir
		var pa: Vector2 = a[1]
		var pb: Vector2 = b[1]
		var ka := Color(light, 0.55 * (1.0 - a[2] / 0.13))
		var kb := Color(light, 0.55 * (1.0 - b[2] / 0.13))
		var i0 := pa + da * 0.75
		var o0 := pa + da * tip
		var i1 := pb + db * 0.75
		var o1 := pb + db * tip
		ci.draw_polygon(PackedVector2Array([Look.at(i0.x, i0.y), Look.at(o0.x, o0.y), Look.at(o1.x, o1.y), Look.at(i1.x, i1.y)]), PackedColorArray([Color(ka, 0.0), ka, kb, Color(kb, 0.0)]))


func _draw_bow(ci: Pen, chest: Vector2) -> void:
	var d := aim.normalized() if bow_out > 0.05 else Vector2(0.95, -0.30)
	var n := Vector2(-d.y, d.x)
	var h := hand_b
	var bend := 0.14 + 0.12 * draw_part
	var light: Color = c.light
	var limb := PackedVector2Array()
	for i in 13:
		var t := i / 12.0 * 2.0 - 1.0            # the grip sits below the middle
		var l := t * (1.12 if t > 0.0 else 0.78)
		limb.append(_s(h + n * l - d * bend * t * t * 1.6))
	ci.draw_polyline(limb, c.line, 11.0, true)
	ci.draw_polyline(limb, Color("333c49"), 7.0, true)
	ci.draw_polyline(limb, Color(light, 0.9), 2.0, true)
	var nock := hand_a if _p.draw > 0 else h - d * bend * 1.6
	ci.draw_polyline(PackedVector2Array([limb[0], _s(nock), limb[12]]), Color(light, 0.85), 1.6, true)
	if _p.draw > 0:
		arrow(ci, _s(nock + d * 0.80), Vector2(d.x * dir, -d.y), light, 0.85)


static func arrow(ci: Pen, tip: Vector2, d: Vector2, light: Color, length: float) -> void:
	var l := length * Look.M
	var n := d.orthogonal()
	var tail := tip - d * l
	ci.draw_line(tail, tip, Color("0a1218"), 5.0, true)
	ci.draw_line(tail, tip, Color("cfd8de"), 2.4, true)
	ci.draw_colored_polygon(PackedVector2Array([tip + d * 7.0, tip - d * 9.0 + n * 5.5, tip - d * 9.0 - n * 5.5]), light)
	for i in 3:
		var a := tail + d * (3.0 + i * 6.0)
		ci.draw_line(a, a - d * 8.0 + n * 7.0, light, 2.4, true)
		ci.draw_line(a, a - d * 8.0 - n * 7.0, light, 2.4, true)
