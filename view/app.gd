extends Node
## The menus and the keys that work everywhere.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Look := preload("res://view/look.gd")
const Item := preload("res://view/item.gd")
const Stage := preload("res://view/stage.gd")
const Court := preload("res://view/court.gd")
const Hud := preload("res://view/hud.gd")
const Settings := preload("res://view/settings.gd")
const Sounds := preload("res://view/sounds.gd")
const Code := preload("res://view/code.gd")
const Touch := preload("res://view/touch.gd")
const SKILLS: Array[String] = ["easy", "normal", "hard"]
const LEVELS: Array[String] = ["STUDENT", "WARRIOR", "MASTER"]
const GAMES: Array[String] = ["THREE ARTS", "CLASSIC", "KATANA", "ARCHER"]
const FIGHTERS: Array[String] = ["renji", "iwao"]
const PRACTICE := 3                      ## fourth choice under PLAYERS

var cfg := Settings.new()
var snd := Sounds.new()
var stage := Stage.new()
var court := Court.new()
var hud := Hud.new()
var touch := Touch.new()
var sheet := Control.new()               ## everything that belongs to the open page
var page := ""
var items: Array[Item] = []
var _at := Vector2.ZERO
var _back: Callable
var _lock := 0.0
var _first := 0                          ## who serves first, changes with every match
var _web := OS.has_feature("web")
var _picture: Texture2D = preload("res://assets/menu.webp")
var _note := ""
var _note_line := 0
var _advice := ""                        ## one line on the end screen after a defeat


func _ready() -> void:
	Look.setup()
	if cfg.keep:
		cfg.load_file()
	stage.cfg = cfg
	stage.snd = snd
	court.stage = stage
	court.hud = hud
	hud.stage = stage
	add_child(snd)
	add_child(stage)
	add_child(court)
	add_child(hud)
	touch.app = self
	touch.stage = stage
	stage.dev.touch = touch
	add_child(touch)
	sheet.size = Vector2(1920, 1080)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_draw_sheet)
	add_child(sheet)
	snd.volume = cfg.v.volume
	stage.finished.connect(show_end)
	if cfg.v.full and not _web:
		_full(true)
	for a: Array in [["ui_up", KEY_W], ["ui_down", KEY_S], ["ui_left", KEY_A], ["ui_right", KEY_D]]:
		var e := InputEventKey.new()
		e.physical_keycode = a[1]
		InputMap.action_add_event(a[0], e)
	DisplayServer.window_set_title(Look.TITLE)
	show_main()


func _full(yes: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if yes else DisplayServer.WINDOW_MODE_WINDOWED)


# ---------------------------------------------------------------- pages

func _open(name_: String, x: float, y: float, back: Callable) -> void:
	for i in items:
		sheet.remove_child(i)
		i.queue_free()
	items.clear()
	page = name_
	_back = back
	_note = ""
	_at = Vector2(x, y)
	hud.quiet = name_ != ""
	sheet.visible = name_ != ""


func _close() -> void:
	_open("", 0, 0, Callable())


func _add(kind: int, text: String, act: Callable, hint := "", role := Look.ACCENT) -> Item:
	var i := Item.new()
	i.kind = kind
	i.text = text
	i.hint = hint
	i.role = role
	i.sound = func(n: String) -> void: snd.play(n, 0.6)
	i.position = _at
	_at.y += 76.0
	if act.is_valid():
		(i.pressed if kind == Item.BUTTON else i.changed).connect(act)
	i.focus_entered.connect(sheet.queue_redraw)
	i.changed.connect(sheet.queue_redraw)
	sheet.add_child(i)
	items.append(i)
	return i


func _choice(text: String, values: Array, index: int, act: Callable, hint: Variant = "") -> Item:
	var i := _add(Item.CHOICE, text, act)
	i.values = values
	i.index = index
	if hint is Array:
		i.hints = hint
	else:
		i.hint = hint
	return i


