extends Node
## Start. Without options the game opens. For tests: --selftest, --balance=N, --play=... (see tests/robot.gd)
const App := preload("res://view/app.gd")
const Robot := preload("res://tests/robot.gd")
const Selftest := preload("res://tests/selftest.gd")
const Balance := preload("res://tests/balance.gd")


func _ready() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args():
		o[a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
	if OS.has_feature("web"):                # the same options behind the address: ?play=katana&turbo=4
		for a in str(JavaScriptBridge.eval("location.search")).trim_prefix("?").split("&", false):
			o["--" + a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
	if o.has("--selftest") or o.has("--balance"):
		var ok := Selftest.run()
		if o.has("--balance"):
			ok = Balance.run(maxi(1, int(o["--balance"]))) and ok
		if not OS.has_feature("web"):
			get_tree().quit(0 if ok else 1)
		return
	var app := App.new()
	app.cfg.keep = not o.has("--play")
	app.touch.enabled = o.has("--touch")      # for tests and for a screen that does not say it has touch
	app.touch.forced = app.touch.enabled
	app.touch.log = o.has("--touchlog")
	app.demo = str(o.get("--demo", ""))
	if app.demo != "":
		app.cfg.keep = false
	add_child(app)
	if o.has("--play"):
		var r := Robot.new()
		r.app = app
		r.games = Array(str(o["--play"]).split(","))
		r.shots = o.get("--shots", "")
		r.turbo = float(o.get("--turbo", "6"))
		r.two = o.has("--two")
		r.mouse = o.has("--mouse")
		r.pad = o.has("--pad")
		add_child(r)
