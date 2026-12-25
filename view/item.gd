extends Control
## One line of a menu: a button, a choice or a slider. Works with keys, gamepad and mouse.
const Look := preload("res://view/look.gd")
signal pressed
signal changed
enum { BUTTON, CHOICE, SLIDER }

var kind := BUTTON
var text := ""
var hint := ""
var hints: Array = []                    ## one per choice
var values: Array = []
var index := 0
var value := 0.0
var lo := 0.0
var hi := 1.0
var step := 0.1
var digits := 2
var percent := false
var role := Look.ACCENT
var dead := false                        ## shown, but cannot be used
var sound: Callable
var _drag := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(640, 66)
	size = custom_minimum_size


func _ready() -> void:
	mouse_entered.connect(func() -> void: if not dead: grab_focus())
	focus_entered.connect(func() -> void:
		queue_redraw()
		if sound.is_valid():
			sound.call("move"))
	focus_exited.connect(queue_redraw)


func tip() -> String:
	return hints[index] if index < hints.size() else hint


func _go(d: int) -> void:
	if kind == CHOICE:
		index = posmod(index + d, values.size())
	elif kind == SLIDER:
		value = clampf(snappedf(value + d * step, step), lo, hi)
	else:
		return
	if sound.is_valid():
		sound.call("move")
	queue_redraw()
	changed.emit()


func _press() -> void:
	if kind == BUTTON:
		if sound.is_valid():
			sound.call("pick")
		pressed.emit()
	elif kind == CHOICE:
		_go(1)


func _gui_input(e: InputEvent) -> void:
	if dead:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and kind == SLIDER:
			var b := _bar()                  # the name and the number do not react, only the bar
			if e.position.x > b.position.x - 18 and e.position.x < b.end.x + 18:
				_drag = true
				_slide(e.position.x)
		elif e.pressed and kind == CHOICE:
			_go(-1 if e.position.x > size.x * 0.45 and e.position.x < size.x * 0.62 else 1)
		elif e.pressed and kind == BUTTON:
			_press()
		if not e.pressed:
			_drag = false
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_slide(e.position.x)
	elif e.is_action_pressed("ui_accept"):
		_press()
		accept_event()
	elif kind != BUTTON and e.is_action_pressed("ui_left", true):
		_go(-1)
		accept_event()
	elif kind != BUTTON and e.is_action_pressed("ui_right", true):
		_go(1)
		accept_event()


func _bar() -> Rect2:
	return Rect2(size.x * 0.58, size.y * 0.5 - 5, size.x * 0.26, 10)


func _slide(x: float) -> void:
	var b := _bar()
	var n := clampf(snappedf(lo + (hi - lo) * (x - b.position.x) / b.size.x, step), lo, hi)
	if n != value:
		value = n
		queue_redraw()
		changed.emit()


func shown() -> String:
	return "%d%%" % roundi(value * 100.0) if percent else String.num(value, digits).pad_decimals(digits)


func _draw() -> void:
	var on := has_focus() and not dead
	var r := Rect2(Vector2.ZERO, size)
	if on:
		Look.panel(self, r.grow(4), Color(role, 0.16), Color(role, 0.25), 6.0, 16.0)
	Look.panel(self, r, Color(Look.PANEL, 0.95 if on else 0.72), role if on else Color(Look.LINE, 0.30), 3.0 if on else 1.5)
	var col := Look.TEXT if on else Color(Look.TEXT, 0.82)
	if dead:
		col = Color(Look.MUTED, 0.45)
	var base := size.y * 0.5 + 10.0
	if kind == BUTTON:
		Look.text(self, Vector2(28, base), text, 28, col, 0, false)
		if on:
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 40, base - 20), Vector2(size.x - 24, base - 10), Vector2(size.x - 40, base)]), role)
		return
	Look.text(self, Vector2(28, base - 2), text, 22, Look.MUTED if not dead else col, 0, false)
	if kind == CHOICE:
		var mid := size.x * 0.76
		Look.text(self, Vector2(mid, base), str(values[index]), 26, col, 1, false)
		var c := role if on else Color(Look.MUTED, 0.5)
		if dead:
			c = Color(Look.MUTED, 0.2)
		var a := size.x * 0.54
		var b := size.x - 22.0
		draw_colored_polygon(PackedVector2Array([Vector2(a + 12, base - 19), Vector2(a, base - 9), Vector2(a + 12, base + 1)]), c)
		draw_colored_polygon(PackedVector2Array([Vector2(b - 12, base - 19), Vector2(b, base - 9), Vector2(b - 12, base + 1)]), c)
	else:
		var b := _bar()
		draw_rect(b, Color(Look.BG2, 0.9))
		var w := b.size.x * (value - lo) / (hi - lo)
		draw_rect(Rect2(b.position, Vector2(w, b.size.y)), role if on else Look.LINE.darkened(0.3))
		draw_circle(b.position + Vector2(w, 5), 11.0, col, true, -1.0, true)
		Look.text(self, Vector2(size.x - 22, base), shown(), 26, col, 2, false)