## links the lines up and down in a ring and puts the focus on one of them
func _link() -> void:
	var live := items.filter(func(i: Item) -> bool: return not i.dead)
	for i in items:
		i.focus_mode = Control.FOCUS_NONE if i.dead else Control.FOCUS_ALL
	for n in live.size():
		var i: Item = live[n]
		i.focus_neighbor_top = i.get_path_to(live[posmod(n - 1, live.size())])
		i.focus_neighbor_bottom = i.get_path_to(live[(n + 1) % live.size()])
		i.focus_neighbor_left = i.get_path_to(i)
		i.focus_neighbor_right = i.get_path_to(i)


func _ready_page(focus: int) -> void:
	_link()
	var s := items[focus].sound
	items[focus].sound = Callable()
	items[focus].grab_focus()
	items[focus].sound = s
	sheet.queue_redraw()


func show_main(focus := 0) -> void:
	stage.stop()
	_open("main", 140, 420, Callable())
	_add(Item.BUTTON, "PLAY", show_play, "Two at one computer, or one against the computer")
	_add(Item.BUTTON, "SETTINGS", show_settings.bind(show_main.bind(1)), "Volume, game speed, aim help, full screen, calm mode")
	if not _web:
		_add(Item.BUTTON, "WATCH A REPLAY CODE", _watch_code, "Copy a code that starts with %s, then press this" % Look.CODE)
		_add(Item.BUTTON, "QUIT", get_tree().quit, "", Look.DANGER)
	_ready_page(focus)


func _store(key: String, line: int) -> Callable:
	return func() -> void:
		cfg.v[key] = items[line].index if typeof(Settings.DEFAULT[key]) == TYPE_INT else items[line].index == 1
		cfg.save()
		if key == "players":
			_dead_lines()
			_link()


## the computer level counts only against the computer, the right fighter not in practice
func _dead_lines() -> void:
	items[2].dead = cfg.v.players == 1 or cfg.v.players == PRACTICE
	items[4].dead = cfg.v.players == PRACTICE
	items[2].queue_redraw()
	items[4].queue_redraw()


func show_play() -> void:
	_open("play", 140, 262, show_main)
	_choice("GAME", GAMES, cfg.v.mode, _store("mode", 0), [
		"One round with the body, one with the blade, one with the bow. Two rounds win.",
		"Only your body: the spot that meets the ball sets its direction.",
		"Three cuts with three directions. The outer third of the blade hits hardest.",
		"Three arrows until the ball changes sides. They stick in it and make it heavier."])
	_choice("PLAYERS", ["ONE", "TWO", "WATCH", "PRACTICE"], cfg.v.players, _store("players", 1), [
		"You against the computer. Keyboard, mouse or gamepad.",
		"Left: A D W S and Space. Right: arrows and Enter. Or gamepads.",
		"The computer plays against itself.",
		"No opponent, no points, no end: the ball comes back after every try."])
	_choice("COMPUTER", LEVELS, cfg.v.skill, _store("skill", 2), [
		"Slow to react and seldom attacks.", "Reacts like a practised player.", "Fast, exact, and attacks whenever it can."])
	var about := ["Renji: longer blade, longer pause after a miss.", "Iwao: cuts and recovers sooner, faster arrows, runs a little slower."]
	_choice("LEFT", ["RENJI", "IWAO"], cfg.v.left, _store("left", 3), about)
	_choice("RIGHT", ["RENJI", "IWAO"], cfg.v.right, _store("right", 4), about)
	_choice("EQUAL FIGHTERS", ["OFF", "ON"], int(cfg.v.equal), _store("equal", 5), "On: both fighters have the same values.")
	_choice("PURE RULES", ["OFF", "ON"], int(cfg.v.pure), _store("pure", 6), "On: no heat, no jump hit bonus. A single art is one round to 15.")
	_add(Item.BUTTON, "START", start_match, "", Look.OK)
	_add(Item.BUTTON, "BACK", show_main)
	_dead_lines()
	_ready_page(7)


