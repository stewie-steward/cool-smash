extends RefCounted
## Everything that stays between two starts of the game.
const FILE := "user://settings.cfg"
const DEFAULT := {
	"volume": 0.8, "full": false, "calm": false,
	"speed": 1.0, "jump_hit": 1.25, "heat": 0.03, "aim_help": 1.0,
	"mode": 0, "players": 0, "skill": 1, "left": 0, "right": 1, "equal": false, "pure": false,
}
## name, text, lowest, highest, step, digits
const SLIDERS := [
	["speed", "GAME SPEED", 0.6, 1.5, 0.05, 2],
	["jump_hit", "JUMP HIT BONUS (CLASSIC)", 1.0, 1.6, 0.05, 2],
	["heat", "HEAT PER PASS OVER THE NET", 0.0, 0.08, 0.005, 3],
	["aim_help", "AIM HELP (ARCHER)", 0.0, 2.0, 0.1, 1],
]

var v := DEFAULT.duplicate()
var keep := true                         ## tests do not touch the file


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) != OK:
		return
	for k: String in DEFAULT:
		var x: Variant = c.get_value("game", k, DEFAULT[k])
		if typeof(x) == typeof(DEFAULT[k]):
			v[k] = x


func save() -> void:
	if not keep:
		return
	var c := ConfigFile.new()
	for k: String in v:
		c.set_value("game", k, v[k])
	c.save(FILE)


func tuning_text() -> String:
	var out: Array[String] = []
	for s: Array in SLIDERS:
		out.append("%s %s" % [s[0], String.num(v[s[0]], s[5])])
	return ", ".join(out)
