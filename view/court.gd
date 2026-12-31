extends Node2D
## Draws the court, the fighters, the ball and the effects. Reads the stage only.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Look := preload("res://view/look.gd")
const Figure := preload("res://view/figure.gd")
const Stage := preload("res://view/stage.gd")
const Hud := preload("res://view/hud.gd")
const Pen := preload("res://view/pen.gd")
const Assets := preload("res://view/assets.gd")
const M := Look.M

var pen := Pen.new()
var stage: Stage
var hud: Hud


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(_dt: float) -> void:
	visible = stage.on
	if not visible:
		return
	var s := stage.shake
	position = Vector2(sin(stage.clock * 91.0), sin(stage.clock * 117.0)) * 9.0 * s * s
	queue_redraw()


func _draw() -> void:
	if stage.g == null:
		return
	var g := stage.g
	draw_texture_rect(Assets.COURTS[g.mode], Rect2(-20, -20, 1960, 1120), false, Assets.COURT_TINTS[g.mode])
	hud.score(self, stage.m)
	_ground(g)
	if stage.land_ok and g.over == 0 and g.live != 0:
		_landing(g)
	var people := 1 if g.solo else 2
	for i in people:                         # soft shadows
		var f := stage.feet[i]
		_oval(Look.at(f.x, 0.0) + Vector2(0, 5), 62.0 / (1.0 + f.y * 0.5), Color(0, 0, 0, 0.45))
	_oval(Look.at(stage.ball.x, 0.0) + Vector2(0, 5), 50.0 / (1.0 + stage.ball.y * 0.25), Color(0, 0, 0, 0.35))
	pen.host = self
	for i in people:
		stage.figs[i].draw(pen)
	if g.mode == Sim.ARCHER:
		for i in people:
			_quiver(g, i)
		_shots(g)
		_aim(g)
	_net()
	_ball(g)
	_effects()
	if stage.ball.y > 6.55:
		_above()
	if stage.debug:
		_circles(g)
	pen.flush(self)


func _oval(at: Vector2, r: float, c: Color) -> void:
	pen.oval(at, r, 0.22, c)


func _ground(g: Sim) -> void:
	var f := Look.FLOOR
	pen.draw_rect(Rect2(-20, f, 1960, 140), Color("071318"))
	pen.draw_rect(Rect2(-20, f, 1960, 30), Color("10252c"))
	for i in range(1, 12):
		if i != 6:
			var x := Look.LEFT + i * M
			pen.draw_line(Vector2(x, f), Vector2(x + (x - 960.0) * 0.10, f + 30), Color(Look.LINE, 0.12), 2.0)
	var l: Color = Look.side_colors(0).light
	var r: Color = Look.side_colors(1).light
	for k: Array in [[8.0, 0.18], [3.0, 0.9]]:
		pen.draw_line(Vector2(Look.LEFT, f), Vector2(960, f), Color(l, k[1]), k[0])
		pen.draw_line(Vector2(960, f), Vector2(1860, f), Color(r, k[1]), k[0])
	# the walls give the ball back
	for s in 2:
		var x := Look.LEFT if s == 0 else 1860.0
		var c := l if s == 0 else r
		var d := -1.0 if s == 0 else 1.0
		pen.draw_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + d * 60, 0), Vector2(x + d * 60, f), Vector2(x, f)]), PackedColorArray([Color(c, 0.02), Color(c, 0.0), Color(c, 0.0), Color(c, 0.22)]))
		pen.draw_line(Vector2(x, 0), Vector2(x, f), Color(c, 0.35), 2.0)
	if g.touches > 0 and g.mode != Sim.ARCHER and g.over == 0:       # touches used on this side
		var cx := Look.at(3.0 if g.side == 0 else 9.0, 0).x
		for i in 3:
			var c := l if g.side == 0 else r
			var p := Vector2(cx + (i - 1) * 40.0, f + 15)
			pen.draw_circle(p, 9.0, Color(Look.BG2, 0.8), true, -1.0, true)
			if i < g.touches:
				pen.draw_circle(p, 7.0, Look.GOLD if g.touches == 3 else c, true, -1.0, true)
			else:
				pen.draw_circle(p, 8.0, Color(c, 0.5), false, 2.0, true)


func _net() -> void:
	var top := Look.at(Sim.NET, Sim.NET_TOP)
	var low := Look.at(Sim.NET, 0.0)
	var w := Sim.NET_R * M
	pen.draw_rect(Rect2(top.x - w, top.y, w * 2, low.y - top.y), Color("0b1b21"))
	pen.draw_rect(Rect2(top.x - w + 3, top.y + 6, w * 2 - 6, low.y - top.y - 6), Color(Look.ACCENT, 0.10))
	for i in 12:
		var y := top.y + 26 + i * 29.0
		pen.draw_line(Vector2(top.x - w + 2, y), Vector2(top.x + w - 2, y + 9), Color(Look.LINE, 0.35), 2.0, true)
	pen.draw_line(top + Vector2(-w, 0), low + Vector2(-w, 0), Color(Look.LINE, 0.7), 2.0)
	pen.draw_line(top + Vector2(w, 0), low + Vector2(w, 0), Color(Look.LINE, 0.7), 2.0)
	pen.draw_circle(top, w + 8, Color(Look.ACCENT, 0.18), true, -1.0, true)
	pen.draw_circle(top, w, Look.TEXT, true, -1.0, true)


