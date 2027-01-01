extends Node
## The menus and the keys that work everywhere.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Look := preload("res://view/look.gd")
const Menu := preload("res://menu/menu.gd")
const Row := preload("res://menu/row.gd")
const Sheet := preload("res://assetsheet/sheet.gd")
const Assets := preload("res://view/assets.gd")
const Stage := preload("res://view/stage.gd")
const Court := preload("res://view/court.gd")
const Hud := preload("res://view/hud.gd")
const Settings := preload("res://view/settings.gd")
const Sounds := preload("res://view/sounds.gd")
const Code := preload("res://view/code.gd")
const Touch := preload("res://view/touch.gd")
const Online := preload("res://view/online.gd")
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
var menu := Menu.new()                    ## the shared menu of the family (menu/)
var page: String:
	get:
		return menu.page
var items: Array[Row]:
	get:
		return menu.items
var demo := ""                            ## "1": the asset sheet, "scene": one frozen moment
var match_id := ""                       ## the play hub opened the game for this match
var robot := 0.0                         ## tests: the match plays itself for so many seconds
var held := false                        ## a match waits behind the main menu
var _lock := 0.0
var _first := 0                          ## who serves first, changes with every match
var _web := OS.has_feature("web")
var _advice := ""                        ## one line on the end screen after a defeat
var _scored := true                      ## this match is written into the leaderboard
var _sheet: Sheet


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
	menu.game = _entries()
	menu.sound = func(n: String) -> void: snd.play(n, 0.6)
	menu.touch_mode = func() -> bool: return touch.enabled or (_web and DisplayServer.is_touchscreen_available())
	menu.prefs.keep = cfg.keep
	menu.board.keep = cfg.keep
	if cfg.keep:
		menu.prefs.load_all()
	else:
		menu.board.file = "user://test-board.json"
	menu.prefs_changed.connect(_prefs)
	add_child(menu)
	if not cfg.keep:
		menu.board.list.clear()
	menu.apply_prefs()
	stage.finished.connect(show_end)
	for a: Array in [["ui_up", KEY_W], ["ui_down", KEY_S], ["ui_left", KEY_A], ["ui_right", KEY_D]]:
		var e := InputEventKey.new()
		e.physical_keycode = a[1]
		InputMap.action_add_event(a[0], e)
	DisplayServer.window_set_title(Look.TITLE)
	if demo == "scene":
		_demo_scene()
	elif demo != "":
		show_sheet(Callable())
	elif match_id != "":
		var o := Online.new()
		o.app = self
		o.stage = stage
		o.robot = robot
		add_child(o)
		touch.enabled = touch.enabled or (_web and DisplayServer.is_touchscreen_available())      # nobody has touched the screen yet
		o.join(match_id)
	else:
		show_main()


func _prefs() -> void:
	cfg.v.calm = menu.prefs.video.calm
	cfg.v.full = menu.prefs.video.full
	cfg.v.volume = menu.prefs.volume("sfx")
	snd.volume = cfg.v.volume


# ---------------------------------------------------------------- what this game puts into the menu