func start_match() -> void:
	var p := Match.Setup.new()
	p.duel = cfg.v.mode == 0
	if not p.duel:
		p.arts = [cfg.v.mode - 1]
	p.practice = cfg.v.players == PRACTICE
	if p.practice:                           # all three arts in turn, the chosen one first
		var a: int = maxi(0, cfg.v.mode - 1)
		p.duel = true
		p.arts = [a, (a + 1) % 3, (a + 2) % 3]
	p.pure = cfg.v.pure
	p.equal = cfg.v.equal
	p.fighters = [FIGHTERS[cfg.v.left], FIGHTERS[cfg.v.right]]
	p.tune.jump_hit = cfg.v.jump_hit
	p.tune.heat = cfg.v.heat
	cfg.save()
	_close()
	snd.play("drum")
	stage.start(p, [1, 2, 0, 1][cfg.v.players], SKILLS[cfg.v.skill], 0 if p.practice else _first)
	if not p.practice:
		_first = 1 - _first


func pause() -> void:
	if not stage.on or page != "":
		return
	stage.paused = true
	_open("pause", 640, 300, resume)
	_add(Item.BUTTON, "CONTINUE", resume, "", Look.OK)
	if stage.m.setup.practice:
		_add(Item.BUTTON, "NEXT ART: " + Look.ARTS[stage.m.setup.arts[(stage.m.round_no + 1) % 3]], func() -> void:
			resume()
			stage.next_art())
	_add(Item.BUTTON, "WATCH THE LAST TRY" if stage.m.setup.practice else "WATCH THE LAST POINT", replay).dead = not stage.can_replay()
	if not stage.m.setup.practice:
		_add(Item.BUTTON, "COPY THE LAST POINT AS CODE", _copy_code.bind(2), "One line of text with the whole point, to send it to somebody").dead = not stage.can_replay()
	_add(Item.BUTTON, "START AGAIN", start_match)
	_add(Item.BUTTON, "TIMES AND TRUE SIZES", toggle_times, "Frames per second, step time, and the circles the rules use")
	_add(Item.BUTTON, "SETTINGS", show_settings.bind(_pause_again))
	_add(Item.BUTTON, "LEAVE THE MATCH", show_main, "", Look.DANGER)
	_ready_page(0)


func _pause_again() -> void:
	_close()
	pause()


func resume() -> void:
	_close()
	stage.paused = false
	stage.dev.reset()


func replay() -> void:
	if stage.can_replay():
		_close()
		stage.start_replay()


func _copy_code(line: int) -> void:
	if stage.last != null:
		DisplayServer.clipboard_set(Code.write(stage.last))
		_say("COPIED", line)


func _say(what: String, line: int) -> void:
	_note = what
	_note_line = line
	sheet.queue_redraw()


func _watch_code() -> void:
	var r := Code.read(DisplayServer.clipboard_get())
	if r == null:
		_say("NO CODE FOUND", 2)
		return
	watch(r)


## shows one recorded point and returns to the menu
func watch(r: Match.Record) -> void:
	var p := Match.Setup.new()
	p.arts = [r.mode]
	p.fighters.assign(r.fighters.map(func(f: String) -> String: return "renji" if f == "even" else f))
	p.tune = r.tune
	_close()
	stage.start(p, 0, "normal", r.server)
	stage.last = r
	stage.replay_done = show_main
	stage.start_replay()


func toggle_times() -> void:
	hud.show_times = not hud.show_times
	stage.debug = hud.show_times