func _landing(g: Sim) -> void:
	var c: Color = Look.side_colors(0 if stage.land_x < Sim.NET else 1).light
	var left := clampf((stage.land_t - g.t) / 120.0, 0.0, 1.5)
	var p := Look.at(stage.land_x, 0.0) + Vector2(0, 4)
	pen.oval(p, 40.0, 0.24, Color(c, 0.22))
	pen.ring(p, 40.0, Color(c, 0.95), 5.0, 0.24)
	pen.ring(p, 40.0 + left * 70.0, Color(c, 0.55 * (1.0 - left / 1.6)), 4.0, 0.24)
	pen.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(-11, -26), p + Vector2(11, -26)]), Color(c, 0.9))


func _ball(g: Sim) -> void:
	var c := Look.heat_color(g.crossings)
	var hot := clampf(g.crossings / 14.0, 0.0, 1.0)
	var r := Sim.BALL_R * M
	var p := Look.at(stage.ball.x, stage.ball.y)
	var gold := stage.quick > 0.0
	for t: Array in stage.trail:
		var k: float = 1.0 - t[1] / 0.16
		var q: Vector2 = t[0]
		pen.draw_circle(Look.at(q.x, q.y), r * (0.35 + 0.55 * k), Color(Look.GOLD if gold else c, (0.20 if gold else 0.10) * k), true, -1.0, true)
	var gl := r * (2.3 + hot * 0.9)
	pen.glow(p, gl, Color(c, 0.65 + 0.25 * hot))
	pen.draw_circle(p, r, Color(0.02, 0.09, 0.12), true, -1.0, true)
	pen.draw_circle(p, r - 4, Color(c, 0.75), true, -1.0, true)
	pen.draw_circle(p, r * 0.70, Color(c.lerp(Color.WHITE, 0.45), 0.9), true, -1.0, true)
	pen.draw_circle(p + Vector2(-r * 0.20, -r * 0.24), r * 0.36, Color(1, 1, 1, 0.85), true, -1.0, true)
	pen.draw_circle(p, r - 2, Color(1, 1, 1, 0.9), false, 3.0, true)
	for i in g.stick.size():
		var d := Vector2(g.stick[i].x, -g.stick[i].y)
		Figure.arrow(pen, p + d * r * 0.25, d, Color(0.97, 0.98, 1.0), 0.78)
	if g.live == 0 and g.over == 0:          # the ball waits for the serve
		var k := 1.0 if g.solo else 1.0 - float(g.t) / Sim.SERVE_CLOCK
		var col: Color = Look.side_colors(g.server).light
		if k < 0.35:
			col = Look.DANGER if fmod(stage.clock, 0.3) < 0.15 else Look.TEXT
		pen.draw_arc(p, r + 16, -PI / 2, -PI / 2 + TAU * k, 48, col, 5.0, true)
		pen.flush(self)
		var fs := 32 if stage.phone() else 28
		Look.text(self, p + Vector2(0, -r - 34), "SERVE", fs, col, 1)
		if stage.replay == null and not stage.is_bot(g.server) and not stage.served[g.server][g.mode]:
			var up := -r - 74 if p.y - r - 74 > 360 else r + 60      # not behind the card of the round
			Look.text(self, p + Vector2(0, up), stage.dev.serve_tip(g.server, g.mode), fs, Look.TEXT, 1)


func _above() -> void:
	var x := clampf(Look.at(stage.ball.x, 0).x, 40, 1880)
	var c := Look.heat_color(stage.g.crossings)
	pen.draw_colored_polygon(PackedVector2Array([Vector2(x, 128), Vector2(x - 24, 162), Vector2(x + 24, 162)]), c)
	pen.draw_polyline(PackedVector2Array([Vector2(x, 128), Vector2(x - 24, 162), Vector2(x + 24, 162), Vector2(x, 128)]), Look.BG2, 3.0, true)
	pen.flush(self)
	Look.text(self, Vector2(x, 194), "%.1f m" % (stage.ball.y - 6.4), 24, Look.TEXT, 1)


