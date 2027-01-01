extends Node
## A match from the play hub: joins it, runs the look ahead and puts together what the stage draws.
## Nothing here changes the match. Every wish goes to the server and counts when it comes back.
const Net := preload("res://net/net.gd")
const Ahead := preload("res://view/ahead.gd")
const Versus := preload("res://rules/versus.gd")
const Match := preload("res://rules/match.gd")
const Sim := preload("res://rules/sim.gd")
const Bot := preload("res://rules/bot.gd")
const Look := preload("res://view/look.gd")
const Row := preload("res://menu/row.gd")

var app                                  ## the App
var stage                                ## the Stage
var net := Net.new()
var see := Ahead.new()
var shown: Sim                           ## for the picture: the own fighter from the copy ahead, the other one as confirmed
var names: Array[String] = ["", ""]
var robot := 0.0                         ## tests: plays by itself for so many seconds
var _g: Sim
var _mind: Bot
var _rate := 1.0
var _low := 9.0
var _low_time := 0.0
var _time := 0.0
var _over := 0.0                         ## seconds since the end
var _told := false
var _ask_in := 0.0                       ## seconds until the page about the missing player may come (again)
var _wants_out := 0.0
var _slow := 0.0                         ## seconds the server has been silent


func join(id: String) -> void:
	net.process_priority = -10
	net.on_init = _begin
	net.on_input = see.confirm
	net.on_tick = _tick
	net.on_hash = func() -> String: return str(see.real.state_hash())
	net.changed.connect(_changed)
	net.finished.connect(func(_r: Variant) -> void: _changed())
	see.sample = _sample
	see.send = func(d: Variant) -> bool: return net.input(d)
	add_child(net)
	app.menu.show_wait("JOINING THE MATCH", "", net.back_to_hub)
	net.join(id)


func other() -> int:
	return 1 - see.me


func _begin(st: Dictionary) -> int:
	for i in 2:
		var p: Dictionary = st.players[i] if i < st.players.size() else {}
		names[i] = str(p.get("name", "")).strip_edges().left(24)
		if names[i] == "":
			names[i] = "PLAYER %d" % (i + 1)
	see.start(st)
	shown = Sim.new(0, 0, see.real.m.g.f[0], see.real.m.g.f[1], see.real.m.setup.tune)
	_g = null
	_told = false
	_over = 0.0
	_mind = Bot.new(see.me, "hard", randi(), see.soon.m.g.f[see.me])
	see.frame(0.0, 0.0)
	compose()
	stage.join(self)
	return roundi(st.turnMs / 1000.0 / Sim.DT)


func _tick() -> void:
	see.step_real()
	if robot > 0.0 and see.real.t % 240 == 0:
		print("MP slot %d tick %d hash %d" % [net.you, see.real.t, see.real.state_hash()])


## what the player holds now, asked once for every tick
func _sample(v: Versus) -> Array:
	var g := v.m.g
	if g != _g:
		_g = g
		stage.dev.reset()
		_mind.f = g.f[see.me]
		_mind.reset()
	var o: Sim.Order
	if robot > 0.0:
		o = _mind.play(g) if v.m.state == Match.RALLY and v.ready <= 0 and v.back <= 0 else Sim.Order.new()
	else:
		o = stage.dev.order(see.me, g)
	stage.orders[see.me] = o
	return [(o.mx + 1) | (4 if o.up else 0) | (8 if o.down else 0) | (16 if o.act else 0), roundi(o.ax * 1000), roundi(o.ay * 1000)]


## every frame, called by the stage
func step(dt: float) -> void:
	_time += dt
	if net.st.is_empty():
		return
	# a line that was slow once leaves a turn in store for good: play it out a little faster
	_low = minf(_low, net.behind())
	_low_time += dt
	if _low_time > 1.5:
		_rate = 1.05 if _low >= 0.05 else 1.0
		_low = 9.0
		_low_time = 0.0
	see.behind = net.behind()
	if net.pump(dt * _rate) > 60:            # after a reconnect: nobody wants to hear all of it at once
		see.events.clear()
	see.frame(dt, net.alpha())
	compose()
	_slow = _slow + dt if see.soon.t - see.real.t >= Ahead.MOST - 2 else 0.0
	_pages(dt)