## what the play server keeps: which computer levels are beaten, over all devices
func _cloud_slots() -> Dictionary:
	return {"wins": {
		"read": func() -> PackedByteArray: return str(cfg.v.wins).to_utf8_buffer() if cfg.v.wins != 0 else PackedByteArray(),
		"write": func(b: PackedByteArray) -> void:
			cfg.v.wins = int(b.get_string_from_utf8())
			cfg.save(),
		"merge": func(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
			var both := int(a.get_string_from_utf8()) | int(b.get_string_from_utf8())
			return str(both).to_utf8_buffer() if both != 0 else PackedByteArray()}}


## a match with changed rules does not go on the shared leaderboard
func _cloud_score(e: Dictionary) -> Dictionary:
	if e.get("tuned", false):
		return {}
	return {"filters": {"game": str(e.get("game", "")), "difficulty": str(e.get("diff", "")), "speed": str(roundi(float(e.get("speed", 1.0)) * 100.0))}}


func _entries() -> Dictionary:
	return {
		"title": Array(Look.TITLE.to_upper().split(" ")),
		"version": Look.VERSION,
		"art": _art,
		"in_match": func() -> bool: return stage.on,
		"can_continue": func() -> bool: return held,
		"continue": _continue,
		"multiplayer": true,
		"play_hint": "Two at one computer, or one against the computer",
		"play": _play_rows,
		"pause": _pause_rows,
		"resume": resume,
		"restart": start_match,
		"main_menu": _to_main,
		"game_rows": _game_rows,
		"general_rows": _general_rows,
		"controls": _controls,
		"check_code": _check_code,
		"watch": _watch_text,
		"entry_text": func(e: Dictionary) -> String: return "%s, %s, SPEED %d%%%s" % [str(e.get("game", "")), str(e.get("diff", "")).to_upper(), roundi(float(e.get("speed", 1.0)) * 100.0), ", WON" if e.get("won", false) else ""],
		"themes": ["FUTURE SAMURAI"],
		"audio": true,
		"music": false,
		"wipe": _wipe,
		"cloud": {"id": "cool-smash", "slots": _cloud_slots, "busy": func() -> bool: return stage.on,
			"score": _cloud_score, "filters": [["game", "GAME"], ["difficulty", "COMPUTER"], ["speed", "SPEED"]]},
		"empty_board": "NO ENTRY YET. FINISH A MATCH AGAINST THE COMPUTER.",
	}


func _art(ci: CanvasItem, on: String) -> void:
	if on == "main" or (on == "play" and not menu.big()):
		ci.draw_texture_rect_region(Assets.MENU, Rect2(1010, 0, 910, 1080), Rect2(0, 90, 896, 1063), Color(0.9, 0.95, 1.0))
		var s := Color("08272f")
		ci.draw_polygon(PackedVector2Array([Vector2(1009, 0), Vector2(1330, 0), Vector2(1330, 1080), Vector2(1009, 1080)]), PackedColorArray([s, Color(s, 0.0), Color(Look.BG2, 0.0), Color("031015")]))
		if on == "play":
			_draw_wins(ci)
	elif on == "end":
		_draw_end(ci)
	elif on == "tuning":
		Look.text(ci, Vector2(960, 214), cfg.tuning_text(), 24, Look.GOLD, 1)


func show_main(focus := 0) -> void:
	if not held:
		stage.stop()
	menu.show_main(focus)


## leaving a running match keeps it: CONTINUE leads back
func _to_main() -> void:
	if stage.on and stage.m.state != Match.DONE and stage.replay == null:
		held = true
		stage.paused = true
		menu.show_main(1)
	else:
		held = false
		show_main()


func _continue() -> void:
	held = false
	menu.show_pause()


## asks before a match on hold is thrown away
func _drop(then: Callable) -> void:
	if held:
		menu.confirm("LEAVE THE OLD MATCH?", "The match on hold is lost.", func() -> void:
			held = false
			then.call(), show_main)
	else:
		then.call()


func _store(key: String, line: int) -> Callable:
	return func() -> void:
		cfg.v[key] = items[line].index if typeof(Settings.DEFAULT[key]) == TYPE_INT else items[line].index == 1
		cfg.save()
		if key == "players":
			_dead_lines()
			menu.link()


## the computer level counts only against the computer, the right fighter not in practice
func _dead_lines() -> void:
	items[2].dead = cfg.v.players == 1 or cfg.v.players == PRACTICE
	items[4].dead = cfg.v.players == PRACTICE


func show_play() -> void:
	menu.show_play()


func _play_rows(_menu: Menu) -> Callable:
	menu.choice("GAME", GAMES, cfg.v.mode, _store("mode", 0), [
		"One round with the body, one with the blade, one with the bow. Two rounds win.",
		"Only your body: the spot that meets the ball sets its direction.",
		"Three cuts with three directions. The outer third of the blade hits hardest.",
		"Three arrows until the ball changes sides. They stick in it and make it heavier."])
	menu.choice("PLAYERS", ["ONE", "TWO", "WATCH", "PRACTICE"], cfg.v.players, _store("players", 1), [
		"You against the computer. Keyboard, mouse, gamepad or touch.",
		"Left: A D W S and Space. Right: arrows and Enter. Or gamepads.",
		"The computer plays against itself.",
		"No opponent, no points, no end: the ball comes back after every try."])
	menu.choice("COMPUTER", LEVELS, cfg.v.skill, _store("skill", 2), [
		"Slow to react and seldom attacks.", "Reacts like a practised player.", "Fast, exact, and attacks whenever it can."])
	var about := ["Renji: longer blade, longer pause after a miss.", "Iwao: cuts and recovers sooner, faster arrows, runs a little slower."]
	menu.choice("LEFT", ["RENJI", "IWAO"], cfg.v.left, _store("left", 3), about)
	menu.choice("RIGHT", ["RENJI", "IWAO"], cfg.v.right, _store("right", 4), about)
	menu.choice("EQUAL FIGHTERS", ["OFF", "ON"], int(cfg.v.equal), _store("equal", 5), "On: both fighters have the same values.")
	menu.choice("PURE RULES", ["OFF", "ON"], int(cfg.v.pure), _store("pure", 6), "On: no heat, no jump hit bonus. A single art is one round to 15.")
	_dead_lines()
	return func() -> void: _drop(start_match)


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
	held = false
	_scored = false
	menu.close()
	snd.play("drum")
	stage.start(p, [1, 2, 0, 1][cfg.v.players], SKILLS[cfg.v.skill], 0 if p.practice else _first)
	if not p.practice:
		_first = 1 - _first


func pause() -> void:
	if not stage.on or page != "" or _sheet != null:
		return
	if stage.link != null:
		stage.link.ask_leave()
		return
	stage.paused = true
	menu.show_pause()


func _pause_rows(_menu: Menu) -> void:
	if stage.m.setup.practice:
		menu.add(Row.BUTTON, "NEXT ART: " + Look.ARTS[stage.m.setup.arts[(stage.m.round_no + 1) % 3]], func() -> void:
			resume()
			stage.next_art())
	menu.add(Row.BUTTON, "WATCH THE LAST TRY" if stage.m.setup.practice else "WATCH THE LAST POINT", replay).dead = not stage.can_replay()
	if not stage.m.setup.practice:
		menu.add(Row.BUTTON, "COPY THE LAST POINT AS CODE", _copy_code, "One line of text with the whole point, to send it to somebody").dead = not stage.can_replay()


func resume() -> void:
	menu.close()
	stage.paused = false
	stage.dev.reset()


func replay() -> void:
	if stage.can_replay():
		menu.close()
		stage.start_replay()


func _copy_code() -> void:
	if stage.last != null:
		DisplayServer.clipboard_set(Code.write(stage.last))
		menu.say("COPIED")


func _check_code(text: String) -> Dictionary:
	if stage.link != null:
		return {"err": "NOT DURING A MATCH"}
	var r := Code.read(text)
	if r == null:
		if text == "":
			return {"err": "NOTHING TO PASTE"}
		return {"err": "THIS CODE CANNOT BE READ" if text.begins_with(Look.CODE) else "NOT A %s CODE" % Look.TITLE.to_upper()}
	return {"label": "%s, ONE POINT OF %d SECONDS" % [Look.ARTS[r.mode], maxi(1, roundi(r.steps / 120.0))]}


func _watch_text(text: String) -> void:
	var r := Code.read(text)
	if r != null:
		_drop(watch.bind(r))


## shows one recorded point and returns to the menu
func watch(r: Match.Record) -> void:
	var p := Match.Setup.new()
	p.arts = [r.mode]
	p.fighters.assign(r.fighters.map(func(f: String) -> String: return "renji" if f == "even" else f))
	p.tune = r.tune
	menu.close()
	_scored = true
	stage.start(p, 0, "normal", r.server)
	stage.last = r
	stage.replay_done = show_main
	stage.start_replay()


func toggle_times() -> void:
	hud.show_times = not hud.show_times
	stage.debug = hud.show_times


func _game_rows(_menu: Menu) -> void:
	if stage.link != null:                   # the same for both
		menu.label("Speed and aim help are the same for everybody in a match over the network.")
		return
	for a: Array in [["speed", "GAME SPEED", "100% is normal. Lower is easier: ball and fighters slow down together."], ["aim_help", "AIM HELP", "Archer: how much the game corrects your aim. 0% is none, 100% is normal."]]:
		var n := items.size()
		var s: Array = Settings.SLIDERS.filter(func(x: Array) -> bool: return x[0] == a[0])[0]
		menu.slider(a[1], s[2], s[3], s[4], cfg.v[a[0]], func() -> void:
			cfg.v[a[0]] = items[n].value
			_tuned(), a[2])


func _general_rows(_menu: Menu) -> void:
	if stage.link != null:
		return
	var back := func() -> void: menu.show_settings(menu.show_pause if stage.on and not held else show_main)
	menu.add(Row.BUTTON, "TIMES AND TRUE SIZES", func() -> void:
		toggle_times()
		menu.say("TIMES " + ("ON" if hud.show_times else "OFF")), "Frames per second, step time, and the circles the rules use")
	menu.add(Row.BUTTON, "TUNING SLIDERS", func() -> void: show_tuning(back))
	menu.add(Row.BUTTON, "ASSET SHEET", func() -> void: show_sheet(back), "Every picture of the game on one page")


func _controls() -> Array:
	var out: Array = []
	for art in 3:
		var parts: Array[String] = []
		for pair: Array in stage.dev.names(0, art):
			parts.append("%s: %s" % [pair[0], pair[1]])
		out.append(Look.ARTS[art] + " -  " + ",   ".join(parts))
	if touch.enabled:
		out.append("The pause button is at the top right.")
	else:
		out.append("SECOND PLAYER: arrows run and jump, Enter cuts or draws.")
		out.append("P: pause.   R: watch the point again.   K: tuning.   L: times." if stage.dev.web else "Esc: pause.   R: watch the point again.   F1: tuning.   F3: times.")
	return out


func _wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg.file))
	var keep_file := cfg.file
	cfg.v = Settings.DEFAULT.duplicate()
	cfg.file = keep_file
	_prefs()