func show_settings(back: Callable) -> void:
	_open("settings", 640 if stage.on else 140, 300 if stage.on else 420, back)
	var v := _add(Item.SLIDER, "VOLUME", func() -> void:
		cfg.v.volume = items[0].value
		snd.volume = cfg.v.volume
		cfg.save())
	v.percent = true
	v.step = 0.05
	v.value = cfg.v.volume
	for a: Array in [["speed", "GAME SPEED", "100% is normal. Lower is easier: ball and fighters slow down together."], ["aim_help", "AIM HELP", "Archer: how much the game corrects your aim. 0% is none, 100% is normal."]]:
		var n := items.size()
		var s: Array = Settings.SLIDERS.filter(func(x: Array) -> bool: return x[0] == a[0])[0]
		var i := _add(Item.SLIDER, a[1], func() -> void:
			cfg.v[a[0]] = items[n].value
			_tuned(), a[2])
		i.percent = true
		i.lo = s[2]
		i.hi = s[3]
		i.step = s[4]
		i.value = cfg.v[a[0]]
	_choice("FULL SCREEN", ["OFF", "ON"], int(DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN), func() -> void:
		cfg.v.full = items[3].index == 1
		_full(cfg.v.full)
		cfg.save())
	_choice("CALM MODE", ["OFF", "ON"], int(cfg.v.calm), _store("calm", 4), "On: the picture does not shake, fewer sparks, shorter stops.")
	_add(Item.BUTTON, "BACK", back)
	_ready_page(0)


func show_tuning() -> void:
	var back := show_main
	if page == "pause":
		back = _pause_again
	elif stage.on:
		back = resume
	stage.paused = true
	_open("tuning", 560 if stage.on else 140, 300, back)
	for n in Settings.SLIDERS.size():
		var s: Array = Settings.SLIDERS[n]
		var i := _add(Item.SLIDER, s[1], func() -> void:
			cfg.v[s[0]] = items[n].value
			_tuned(), "The speed and the aim help change at once, the rest from the next point on.")
		i.lo = s[2]
		i.hi = s[3]
		i.step = s[4]
		i.digits = s[5]
		i.value = cfg.v[s[0]]
	_add(Item.BUTTON, "COPY THE VALUES AS TEXT", func() -> void:
		DisplayServer.clipboard_set(cfg.tuning_text())
		_say("COPIED", 4))
	_add(Item.BUTTON, "BACK TO THE FIRST VALUES", func() -> void:
		for n in Settings.SLIDERS.size():
			var k: String = Settings.SLIDERS[n][0]
			cfg.v[k] = Settings.DEFAULT[k]
			items[n].value = cfg.v[k]
			items[n].queue_redraw()
		_tuned())
	_add(Item.BUTTON, "DONE", back, "", Look.OK)
	for i in items:
		i.size.x = 800
	_ready_page(0)


func _tuned() -> void:
	cfg.save()
	_note = ""
	stage.dev.help = cfg.v.aim_help
	if stage.m != null and not stage.m.setup.pure:
		stage.m.setup.tune.jump_hit = cfg.v.jump_hit
		stage.m.setup.tune.heat = cfg.v.heat
	sheet.queue_redraw()


func show_end() -> void:
	var m := stage.m
	var game: int = 0 if m.setup.duel else m.setup.arts[0] + 1
	var level := SKILLS.find(stage.skill)
	_advice = ""
	_open("end", 640, 590, show_main)
	_add(Item.BUTTON, "REMATCH", start_match, "", Look.OK)
	if stage.humans == 1:
		if m.winner() == 0:
			cfg.v.wins |= Settings.win_bit(game, level)
			cfg.save()
			if level < 2:
				_add(Item.BUTTON, "NEXT OPPONENT: " + LEVELS[level + 1], _at_level.bind(level + 1), "", Look.GOLD)
		else:
			_advice = stage.advice()
			if level > 0 and m.history.any(func(h: Array) -> bool: return h[1] <= 3 and h[2] > h[1]):
				_add(Item.BUTTON, "EASIER OPPONENT: " + LEVELS[level - 1], _at_level.bind(level - 1), "", Look.GOLD)
	_add(Item.BUTTON, "WATCH THE LAST POINT", func() -> void:
		stage.replay_done = show_end
		replay())
	_add(Item.BUTTON, "COPY THE LAST POINT AS CODE", _copy_code.bind(items.size()))
	_add(Item.BUTTON, "OTHER GAME", func() -> void:
		stage.stop()
		show_play())
	_add(Item.BUTTON, "MAIN MENU", show_main)
	_lock = 0.8
	_ready_page(0)


