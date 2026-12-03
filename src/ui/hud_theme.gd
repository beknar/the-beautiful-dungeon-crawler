class_name HudTheme
extends RefCounted
## The Act I palette and panel styles from GDD §14.2. Fonts (Cinzel, Alegreya Sans) come with the
## asset import; until then the engine's default font is used.

const BACKGROUND := Color("#0b0908")
const PANEL := Color("#1a1613")
const PANEL_RAISED := Color("#231e19")
const BORDER := Color("#3a3027")
const BORDER_STRONG := Color("#4a3f34")
const TEXT := Color("#e8dfcf")
const TEXT_MUTED := Color("#a89a85")
const TEXT_BRIGHT := Color("#f4ecdf")
const ACCENT := Color("#c9a45c")
const HP := Color("#c4483a")
const HP_BACK := Color("#2a1715")
const RESOURCE := Color("#5d8fe0")
const RESOURCE_BACK := Color("#151d2b")
const DAMAGE_FLASH := Color("#e0503f")
const OVER_LIMIT := Color("#e0503f")   # a weight over the limit

## Item rarity (INV-05): a colour and, for colour-blind players, a corner shape (none, dot, diamond,
## star, crown), Common to Legendary.
const RARITY := [Color("#a89a85"), Color("#6fbf5a"), Color("#5d8fe0"), Color("#b27ae0"), Color("#e0953f")]
const RARITY_SHAPES := ["", "dot", "diamond", "star", "crown"]
## Placeholder icon colours by item kind, until the item art arrives.
const ITEM_KIND := {"weapon": Color("#5a4636"), "unarmed": Color("#5a4636"), "armor": Color("#3f4a52"),
	"shield": Color("#4a4030"), "potion": Color("#5a2f3a"), "food": Color("#4d4a2a"), "ammo": Color("#3a3a3a"),
	"ring": Color("#4a3a5a"), "quest": Color("#5a5030"), "scroll": Color("#55503f"), "material": Color("#3f5045")}

const PANEL_RADIUS := 10
const SLOT_RADIUS := 6
const PILL_RADIUS := 999


static func box(bg: Color, border: Color = BORDER, radius: int = PANEL_RADIUS, border_w: int = 1, margin: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = mini(margin, 6)
	s.content_margin_bottom = mini(margin, 6)
	return s


static func panel(node_name: String, rect: Rect2, margin: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.position = rect.position
	p.size = rect.size
	var s := box(PANEL, BORDER, PANEL_RADIUS, 1, margin)
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", s)
	return p


## Panel-coloured button styles (menus): an accent border on hover, and an accent outline for
## keyboard and gamepad focus.
static func style_button(b: Button, font_size: int = 16) -> void:
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", box(PANEL_RAISED, BORDER_STRONG, SLOT_RADIUS))
	b.add_theme_stylebox_override("hover", box(PANEL_RAISED, ACCENT, SLOT_RADIUS))
	b.add_theme_stylebox_override("pressed", box(PANEL, ACCENT, SLOT_RADIUS))
	b.add_theme_stylebox_override("disabled", box(PANEL, BORDER, SLOT_RADIUS))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), ACCENT, SLOT_RADIUS, 2))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	b.add_theme_color_override("font_focus_color", TEXT_BRIGHT)
	b.add_theme_color_override("font_pressed_color", ACCENT)
	b.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func label(text: String, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
