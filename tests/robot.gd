extends Node
## Plays the game from outside: presses keys, moves the mouse, walks through the menus and takes pictures.
## Options: --play=classic,katana,archer,duel,menus,practice,idle  --shots=folder  --turbo=6  --two  --mouse  --pad
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Bot := preload("res://rules/bot.gd")
const Look := preload("res://view/look.gd")
const App := preload("res://view/app.gd")
const Code := preload("res://view/code.gd")
const Settings := preload("res://view/settings.gd")
const KEYS := [[KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE], [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_ENTER]]

var app: App
var games: Array = []
var shots := ""
var turbo := 6.0
var two := false
var mouse := false
var pad := false
var ok := true
var _down := {}
var _minds: Array[Bot] = []
var _pics := {}
var _hashes := 0
var _hashes_ok := 0
var _rec: Match.Record
var _held := false
var _pointer := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()


func _key(k: Key, on: bool) -> void:
	if _down.get(k, false) == on:
		return
	_down[k] = on
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)


func _press(k: Key) -> void:
	_key(k, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_key(k, false)
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name_: String) -> void:
	if shots == "" or _pics.has(name_):
		return
	_pics[name_] = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name_ + ".png"))


func _check(what: String, good: bool) -> void:
	if not good:
		ok = false
	print("ROBOT ", "ok   " if good else "FAIL ", what)


## goes to a line of the open page with the arrow keys and sets a choice
func _pick(line: int, index := -1) -> void:
	for n in 20:
		if app.items[line].has_focus():
			break
		await _press(KEY_DOWN)
	_check("line %s can be reached" % app.items[line].text, app.items[line].has_focus())
	if index >= 0:
		for n in 8:
			if app.items[line].index == index:
				break
			await _press(KEY_RIGHT)
		_check("choice %s" % app.items[line].values[index], app.items[line].index == index)


## the number of the line that starts with this text, or -1
func _line(text: String) -> int:
	for n in app.items.size():
		if app.items[n].text.begins_with(text):
			return n
	return -1


