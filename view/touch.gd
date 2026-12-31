extends Control
## On-screen controls for phones and tablets, drawn over the court.
## Left half of the screen: a floating stick that appears where the thumb lands (run, and the direction of a cut).
## Right half: a JUMP button, and in Katana and Archer everything else on that side is the action button
## (CUT, or BOW: hold to draw, drag to aim, let go to shoot). Top right: pause.
## The rules never see touches: Devices turns this into the same orders as keys and gamepads.
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const R_STICK := 150.0                   ## how far the thumb moves the stick (screen units, the court is 1920 x 1080)
const R_AIM := 130.0                     ## how far the bow aim is dragged
const REST_STICK := Vector2(270, 850)    ## where the faint rings wait
const JUMP_AT := Vector2(1500, 900)
const JUMP_R := 100.0
const ACT_AT := Vector2(1745, 800)
const ACT_R := 112.0
const PAUSE_AT := Vector2(1862, 58)
const PAUSE_R := 46.0

var stage                                ## the Stage
var app                                  ## the App
var visible_now := false
var enabled := false                     ## the first touch turns it on, a key or a gamepad button off
var log := false                         ## ?touchlog: the browser test reads what the fingers ordered, without forcing the controls on
var forced := false                      ## ?touch in the address or --touch: stays on
var axis := Vector2.ZERO                 ## stick, -1 to 1, y up
var jump := false
var act := false
var act_vec := Vector2.ZERO              ## the drag on the action button, -1 to 1, y up
const NONE := 1 << 40                   ## no finger: iOS ids can wrap to negative numbers, but stay within 32 bits
var _stick_i := NONE
var _stick_o := Vector2.ZERO
var _stick_p := Vector2.ZERO
var _jump_i := NONE
var _act_i := NONE
var _act_o := Vector2.ZERO
var _act_p := Vector2.ZERO
var _pause_i := NONE


func _ready() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## touches count while a match is on and nothing else is open
func live() -> bool:
	return enabled and app.page == "" and stage.on and stage.humans > 0 and stage.replay == null and not stage.paused


func _input(e: InputEvent) -> void:
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not forced:
		enabled = false
		_release_all()
	elif e is InputEventScreenTouch:
		if e.pressed:
			enabled = true
			if live():
				_down(e.index, e.position)
		else:
			_up(e.index)
	elif e is InputEventScreenDrag and live():
		_move(e.index, e.position)


func _process(_dt: float) -> void:
	if not live():
		if _stick_i != NONE or _jump_i != NONE or _act_i != NONE or _pause_i != NONE:
			_release_all()
		if visible_now:
			visible_now = false
			queue_redraw()
		return
	visible_now = true
	queue_redraw()


func _down(i: int, p: Vector2) -> void:
	if p.distance_to(PAUSE_AT) < PAUSE_R * 1.5:
		_pause_i = i
		app.pause()
		return
	var arts: bool = stage.g.mode != Sim.CLASSIC
	if p.x >= 960.0:
		if p.distance_to(JUMP_AT) < JUMP_R * 1.5 or not arts:
			if _jump_i == NONE:
				_jump_i = i
		elif _act_i == NONE:
			_act_i = i
			_act_o = p
			_act_p = p
	elif _stick_i == NONE:
		_stick_i = i
		_stick_o = p
		_stick_p = p
	_refresh()


func _move(i: int, p: Vector2) -> void:
	if i == _stick_i:
		_stick_p = p
		var d := p - _stick_o
		if d.length() > R_STICK:                 # the stick follows a thumb that runs far
			_stick_o = p - d.normalized() * R_STICK
	elif i == _act_i:
		_act_p = p
	_refresh()


func _up(i: int) -> void:
	if i == _stick_i:
		_stick_i = NONE
	if i == _jump_i:
		_jump_i = NONE
	if i == _act_i:
		_act_i = NONE
	if i == _pause_i:
		_pause_i = NONE
	_refresh()


func _release_all() -> void:
	_stick_i = NONE
	_jump_i = NONE
	_act_i = NONE
	_pause_i = NONE
	_refresh()


