class_name LobbyMedallion
extends Button

const CELLS := [
	Rect2(19,45,143,24),Rect2(28,41,94,22),Rect2(28,46,65,17),Rect2(28,50,85,13),
	Rect2(23,29,40,56),Rect2(28,50,78,13),Rect2(34,44,23,24),Rect2(1,41,127,31),
	Rect2(31,35,26,34),Rect2(28,50,48,13),Rect2(33,40,23,31),Rect2(1,38,135,37),
	Rect2(1,37,136,39),Rect2(34,44,23,24),Rect2(24,11,25,92),Rect2(22,23,75,58),
	Rect2(22,23,75,58),Rect2(28,50,46,13),Rect2(34,44,23,24),Rect2(28,42,31,31),
]
var symbol := ""
var caption := ""
var tone := Color("#e0b367")
var chosen := false
var kind := "job"
var numbered := 0
var occupied := false
var _glyph: AtlasTexture
var _over := false
var _time := 0.0

func _ready() -> void:
	for state: String in ["normal","hover","pressed","disabled","focus"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	mouse_filter=Control.MOUSE_FILTER_PASS
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_process(chosen)

func describe(weapon: String, label: String, color: Color) -> void:
	symbol=weapon
	caption=label
	tone=color
	var index: int=ClassMotionProfiles.WEAPONS.find(weapon)
	if index>=0:
		var art := CharacterMotionRig.weapon_texture(weapon)
		_glyph=AtlasTexture.new()
		_glyph.atlas=art.atlas
		_glyph.region=Rect2(art.region.position+CELLS[index].position,CELLS[index].size)
		_glyph.filter_clip=true
	else:
		_glyph=null
	queue_redraw()

func select(active: bool) -> void:
	chosen=active
	set_pressed_no_signal(active)
	set_process(active)
	queue_redraw()

func _hover(value: bool) -> void:
	_over=value
	queue_redraw()

func _process(delta: float) -> void:
	_time=fposmod(_time+delta,18.0)
	queue_redraw()

func _draw() -> void:
	var font:=get_theme_font("font")
	var font_size:=get_theme_font_size("font_size")
	var point:=Vector2(size.x*0.5,size.x*0.47)
	var radius:=minf(size.x*0.39,(size.y-(17.0 if kind=="job" else 4.0))*0.49)
	if radius<=3.0:
		return
	var active:=chosen or _over or has_focus()
	radius*=1.12 if chosen else 1.035 if active else 1.0
	if active:
		var glow:=Vector2.ONE*radius*1.8
		draw_texture_rect(PantheonArt.halo(),Rect2(point-glow,glow*2.0),false,Color(tone,0.48 if chosen else 0.28))
	draw_circle(point,radius,Color("#140f18ee"),true,-1.0,true)
	draw_circle(point,radius*0.85,Color(tone.darkened(0.76),0.88),true,-1.0,true)
	draw_circle(point,radius,Color("#e1b76b" if active else "#957449"),false,1.6,true)
	draw_circle(point,radius*0.86,Color("#bd9157" if active else "#624c34"),false,0.78,true)
	draw_arc(point,radius*0.945,PI*0.99,PI*1.93,26,Color("#ffdf9e" if active else "#b89252"),1.3,true)
	if chosen:
		draw_arc(point,radius*1.06,_time*2.0,_time*2.0+1.10,18,Color("#ffe4a8"),1.85,true)
		draw_arc(point,radius*1.05,_time*2.0+PI,_time*2.0+PI+0.62,16,Color(tone.lightened(0.43)),1.37,true)
	if kind=="slot":
		_draw_crystal(point,radius,font,font_size)
	elif kind=="skill":
		var texture := PantheonArt.combat_mark([6,1,5][numbered])
		var extent:=Vector2.ONE*radius*0.81
		draw_texture_rect(texture,Rect2(point-extent,extent*2.0),false,Color(tone.lightened(0.39)))
	elif _glyph!=null:
		var limit:=radius*1.44/maxf(_glyph.get_width(),_glyph.get_height())
		var extent:=_glyph.get_size()*limit
		var diagonal: bool = _glyph.get_width()>_glyph.get_height()*1.6
		draw_set_transform(point,-0.56 if diagonal else 0.0)
		draw_texture_rect(_glyph,Rect2(-extent*0.5,extent),false,Color("#f6ddb0" if active else "#cfb895"))
		draw_set_transform(Vector2.ZERO)
	if not caption.is_empty():
		var caption_size := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
		var baseline := minf(size.y-1.0,point.y+radius+font_size+3.0)
		var at:=Vector2((size.x-caption_size.x)*0.5,baseline)
		draw_string_outline(font,at,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color("#110d14"))
		draw_string(font,at,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#ffe0a4" if active else "#dac4a8"))

func _draw_crystal(at: Vector2, radius: float, font: Font, font_size: int) -> void:
	var facet:=PackedVector2Array([at+Vector2(0,-1.0)*radius,at+Vector2(0.51,-0.18)*radius,
		at+Vector2(0,0.76)*radius,at+Vector2(-0.51,-0.18)*radius])
	var stone := tone.lightened(0.26) if occupied or chosen else Color("#726272")
	draw_polygon(facet,PackedColorArray([stone.lightened(0.32),stone.darkened(0.21),stone.darkened(0.40),stone]))
	draw_line(facet[0],facet[2],Color("#ffdda5aa"),0.8,true)
	var digit:=str(numbered)
	var width:=font.get_string_size(digit,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var baseline:=at+Vector2(-width*0.5,font_size*0.34)
	draw_string_outline(font,baseline,digit,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,3,Color("#1b101d"))
	draw_string(font,baseline,digit,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#fff0d3"))