## the rally as it is shown. What the ball did is taken from its own time
func compose() -> void:
	var real := see.real.m.g
	var soon := see.soon.m.g
	var ahead := see.phase == Ahead._phase_of(see.soon)
	var a := soon if ahead else real
	var s := shown
	var i := see.info
	s.mode = a.mode
	s.server = a.server
	s.tune = a.tune
	s.f = a.f
	s.live = i & 1
	s.side = i >> 1 & 1
	s.touches = i >> 2 & 7
	s.crossings = i >> 8 & 0xFFF
	s.stuck = i >> 20 & 0xFFF
	s.over = 1 - see.phase % 2
	s.winner = real.winner
	s.why = real.why
	s.t = maxi(0, a.t - int((see.soon.t if ahead else see.real.t) - see.ball_t))
	s.bx = see.ball.x
	s.by = see.ball.y
	s.stick = a.stick.slice(0, s.stuck)
	s.p[see.me].take(soon.p[see.me])
	s.p[other()].take(real.p[other()])
	s.shots.clear()
	for from: Sim in [soon, real]:
		var back := ((see.soon.t - see.mine_t) if from == soon else (see.real.t - see.your_t)) * Sim.DT
		for q in from.shots:
			if (q.who == see.me) == (from == soon):
				var c := Sim.Shot.new()
				c.take(q)
				c.x -= c.vx * back
				c.y -= c.vy * back
				s.shots.append(c)


# ---------------------------------------------------------------- pages

func hub() -> void:
	net.back_to_hub()


## a page that comes by itself: no key that was meant for the game may press its button
func _wait_page(title: String, text: String) -> void:
	app.menu.show_wait(title, text, hub)
	get_viewport().gui_release_focus()


func _changed() -> void:
	var page: String = app.menu.page
	match net.state:
		"waiting":
			_wait_page("WAITING FOR " + _short(other()), "The match starts as soon as both have the game open.")
		"running":
			if page == "wait":
				app.menu.close()
		"lost":
			if net.updating:
				_wait_page("SERVER IS UPDATING", "The match continues in a moment.")
			else:
				_wait_page("CONNECTION LOST", "Connecting again. The match waits for you.")
		"failed":
			_wait_page("NO MATCH", net.message)
		"ended":
			if page == "wait":
				app.menu.close()


func _short(i: int) -> String:
	return names[i].to_upper()


## Esc, or the button at the top right
func ask_leave() -> void:
	if app.menu.page != "" or see.real.over():
		return
	if see.real.can_claim(see.me):
		_ask_in = 0.0                        # nobody has to give a match away to a player who is gone
	else:
		app.menu.show_leave("%s wins if you leave." % names[other()], leave)


func leave() -> void:
	app.menu.close()
	if net.input("leave"):
		_wants_out = 4.0                     # it counts when it comes back
	else:
		hub()


func _claim() -> void:
	app.menu.close()
	_ask_in = 3.0
	net.input("claim")


func _stay() -> void:
	app.menu.close()
	_ask_in = 20.0