func show_tuning(back := Callable()) -> void:
	if not back.is_valid():
		back = show_main
		if page == "pause":
			back = menu.show_pause
		elif stage.on and not held:
			back = resume
	stage.paused = true
	var cols := 2 if menu.big() else 1
	menu.open("tuning", "TUNING", back, {"dim": stage.on, "area": Rect2(145 if cols == 2 else 560, 236, 1630 if cols == 2 else 800, 820), "cols": cols, "width": 800.0, "title_at": Vector2(960, 150), "tip_at": Vector2(960, 1062), "tip_align": 1})
	for n in Settings.SLIDERS.size():
		var s: Array = Settings.SLIDERS[n]
		var i := menu.slider(s[1], s[2], s[3], s[4], cfg.v[s[0]], func() -> void:
			cfg.v[s[0]] = items[n].value
			_tuned(), "The speed and the aim help change at once, the rest from the next point on.")
		i.percent = false
		i.digits = s[5]
	menu.add(Row.BUTTON, "COPY THE VALUES AS TEXT", func() -> void:
		DisplayServer.clipboard_set(cfg.tuning_text())
		menu.say("COPIED"))
	menu.add(Row.BUTTON, "BACK TO THE FIRST VALUES", func() -> void:
		for n in Settings.SLIDERS.size():
			var k: String = Settings.SLIDERS[n][0]
			cfg.v[k] = Settings.DEFAULT[k]
			items[n].value = cfg.v[k]
			items[n].queue_redraw()
		_tuned())
	menu.add(Row.BUTTON, "DONE", back, "", Look.OK)
	menu.ready_page(0)


