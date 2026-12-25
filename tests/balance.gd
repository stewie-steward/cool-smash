extends RefCounted
## Bot against bot. --balance=N plays N matches per art and prints the same figures as the first check.
const Sim := preload("res://rules/sim.gd")
const Match := preload("res://rules/match.gd")
const Bot := preload("res://rules/bot.gd")


## won by a good attack, or lost by a mistake?
static func attack(g: Sim) -> bool:
	if g.why == Sim.WHY_CLOCK:
		return false
	var loser := 1 - g.winner
	var h := g.log_t.size() - 1
	while h >= 0 and g.log_who[h] == loser:
		h -= 1
	if h < 0:
		return false
	var first := h + 1 if h + 1 < g.log_t.size() else -1
	var end := g.log_t[first] if first >= 0 else g.t
	var x := g.log_x[first * 2] if first >= 0 else g.bx
	var sec := (end - g.log_t[h]) * Sim.DT
	var run := absf(x - g.log_x[h * 2 + 1]) - 0.6
	if g.mode == Sim.ARCHER:
		return sec < 0.9
	return sec < 0.55 or run / maxf(0.05, sec - 0.2) > 0.6 * Sim.RUN


static func play(art: int, s: int, skills: Array, fighters: Array, st: Dictionary) -> int:
	var setup := Match.Setup.new()
	setup.arts = [art]
	setup.fighters.assign(fighters)
	var m := Match.new(setup, s % 2)
	var bots: Array[Bot] = []
	for i in 2:
		bots.append(Bot.new(i, skills[i], s * 7919 + i * 104729 + 1, m.g.f[i]))
	var g: Sim = null
	while m.state != Match.DONE:
		if m.state != Match.RALLY:
			m.skip_pause()
			m.step(bots[0].out, bots[1].out)
			continue
		if m.g != g:
			g = m.g
			bots[0].reset()
			bots[1].reset()
		var t0 := Time.get_ticks_usec()
		var a := bots[0].play(g)
		var t1 := Time.get_ticks_usec()
		var b := bots[1].play(g)
		m.step(a, b)
		st.bot_usec = st.get("bot_usec", 0) + t1 - t0
		st.bot_max = maxi(st.get("bot_max", 0), t1 - t0)
		st.steps = st.get("steps", 0) + 1
		if g.over != 0:
			st.n = st.get("n", 0) + 1
			st.t = st.get("t", 0) + g.t
			st.longest = maxi(st.get("longest", 0), g.t)
			st.cross = st.get("cross", 0) + g.crossings
			st.serve = st.get("serve", 0) + int(g.winner == g.server)
			st.attack = st.get("attack", 0) + int(attack(g))
			st.hits = st.get("hits", 0) + g.hits
			if g.t > 14400:
				st.endless = st.get("endless", 0) + 1
			var again := Match.Player.new(m.rec)
			if st.n % 10 == 0:               # the record must end in the same state
				var c := m.rec.start()
				while again.next():
					c.step(again.o[0], again.o[1])
				st.replays = st.get("replays", 0) + 1
				st.replays_ok = st.get("replays_ok", 0) + int(c.state_hash() == m.rec.end_hash)
	st.matches = st.get("matches", 0) + 1
	st.points = st.get("points", 0) + m.rallies
	return m.winner()


static func run(n: int) -> bool:
	var ok := true
	for art in 3:
		var st := {}
		for s in n:
			play(art, s + 1, ["hard", "hard"], ["even", "even"], st)
		var better := {}
		for pair: Array in [["hard", "normal"], ["normal", "easy"]]:
			var w := 0
			for s in n:
				var flip := s % 2 == 1
				var x := play(art, 5000 + s, [pair[1], pair[0]] if flip else pair, ["even", "even"], {})
				w += int(x == (1 if flip else 0))
			better[" beats ".join(pair)] = "%d%%" % (100 * w / n)
		var fw := 0
		for s in n:
			var flip := s % 2 == 1
			fw += int(play(art, 9000 + s, ["hard", "hard"], ["iwao", "renji"] if flip else ["renji", "iwao"], {}) == (1 if flip else 0))
		var c: float = st.n
		print("BALANCE %s: %d matches, %d rallies: crossings %.1f, %.1f s, longest %.0f s, serve %.0f%%, mistakes %.1f%%, touches %.1f, points per match %.1f" % [["classic", "katana", "archer"][art], n, st.n, st.cross / c, st.t / c / 120, st.longest / 120.0, 100 * st.serve / c, 100 - 100 * st.attack / c, st.hits / c, st.points / float(n)])
		print("        %s, renji against iwao %d%%, bot %.4f ms per step, at most %.2f ms, records %d of %d equal" % [better, 100 * fw / n, st.bot_usec / 1000.0 / st.steps, st.bot_max / 1000.0, st.get("replays_ok", 0), st.get("replays", 0)])
		ok = ok and st.get("endless", 0) == 0 and st.get("replays_ok", 0) == st.get("replays", 0)
	print("BALANCE ", "OK" if ok else "FAILED")
	return ok