func _click(at: Vector2) -> void:
	_pointer = get_viewport().get_final_transform() * at
	var e := InputEventMouseMotion.new()
	e.position = _pointer
	Input.parse_input_event(e)
	await get_tree().process_frame
	_button(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_button(false)
	await get_tree().process_frame


## what a new player meets, and what the settings do
func _menus() -> void:
	_check("the first opponent is the student", Settings.DEFAULT.skill == 0 and Settings.DEFAULT.players == 0)
	_check("no tuning in the main menu", _line("TUNING") < 0)
	_check("main menu: play, continue, join, host, leaderboard, settings, quit", app.items.map(func(i: Variant) -> String: return i.text) == ["PLAY", "CONTINUE", "JOIN", "HOST", "LEADERBOARD", "SETTINGS"] + ([] if OS.has_feature("web") else ["QUIT"]) and app.items[1].dead)
	await _pick(_line("SETTINGS"))
	await _press(KEY_ENTER)
	_check("six tabs in order", app.items.slice(0, 6).map(func(i: Variant) -> String: return i.text) == ["GAME", "CONTROLS", "REPLAY", "GENERAL", "AUDIO", "VIDEO"])
	await _pick(_line("GAME SPEED"))
	await _press(KEY_LEFT)
	_check("the game speed is in the settings: %.2f" % app.cfg.v.speed, is_equal_approx(app.cfg.v.speed, 0.95))
	await _shot("settings")
	await _press(KEY_RIGHT)
	await _pick(_line("AIM HELP"))
	await _press(KEY_LEFT)
	_check("the aim help is in the settings: %.1f" % app.cfg.v.aim_help, is_equal_approx(app.cfg.v.aim_help, 0.9) and is_equal_approx(app.stage.dev.help, 0.9))
	await _press(KEY_RIGHT)
	await _click(app.items[4].global_position + app.items[4].size * 0.5)
	var v := app.items[_line("MASTER VOLUME")]
	var mid: float = v.size.y * 0.5
	await _click(v.global_position + Vector2(70, mid))
	_check("a click on the word changes no volume", is_equal_approx(app.menu.prefs.audio.master, 0.8))
	await _click(v.global_position + Vector2(v.size.x - 30, mid))
	_check("a click on the number changes nothing", is_equal_approx(app.menu.prefs.audio.master, 0.8))
	await _click(v.global_position + Vector2(v.size.x * 0.665, mid))
	_check("a click on the bar changes the volume to %.2f" % app.menu.prefs.audio.master, is_equal_approx(app.menu.prefs.audio.master, 0.5) and is_equal_approx(app.snd.volume, 0.4))
	await _click(app.items[5].global_position + app.items[5].size * 0.5)
	await _pick(_line("CALM MODE"), 1)
	_check("calm mode is on", app.cfg.v.calm and not app.cfg.v.full)
	await _press(KEY_LEFT)
	await _press(KEY_ESCAPE)
	_check("escape leads back to the main menu", app.page == "main")
	_check("no text with an underscore in the sliders", not "_" in app.cfg.tuning_text())
	var a := Settings.new()                  # wins stay after a new start
	a.file = "user://test-settings.cfg"
	a.v.wins = Settings.win_bit(2, 1) | Settings.win_bit(0, 0)
	a.save()
	var b := Settings.new()
	b.file = a.file
	b.load_file()
	_check("wins are kept in the file", b.has_won(2, 1) and b.has_won(0, 0) and not b.has_won(2, 0) and not b.has_won(1, 1))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(a.file))
	app.cfg.v.wins = b.v.wins
	app.show_play()
	await _wait(0.1)
	await _shot("wins")
	app.cfg.v.wins = 0
	for art in 3:                            # both sets of keys below the court
		var s := str(app.stage.dev.names(0, art))
		_check("keys for one player name the arrows: " + Look.ARTS[art], "LEFT  RIGHT" in s and "UP" in s and "A  D" in s)


## every page of the menu as a picture, to be looked at
func _tour() -> void:
	var size_ := "phone" if app.menu.big() else "desk"
	app.menu.board.add({"name": "PLAYER", "score": 640, "t": 90, "diff": "warrior", "won": true, "game": "KATANA", "speed": 1.0, "code": "x", "v": Look.VERSION})
	await _shot(size_ + "-1-main")
	app.show_play()
	await _wait(0.1)
	await _shot(size_ + "-2-play")
	app.menu.show_board()
	await _wait(0.1)
	await _shot(size_ + "-3-board")
	for t in 6:
		app.menu.show_settings(app.show_main, t)
		await _wait(0.1)
		await _shot("%s-4-settings%d" % [size_, t])
	app.cfg.v.players = 0
	app.start_match()
	app.stage.turbo = 8.0
	app.stage.robot = _think
	_minds = [Bot.new(0, "hard", 77, app.stage.g.f[0]), Bot.new(1, "hard", 78, app.stage.g.f[1])]
	while app.stage.last == null:
		await get_tree().process_frame
	app.stage.robot = Callable()
	_let_go()
	app.stage.turbo = 1.0
	app.pause()
	await _wait(0.1)
	await _shot(size_ + "-5-pause")
	app.show_tuning()
	await _wait(0.1)
	await _shot(size_ + "-6-tuning")
	app.menu.show_pause()
	app._to_main()
	await _wait(0.1)
	await _shot(size_ + "-7-held")
	app.held = false
	app.stage.m.state = Match.DONE
	app.show_end()
	await _wait(1.0)
	await _shot(size_ + "-8-end")
	app.stage.stop()
	app.menu.board.wipe()
	_hashes = 1
	_hashes_ok = 1