func _tuned() -> void:
	cfg.save()
	if stage.link != null:
		return
	stage.dev.help = cfg.v.aim_help
	if stage.m != null and not stage.m.setup.pure:
		stage.m.setup.tune.jump_hit = cfg.v.jump_hit
		stage.m.setup.tune.heat = cfg.v.heat
	menu.queue_redraw()


func show_end() -> void:
	var m := stage.m
	var game: int = 0 if m.setup.duel else m.setup.arts[0] + 1
	var level := SKILLS.find(stage.skill)
	_advice = ""
	var cols := 2 if menu.big() else 1
	menu.open("end", "", show_main, {"dim": true, "area": Rect2(145 if cols == 2 else 640, 590, 1630 if cols == 2 else 640, 470), "cols": cols, "width": 800.0 if cols == 2 else 640.0, "tip_at": Vector2(960, 1064), "tip_align": 1})
	menu.add(Row.BUTTON, "REMATCH", start_match, "", Look.OK)
	if stage.humans == 1:
		if m.winner() == 0:
			cfg.v.wins |= Settings.win_bit(game, level)
			cfg.save()
			if level < 2:
				menu.add(Row.BUTTON, "NEXT OPPONENT: " + LEVELS[level + 1], _at_level.bind(level + 1), "", Look.GOLD)
		else:
			_advice = stage.advice()
			if level > 0 and m.history.any(func(h: Array) -> bool: return h[1] <= 3 and h[2] > h[1]):
				menu.add(Row.BUTTON, "EASIER OPPONENT: " + LEVELS[level - 1], _at_level.bind(level - 1), "", Look.GOLD)
	_write_score(game, level)
	menu.add(Row.BUTTON, "WATCH THE LAST POINT", func() -> void:
		stage.replay_done = show_end
		replay())
	menu.add(Row.BUTTON, "COPY THE LAST POINT AS CODE", _copy_code)
	menu.add(Row.BUTTON, "OTHER GAME", func() -> void:
		stage.stop()
		show_play())
	menu.add(Row.BUTTON, "MAIN MENU", show_main)
	_lock = 0.8
	menu.ready_page(0)


