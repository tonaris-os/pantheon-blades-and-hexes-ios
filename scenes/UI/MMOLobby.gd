extends Control

signal character_opened

const COMPACT_WIDTH := 768.0
const GOLD := Color("#edc783")
const PEARL := Color("#ecddc6")
const MUTED := Color("#ae987e")
const ACCENTS := {
	"greatsword":"#ffae59","samurai":"#ef5872","knight":"#dcd2ab","taoist":"#68bcff",
	"hexer":"#6fc79e","alchemist":"#6fe0c1","mage":"#91c4ff","priest":"#ffdf92",
	"archer":"#78c9b2","berserker":"#ef7958","ninja":"#b89def","jester":"#ec91d6",
}
const ROLE_TAGS := {
	"greatsword":"近戰・破甲爆發","samurai":"近戰・二刀流","knight":"近戰・劍盾重裝",
	"taoist":"中程・符咒御靈","hexer":"遠程・咒術鬼火","alchemist":"中程・鍊成炮擊",
	"mage":"遠程・星穹元素","priest":"遠程・神聖審判","archer":"遠程・投影狙擊",
	"berserker":"近戰・雙斧狂攻","ninja":"近戰・瞬身奇襲","jester":"中遠程・輪盤控場",
}
const STATS := ["力量","體質","敏捷","靈巧","智力","精神"]

class ForgeButton extends Button:
	var lettering: Label
	var _phase := 0.0
	func _ready() -> void:
		for state: String in ["normal","hover","pressed","disabled","focus"]:
			add_theme_stylebox_override(state,StyleBoxEmpty.new())
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		lettering=PantheonTheme.title("踏入萬神紀元",21,Color("#fff0c5"))
		lettering.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		lettering.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		lettering.add_theme_color_override("font_shadow_color",Color("#36221a"))
		lettering.add_theme_constant_override("shadow_offset_y",1)
		add_child(lettering)
		lettering.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _process(delta: float) -> void:
		_phase=fposmod(_phase+delta*0.43,1.0)
		queue_redraw()
	func _draw() -> void:
		var w:=size.x
		var h:=size.y
		if w<25.0 or h<13.0:
			return
		var cut:=minf(11.0,h*0.22)
		var boundary:=PackedVector2Array([Vector2(cut,2),Vector2(w-cut,2),Vector2(w-2,cut),
			Vector2(w-2,h-cut),Vector2(w-cut,h-2),Vector2(cut,h-2),Vector2(2,h-cut),Vector2(2,cut)])
		var bronze:=Color("#905936") if is_hovered() or has_focus() else Color("#71472e")
		draw_polygon(boundary,PackedColorArray([Color("#8e673c"),Color("#a47842"),bronze,Color("#3b2326"),
			Color("#301924"),Color("#3b2026"),Color("#42262a"),bronze]))
		boundary.append(boundary[0])
		draw_polyline(boundary,Color("#c89458"),1.9,true)
		draw_line(Vector2(cut+2,6),Vector2(w-cut-2,6),Color("#f2d09bba"),1.0,true)
		draw_line(Vector2(cut+3,h-6),Vector2(w-cut-3,h-6),Color("#daa04788"),1.0,true)
		var sweep:=lerpf(cut+3,w-cut-3,_phase)
		draw_line(Vector2(maxf(cut+3,sweep-27),4),Vector2(minf(w-cut-3,sweep+27),4),
			Color("#ffe4a1",sin(_phase*PI)*0.94),2.0,true)
		for side in [cut+7,w-cut-7]:
			var at:=Vector2(side,h*0.5)
			draw_colored_polygon(PackedVector2Array([at-Vector2(0,4),at+Vector2(3,0),at+Vector2(0,4),at-Vector2(3,0)]),Color("#dcb276"))