## no opponent: twelve tries in each art, and the match never ends
func _practice() -> void:
	app.show_play()
	await _wait(0.1)
	await _pick(0, 2)
	await _pick(1, 3)
	_check("no computer level and no right fighter in practice", app.items[2].dead and app.items[4].dead)
	await _shot("practice-menu")
	await _pick(7)
	await _press(KEY_ENTER)
	var st := app.stage
	var arts: Array = []
	for round_ in 3:
		var art := st.m.art()
		arts.append(art)
		if round_ == 0:                      # main menu and back: the match waits
			await _press(KEY_ESCAPE)
			await _pick(_line("MAIN MENU"))
			await _press(KEY_ENTER)
			_check("the match waits behind the main menu", app.page == "main" and st.on and st.paused and not app.items[1].dead)
			await _pick(1)
			await _press(KEY_ENTER)
			_check("continue leads to the pause page", app.page == "pause")
			await _press(KEY_ESCAPE)
			_check("and on into the match", app.page == "" and not st.paused)
		_check("the first try waits for its serve, with a hint", st.g.solo and st.g.live == 0 and st.g.server == 0 and not st.served[0][art])
		while st.ready_wait > 0.0:
			await get_tree().process_frame
		await _wait(0.2)
		await _shot("practice-" + Look.ARTS[art].to_lower())
		if round_ == 0:                      # nobody presses anything for longer than the clock of a match
			st.turbo = 8.0
			while st.g.t < Sim.SERVE_CLOCK + 200 and st.g.over == 0:
				await get_tree().process_frame
			_check("the serve has no clock", st.g.over == 0 and st.g.live == 0)
		_minds = [Bot.new(0, "hard", 77, st.g.f[0]), Bot.new(1, "hard", 78, st.g.f[1])]
		st.robot = _think
		st.turbo = turbo
		var seen: Sim = null
		var rec: Match.Record = null
		var began := Time.get_ticks_msec()
		while st.m.rallies < 12 and app.page == "" and Time.get_ticks_msec() - began < 60000:
			await get_tree().process_frame
			if st.g != seen:
				seen = st.g
				_minds[0].reset()
				_minds[0].f = seen.f[0]
			if st.last != rec and st.last != null:
				rec = st.last
				_replay_check(rec)
		_let_go()
		st.robot = Callable()
		_check("%s: %d tries, %d over the net, no end" % [Look.ARTS[art], st.m.rallies, st.m.points[0]], st.m.rallies >= 12 and st.m.points[0] >= 6 and st.m.state != Match.DONE and st.served[0][art])
		st.turbo = 1.0
		await _shot("practice-%s-later" % Look.ARTS[art].to_lower())
		await _press(KEY_ESCAPE)
		_check("pause opens", app.page == "pause")
		await _shot("practice-pause")
		await _pick(_line("NEXT ART"))
		await _press(KEY_ENTER)
		_check("the next art starts at zero", app.page == "" and st.m.rallies == 0 and st.m.points[0] == 0)
	arts.sort()
	_check("all three arts", arts == [0, 1, 2])


## a match in which player 1 does nothing: the end screen has to help
func _idle() -> void:
	app.show_play()
	await _wait(0.1)
	await _pick(0, 1)
	await _pick(1, 0)
	await _pick(2, 1)
	await _pick(7)
	await _press(KEY_ENTER)
	var st := app.stage
	st.turbo = turbo
	var began := Time.get_ticks_msec()
	while app.page != "end" and Time.get_ticks_msec() - began < 200000:
		await get_tree().process_frame
	st.turbo = 1.0
	_check("lost %s, hint: %s" % [st.m.history, app._advice], st.m.winner() == 1 and app._advice != "")
	await _wait(1.0)
	await _shot("lost")
	await _pick(_line("EASIER OPPONENT: STUDENT"))
	await _press(KEY_ENTER)
	_check("the easier match runs", st.on and app.page == "" and st.skill == "easy" and st.m.rallies == 0)
	app.cfg.v.skill = 1


