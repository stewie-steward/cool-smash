extends RefCounted
## Replays recorded rallies and compares the number of the final state. Runs in every build: --selftest, or ?selftest in the browser.
const Sim := preload("res://rules/sim.gd")
const VersusTest := preload("res://tests/versus.gd")
const Feel := preload("res://tests/feel.gd")


## one tape: [rallies, equal, steps, milliseconds, first difference]
static func tape(path: String, tune: Sim.Tune) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return [0, 0, 0, 0.0, "file is missing: " + path]
	var n := 0
	var same := 0
	var steps := 0
	var usec := 0
	var diff := ""
	while f.get_position() < f.get_length():
		var h := f.get_line().split(" ")
		var count := int(h[6])
		var orders: Array[Array] = [_orders(f), _orders(f)]
		var a: Array[Sim.Order] = []
		var b: Array[Sim.Order] = []
		a.assign(orders[0])
		b.assign(orders[1])
		var g := Sim.new(["classic", "katana", "archer"].find(h[1]), int(h[2]), Sim.fighter(h[3]), Sim.fighter(h[4]), tune)
		var t0 := Time.get_ticks_usec()
		for i in count:
			g.step(a[i], b[i])
		usec += Time.get_ticks_usec() - t0
		n += 1
		steps += count
		if g.state_hash() == int(h[5]):
			same += 1
		elif diff == "":
			diff = "%s -> %d" % [" ".join(h), g.state_hash()]
	return [n, same, steps, usec / 1000.0, diff]


static func _orders(f: FileAccess) -> Array:
	var out := []
	for r in f.get_16():
		var n := f.get_16()
		var k := f.get_8()
		var o := Sim.Order.new()
		o.mx = (k & 3) - 1
		o.up = k & 4 != 0
		o.down = k & 8 != 0
		o.act = k & 16 != 0
		if k & 64:
			o.ax = f.get_double()
			o.ay = f.get_double()
		for i in n:
			out.append(o)
	return out


static func run() -> bool:
	var ok := true
	var old := Sim.Tune.new()            # the first set of numbers, recorded with another program
	old.jump_hit = 1.2
	old.jump_min = 0.3
	for e in [["res://tests/tape-old.bin", old], ["res://tests/tape-new.bin", Sim.Tune.new()]]:
		var r := tape(e[0], e[1])
		print("SELFTEST %s: %d of %d rallies equal, %d steps, %.4f ms per step %s" % [e[0].get_file(), r[1], r[0], r[2], r[3] / maxf(1, r[2]), r[4]])
		ok = ok and r[0] > 0 and r[0] == r[1]
	ok = VersusTest.run() and ok
	ok = Feel.check() and ok
	print("SELFTEST ", "OK" if ok else "FAILED")
	return ok