## one line in the leaderboard per match against the computer
func _write_score(game: int, level: int) -> void:
	if _scored or stage.humans != 1 or stage.m.setup.practice:
		return
	_scored = true
	var m := stage.m
	var mine := 0
	var theirs := 0
	for h: Array in m.history:
		mine += h[1]
		theirs += h[2]
	var won := m.winner() == 0
	var base := maxi(0, mine * 10 - theirs * 5 + (300 if won else 0))
	menu.board.add({"name": Menu.Board.player_name(), "score": roundi(base * [1, 2, 4][level] * float(cfg.v.speed)), "t": roundi(m.steps / 120.0),
		"diff": LEVELS[level].to_lower(), "won": won, "game": GAMES[game], "speed": cfg.v.speed, "aim_help": cfg.v.aim_help,
		"tuned": ["jump_hit", "heat", "aim_help"].any(func(k: String) -> bool: return not is_equal_approx(cfg.v[k], Settings.DEFAULT[k])),
		"code": Code.write(stage.last) if stage.last != null else "", "v": Look.VERSION})


func _at_level(level: int) -> void:
	cfg.v.skill = level
	start_match()


# ---------------------------------------------------------------- the asset sheet and the demo scene

func show_sheet(back: Callable) -> void:
	menu.close()
	_sheet = Sheet.new()
	var list := Assets.new()
	_sheet.entries = list.entries()
	_sheet.ground = list.ground
	_sheet.tree_exited.connect(list.free_all)
	if back.is_valid():
		_sheet.closed = func() -> void:
			_sheet.queue_free()
			_sheet = null
			court.visible = stage.on
			back.call()
	add_child(_sheet)


## one composed moment from the real game, the same on every load: two computer players, fixed seeds, then frozen
func _demo_scene() -> void:
	var p := Match.Setup.new()
	p.arts = [Sim.KATANA]
	p.fighters = [FIGHTERS[0], FIGHTERS[1]]
	stage.turbo = 2.0                        # with this the stage takes fixed seeds for the computer players
	stage.start(p, 0, "hard", 0)
	stage.turbo = 1.0
	stage._rnd.seed = 1
	snd.volume = 0.0
	for n in 12000:
		stage.ready_wait = 0.0
		stage._one_step()
		stage.ball = stage.ball1
		for i in 2:
			stage.feet[i] = stage.feet1[i]
		stage._figures(Sim.DT)
		for e: Array in stage.fx:
			e[2] += Sim.DT
		stage.fx = stage.fx.filter(func(e: Array) -> bool: return e[2] < e[3])
		if stage.g.live != 0:
			stage.trail.append([stage.ball, 0.0])
		for t: Array in stage.trail:
			t[1] += Sim.DT
		while not stage.trail.is_empty() and stage.trail[0][1] > 0.16:
			stage.trail.pop_front()
		var g := stage.g
		if g.over == 0 and g.crossings >= 3 and g.by > 2.6 and g.p[0].y > 0.4 and absf(g.bx - g.p[0].x) < 2.0:
			break
	stage.paused = true
	stage.clock = 1.0
	stage.freeze = 0.0
	stage.shake = 0.0
	stage.art_time = [Stage.HELP_TIME, Stage.HELP_TIME, Stage.HELP_TIME]
	for art in 3:
		stage.served[0][art] = true
	menu.close()


# ---------------------------------------------------------------- keys

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and stage.on and stage.link == null and stage.humans > 0 and not stage.robot.is_valid():
		pause()


## keys do nothing on the page that has just opened
func lock(sec: float) -> void:
	_lock = sec