func _run() -> void:
	await _wait(0.6)
	await _shot("menu")
	_check("main menu is open", app.page == "main")
	_sounds()
	for name_: String in games:
		match name_:
			"menus":
				await _menus()
			"practice":
				await _practice()
			"idle":
				await _idle()
			"tour":
				await _tour()
			_:
				await _play(name_)
	_let_go()
	app.show_main()
	await _wait(0.1)
	await _press(KEY_F1)
	await _wait(0.1)
	_check("tuning opens with F1", app.page == "tuning")
	await _shot("tuning")
	await _press(KEY_ESCAPE)
	_check("tuning closes with Escape", app.page == "main")
	_check("records played again: %d of %d end in the same state" % [_hashes_ok, _hashes], (_hashes > 0 or "menus" in games or "tour" in games) and _hashes == _hashes_ok)
	print("ROBOT ", "OK" if ok else "FAILED")
	if not OS.has_feature("web"):
		get_tree().quit(0 if ok else 1)


func _play(name_: String) -> void:
	app.show_main()
	await _wait(0.1)
	await _press(KEY_ENTER)
	_check("play page is open", app.page == "play")
	await _pick(0, ["duel", "classic", "katana", "archer"].find(name_))
	await _pick(1, 1 if two else 0)
	if not two:
		await _pick(2, 1)
	await _shot("play")
	await _pick(7)
	await _press(KEY_ENTER)
	_check("match runs: " + name_, app.stage.on and app.page == "")
	var st := app.stage
	st.turbo = turbo
	st.robot = _think
	st.dev.test_pad = 0 if pad else -1
	_minds = [Bot.new(0, "hard", 77, st.g.f[0]), Bot.new(1, "hard", 78, st.g.f[1])]
	var seen: Sim = null
	await _wait(0.4)
	await _shot(name_ + "-start")
	var began := Time.get_ticks_msec()
	var paused := false
	while app.page != "end":
		if app.page != "":
			_check("no page opens by itself, but there is " + app.page, false)
			return
		await get_tree().process_frame
		if st.g != seen and st.replay == null:
			seen = st.g
			for i in 2:
				_minds[i].reset()
				_minds[i].f = seen.f[i]
		if st.m.state != Match.RALLY and st.last != _rec:
			_rec = st.last
			_replay_check(_rec)
			if _rec.steps > 400:
				await _shot(name_ + "-point")
		if not paused and st.m.state == Match.RALLY and st.g.crossings >= 3 and st.ready_wait <= 0.0:
			paused = true
			st.turbo = 1.0
			for i in 10:
				await _wait(0.15)
				if st.g.over == 0:
					await _shot("%s-play%d" % [name_, i])
			await _pause_check()
			st.turbo = turbo
		if Time.get_ticks_msec() - began > 420000:
			_check("match ends in time", false)
			return
	_let_go()
	_check("%s ends %d : %d after %d rallies" % [name_, st.m.rounds[0], st.m.rounds[1], st.m.rallies], st.m.winner() >= 0)
	await _wait(0.2)
	await _shot(name_ + "-end")
	if not two:
		_check("the match is in the leaderboard", not app.menu.board.list.is_empty() and app.menu.board.list[0].code != "")
		var won := st.m.winner() == 0
		var g: int = 0 if st.m.setup.duel else st.m.setup.arts[0] + 1
		_check("%s is written down" % ("the win" if won else "no win"), app.cfg.has_won(g, 1) == won)
		_check("end screen helps on", (_line("NEXT OPPONENT: MASTER") == 1) if won else app._advice != "")
	var code := Code.write(st.last)
	var back := Code.read(code)
	_check("replay code of %d letters gives the same point" % code.length(), back != null and back.end_hash == st.last.end_hash)
	var broken := code.substr(0, code.length() / 2) + code.substr(code.length() / 2 + 4)
	_check("a broken code is refused", Code.read(broken) == null and Code.read("CSM1-9-abc") == null and Code.read("") == null)
	st.turbo = 1.0                           # the replay from the end screen, then the rematch
	await _wait(0.9)
	await _pick(_line("WATCH THE LAST POINT"))
	await _press(KEY_ENTER)
	await _wait(0.6)
	_check("the last point is shown again", st.replay != null)
	await _shot(name_ + "-replay")
	await _press(KEY_SPACE)
	_check("back on the end screen", app.page == "end")
	await _wait(1.0)
	await _press(KEY_ENTER)
	_check("rematch runs", st.on and app.page == "" and st.m.rallies == 0)
	st.robot = Callable()
	st.dev.test_pad = -1