func _refresh() -> void:
	axis = Vector2.ZERO
	if _stick_i != NONE:
		var d := ((_stick_p - _stick_o) / R_STICK).limit_length(1.0)
		axis = Vector2(d.x, -d.y)
	jump = _jump_i != NONE
	act = _act_i != NONE
	act_vec = Vector2.ZERO
	if act:
		var d := ((_act_p - _act_o) / R_AIM).limit_length(1.0)
		act_vec = Vector2(d.x, -d.y)


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if not visible_now:
		return
	var arts: bool = stage.g.mode != Sim.CLASSIC
	var c := Look.ACCENT
	var base := Color(Look.BG2, 0.35)
	var big: bool = stage.phone()
	# stick
	var o := _stick_o if _stick_i != NONE else REST_STICK
	var k := o + (_stick_p - _stick_o).limit_length(R_STICK) if _stick_i != NONE else REST_STICK
	draw_circle(o, R_STICK, base, true, -1.0, true)
	draw_arc(o, R_STICK, 0.0, TAU, 64, Color(c, 0.55 if _stick_i != NONE else 0.28), 4.0, true)
	draw_circle(k, 58.0, Color(c, 0.55 if _stick_i != NONE else 0.22), true, -1.0, true)
	draw_arc(k, 58.0, 0.0, TAU, 40, Color(Look.TEXT, 0.5), 3.0, true)
	if _stick_i == NONE:
		Look.text(self, REST_STICK + Vector2(0, -R_STICK - 14), "RUN", 30 if big else 26, Color(Look.TEXT, 0.6), 1, false)
	# jump
	var jc := Look.OK
	draw_circle(JUMP_AT, JUMP_R, Color(base, 0.45 if jump else 0.35), true, -1.0, true)
	draw_arc(JUMP_AT, JUMP_R, 0.0, TAU, 56, Color(jc, 0.85 if jump else 0.5), 4.0, true)
	var u := JUMP_AT + Vector2(0, 8)
	draw_polyline(PackedVector2Array([u + Vector2(-30, 16), u + Vector2(0, -18), u + Vector2(30, 16)]), Color(jc, 0.8), 8.0, true)
	Look.text(self, JUMP_AT + Vector2(0, JUMP_R + 34), "JUMP", 30 if big else 24, Color(Look.TEXT, 0.6), 1, false)
	# action
	if arts:
		var ac := Look.GOLD
		var name_ := "CUT" if stage.g.mode == Sim.KATANA else "BOW"
		var at := _act_o if _act_i != NONE else ACT_AT
		draw_circle(at, ACT_R, Color(base, 0.45 if act else 0.35), true, -1.0, true)
		draw_arc(at, ACT_R, 0.0, TAU, 56, Color(ac, 0.85 if act else 0.5), 4.0, true)
		if _act_i != NONE and stage.g.mode == Sim.ARCHER:
			var kk := at + (_act_p - _act_o).limit_length(R_AIM)
			draw_line(at, kk, Color(ac, 0.7), 6.0, true)
			draw_circle(kk, 34.0, Color(ac, 0.75), true, -1.0, true)
		else:
			Look.text(self, at + Vector2(0, 10), name_, 34, Color(ac, 0.9 if act else 0.65), 1, false)
		if _act_i == NONE and stage.g.mode == Sim.ARCHER:
			Look.text(self, at + Vector2(0, ACT_R + 34), "HOLD, DRAG TO AIM", 30 if big else 22, Color(Look.TEXT, 0.6), 1, false)
	# pause
	draw_circle(PAUSE_AT, PAUSE_R, Color(Look.BG2, 0.5), true, -1.0, true)
	draw_arc(PAUSE_AT, PAUSE_R, 0.0, TAU, 40, Color(Look.TEXT, 0.55), 3.0, true)
	if stage.link != null:                       # nothing pauses over the network: a cross to leave
		draw_line(PAUSE_AT + Vector2(-14, -14), PAUSE_AT + Vector2(14, 14), Color(Look.TEXT, 0.8), 7.0, true)
		draw_line(PAUSE_AT + Vector2(-14, 14), PAUSE_AT + Vector2(14, -14), Color(Look.TEXT, 0.8), 7.0, true)
		return
	draw_rect(Rect2(PAUSE_AT + Vector2(-13, -16), Vector2(9, 32)), Color(Look.TEXT, 0.8))
	draw_rect(Rect2(PAUSE_AT + Vector2(4, -16), Vector2(9, 32)), Color(Look.TEXT, 0.8))