func _process(dt: float) -> void:
	_lock = maxf(0.0, _lock - dt)
	hud.quiet = page != "" or demo == "scene"


func _input(e: InputEvent) -> void:
	if _sheet != null or demo == "scene":
		return
	stage.dev.note_event(e)
	if e is InputEventMouse:
		stage.dev.mouse = Vector2((e.position.x - Look.LEFT) / Look.M, (Look.FLOOR - e.position.y) / Look.M)
	if not e.is_pressed() or e.is_echo():
		return
	if _lock > 0.0 and page in ["end", "result", "claim"]:        # nobody skips the end screen with the last cut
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
	elif (key == KEY_F1 or key == KEY_K) and stage.link == null:
		if page == "tuning":
			menu.back()
		elif page == "" or page == "pause" or (page == "main" and not held):
			show_tuning()
	elif page == "" and (key == KEY_ESCAPE or key == KEY_P or pad == JOY_BUTTON_START):
		pause()
	elif page != "" and (e.is_action_pressed("ui_cancel") or (pad == JOY_BUTTON_START and page == "pause")):
		menu.back()
	elif page == "" and stage.on and stage.link == null and stage.m.state == Match.POINT and (key == KEY_R or pad == JOY_BUTTON_Y):
		replay()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- pictures behind the pages

## which computer levels have been beaten in which game
func _draw_wins(ci: CanvasItem) -> void:
	var r := Rect2(1150, 262, 640, 310)
	Look.panel(ci, r, Color(Look.BG2, 0.86), Color(Look.LINE, 0.6), 2.0, 22.0)
	Look.text(ci, r.position + Vector2(28, 46), "BEATEN SO FAR", 26, Look.TEXT)
	for s in 3:
		Look.text(ci, r.position + Vector2(300 + s * 130, 92), LEVELS[s], 20, Look.MUTED, 1)
	for g in 4:
		var y := 136.0 + g * 44.0
		Look.text(ci, r.position + Vector2(28, y), GAMES[g], 24, Look.TEXT)
		for s in 3:
			var p := r.position + Vector2(300 + s * 130, y - 9)
			if cfg.has_won(g, s):
				ci.draw_circle(p, 15.0, Color(Look.OK, 0.25), true, -1.0, true)
				ci.draw_polyline(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(-2, 7), p + Vector2(9, -7)]), Look.OK, 4.0, true)
			else:
				ci.draw_circle(p, 4.0, Color(Look.MUTED, 0.6), true, -1.0, true)


func _draw_end(ci: CanvasItem) -> void:
	var m := stage.m
	var w := m.winner()
	var c: Color = Look.side_colors(w).light
	Look.panel(ci, Rect2(410, 60, 1100, 500), Color(Look.BG2, 0.88), Color(c, 0.8), 3.0, 30.0)
	Look.text(ci, Vector2(960, 160), stage.who(w) + " WINS", 92, c, 1)
	var sub := "COMPUTER AGAINST COMPUTER"
	if stage.humans == 2:
		sub = "%s SIDE, PLAYER %d" % ["LEFT" if w == 0 else "RIGHT", w + 1]
	elif stage.humans == 1:
		sub = "YOU BEAT THE COMPUTER" if w == 0 else "THE COMPUTER WAS BETTER THIS TIME"
	Look.text(ci, Vector2(960, 206), sub, 26, Look.MUTED, 1)
	var y := 268.0
	for h: Array in m.history:
		Look.text(ci, Vector2(760, y), Look.ARTS[h[0]], 32, Look.TEXT, 0)
		for i in 2:
			var won: bool = h[1 + i] > h[2 - i]
			Look.text(ci, Vector2(1060 + i * 90, y), str(h[1 + i]), 38, Look.side_colors(i).light if won else Look.MUTED, 1)
		Look.text(ci, Vector2(1105, y - 2), ":", 34, Look.MUTED, 1)
		y += 46.0
	Look.text(ci, Vector2(960, 432), "%d RALLIES, THE LONGEST %d SECONDS" % [m.rallies, roundi(m.longest / 120.0)], 26, Look.TEXT, 1)
	Look.text(ci, Vector2(960, 470), "TOUCHES %d : %d" % [m.hits[0], m.hits[1]], 24, Look.MUTED, 1)
	if _advice != "":
		Look.text(ci, Vector2(960, 526), _advice, 23, Look.GOLD, 1)
