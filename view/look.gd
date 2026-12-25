extends RefCounted
## Title, colours and small helpers of the picture.
const TITLE := "Cool Smash"              ## the only place for the name of the game
const CODE := "CSM"                      ## replay codes start with it
const VERSION := "0.1"

const BG0 := Color("0c3a44")
const BG1 := Color("06222a")
const BG2 := Color("020c10")
const TEXT := Color("e6fffd")
const MUTED := Color("7fb8bd")
const ACCENT := Color("5ff3ff")
const PANEL := Color("0d3c47")
const LINE := Color("2fd0e0")
const DANGER := Color("ff6a6a")
const OK := Color("7dffcf")
const GOLD := Color("ffc04d")

const ARTS: Array[String] = ["CLASSIC", "KATANA", "ARCHER"]
const NAMES := {"renji": "RENJI", "iwao": "IWAO", "even": "EVEN", "shiori": "SHIORI", "kaede": "KAEDE"}

## screen: 150 pixels are one metre, the floor lies 118 pixels above the lower edge
const M := 150.0
const LEFT := 60.0
const FLOOR := 962.0

static var font: FontVariation


static func setup() -> void:
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.7
	font.spacing_glyph = 1


static func at(x: float, y: float) -> Vector2:
	return Vector2(LEFT + x * M, FLOOR - y * M)


## plates, dark plates, cloth, light, outline of each side
static func side_colors(side: int) -> Dictionary:
	if side == 0:
		return {"plate": Color("dfe7ec"), "plate2": Color("9fb0bb"), "cloth": Color("27313d"), "light": Color("5ff3ff"), "line": Color("0a1218"), "sash": Color("2f6f86")}
	return {"plate": Color("6b343f"), "plate2": Color("40222b"), "cloth": Color("241d26"), "light": Color("ff5564"), "line": Color("b0424e"), "sash": Color("8a1f30")}


static func heat_color(crossings: int) -> Color:
	var h := clampf(crossings / 10.0, 0.0, 1.0)
	if h < 0.5:
		return Color("2fc7d8").lerp(Color("f2ffff"), h * 2.0)
	return Color("f2ffff").lerp(Color("c08bff"), h * 2.0 - 1.0)


## one line of text. align: 0 left, 1 centre, 2 right; at = that point of the base line
static func text(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color, align := 0, shadow := true) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(w * 0.5 * align, 0)
	if shadow:
		ci.draw_string(font, p + Vector2(0, maxf(2.0, size * 0.05)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(BG2, 0.85 * col.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


## panel with two cut corners: top left and bottom right
static func panel(ci: Variant, r: Rect2, fill: Color, ring: Color, width := 2.0, cut := 14.0) -> void:
	var a := r.position
	var b := r.end
	var pts := PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + cut)])
	ci.draw_colored_polygon(pts, fill)
	if ring.a > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, ring, width, true)
