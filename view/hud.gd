extends Node2D
## Score, rounds, messages, controls and the measured times.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Look := preload("res://view/look.gd")
const Stage := preload("res://view/stage.gd")
const RULE: Array[String] = [
	"THE SPOT OF YOUR BODY THAT MEETS THE BALL SETS ITS DIRECTION. HIGH IN THE AIR IT FLIES FASTER.",
	"THREE CUTS, THREE WAYS. THE OUTER THIRD OF THE BLADE HITS HARDEST. MISS, AND YOU ARE OPEN.",
	"THREE ARROWS UNTIL THE BALL CHANGES SIDES. EVERY ARROW STICKS AND MAKES IT HEAVIER.",
]

var stage: Stage
var show_times := false
var quiet := false                       ## a menu lies on top


func _process(_dt: float) -> void:
	visible = stage.on
	if visible:
		queue_redraw()


func _draw() -> void:
	var m := stage.m
	var g := stage.g
	if m == null or g == null:
		return
	if not quiet:
		if stage.replay != null:
			_tag("REPLAY", "ANY KEY: BACK TO THE MATCH")
		elif stage.ready_wait > 0.0 and m.state == Match.RALLY:
			_card(m)
		elif m.state != Match.RALLY:
			_message(m)
		elif g.t < 150:
			_point_ball(m)
		_help(g)
	if show_times:
		_times()


## behind the fighters and the ball, so that nothing hides a high ball
func score(ci: CanvasItem, m: Match) -> void:
	if m.setup.practice:
		var c: Color = Look.side_colors(0).light
		Look.panel(ci, Rect2(960 - 330, 16, 660, 78), Color(Look.BG2, 0.86), Color(c, 0.65), 2.0)
		Look.text(ci, Vector2(960, 49), "PRACTICE: " + Look.ARTS[m.art()], 28, Look.TEXT, 1)
		Look.text(ci, Vector2(960, 81), "OVER THE NET: %d OF %d" % [m.points[0], m.rallies], 22, c, 1)
		return
	for i in 2:
		var d := -1.0 if i == 0 else 1.0
		var c: Color = Look.side_colors(i).light
		var r := Rect2(960 - 560 if i == 0 else 960 + 90, 16, 470, 78)
		Look.panel(ci, r, Color(Look.BG2, 0.80), Color(c, 0.65), 2.0)
		var x := 960.0 + d * 118.0
		Look.text(ci, Vector2(x, 78), str(m.points[i]), 62, Look.TEXT, 2 if i == 0 else 0)
		var nx := 960.0 + d * 530.0
		Look.text(ci, Vector2(nx, 52), stage.who(i), 30, c, 0 if i == 0 else 2)
		var sub := "YOU"
		if stage.is_bot(i):
			sub = "COMPUTER, " + {"easy": "STUDENT", "normal": "WARRIOR", "hard": "MASTER"}[stage.skill]
		elif stage.humans == 2:
			sub = "PLAYER %d" % (i + 1)
		Look.text(ci, Vector2(nx, 80), sub, 20, Look.MUTED, 0 if i == 0 else 2)
		for k in m.rounds_to_win():          # rounds won
			var p := Vector2(960.0 + d * (240.0 + k * 30.0), 42)
			ci.draw_circle(p, 10.0, c if k < m.rounds[i] else Color(Look.BG2, 0.9), true, -1.0, true)
			ci.draw_circle(p, 10.0, c, false, 2.0, true)
		if m.server == i and m.state != Match.DONE:
			var p := Vector2(960.0 + d * 255.0, 74)
			Look.text(ci, p, "SERVES", 18, Look.GOLD, 1)
	Look.panel(ci, Rect2(960 - 82, 16, 164, 78), Color(Look.BG2, 0.86), Color(Look.LINE, 0.5), 2.0)
	Look.text(ci, Vector2(960, 49), Look.ARTS[m.art()], 25, Look.TEXT, 1)
	var g := stage.g
	var hot := roundi((g.tempo() - 1.0) * 100.0)
	Look.text(ci, Vector2(960, 80), "HEAT +%d%%" % hot if hot > 0 else ("TO %d" % m.round_points()), 20, Look.heat_color(g.crossings) if hot > 0 else Look.MUTED, 1)


func _tag(a: String, b: String) -> void:
	Look.text(self, Vector2(960, 220), a, 54, Look.GOLD, 1)
	Look.text(self, Vector2(960, 262), b, 24, Look.TEXT, 1)


