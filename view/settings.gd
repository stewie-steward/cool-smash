extends RefCounted
## Everything that stays between two starts of the game.
const FILE := "user://settings.cfg"
const DEFAULT := {
	"volume": 0.8, "full": false, "calm": false,
	"speed": 1.0, "jump_hit": 1.25, "heat": 0.03, "aim_help": 1.0,
	"wins": 0,                           ## one bit per game and computer level
	"mode": 0, "players": 0, "skill": 0, "left": 0, "right": 1, "equal": false, "pure": false,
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
var file := FILE


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(file) != OK:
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
	c.save(file)


static func win_bit(mode: int, skill: int) -> int:
	return 1 << (mode * 3 + skill)


func has_won(mode: int, skill: int) -> bool:
	return v.wins & win_bit(mode, skill) != 0


func tuning_text() -> String:
	var out: Array[String] = []
	for s: Array in SLIDERS:
		out.append("%s %s" % [s[0].replace("_", " "), String.num(v[s[0]], s[5])])
	return ", ".join(out)