func _at_level(level: int) -> void:
	cfg.v.skill = level
	start_match()


# ---------------------------------------------------------------- keys

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and stage.on and stage.humans > 0 and not stage.robot.is_valid():
		pause()


func _process(dt: float) -> void:
	_lock = maxf(0.0, _lock - dt)


func _input(e: InputEvent) -> void:
	stage.dev.note_event(e)
	if e is InputEventMouse:
		stage.dev.mouse = Vector2((e.position.x - Look.LEFT) / Look.M, (Look.FLOOR - e.position.y) / Look.M)
	if not e.is_pressed() or e.is_echo():
		return
	if _lock > 0.0 and page == "end":        # nobody skips the end screen with the last cut
		get_viewport().set_input_as_handled()
		return
	var key: int = e.keycode if e is InputEventKey else 0
	var pad: int = e.button_index if e is InputEventJoypadButton else -1
	if stage.replay != null and page == "":
		if key != KEY_F3 and key != KEY_L and (e is InputEventKey or pad >= 0 or e is InputEventMouseButton):
			stage.end_replay()
			get_viewport().set_input_as_handled()
			return
	if key == KEY_F3 or key == KEY_L:
		toggle_times()
	elif key == KEY_F1 or key == KEY_K:
		if page == "tuning":
			_back.call()
		elif page == "" or page == "pause" or page == "main":
			show_tuning()
	elif page == "" and (key == KEY_ESCAPE or key == KEY_P or pad == JOY_BUTTON_START):
		pause()
	elif page != "" and (e.is_action_pressed("ui_cancel") or (pad == JOY_BUTTON_START and page == "pause")):
		if _back.is_valid():
			snd.play("move", 0.6)
			_back.call()
	elif page == "" and stage.on and stage.m.state == Match.POINT and (key == KEY_R or pad == JOY_BUTTON_Y):
		replay()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- what lies behind the lines of a page

func _draw_sheet() -> void:
	if stage.on:
		sheet.draw_rect(Rect2(0, 0, 1920, 1080), Color(Look.BG2, 0.62))
	else:
		var b := Look.BG2
		sheet.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(1920, 0), Vector2(1920, 1080), Vector2(0, 1080)]), PackedColorArray([Look.BG0, Look.BG1, b, b]))
		for x in range(0, 1920, 26):
			sheet.draw_line(Vector2(x, 0), Vector2(x, 1080), Color(Look.LINE, 0.05), 1.0)
		for y in range(0, 1080, 26):
			sheet.draw_line(Vector2(0, y), Vector2(1920, y), Color(Look.LINE, 0.05), 1.0)
		sheet.draw_texture_rect_region(_picture, Rect2(1010, 0, 910, 1080), Rect2(0, 90, 896, 1063), Color(0.9, 0.95, 1.0))
		var s := Color("08272f")
		sheet.draw_polygon(PackedVector2Array([Vector2(1009, 0), Vector2(1330, 0), Vector2(1330, 1080), Vector2(1009, 1080)]), PackedColorArray([s, Color(s, 0.0), Color(b, 0.0), Color("031015")]))
	match page:
		"main":
			Look.text(sheet, Vector2(136, 250), Look.TITLE.to_upper().get_slice(" ", 0), 120, Look.TEXT)
			Look.text(sheet, Vector2(136, 356), Look.TITLE.to_upper().get_slice(" ", 1), 96, Look.ACCENT)
		"play":
			Look.text(sheet, Vector2(136, 180), "PLAY", 80, Look.TEXT)
			_draw_wins()
		"settings":
			Look.text(sheet, items[0].position + Vector2(-4, -60), "SETTINGS", 72, Look.TEXT)
		"pause":
			Look.text(sheet, Vector2(960, 230), "PAUSE", 84, Look.TEXT, 1)
		"tuning":
			Look.text(sheet, items[0].position + Vector2(-4, -80), "TUNING", 72, Look.TEXT)
			Look.text(sheet, items[0].position + Vector2(0, -30), cfg.tuning_text(), 24, Look.GOLD)
		"end":
			_draw_end()
	if _note != "" and _note_line < items.size():
		var i := items[_note_line]
		Look.text(sheet, i.position + Vector2(i.size.x + 24, 43), _note, 24, Look.OK if _note == "COPIED" else Look.DANGER)
	for i in items:
		if i.has_focus() and i.tip() != "":
			Look.text(sheet, Vector2(960 if stage.on else 140, 1040), i.tip(), 26, Look.ACCENT, 1 if stage.on else 0)