func _card(m: Match) -> void:
	Look.panel(self, Rect2(960 - 760, 124, 1520, 200), Color(Look.BG2, 0.86), Color(Look.LINE, 0.7), 2.5, 26.0)
	var head := Look.ARTS[m.art()]
	if m.setup.practice:
		head = "PRACTICE: " + head
	elif m.rounds_to_win() > 1:
		head = "ROUND %d: %s" % [m.round_no + 1, head]
	Look.text(self, Vector2(960, 209), head, 66, Look.TEXT, 1)
	Look.text(self, Vector2(960, 264), RULE[m.art()], 24, Look.ACCENT, 1)
	var goal := "FIRST TO %d POINTS, TWO AHEAD" % m.round_points()
	if m.setup.practice:
		goal = "NO OPPONENT AND NO END. THE BALL COMES BACK AFTER EVERY TRY. ANOTHER ART: PAUSE MENU"
	elif m.rounds_to_win() > 1:
		goal += ", %d ROUNDS WIN" % m.rounds_to_win()
	Look.text(self, Vector2(960, 298), goal, 22, Look.MUTED, 1)


func _message(m: Match) -> void:
	var g := stage.g
	var c: Color = Look.side_colors(g.winner).light
	if m.state == Match.POINT:
		var good := g.winner == 0
		Look.text(self, Vector2(960, 250), ("OVER THE NET" if good else "ONCE MORE") if g.solo else "POINT FOR " + stage.who(g.winner), 60, Look.OK if g.solo and good else (Look.TEXT if g.solo else c), 1)
		var why := ""
		if g.why == Sim.WHY_TOUCHES:
			why = "FOUR TOUCHES"
		elif g.why == Sim.WHY_CLOCK:
			why = "THE SERVE CAME TOO LATE"
		if why != "":
			Look.text(self, Vector2(960, 296), why, 30, Look.TEXT, 1)
		if stage.humans > 0 and not (stage.dev.touch != null and stage.dev.touch.enabled):
			Look.text(self, Vector2(960, 336), "R: WATCH THE POINT AGAIN", 22, Look.MUTED, 1)
	elif m.state == Match.ROUND:
		Look.panel(self, Rect2(960 - 520, 250, 1040, 190), Color(Look.BG2, 0.86), Color(c, 0.8), 2.5, 26.0)
		Look.text(self, Vector2(960, 330), "ROUND FOR " + stage.who(g.winner), 60, c, 1)
		Look.text(self, Vector2(960, 395), "%d : %d" % [m.points[0], m.points[1]], 50, Look.TEXT, 1)
		if stage.humans == 1 and g.winner == 1 and m.points[0] <= 3:
			Look.panel(self, Rect2(960 - 700, 454, 1400, 52), Color(Look.BG2, 0.9), Color(Look.GOLD, 0.6), 1.5, 12.0)
			Look.text(self, Vector2(960, 489), stage.advice(), 23, Look.GOLD, 1)


func _point_ball(m: Match) -> void:
	if m.setup.practice:
		return
	for i in 2:
		var s := ""
		if m.match_point(i):
			s = "MATCH POINT FOR "
		elif m.round_point(i):
			s = "ROUND POINT FOR "
		if s != "":
			Look.text(self, Vector2(960, 170 + 44 * i), s + stage.who(i), 34, Look.side_colors(i).light, 1)


## the keys, below the floor: during the first minute of each art, or when nobody serves
func _help(g: Sim) -> void:
	var left: float = Stage.HELP_TIME - stage.art_time[g.mode]
	if stage.replay != null:
		return
	if stage.humans > 0 and (left > 0.0 or (g.live == 0 and g.t > 300)):
		for i in stage.humans:
			var c: Color = Look.side_colors(i).light
			var x0 := 72.0 if i == 0 else 1000.0
			var x := x0
			var stop := x + (1776.0 if stage.humans == 1 else 850.0)
			var y := 1016.0
			for pair: Array in stage.dev.names(i, g.mode):
				var w := Look.font.get_string_size(pair[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
				var v := Look.font.get_string_size(pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
				if x + w + v + 34 > stop:
					x = x0
					y += 38.0
				Look.panel(self, Rect2(x, y - 23, w + 20, 31), Color(Look.BG2, 0.9), Color(c, 0.8), 1.5, 6.0)
				Look.text(self, Vector2(x + 10, y), pair[0], 20, Look.TEXT, 0, false)
				Look.text(self, Vector2(x + w + 28, y), pair[1], 20, Look.MUTED, 0, false)
				x += w + v + 52.0
	else:
		if stage.dev.touch != null and stage.dev.touch.enabled:
			return
		Look.text(self, Vector2(960, 1050), "P: PAUSE     K: TUNING     L: TIMES" if stage.dev.web else "ESC: PAUSE     F1: TUNING     F3: TIMES", 20, Color(Look.MUTED, 0.7), 1, false)


func _times() -> void:
	Look.panel(self, Rect2(66, 16, 326, 78), Color(Look.BG2, 0.85), Color(Look.LINE, 0.5), 1.5)
	Look.text(self, Vector2(80, 40), "%d FRAMES PER SECOND" % Engine.get_frames_per_second(), 18, Look.TEXT)
	Look.text(self, Vector2(80, 63), "STEP %.3f ms, LONGEST %.2f" % [stage.step_ms, stage.step_worst], 17, Look.MUTED)
	Look.text(self, Vector2(80, 85), "120 STEPS/s, SPEED %.2f" % stage.cfg.v.speed, 17, Look.MUTED)
