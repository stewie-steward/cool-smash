extends RefCounted
## Collects circles, lines and areas of one frame and hands them over as one mesh. One call instead of hundreds:
## that decides the frame rate in the browser. The functions have the names of the engine's own ones.
const SIZE := 256.0
const CIRCLE := Rect2(4, 4, 120, 120)
const GLOW := Rect2(132, 4, 120, 120)
const LINE_A := Vector2(20, 200)         ## across a line: soft edge, full, soft edge
const LINE_B := Vector2(84, 200)
const FULL := Vector2(200, 200)

static var _sheet: ImageTexture
var _p := PackedVector2Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _i := PackedInt32Array()
var host: CanvasItem                     ## where pictures go; set before drawing
var base := Transform2D.IDENTITY         ## the transform the host is drawing with


## a piece of a picture, in the order of the shapes around it
func picture(tex: Texture2D, from: Rect2, to: Rect2, move: Transform2D, col: Color) -> void:
	if host == null:
		return
	flush(host)
	host.draw_set_transform_matrix(base * move)
	host.draw_texture_rect_region(tex, to, from, col)
	host.draw_set_transform_matrix(base)


static func sheet() -> ImageTexture:
	if _sheet == null:
		var m := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		m.fill(Color(1, 1, 1, 0))
		for y in 128:
			for x in 128:
				var d := Vector2(x + 0.5 - 64.0, y + 0.5 - 64.0).length()
				m.set_pixel(x, y, Color(1, 1, 1, clampf(59.0 - d + 0.5, 0.0, 1.0)))
				var g := clampf(1.0 - d / 60.0, 0.0, 1.0)
				m.set_pixel(x + 128, y, Color(1, 1, 1, g * g * (0.6 + 0.4 * g)))
		for y in range(150, 250):
			for x in range(20, 84):
				m.set_pixel(x, y, Color(1, 1, 1, clampf(minf(x - 20 + 0.5, 84 - x - 0.5) / 1.6, 0.0, 1.0)))
			for x in range(150, 250):
				m.set_pixel(x, y, Color.WHITE)
		m.generate_mipmaps()
		_sheet = ImageTexture.create_from_image(m)
	return _sheet


func flush(ci: CanvasItem) -> void:
	if _i.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _i, _p, _c, _u, PackedInt32Array(), PackedFloat32Array(), sheet().get_rid())
	_p.clear()
	_c.clear()
	_u.clear()
	_i.clear()


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	var n := _p.size()
	_p.append(a)
	_p.append(b)
	_p.append(c)
	_p.append(d)
	_u.append(ua)
	_u.append(ub)
	_u.append(uc)
	_u.append(ud)
	for k in 4:
		_c.append(col)
	_i.append_array(PackedInt32Array([n, n + 1, n + 2, n, n + 2, n + 3]))


func _stamp(at: Vector2, rx: float, ry: float, r: Rect2, col: Color) -> void:
	var a := r.position / SIZE
	var b := r.end / SIZE
	_quad(at + Vector2(-rx, -ry), at + Vector2(rx, -ry), at + Vector2(rx, ry), at + Vector2(-rx, ry), a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), col)


func oval(at: Vector2, r: float, flat: float, col: Color) -> void:
	_stamp(at, r * 60.0 / 59.0, r * flat * 60.0 / 59.0, CIRCLE, col)


func glow(at: Vector2, r: float, col: Color) -> void:
	_stamp(at, r, r, GLOW, col)


func ring(at: Vector2, r: float, col: Color, w: float, flat := 1.0) -> void:
	draw_arc(at, r, 0.0, TAU, 24 if r < 40.0 else 40, col, w, true, flat)


func draw_arc(at: Vector2, r: float, from: float, to: float, parts: int, col: Color, w := 1.0, _soft := true, flat := 1.0) -> void:
	var ua := LINE_A / SIZE
	var ub := LINE_B / SIZE
	var h := w * 0.5 + 0.5
	var n := _p.size()
	for k in parts + 1:
		var d := Vector2.from_angle(from + (to - from) * k / parts)
		d.y *= flat
		_p.append(at + d * (r - h))
		_p.append(at + d * (r + h))
		_u.append(ua)
		_u.append(ub)
		_c.append(col)
		_c.append(col)
		if k > 0:
			var q := n + k * 2
			_i.append_array(PackedInt32Array([q - 2, q - 1, q + 1, q - 2, q + 1, q]))


func draw_circle(at: Vector2, r: float, col: Color, filled := true, w := 1.0, _soft := true) -> void:
	if filled:
		oval(at, r, 1.0, col)
	else:
		ring(at, r, col, w)


func draw_line(a: Vector2, b: Vector2, col: Color, w := 1.0, _soft := true) -> void:
	bar(a, b, w * 0.5 + 0.5, w * 0.5 + 0.5, col)


## a line whose width changes from one end to the other
func bar(a: Vector2, b: Vector2, wa: float, wb: float, col: Color) -> void:
	var n := (b - a).normalized().orthogonal()
	var ua := LINE_A / SIZE
	var ub := LINE_B / SIZE
	_quad(a + n * wa, b + n * wb, b - n * wb, a - n * wa, ua, ua, ub, ub, col)


func draw_polyline(p: PackedVector2Array, col: Color, w := 1.0, _soft := true) -> void:
	for k in range(1, p.size()):
		draw_line(p[k - 1], p[k], col, w)
		if w > 4.0 and col.a > 0.95 and k > 1:
			oval(p[k - 1], w * 0.5, 1.0, col)


func draw_rect(r: Rect2, col: Color, _filled := true) -> void:
	var u := FULL / SIZE
	_quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), u, u, u, u, col)


func draw_polygon(p: PackedVector2Array, cols: PackedColorArray) -> void:
	var t := PackedInt32Array([0, 1, 2]) if p.size() == 3 else Geometry2D.triangulate_polygon(p)
	var n := _p.size()
	var u := FULL / SIZE
	for k in p.size():
		_p.append(p[k])
		_c.append(cols[k] if cols.size() > 1 else cols[0])
		_u.append(u)
	for k in t:
		_i.append(n + k)


func draw_colored_polygon(p: PackedVector2Array, col: Color) -> void:
	draw_polygon(p, PackedColorArray([col]))
