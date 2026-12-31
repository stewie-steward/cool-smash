extends RefCounted
## Turns keys, mouse and gamepads into orders for the rules, 120 times a second.
const Sim := preload("res://rules/sim.gd")
const Bot := preload("res://rules/bot.gd")
const Look := preload("res://view/look.gd")
const EARLY := 10                        ## a cut pressed up to 10 steps too early still counts

var humans := 1
var seat := 0                            ## which side the only player at this screen has
var raw := false                         ## over the network: the rules remember a cut that was pressed too early
var help := 1.0                          ## aim help: 1 = 22 degrees with keys, 8 with stick and mouse
var right_ctrl := false
var web := OS.has_feature("web")
var mouse := Vector2.ZERO                ## in metres
var mouse_aims := false
var _was: Array[bool] = [false, false]
var _pend: Array[int] = [0, 0]
var _block_up: Array[bool] = [false, false]
var aim: Array[Vector2] = [Vector2(0.6, 0.8), Vector2(-0.6, 0.8)]
var _drawing: Array[bool] = [false, false]
var snapped: Array[bool] = [false, false]      ## the aim help holds the meeting point
var meet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var touch                                ## the on-screen controls (view/touch.gd), null in tests
var _line := ""
var test_pad := -1                       ## a pad that only exists in the tests


func reset() -> void:
	_pend = [0, 0]
	_drawing = [false, false]


func note_event(e: InputEvent) -> void:
	if e is InputEventKey and e.keycode == KEY_CTRL and e.location == KEY_LOCATION_RIGHT:
		right_ctrl = e.pressed


## which gamepad belongs to this player? One pad and two people: the pad is player 2
func pad_of(slot: int) -> int:
	var pads := Input.get_connected_joypads()
	if test_pad >= 0:
		pads = [test_pad]
	if pads.is_empty():
		return -1
	if humans == 1:
		return pads[0] if slot == seat else -1
	if pads.size() == 1:
		return pads[0] if slot == 1 else -1
	return pads[slot]


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func order(slot: int, g: Sim) -> Sim.Order:
	var o := Sim.Order.new()
	var one := slot == 0 or humans == 1
	var two := slot == 1 or humans == 1
	var left := one and _key(KEY_A) or two and _key(KEY_LEFT)
	var right := one and _key(KEY_D) or two and _key(KEY_RIGHT)
	var up := one and _key(KEY_W) or two and _key(KEY_UP)
	var down := one and _key(KEY_S) or two and _key(KEY_DOWN)
	var act := one and _key(KEY_SPACE) or two and (_key(KEY_ENTER) or _key(KEY_KP_ENTER) or _key(KEY_KP_0) or (right_ctrl and not web))
	var stick := Vector2.ZERO
	var keys := Vector2(int(right) - int(left), int(up) - int(down))
	var pad := pad_of(slot)
	if pad >= 0:
		var l := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), -Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var r := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		stick = r if r.length() > 0.4 else (l if l.length() > 0.4 else Vector2.ZERO)
		left = left or l.x < -0.4 or Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_LEFT)
		right = right or l.x > 0.4 or Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_RIGHT)
		up = up or Input.is_joy_button_pressed(pad, JOY_BUTTON_A)
		down = down or l.y < -0.5 or Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_DOWN)
		act = act or Input.is_joy_button_pressed(pad, JOY_BUTTON_X) or Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	var tc: bool = touch != null and touch.live() and slot == seat
	var tup := false
	var touch_aim := false
	if tc:                                   # the screen: same orders as a gamepad, jump has its own button
		var l: Vector2 = touch.axis
		left = left or l.x < -0.35
		right = right or l.x > 0.35
		down = down or l.y < -0.6
		tup = touch.jump
		act = act or touch.act
		if g.mode == Sim.ARCHER and touch.act_vec.length() > 0.4:
			stick = touch.act_vec
			touch_aim = true
	# a finger also moves the mouse in the engine: it must not cut or aim
	var by_mouse: bool = humans == 1 and slot == seat and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not (touch != null and touch.enabled)
	if tc:
		mouse_aims = false
	act = act or by_mouse
	o.mx = int(right) - int(left)
	o.down = down
	var q := g.p[slot]
	if g.mode == Sim.ARCHER:
		o.act = act
		_aim(slot, g, o, keys, stick, by_mouse, touch_aim)
		if q.draw > 0 and up:                # up means "aim up" while drawing, not "jump" right after the shot
			_block_up[slot] = true
	elif g.mode == Sim.KATANA and raw:
		o.act = act
	elif g.mode == Sim.KATANA:
		if act and not _was[slot]:
			_pend[slot] = EARLY
		if _pend[slot] > 0:
			if q.sw == 0 and q.rec <= 1 and q.act == 0:
				o.act = true
				_pend[slot] = 0
			else:
				_pend[slot] -= 1
	if not up:
		_block_up[slot] = false
	o.up = (up and not _block_up[slot]) or tup
	_was[slot] = act
	if tc and (touch.forced or touch.log):                  # lets the browser test see what a finger did
		var line := "TOUCH order mx=%d up=%s down=%s act=%s ay=%s" % [o.mx, o.up, o.down, o.act, o.ay > 0.0]
		if line != _line:
			_line = line
			print(line)
	return o


