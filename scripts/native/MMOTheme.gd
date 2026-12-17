class_name PantheonTheme
extends RefCounted

const GOLD := Color("#e8c78b")
const CREAM := Color("#f1e9d7")
const JADE := Color("#7dcdb0")
const MUTED := Color("#a5b5b0")
const BG := Color("#101c22")

static func plate(fill: Color, border: Color, radius := 10, inset := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color=fill
	box.border_color=border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left=inset
	box.content_margin_right=inset
	box.content_margin_top=inset
	box.content_margin_bottom=inset
	return box

static func interface_theme() -> Theme:
	var skin := Theme.new()
	skin.default_font=ThemeDB.fallback_font
	skin.default_font_size=17
	skin.set_color("font_color","Label",CREAM)
	skin.set_color("font_color","Button",CREAM)
	skin.set_color("font_hover_color","Button",Color.WHITE)
	skin.set_color("font_disabled_color","Button",MUTED)
	skin.set_stylebox("normal","Button",plate(Color("#213139"),Color("#4b5551"),7,9))
	skin.set_stylebox("hover","Button",plate(Color("#31494b"),GOLD,7,9))
	skin.set_stylebox("pressed","Button",plate(Color("#415749"),GOLD,7,9))
	skin.set_stylebox("disabled","Button",plate(Color("#1a252b"),Color("#333e3f"),7,9))
	skin.set_stylebox("panel","PanelContainer",plate(Color(0.039,0.073,0.089,0.91),Color("#52625c")))
	skin.set_stylebox("panel","ItemList",plate(Color("#142229"),Color("#475955"),6,6))
	skin.set_stylebox("selected","ItemList",plate(Color("#314d4c"),GOLD,4,4))
	skin.set_stylebox("selected_focus","ItemList",plate(Color("#314d4c"),GOLD,4,4))
	skin.set_stylebox("normal","LineEdit",plate(Color("#122128"),Color("#52625c"),7,8))
	skin.set_stylebox("focus","LineEdit",plate(Color("#162930"),GOLD,7,8))
	return skin

static func title(value: String, size := 24, tone := GOLD) -> Label:
	var label := Label.new()
	label.text=value
	label.add_theme_color_override("font_color",tone)
	label.add_theme_font_size_override("font_size",size)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return label

static func paragraph(value: String, size := 16) -> Label:
	var label := title(value,size,CREAM)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

static func button(value: String, action: Callable) -> Button:
	var result := Button.new()
	result.text=value
	result.pressed.connect(action)
	return result

static func panel() -> PanelContainer:
	var result := PanelContainer.new()
	result.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return result

static func bind_rect(node: Control, left: float, top: float, right: float, bottom: float, offsets: Vector4) -> void:
	node.anchor_left=left
	node.anchor_top=top
	node.anchor_right=right
	node.anchor_bottom=bottom
	node.offset_left=offsets.x
	node.offset_top=offsets.y
	node.offset_right=offsets.z
	node.offset_bottom=offsets.w