## which computer levels have been beaten in which game
func _draw_wins() -> void:
	var r := Rect2(1150, 262, 640, 310)
	Look.panel(sheet, r, Color(Look.BG2, 0.86), Color(Look.LINE, 0.6), 2.0, 22.0)
	Look.text(sheet, r.position + Vector2(28, 46), "BEATEN SO FAR", 26, Look.TEXT)
	for s in 3:
		Look.text(sheet, r.position + Vector2(300 + s * 130, 92), LEVELS[s], 20, Look.MUTED, 1)
	for g in 4:
		var y := 136.0 + g * 44.0
		Look.text(sheet, r.position + Vector2(28, y), GAMES[g], 24, Look.TEXT)
		for s in 3:
			var p := r.position + Vector2(300 + s * 130, y - 9)
			if cfg.has_won(g, s):
				sheet.draw_circle(p, 15.0, Color(Look.OK, 0.25), true, -1.0, true)
				sheet.draw_polyline(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(-2, 7), p + Vector2(9, -7)]), Look.OK, 4.0, true)
			else:
				sheet.draw_circle(p, 4.0, Color(Look.MUTED, 0.6), true, -1.0, true)


func _draw_end() -> void:
	var m := stage.m
	var w := m.winner()
	var c: Color = Look.side_colors(w).light
	Look.panel(sheet, Rect2(410, 60, 1100, 500), Color(Look.BG2, 0.88), Color(c, 0.8), 3.0, 30.0)
	Look.text(sheet, Vector2(960, 160), stage.who(w) + " WINS", 92, c, 1)
	var sub := "COMPUTER AGAINST COMPUTER"
	if stage.humans == 2:
		sub = "%s SIDE, PLAYER %d" % ["LEFT" if w == 0 else "RIGHT", w + 1]
	elif stage.humans == 1:
		sub = "YOU BEAT THE COMPUTER" if w == 0 else "THE COMPUTER WAS BETTER THIS TIME"
	Look.text(sheet, Vector2(960, 206), sub, 26, Look.MUTED, 1)
	var y := 268.0
	for h: Array in m.history:
		Look.text(sheet, Vector2(760, y), Look.ARTS[h[0]], 32, Look.TEXT, 0)
		for i in 2:
			var won: bool = h[1 + i] > h[2 - i]
			Look.text(sheet, Vector2(1060 + i * 90, y), str(h[1 + i]), 38, Look.side_colors(i).light if won else Look.MUTED, 1)
		Look.text(sheet, Vector2(1105, y - 2), ":", 34, Look.MUTED, 1)
		y += 46.0
	Look.text(sheet, Vector2(960, 432), "%d RALLIES, THE LONGEST %d SECONDS" % [m.rallies, roundi(m.longest / 120.0)], 26, Look.TEXT, 1)
	Look.text(sheet, Vector2(960, 470), "TOUCHES %d : %d" % [m.hits[0], m.hits[1]], 24, Look.MUTED, 1)
	if _advice != "":
		Look.text(sheet, Vector2(960, 526), _advice, 23, Look.GOLD, 1)