func _aim(slot: int, g: Sim, o: Sim.Order, keys: Vector2, stick: Vector2, by_mouse: bool, touch_aim := false) -> void:
	var q := g.p[slot]
	if not o.act and q.draw == 0:
		_drawing[slot] = false
		return
	var pw := 0.5 + 0.5 * clampf((q.draw - Sim.DRAW_MIN) / (Sim.DRAW_FULL * g.f[slot].draw - Sim.DRAW_MIN), 0.0, 1.0)
	var best := Bot.lead(g, slot, pw)
	var to_ball := Vector2(best[0], best[1])
	var limit := 8.0
	snapped[slot] = false
	if by_mouse or (mouse_aims and humans == 1 and stick == Vector2.ZERO and keys == Vector2.ZERO):
		mouse_aims = true
		var from := Vector2(q.x + (-1 if slot == 1 else 1) * Sim.BOW_X, q.y + Sim.BOW_Y)
		aim[slot] = (mouse - from).normalized() if mouse.distance_to(from) > 0.05 else to_ball
	elif stick != Vector2.ZERO:
		mouse_aims = false
		aim[slot] = stick.normalized()
		if touch_aim:
			limit = 22.6                     # a thumb is not a stick: as wide as with keys
	else:
		limit = 22.6
		if keys != Vector2.ZERO:
			mouse_aims = false
			aim[slot] = keys.normalized()
		elif not _drawing[slot]:             # no key held: the nearest of the eight directions to the ball
			aim[slot] = Vector2.from_angle(roundf(to_ball.angle() / (PI / 4)) * PI / 4)
	_drawing[slot] = true
	var a := aim[slot]
	if absf(a.angle_to(to_ball)) <= deg_to_rad(limit * help):
		o.ax = best[0]
		o.ay = best[1]
		snapped[slot] = true
		meet[slot] = Vector2(best[3], best[4])
	else:
		var ax: float = a.x
		var ay: float = a.y
		var l := sqrt(ax * ax + ay * ay)
		o.ax = ax / l
		o.ay = ay / l


## how to reach the waiting ball, shown until the first serve in this art has worked
func serve_tip(slot: int, art: int) -> String:
	if touch != null and touch.enabled and slot == seat:
		if art == Sim.ARCHER:
			return "STEP BACK, HOLD THE BOW, LET GO WHEN FULL"
		return "STEP BACK, JUMP, THEN CUT" if art == Sim.KATANA else "STEP BACK, THEN JUMP INTO THE BALL"
	var pad := pad_of(slot) >= 0
	var first := slot == 0 or humans == 1
	var jump := "A" if pad else ("W" if first else "UP")
	var act := "X" if pad else ("SPACE" if first else "ENTER")
	if art == Sim.ARCHER:
		return "STEP BACK, HOLD %s, LET GO WHEN FULL" % act
	return "STEP BACK, JUMP WITH %s, THEN CUT WITH %s" % [jump, act] if art == Sim.KATANA else "STEP BACK, THEN JUMP INTO THE BALL WITH %s" % jump


## what to show on the screen: pairs of key and meaning
func names(slot: int, art: int) -> Array:
	if touch != null and touch.enabled and slot == seat:
		var t := [["LEFT THUMB", "run"], ["JUMP", "jump, hold = higher"]]
		if art == Sim.KATANA:
			t.append(["CUT", "rising cut"])
			t.append(["CUT + STICK TO THE NET", "level cut"])
			t.append(["CUT + STICK DOWN", "falling cut"])
		elif art == Sim.ARCHER:
			t.append(["HOLD BOW", "draw the bow"])
			t.append(["DRAG IT", "aim"])
			t.append(["LET GO", "shoot"])
		else:
			t.append(["YOUR BODY", "hits the ball: the spot you touch sets its direction"])
		return t
	var pad := pad_of(slot) >= 0
	var first := slot == 0 or humans == 1    # alone, the left set of keys is named on either side
	var move := "A  D" if first else "LEFT  RIGHT"
	var jump := "W" if first else "UP"
	var low := "S" if first else "DOWN"
	var act := "SPACE" if first else "ENTER"
	var net := "D" if slot == 0 else ("A" if first else "LEFT")
	if pad:
		move = "STICK"
		jump = "A"
		low = "DOWN"
		net = "TO THE NET"
		act = "X"
	var both := humans == 1 and not pad      # alone, the arrow keys work too
	if both:
		move += "  /  LEFT  RIGHT"
		jump += "  /  UP"
	var out := [[move, "run"], [jump, "jump, hold = higher"]]
	if art == Sim.KATANA:
		out.append([act + ("  /  ENTER" if both else ""), "rising cut"])
		out.append([act + " + " + net, "level cut"])
		out.append([act + " + " + low, "falling cut"])
	elif art == Sim.ARCHER:
		if both:
			act = "MOUSE / SPACE / ENTER"
		out.append(["HOLD " + act, "draw the bow"])
		out.append(["MOUSE / KEYS" if humans == 1 and not pad else ("RIGHT STICK" if pad else "DIRECTION KEYS"), "aim"])
		out.append(["LET GO", "shoot"])
	else:
		out.append(["YOUR BODY", "hits the ball: the spot you touch sets its direction"])
	return out