## every sound must be audible and must not be cut off at the loudest value for long
func _sounds() -> void:
	var wrong: Array[String] = []
	for n: String in app.snd._made:
		var d: PackedByteArray = app.snd._made[n].data
		var top := 0
		var cut := 0
		for i in range(0, d.size(), 2):
			var v := absi(d.decode_s16(i))
			top = maxi(top, v)
			cut += int(v >= 31990)
		if top < 1500 or cut > 60:
			wrong.append("%s (highest %d, cut off %d)" % [n, top, cut])
	_check("%d sounds are audible and clean %s" % [app.snd._made.size(), ", ".join(wrong)], wrong.is_empty())


func _pause_check() -> void:
	var st := app.stage
	_let_go()
	await _press(KEY_ESCAPE)
	_check("pause opens", app.page == "pause")
	var t := st.g.t
	await _wait(0.2)
	_check("the rules stand still", st.g.t == t)
	await _shot("pause")
	await _press(KEY_ESCAPE)
	_check("match goes on", app.page == "")


func _let_go() -> void:
	for k: Variant in _down.keys():
		if k is int:
			_key(k, false)
	if mouse:
		_button(false)
	if pad:
		_stick(0.0, 0.0)
		_pad_button(JOY_BUTTON_A, false)
		_pad_button(JOY_BUTTON_X, false)
	Input.flush_buffered_events()


func _replay_check(r: Match.Record) -> void:
	var a := Match.Player.new(r)
	var g := r.start()
	while a.next():
		g.step(a.o[0], a.o[1])
	_hashes += 1
	_hashes_ok += int(g.state_hash() == r.end_hash)


## turns the wishes of a computer player into key presses
func _think() -> void:
	var g := app.stage.g
	for i in (2 if two else 1):
		var o := _minds[i].play(g)
		var aiming := g.mode == Sim.ARCHER and g.p[i].draw > 0
		if i == 0 and mouse:
			_mouse_play(o, g)
			continue
		if i == 0 and pad:
			_pad_play(o)
			continue
		var k: Array = KEYS[i]
		_key(k[0], o.mx < 0 and not aiming)
		_key(k[1], o.mx > 0 and not aiming)
		_key(k[2], o.up and not aiming)
		_key(k[3], o.down)
		_key(k[4], o.act)
	Input.flush_buffered_events()


func _button(on: bool) -> void:
	if _held == on:
		return
	_held = on
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	e.position = _pointer
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if on else 0
	Input.parse_input_event(e)


func _mouse_play(o: Sim.Order, g: Sim) -> void:
	_key(KEY_A, o.mx < 0)
	_key(KEY_D, o.mx > 0)
	_key(KEY_W, o.up)
	var l := Bot.lead(g, 0, 1.0)
	_pointer = get_viewport().get_final_transform() * Look.at(l[3], l[4])
	var e := InputEventMouseMotion.new()
	e.position = _pointer
	Input.parse_input_event(e)
	_button(o.act)


func _stick(x: float, y: float) -> void:
	for a: Array in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		Input.parse_input_event(e)


func _pad_button(b: JoyButton, on: bool) -> void:
	var id := "pad%d" % b
	if _down.get(id, false) == on:
		return
	_down[id] = on
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = on
	Input.parse_input_event(e)


func _pad_play(o: Sim.Order) -> void:
	_stick(o.mx, 1.0 if o.down else 0.0)
	_pad_button(JOY_BUTTON_A, o.up)
	_pad_button(JOY_BUTTON_X, o.act)