class StatLine extends Control:
	var caption := ""
	var score := 0.0
	var tint := GOLD
	func _draw() -> void:
		var font:=get_theme_font("font")
		var font_size:=get_theme_font_size("font_size")
		var end:=roundi(score)
		var width:=font.get_string_size(str(end),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		draw_string(font,Vector2(0,font_size),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#c8b396"))
		draw_string(font,Vector2(size.x-width,font_size),str(end),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#f7ddad"))
		var y:=size.y-4.0
		draw_rect(Rect2(0,y,size.x,2),Color("#af8b623a"))
		draw_rect(Rect2(0,y,size.x*clampf(score/26.0,0.0,1.0),2),tint)

var _picked := "greatsword"
var _slot := 0
var _slot_buttons: Array[LobbyMedallion] = []
var _role_buttons: Dictionary = {}
var _skill_buttons: Array[LobbyMedallion] = []
var _stat_lines: Array[StatLine] = []
var _skill_index := 0
var _featured: Array[Dictionary] = []
var _stage: ClassMotionPreview
var _temple: LobbyTempleBackdrop
var _brand: Label
var _brand_sub: Label
var _slots: HBoxContainer
var _slot_name: Label
var _role_scroll: ScrollContainer
var _role_row: HBoxContainer
var _motion: HBoxContainer
var _motion_buttons: Array[Button] = []
var _details: Control
var _details_scroll: ScrollContainer
var _wash: TextureRect
var _title: Label
var _tag: Label
var _stats: GridContainer
var _skills: HBoxContainer
var _skill_title: Label
var _skill_desc: Label
var _entry: HBoxContainer
var _name: LineEdit
var _enter: ForgeButton
var _error: Label
var _transition: ColorRect
var _web_name_field: JavaScriptObject
var _web_name_callback: JavaScriptObject
var _lobby_window: Window
var _desktop_canvas_size: Vector2i
var _compact := false
var _portrait := false
var _leaving := false

func _ready() -> void:
	theme=PantheonTheme.interface_theme()
	var base := ThemeDB.fallback_font
	if base is FontVariation:
		var variant := base.duplicate() as FontVariation
		variant.variation_opentype={"wght":535}
		theme.default_font=variant
	if not GameDatabase.error_message.is_empty():
		var error:=PantheonTheme.paragraph(GameDatabase.error_message,22)
		add_child(error)
		PantheonTheme.bind_rect(error,0,0,1,1,Vector4(30,30,-30,-30))
		return
	_lobby_window=get_window()
	_desktop_canvas_size=_lobby_window.content_scale_size
	_build()
	for i in range(SaveManager.slots.size()):
		if not SaveManager.slots[i].is_empty():
			_slot=i
			break
	_select_slot(_slot)
	resized.connect(_resize_layout)
	_lobby_window.size_changed.connect(_resize_layout)
	_resize_layout()
	_arrange.call_deferred()

func _exit_tree() -> void:
	if is_instance_valid(_lobby_window) and _lobby_window.size_changed.is_connected(_resize_layout):
		_lobby_window.size_changed.disconnect(_resize_layout)
	if resized.is_connected(_resize_layout):
		resized.disconnect(_resize_layout)
	if _web_name_field!=null:
		_web_name_field.hide()
		_web_name_field.notify=null
	if not _leaving:
		_restore_canvas()

func _restore_canvas() -> void:
	if is_instance_valid(_lobby_window):
		_lobby_window.content_scale_size=_desktop_canvas_size

func _build() -> void:
	_temple=LobbyTempleBackdrop.new()
	add_child(_temple)
	_stage=ClassMotionPreview.new()
	_stage.temple_mode=true
	add_child(_stage)
	_brand=PantheonTheme.title("萬神紀元",53,GOLD)
	_brand_sub=PantheonTheme.title("刃 與 咒",22,PEARL)
	for label: Label in [_brand,_brand_sub]:
		_add_shadow(label)
		add_child(label)
	_slots=HBoxContainer.new()
	_slots.alignment=BoxContainer.ALIGNMENT_END
	_slots.add_theme_constant_override("separation",6)
	add_child(_slots)
	for i in range(SaveManager.SLOT_COUNT):
		var button:=LobbyMedallion.new()
		button.kind="slot"
		button.numbered=i+1
		button.toggle_mode=true
		button.pressed.connect(_select_slot.bind(i))
		_slots.add_child(button)
		_slot_buttons.append(button)
	_slot_name=PantheonTheme.title("",15,PEARL)
	_slot_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_add_shadow(_slot_name)
	add_child(_slot_name)

	_motion=HBoxContainer.new()
	_motion.add_theme_constant_override("separation",9)
	add_child(_motion)
	for definition: Array in ClassMotionPreview.MODES:
		var button:=PantheonTheme.button(str(definition[0]),_play_motion.bind(str(definition[1])))
		button.toggle_mode=true
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_style_ghost(button)
		_motion.add_child(button)
		_motion_buttons.append(button)
	_role_scroll=ScrollContainer.new()
	_role_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_role_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_role_scroll.scroll_deadzone=6
	_role_scroll.follow_focus=true
	_role_scroll.gui_input.connect(_scroll_roles)
	add_child(_role_scroll)
	_role_row=HBoxContainer.new()
	_role_row.alignment=BoxContainer.ALIGNMENT_CENTER
	_role_row.add_theme_constant_override("separation",4)
	_role_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_role_scroll.add_child(_role_row)
	for role: Dictionary in GameDatabase.roles.values():
		var button:=LobbyMedallion.new()
		var id:=str(role.id)
		button.name="Role_"+id
		button.toggle_mode=true
		button.tooltip_text=str(role.name)
		button.describe(str(ClassMotionProfiles.ART[id][0]),GameDatabase.role_label(role),Color(str(ACCENTS[id])))
		button.pressed.connect(_select_role.bind(id))
		_role_row.add_child(button)
		_role_buttons[id]=button

	_details=Control.new()
	_details.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_details)
	_wash=TextureRect.new()
	_wash.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_wash.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_details.add_child(_wash)
	_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wash.texture=_scroll_wash()
	_details_scroll=ScrollContainer.new()
	_details_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_details_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_details_scroll.scroll_deadzone=7
	_details.add_child(_details_scroll)
	PantheonTheme.bind_rect(_details_scroll,0,0,1,1,Vector4(8,5,-8,-3))
	var info:=VBoxContainer.new()
	info.add_theme_constant_override("separation",6)
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_details_scroll.add_child(info)
	_title=PantheonTheme.paragraph("",32)
	_title.add_theme_color_override("font_color",GOLD)
	_add_shadow(_title)
	info.add_child(_title)
	_tag=PantheonTheme.paragraph("",15)
	info.add_child(_tag)
	_stats=GridContainer.new()
	_stats.columns=2
	_stats.add_theme_constant_override("h_separation",18)
	_stats.add_theme_constant_override("v_separation",6)
	info.add_child(_stats)
	for label: String in STATS:
		var meter:=StatLine.new()
		meter.caption=label
		meter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_stats.add_child(meter)
		_stat_lines.append(meter)
	_skills=HBoxContainer.new()
	_skills.add_theme_constant_override("separation",5)
	info.add_child(_skills)
	for i in range(3):
		var button:=LobbyMedallion.new()
		button.kind="skill"
		button.numbered=i
		button.toggle_mode=true
		button.pressed.connect(_read_skill.bind(i))
		_skills.add_child(button)
		_skill_buttons.append(button)
	_skill_title=PantheonTheme.paragraph("",17)
	_skill_title.add_theme_color_override("font_color",GOLD)
	_add_shadow(_skill_title)
	info.add_child(_skill_title)
	_skill_desc=PantheonTheme.paragraph("",14)
	_skill_desc.add_theme_color_override("font_color",PEARL)
	_add_shadow(_skill_desc)
	info.add_child(_skill_desc)

	_entry=HBoxContainer.new()
	_entry.add_theme_constant_override("separation",8)
	add_child(_entry)
	_name=LineEdit.new()
	_name.placeholder_text="刻寫英靈之名"
	_name.max_length=16
	_name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_name.add_theme_color_override("font_color",PEARL)
	_name.add_theme_color_override("font_placeholder_color",MUTED)
	_name.add_theme_stylebox_override("normal",PantheonTheme.plate(Color("#1c141bb7"),Color("#896843"),6,11))
	_name.add_theme_stylebox_override("focus",PantheonTheme.plate(Color("#2c1d21df"),GOLD,6,11))
	_name.text_submitted.connect(func(_value: String) -> void: _open_slot())
	_entry.add_child(_name)
	_enter=ForgeButton.new()
	_enter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_enter.pressed.connect(_open_slot)
	_entry.add_child(_enter)
	_error=PantheonTheme.title("",14,Color("#ffac92"))
	_error.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	add_child(_error)
	_transition=ColorRect.new()
	_transition.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_transition.color=Color.TRANSPARENT
	add_child(_transition)
	_transition.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.has_feature("web"):
		_web_name_field=JavaScriptBridge.get_interface("pantheonLobbyName")
		if _web_name_field!=null:
			_web_name_callback=JavaScriptBridge.create_callback(_on_web_name)
			_web_name_field.notify=_web_name_callback
			_name.text_changed.connect(func(value: String) -> void: _web_name_field.setValue(value))
			_name.item_rect_changed.connect(func() -> void: _place_web_name.call_deferred())

func _add_shadow(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color",Color("#100b13"))
	label.add_theme_constant_override("shadow_offset_y",2)

func _style_ghost(button: Button) -> void:
	button.add_theme_stylebox_override("normal",PantheonTheme.plate(Color("#21152070"),Color("#967045a0"),12,5))
	button.add_theme_stylebox_override("hover",PantheonTheme.plate(Color("#473028b0"),GOLD,12,5))
	button.add_theme_stylebox_override("pressed",PantheonTheme.plate(Color("#55392cce"),GOLD,12,5))
	button.add_theme_stylebox_override("focus",PantheonTheme.plate(Color.TRANSPARENT,GOLD,12,4))
	button.add_theme_color_override("font_color",PEARL)
	button.add_theme_color_override("font_pressed_color",GOLD)

func _scroll_wash() -> GradientTexture2D:
	var gradient:=Gradient.new()
	gradient.offsets=PackedFloat32Array([0.0,0.18,0.62,1.0])
	gradient.colors=PackedColorArray([Color("#160f1707"),Color("#1a111ab4"),Color("#161019aa"),Color("#160f1720")])
	var wash:=GradientTexture2D.new()
	wash.gradient=gradient
	wash.height=8
	wash.width=192
	return wash

func _content_pixels() -> Vector2:
	if OS.has_feature("web"):
		var document:=JavaScriptBridge.get_interface("document")
		var canvas: JavaScriptObject=document.getElementById("canvas")
		if canvas!=null:
			var rect: JavaScriptObject=canvas.getBoundingClientRect()
			return Vector2(float(rect.width),float(rect.height))
	return Vector2(get_window().size)/maxf(1.0,DisplayServer.screen_get_scale())

func _resize_layout() -> void:
	if _leaving:
		return
	var pixels:=_content_pixels()
	if pixels.x<=0 or pixels.y<=0:
		return
	var typing: bool=_web_name_field!=null and bool(_web_name_field.focused)
	_portrait=pixels.y>pixels.x or (_portrait and typing)
	_compact=_portrait or pixels.x<COMPACT_WIDTH or typing
	var canvas_size:=Vector2i(pixels.round()) if _compact else _desktop_canvas_size
	if _lobby_window.content_scale_size!=canvas_size:
		_lobby_window.content_scale_size=canvas_size
	_arrange.call_deferred()

func _arrange() -> void:
	if _leaving or _temple==null or size.x<=0 or size.y<=0:
		return
	var w:=size.x
	var h:=size.y
	var margin:=16.0 if _portrait else 25.0 if _compact else 59.0
	var edge:=14.0 if _portrait else 22.0 if _compact else 42.0
	var safe:=MobileAdventureControls.safe_padding(get_window(),size)
	margin=maxf(margin,maxf(safe.x,safe.z)+12.0)
	edge=maxf(edge,safe.y+12.0)
	_temple.size=size
	_temple.portrait=_portrait
	_stage.size=size
	_stage.temple_portrait=_portrait
	_brand.position=Vector2(margin,edge)
	_brand.add_theme_font_size_override("font_size",26 if _portrait else 31 if _compact else 55)
	_brand_sub.position=Vector2(margin+2,edge+(33 if _portrait else 40 if _compact else 66))
	_brand_sub.add_theme_font_size_override("font_size",13 if _compact else 22)
	var crystal:=33.0 if _portrait else 37.0 if _compact else 51.0
	for button in _slot_buttons:
		button.custom_minimum_size=Vector2(crystal,crystal)
		button.add_theme_font_size_override("font_size",13 if _compact else 18)
	_slots.size=Vector2(crystal*4.0+18.0,crystal)
	_slots.position=Vector2(w-margin-_slots.size.x,edge)
	_slot_name.add_theme_font_size_override("font_size",11 if _compact else 16)
	_slot_name.position=Vector2(maxf(margin,w-margin-225.0),edge+crystal+5.0)
	_slot_name.size.x=minf(w-margin*2.0,225.0)

	var emblem:=clampf(w/6.4,53.0,66.0) if _portrait else clampf(w/15.6,43.0,91.0)
	var strip_width:=minf(w-margin*2.0,emblem*12.0+44.0)
	var emblem_height:=emblem+(16.0 if _compact else 20.0)
	var portrait_reserve:=minf(184.0,h*0.36)
	var strip_y:=minf(h*0.525,h-65.0-safe.w-emblem_height-portrait_reserve) if _portrait else h*0.727
	_stage.temple_altar_y=maxf(72.0,strip_y-57.0) if _portrait else 0.0
	_role_scroll.position=Vector2((w-strip_width)*0.5,strip_y)
	_role_scroll.size=Vector2(strip_width,emblem_height)
	for button: LobbyMedallion in _role_buttons.values():
		button.custom_minimum_size=Vector2(emblem,emblem_height)
		button.add_theme_font_size_override("font_size",12 if _compact else 16)
	var motion_width:=minf(w-margin*2.0,322.0 if _portrait else 348.0 if _compact else 456.0)
	var motion_height:=32.0 if _portrait else 29.0 if _compact else 40.0
	for button in _motion_buttons:
		button.add_theme_font_size_override("font_size",12 if _compact else 16)
		button.custom_minimum_size.y=motion_height
	_motion.position=Vector2((w-motion_width)*0.5,strip_y-motion_height-6.0)
	_motion.size=Vector2(motion_width,motion_height)
	_motion.visible=not _portrait or h>615.0

	var entry_width:=minf(w-margin*2.0,560.0 if not _compact else 420.0)
	var entry_height:=48.0 if _portrait else 36.0 if _compact else 54.0
	var bottom:=maxf(17.0 if _compact else 32.0,safe.w+12.0)
	_entry.position=Vector2((w-entry_width)*0.5,h-entry_height-bottom)
	_entry.size=Vector2(entry_width,entry_height)
	_name.custom_minimum_size=Vector2(106.0 if _portrait else 145.0 if _compact else 230.0,entry_height)
	_name.add_theme_font_size_override("font_size",15 if _compact else 20)
	_enter.custom_minimum_size=Vector2(128.0 if _portrait else 145.0 if _compact else 219.0,entry_height)
	_enter.lettering.add_theme_font_size_override("font_size",16 if _compact else 21)
	_error.position=Vector2(0,_entry.position.y-(17.0 if _compact else 22.0))
	_error.size.x=w
	_error.add_theme_font_size_override("font_size",11 if _compact else 15)

	if _portrait:
		var details_y := strip_y+emblem_height+4.0
		_details.position=Vector2(margin,details_y)
		_details.size=Vector2(w-margin*2.0,maxf(22.0,_entry.position.y-details_y-5.0))
	else:
		var detail_w:=clampf(w*0.242,174.0 if _compact else 286.0,390.0)
		_details.position=Vector2(w-detail_w-margin,h*(0.265 if _compact else 0.296))
		_details.size=Vector2(detail_w,h*(0.44 if _compact else 0.405))
	_title.add_theme_font_size_override("font_size",24 if _portrait else 19 if _compact else 34)
	_tag.add_theme_font_size_override("font_size",12 if _compact else 16)
	_stats.columns=3 if _portrait else 2
	# Keep the three touch targets in view while details below them can scroll.
	var skill_order:=2 if _portrait else 3
	if _skills.get_index()!=skill_order:
		_skills.get_parent().move_child(_skills,skill_order)
	for meter in _stat_lines:
		meter.custom_minimum_size=Vector2(39.0 if _compact else 95.0,18.0 if _compact else 26.0)
		meter.add_theme_font_size_override("font_size",11 if _compact else 15)
	for button in _skill_buttons:
		var diameter:=33.0 if _compact else 47.0
		button.custom_minimum_size=Vector2.ONE*diameter
	_skill_title.add_theme_font_size_override("font_size",15 if _portrait else 13 if _compact else 18)
	_skill_desc.add_theme_font_size_override("font_size",14 if _portrait else 12 if _compact else 16)
	var native_input:=not _compact or _web_name_field==null
	_name.focus_mode=Control.FOCUS_ALL if native_input else Control.FOCUS_NONE
	_name.mouse_filter=Control.MOUSE_FILTER_STOP if native_input else Control.MOUSE_FILTER_IGNORE
	_place_web_name.call_deferred()

func _scroll_roles(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_role_scroll.scroll_horizontal+=-66 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 66
			_role_scroll.accept_event()

func _play_motion(which: String) -> void:
	_stage.play_motion(which)
	for i in range(_motion_buttons.size()):
		_motion_buttons[i].set_pressed_no_signal(ClassMotionPreview.MODES[i][1]==which)

func _select_role(id: String) -> void:
	_picked=id
	var role: Dictionary=GameDatabase.roles[id]
	var accent:=Color(str(ACCENTS[id]))
	_temple.tint=accent
	_stage.set_motion_role(id,accent)
	_stage.enter_temple()
	for button in _motion_buttons:
		button.set_pressed_no_signal(false)
	for key: String in _role_buttons:
		_role_buttons[key].select(key==id)
	_role_scroll.ensure_control_visible.call_deferred(_role_buttons[id])
	_title.text=str(role.name)
	_tag.text="【%s】　%s"%[ROLE_TAGS[id],role.weapon]
	_tag.add_theme_color_override("font_color",accent.lightened(0.33))
	for i in range(_stat_lines.size()):
		var meter:=_stat_lines[i]
		meter.score=PantheonRules.value(role.baseAttributes,SaveManager.STAT_KEYS[i])
		meter.tint=accent
		meter.queue_redraw()
	var attacks: Array=role.activeSkills.filter(func(skill: Dictionary)->bool: return str(skill.get("category","attack"))=="attack")
	if attacks.is_empty():
		attacks=role.activeSkills
	_featured.assign([attacks[0],attacks[mini(2,attacks.size()-1)],attacks.back()])
	for i in range(_skill_buttons.size()):
		_skill_buttons[i].describe("","",accent)
		_skill_buttons[i].tooltip_text=str(_featured[i].name)
	_read_skill(0)

func _read_skill(index: int) -> void:
	_skill_index=index
	var row:=_featured[index]
	for i in range(_skill_buttons.size()):
		_skill_buttons[i].select(i==_skill_index)
	_skill_title.text=str(row.name)
	var skill:=PantheonRules.skill_at(row,1)
	var effects:=PackedStringArray()
	var entries: Variant=skill.get("conditionApplications",skill.get("afflictions",[]))
	if entries is Array:
		for item: Variant in entries:
			if item is Dictionary and GameDatabase.conditions.has(str(item.get("type",""))):
				var seconds:=PantheonRules.value(item,"duration")/1000.0
				var label:=str(GameDatabase.conditions[item.type].name)
				var line:=label+" "+String.num(seconds,2)+" 秒" if seconds>0.0 else label
				if not line in effects:
					effects.append(line)
	var text_value:=str(row.get("description",""))
	_skill_desc.text=text_value if effects.is_empty() else text_value+"\n負面效果　"+"、".join(effects)
	_details_scroll.scroll_vertical=0

func _select_slot(index: int) -> void:
	_slot=index
	var current: Dictionary=SaveManager.slots[_slot]
	for i in range(_slot_buttons.size()):
		var record: Dictionary=SaveManager.slots[i]
		var button:=_slot_buttons[i]
		button.occupied=not record.is_empty()
		button.tooltip_text="靈魂槽 %d · 空位"%(i+1) if record.is_empty() else "%s · Lv.%s"%[record.name,record.level]
		button.select(i==_slot)
	_slot_name.text="靈魂槽 %02d · 空位"%(_slot+1) if current.is_empty() else "%s · Lv.%s"%[current.name,current.level]
	_name.visible=current.is_empty()
	_enter.lettering.text="踏入萬神紀元"
	_error.text=""
	_select_role(_picked if current.is_empty() else str(current.role))
	_place_web_name.call_deferred()

func _place_web_name() -> void:
	if _web_name_field==null:
		return
	if _leaving or not _compact or not _name.is_visible_in_tree() or size.x<=0 or size.y<=0:
		_web_name_field.hide()
		return
	var transform:=_name.get_global_transform_with_canvas()
	var origin:=transform.origin/size
	var extent:=transform.basis_xform(_name.size)/size
	_web_name_field.show(origin.x,origin.y,extent.x,extent.y)

func _on_web_name(args: Array) -> void:
	if _leaving:
		return
	match str(args[0]):
		"input":
			_name.text=str(args[1])
		"submit":
			_open_slot()
		"blur":
			_resize_layout.call_deferred()

func _open_slot() -> void:
	if _leaving:
		return
	var label:=str(_web_name_field.readValue()) if _compact and _web_name_field!=null and _name.visible else _name.text
	var ready_slot:=SaveManager.open_slot(_slot) if not SaveManager.slots[_slot].is_empty() else SaveManager.create_slot(_slot,label,_picked)
	if not ready_slot:
		_error.text="請刻寫角色名稱，並確認本機存檔可用。"
		return
	_leaving=true
	_error.text=""
	_enter.disabled=true
	_place_web_name()
	_stage.activate_portal()
	_transition.mouse_filter=Control.MOUSE_FILTER_STOP
	var flash:=_stage.tint.lightened(0.78)
	var animation:=create_tween()
	animation.tween_property(_transition,"color",Color(flash,0.74),0.25).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	animation.tween_property(_transition,"color",Color(flash,0.18),0.18)
	animation.tween_property(_transition,"color",Color("#110b16"),0.28)
	await animation.finished
	_restore_canvas()
	character_opened.emit()
