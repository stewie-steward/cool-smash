extends RefCounted
## The pictures of the game in one list: the loaded files, and everything that is drawn in code.
## The court and the menu take their files from here, the asset sheet shows the list.
const MENU: Texture2D = preload("res://assets/menu.webp")
const COURT: Texture2D = preload("res://assets/court.webp")
## one court for each art (classic, katana, archer), each with its own dimming so that fighters and ball stand out
const COURTS: Array[Texture2D] = [preload("res://assets/court-classic.webp"), COURT, preload("res://assets/court-archer.webp")]
const COURT_TINTS: Array[Color] = [Color(0.56, 0.54, 0.60), Color(0.62, 0.68, 0.72), Color(0.46, 0.52, 0.58)]
const M := 150.0
const FIGHTERS := ["renji", "iwao"]
const ARTS := ["CLASSIC", "KATANA", "ARCHER"]

var _court: Object
var _stage: Object
var _touch: Object
var _made: Array = []


func _sim(art: int, fighter: String) -> Object:
	var Match := load("res://rules/match.gd")
	var s: Object = Match.Setup.new()
	s.arts.assign([art])
	s.fighters.assign([fighter, fighter])
	var m: Object = Match.new(s, 0)
	_made.append(m)
	return m.g


func ground(ci: CanvasItem, r: Rect2) -> void:
	var k := Vector2(COURT.get_size()) / Vector2(1960, 1120)
	ci.draw_texture_rect_region(COURT, r, Rect2(Vector2(200, 300) * k, r.size * k), Color(0.62, 0.68, 0.72))


## draws with the court's own code, moved so that `from` of the court lands on `at`
func _moved(ci: CanvasItem, at: Vector2, from: Vector2, what: Callable) -> void:
	ci.draw_set_transform(at - from)
	_court.pen.host = ci
	_court.pen.base = Transform2D(0.0, at - from)
	what.call()
	_court.pen.flush(ci)
	_court.pen.base = Transform2D.IDENTITY
	ci.draw_set_transform(Vector2.ZERO)


func entries() -> Array:
	var Look := load("res://view/look.gd")
	var Sim := load("res://rules/sim.gd")
	var Figure := load("res://view/figure.gd")
	_court = load("res://view/court.gd").new()
	_stage = load("res://view/stage.gd").new()
	_touch = load("res://view/touch.gd").new()
	_court.stage = _stage
	var out: Array = []
	for art in 3:
		for side in 2:
			for id: String in FIGHTERS:
				var g := _sim(art, id)
				var fig: Object = Figure.new(side, id)
				var state := {"t": -1.0}
				out.append({"group": "FIGHTERS, " + ARTS[art], "name": "%s %s" % [id.to_upper(), "left" if side == 0 else "right"], "size": Vector2(230, 320),
					"draw": func(ci: CanvasItem, at: Vector2, t: float) -> void:
						var p: Object = g.p[side]
						p.vx = 3.0 * (1.0 if side == 0 else -1.0) if fmod(t, 4.0) < 2.0 else 0.0
						if art == Sim.ARCHER:
							p.draw = 40 if fmod(t, 4.0) >= 2.0 else 0
						var dt := 0.016 if state.t < 0.0 else clampf(t - state.t, 0.0, 0.05)
						state.t = t
						fig.update(g, 6.0, 0.0, Vector2(6.0 + fig.dir * 1.5, 2.4), dt)
						_moved(ci, at, Look.at(6.0, 0.0), func() -> void: fig.draw(_court.pen))})
	var ball := func(crossings: int, stuck: int) -> Callable:
		var g := _sim(2, "renji")
		g.live = 1
		g.crossings = crossings
		for i in stuck:
			g.stick.append(Vector2.from_angle(0.6 + i * 2.1))
		return func(ci: CanvasItem, at: Vector2, _t: float) -> void:
			_stage.g = g
			_stage.ball = Vector2(6.0, 3.0)
			_stage.trail.clear()
			_stage.quick = 0.0
			_moved(ci, at + Vector2(0, -90), Look.at(6.0, 3.0), func() -> void: _court._ball(g))
	out.append({"group": "BALL AND ARROWS", "name": "ball, cold", "size": Vector2(180, 180), "draw": ball.call(0, 0)})
	out.append({"group": "BALL AND ARROWS", "name": "ball, hot", "size": Vector2(180, 180), "draw": ball.call(12, 0)})
	out.append({"group": "BALL AND ARROWS", "name": "ball with arrows", "size": Vector2(180, 180), "draw": ball.call(4, 2)})
	out.append({"group": "BALL AND ARROWS", "name": "arrow", "size": Vector2(160, 80), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
		_moved(ci, at, Vector2.ZERO, func() -> void: Figure.arrow(_court.pen, Vector2(60, -40), Vector2.RIGHT, Look.side_colors(0).light, 1.0))})
	out.append({"group": "BALL AND ARROWS", "name": "arrows left", "size": Vector2(160, 110), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
		var g := _sim(2, "renji")
		g.p[0].arrows = 2
		_stage.feet[0] = Vector2(6.0, 0.0)
		_moved(ci, at + Vector2(0, -50), Look.at(6.0, 2.22), func() -> void: _court._quiver(g, 0))})
	out.append({"group": "COURT", "name": "net", "size": Vector2(100, 400), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
		_moved(ci, at, Look.at(6.0, 0.0), func() -> void: _court._net())})
	out.append({"group": "COURT", "name": "landing mark", "size": Vector2(240, 100), "draw": func(ci: CanvasItem, at: Vector2, t: float) -> void:
		var g := _sim(0, "renji")
		_stage.land_x = 3.0
		_stage.land_t = g.t + int((1.0 - fmod(t, 1.0)) * 150.0)
		_moved(ci, at + Vector2(0, -20), Look.at(3.0, 0.0), func() -> void: _court._landing(g))})
	for k: Array in [["menu picture (a third)", MENU], ["court, Classic (a third)", COURTS[0]], ["court, Katana (a third)", COURT], ["court, Archer (a third)", COURTS[2]]]:
		var tex: Texture2D = k[1]
		out.append({"group": "PICTURES", "name": k[0], "size": Vector2(tex.get_size()) / 3.0, "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
			var s := Vector2(tex.get_size()) / 3.0
			ci.draw_texture_rect(tex, Rect2(at - Vector2(s.x * 0.5, s.y), s), false)})
	for k: Array in [["jump", 100.0, "OK"], ["cut / bow", 112.0, "GOLD"], ["pause", 46.0, "TEXT"], ["stick", 150.0, "ACCENT"]]:
		var r: float = k[1]
		var col: Color = {"OK": Look.OK, "GOLD": Look.GOLD, "TEXT": Look.TEXT, "ACCENT": Look.ACCENT}[k[2]]
		var word: String = k[0]
		out.append({"group": "TOUCH CONTROLS", "name": word, "size": Vector2(r * 2 + 10, r * 2 + 10), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
			var c := at + Vector2(0, -r - 5)
			ci.draw_circle(c, r, Color(Look.BG2, 0.45), true, -1.0, true)
			ci.draw_arc(c, r, 0.0, TAU, 56, Color(col, 0.7), 4.0, true)
			Look.text(ci, c + Vector2(0, 10), word.to_upper(), 26, col, 1, false)})
	return out


func free_all() -> void:
	for n: Object in [_court, _stage, _touch]:
		if n != null:
			n.free()