## arrows left, over the head: full, empty, and the one that is being fetched
func _quiver(g: Sim, i: int) -> void:
	var q := g.p[i]
	var c: Color = Look.side_colors(i).light
	var p := Look.at(stage.feet[i].x, stage.feet[i].y + 2.22)
	Look.panel(pen, Rect2(p.x - 52, p.y - 26, 104, 52), Color(Look.BG2, 0.72), Color(c, 0.55), 1.5, 8.0)
	for k in Sim.QUIVER:
		var a := p + Vector2((k - 1) * 30.0, 0)
		if k < q.arrows:
			var ready := q.reload <= 0 or k < q.arrows - 1
			var col := c if ready else Color(c, 0.45)
			pen.draw_line(a + Vector2(0, 17), a + Vector2(0, -10), Color(Look.TEXT, 1.0 if ready else 0.4), 4.0, true)
			pen.draw_colored_polygon(PackedVector2Array([a + Vector2(0, -20), a + Vector2(-8, -7), a + Vector2(8, -7)]), col)
			pen.draw_line(a + Vector2(0, 11), a + Vector2(-7, 18), col, 3.0, true)
			pen.draw_line(a + Vector2(0, 11), a + Vector2(7, 18), col, 3.0, true)
		else:
			pen.draw_line(a + Vector2(-7, 0), a + Vector2(7, 0), Color(Look.MUTED, 0.6), 3.0, true)
	if q.draw > 0:                           # how far the bow is drawn
		var full := Sim.DRAW_FULL * g.f[i].draw
		var w := clampf(q.draw / full, 0.0, 1.0)
		pen.draw_rect(Rect2(p.x - 50, p.y + 30, 100, 8), Color(Look.BG2, 0.8))
		pen.draw_rect(Rect2(p.x - 50, p.y + 30, 100 * w, 8), Look.GOLD if w >= 1.0 else c)


func _shots(g: Sim) -> void:
	for s in g.shots:
		var back := Sim.DT * (1.0 - stage.alpha)
		var v := Vector2(s.vx, -s.vy).normalized()
		var p := Look.at(s.x - s.vx * back, s.y - s.vy * back)
		var c: Color = Look.side_colors(s.who).light
		pen.draw_line(p - v * 190.0, p - v * 60.0, Color(c, 0.16), 6.0, true)
		pen.draw_line(p - v * 120.0, p, Color(c, 0.4), 4.0, true)
		Figure.arrow(pen, p, v, c, 0.85)


## for people only: the direction of the bow and the place where arrow and ball would meet
func _aim(g: Sim) -> void:
	for i in 2:
		var q := g.p[i]
		if stage.is_bot(i) or q.draw <= 0 or stage.replay != null or g.over != 0:
			continue
		var o := stage.orders[i]
		var c: Color = Look.side_colors(i).light
		var a := Look.at(stage.feet[i].x + (-1 if i == 1 else 1) * Sim.BOW_X, stage.feet[i].y + Sim.BOW_Y)
		var d := Vector2(o.ax, -o.ay)
		for k in range(4, 18):
			pen.draw_circle(a + d * k * 34.0, 4.0, Color(c, 0.85 - k * 0.045), true, -1.0, true)
		if stage.dev.snapped[i]:
			var p := Look.at(stage.dev.meet[i].x, stage.dev.meet[i].y)
			pen.draw_circle(p, 26.0, Look.GOLD, false, 3.0, true)
			for k in 4:
				var e := Vector2.from_angle(k * PI / 2)
				pen.draw_line(p + e * 20, p + e * 36, Look.GOLD, 3.0, true)


func _effects() -> void:
	for e: Array in stage.fx:
		var k: float = e[2] / e[3]
		var at: Vector2 = e[1]
		var c: Color = e[4]
		match int(e[0]):
			0:
				var r: float = (30.0 + 90.0 * sqrt(k)) * float(e[5])
				pen.draw_circle(Look.at(at.x, at.y), r, Color(c, 0.9 * (1.0 - k)), false, 7.0 * (1.0 - k) + 1.0, true)
			1:
				var v: Vector2 = e[6]
				var p := at + v * float(e[2]) + Vector2(0, -4.0 * float(e[2]) * float(e[2]))
				var a := Look.at(p.x, maxf(0.02, p.y))
				pen.draw_line(a, a - Vector2(v.x, -v.y) * 5.0 * float(e[5]), Color(c, 1.0 - k), 4.0 * (1.0 - k) + 1.0, true)
			2:
				var a := Look.at(at.x, at.y)
				pen.draw_line(a - Vector2(0, 40 + 90 * k), a + Vector2(0, 40 + 90 * k), Color(c, 0.9 * (1.0 - k)), 8.0, true)


## the true sizes of the rules
func _circles(g: Sim) -> void:
	for i in 2:
		var f := stage.feet[i]
		pen.draw_circle(Look.at(f.x, f.y + Sim.UPPER_Y), Sim.UPPER_R * M, Color(1, 1, 1, 0.8), false, 2.0, true)
		pen.draw_circle(Look.at(f.x, f.y + Sim.LOWER_Y), Sim.LOWER_R * M, Color(1, 1, 1, 0.5), false, 2.0, true)
		if g.mode == Sim.KATANA:
			var s := -1 if i == 1 else 1
			var p := Look.at(f.x + s * Sim.SW_PIVOT_X, f.y + Sim.SW_PIVOT_Y)
			pen.draw_circle(p, Sim.SW_REACH * g.f[i].reach * M, Color(Look.GOLD, 0.5), false, 2.0, true)
	pen.draw_circle(Look.at(stage.ball.x, stage.ball.y), Sim.BALL_R * M, Color(1, 0.4, 1, 0.9), false, 2.0, true)