func _pages(dt: float) -> void:
	var v := see.real
	if robot > 0.0:
		_robot()
	if v.over() or (net.state == "ended" and net.behind() <= 0.0):
		if not _told:
			_told = true
			net.end(result())
		_over += dt
		if _over > (1.6 if v.how == Versus.PLAYED else 0.3) and app.menu.page != "result":
			_show_result()
		return
	if _wants_out > 0.0:
		_wants_out -= dt
		if _wants_out <= 0.0:
			hub()
	_ask_in = maxf(0.0, _ask_in - dt)
	if v.can_claim(see.me):
		if app.menu.page == "" and _ask_in <= 0.0:
			app.menu._match_page("claim", "%s IS GONE" % _short(other()), _stay)
			app.menu.label("The match waits. You can go on waiting, or take the win.")
			var stay: Row = app.menu.add(Row.BUTTON, "KEEP WAITING", _stay, "", Look.OK)
			app.menu.add(Row.BUTTON, "TAKE THE WIN", _claim, "", Look.GOLD)
			app.menu.ready_page(app.menu.items.find(stay))
			app.lock(0.8)
	else:
		_ask_in = 0.0
		if app.menu.page == "claim":
			app.menu.close()


## the rounds as [art, points left, points right], also the one that was not played to its end
func _rounds() -> Array:
	var m := see.real.m
	var out: Array = m.history.duplicate(true)
	if see.real.how != Versus.PLAYED and m.history.size() <= m.round_no and m.points[0] + m.points[1] > 0:
		out.append([m.art(), m.points[0], m.points[1]])
	return out


func result() -> Dictionary:
	var v := see.real
	return {"winner": v.winner() if v.over() else -1, "rounds": v.m.rounds.duplicate(), "points": _rounds().map(func(h: Array) -> Array: return [h[1], h[2]]), "how": ["played", "left", "claimed"][v.how]}


func _show_result() -> void:
	var v := see.real
	var rows: Array = []
	var rounds := _rounds()
	for n in rounds.size():
		var h: Array = rounds[n]
		rows.append(["ROUND %d, %s" % [n + 1, Look.ARTS[h[0]]], "%d : %d" % [h[1], h[2]]])
	var title := "THE MATCH IS OVER"
	if v.over():
		title = "YOU WIN" if v.winner() == see.me else "%s WINS" % _short(v.winner())
		rows.push_front(["%s : %s" % [_short(0), _short(1)], "%d : %d" % [v.m.rounds[0], v.m.rounds[1]]])
		if v.how == Versus.LEFT:
			rows.append(["%s left the match" % names[1 - v.winner()], ""])
		elif v.how == Versus.CLAIMED:
			rows.append(["%s was gone too long" % names[1 - v.winner()], ""])
		if v.how == Versus.PLAYED:
			rows.append(["%d rallies, the longest %d seconds" % [v.m.rallies, roundi(v.m.longest / 120.0)], ""])
	app.menu.show_result(title, rows, hub)
	app.lock(0.8)


## one line over the court while somebody is missing, or while the server is silent
func note() -> String:
	var v := see.real
	if v.over() or net.state != "running":
		return ""
	if v.back > 0:
		if v.silence(other()) > Versus.SILENT:
			return "WAITING FOR %s: %d" % [_short(other()), maxi(0, ceili((Versus.CLAIM - v.silence(other())) / 120.0))]
		return "GET READY"
	return "SLOW CONNECTION" if _slow > 0.6 else ""


func gone(i: int) -> bool:
	return i < net.online.size() and not net.online[i]


# ---------------------------------------------------------------- tests

func _robot() -> void:
	if _time < robot and not (see.real.over() and _over > 2.5):
		return
	var a: Dictionary = see.stats
	var f := maxf(1.0, a.frames)
	print("FEEL slot %d: ahead %d ms, inputs %d, late %d (at most %d ms), own fighter put right %d (at most %.2f m), ball %d (at most %.2f m), %.2f ms a frame (at most %.1f), %d frames, points %s, rounds %s, desync %s" % [
		net.you, roundi(a.lead / f / 0.12), a.inputs, a.late, roundi(a.latest / 0.12), a.me_fixes, a.me_far, a.ball_fixes, a.ball_far, a.usec / 1000.0 / f, a.usec_most / 1000.0, a.frames, see.real.m.points, see.real.m.rounds, net.desync])
	robot = 0.0
	if not OS.has_feature("web"):
		get_tree().quit(1 if net.desync else 0)
