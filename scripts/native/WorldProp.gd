class_name PantheonProp
extends Node2D

var kind := ""
var label := ""
var variant := 0
var biome := ""
var light_tone := Color.WHITE
var _halo: Sprite2D
var _animation: Sprite2D
var _next_frame := 0
const FIRE_EMBERS := 9
const BAKED_ROWS := {"torch":0,"brazier":1,"crystal":2,"altar":4,"portal":5}
const FOLIAGE := {"coast":[0,0,9],"bamboo":[6,1,8],"crypt":[1,5,11],"lava":[4,5,7],"abyss":[5,10,11],
	"frost":[2,2,10],"desert":[3,3,8],"jungle":[7,7,9],"swamp":[7,9,9]}
const PROP_ANCHORS := [Vector3i(84,237,218),Vector3i(119,238,223),Vector3i(131,238,224),Vector3i(132,230,188),
	Vector3i(121,219,186),Vector3i(129,221,190),Vector3i(110,232,218),Vector3i(120,228,213),
	Vector3i(121,222,199),Vector3i(118,224,209),Vector3i(122,215,190),Vector3i(127,193,144)]
const PROP_HEIGHT := [136,148,149,66,73,104,148,94,25,56,72,73]

func _ready() -> void:
	if not animated():
		return
	var tone := _crystal_glow() if kind=="crystal" else (Color("#ff8d3d") if kind in ["torch","brazier","altar"] else Color("#70c9f0"))
	var is_rune := kind in ["portal","altar"]
	_add_halo(Vector2(0,0),Vector2(1.58,0.68),Color(tone,0.35),true)
	if OS.has_feature("web"):
		var sheet := PantheonArt.texture("world-prop-animations.png")
		if sheet!=null:
			_animation=Sprite2D.new()
			_animation.texture=sheet
			_animation.hframes=8
			_animation.vframes=6
			_animation.centered=false
			_animation.position=Vector2(-64,-115)
			var row: int = 3 if kind=="crystal" and biome in ["frost","coast"] else BAKED_ROWS[kind]
			_animation.frame_coords=Vector2i(variant%8,row)
			add_child(_animation)
	if not is_rune:
		_halo=_add_halo(Vector2(0,-42),Vector2(0.85,1.13),Color(tone,0.46),false)

func animated() -> bool:
	return kind in ["torch","portal","altar","brazier","crystal"]

func _add_halo(at: Vector2, size_at: Vector2, tone: Color, behind: bool) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture=PantheonArt.halo()
	sprite.material=PantheonArt.additive()
	sprite.modulate=tone
	sprite.scale=size_at
	sprite.position=at
	sprite.show_behind_parent=behind
	add_child(sprite)
	return sprite

func configure(type: String, caption: String, tile: Vector2, index: int = 0, climate := "", light := Color.WHITE) -> void:
	kind = type
	label = caption
	variant = index
	biome = climate
	light_tone=light.lerp(Color.WHITE,0.42)
	position = PantheonTerrain.project(tile)
	set_process(false)

func set_animation_visible(enabled: bool) -> void:
	if enabled==is_processing():
		return
	set_process(enabled)
	if enabled:
		_next_frame=Time.get_ticks_msec()+posmod(variant*11,37)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now<_next_frame:
		return
	_next_frame=now+41
	if _halo!=null:
		_halo.modulate.a=0.43+sin(now*0.004+position.x*0.17)*0.10
	if _animation!=null:
		_animation.frame_coords.x=posmod(now/85+variant,8)
	else:
		queue_redraw()

func _draw() -> void:
	if _animation!=null:
		if not label.is_empty():
			_label(label,Vector2(0,-45),Color("#e3af63") if kind=="altar" else Color("#87ddeb"),14)
		return
	match kind:
		"house":
			_draw_house()
		"tree":
			_draw_tree()
		"torch":
			_draw_torch()
		"portal","altar":
			_draw_rune()
		"npc":
			_draw_npc()
		"landmark":
			_draw_landmark()
		"brazier":
			_draw_brazier()
		"crystal":
			_draw_crystal()

func _draw_house() -> void:
	var atlas := PantheonArt.texture("world-houses.webp")
	var cell := 3 if variant%3!=0 else 2
	if biome=="frost":
		cell=0
	elif biome in ["lava","abyss","desert"]:
		cell=1
	var scale_at := 0.58+float(variant%4)*0.033
	_shadow(Vector2(12,2),65,0.43)
	if atlas!=null:
		draw_texture_rect_region(atlas,Rect2(Vector2(-190,-247)*scale_at,Vector2(384,256)*scale_at),
			Rect2((cell%2)*384,(cell/2)*256,384,256),Color("#b6adad")*light_tone)
	if not label.is_empty():
		_label(label,Vector2(0,-158),Color("#dfcba1"),17)

func _draw_tree() -> void:
	var atlas := PantheonArt.texture("world-props.webp")
	if atlas==null:
		return
	var palette: Array = FOLIAGE.get(biome,FOLIAGE.bamboo)
	var cell := int(palette[variant%palette.size()])
	var anchor: Vector3i = PROP_ANCHORS[cell]
	var scale_at := float(PROP_HEIGHT[cell])/float(anchor.z)*(0.87+float(variant%5)*0.06)
	_shadow(Vector2(13,4),float(PROP_HEIGHT[cell])*0.24,0.38)
	draw_texture_rect_region(atlas,Rect2(Vector2(-anchor.x,-anchor.y)*scale_at,Vector2(256,256)*scale_at),
		Rect2((cell%4)*256,(cell/4)*256,256,256),Color("#9eaaa0")*light_tone)

func _shadow(at: Vector2, radius: float, ratio: float) -> void:
	var extent := Vector2(radius,radius*ratio)
	draw_texture_rect(PantheonArt.halo(),Rect2(at+Vector2(extent.x*0.16,3)-extent,extent*2.0),false,Color(0.02,0.026,0.045,0.48))
	extent*=Vector2(0.60,0.57)
	draw_texture_rect(PantheonArt.halo(),Rect2(at-extent,extent*2.0),false,Color(0.012,0.018,0.026,0.72))

func _draw_landmark() -> void:
	var atlas := PantheonArt.texture("world-scene-atlas.webp")
	if atlas==null:
		return
	_shadow(Vector2(0,1),77,0.34)
	var size := 195.0 if biome=="harbor" else 164.0
	draw_texture_rect_region(atlas,Rect2(-size*0.5,-size*0.95,size,size),Rect2((variant%8)*192,(variant/8)*192,192,192),Color("#bbb6c8")*light_tone)

func _draw_brazier() -> void:
	var seconds := Time.get_ticks_msec()/1000.0+position.x*0.019
	_shadow(Vector2(5,2),35.0,0.41)
	draw_set_transform(Vector2(0,-8),0.0,Vector2(1,0.47))
	draw_circle(Vector2.ZERO,22.0,Color("#26212d"),true,-1.0,true)
	draw_arc(Vector2.ZERO,22.0,0.0,TAU,38,Color("#615061"),2.8,true)
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(-11,-12),Vector2(-16,-30),Color("#66535b"),4.2,true)
	draw_line(Vector2(10,-12),Vector2(15,-30),Color("#463b46"),4.6,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-26,-32),Vector2(26,-32),Vector2(17,-20),Vector2(-17,-20)]),Color("#3c3039"))
	draw_set_transform(Vector2(0,-31),0.0,Vector2(1,0.49))
	draw_circle(Vector2.ZERO,25.5,Color("#25141c"),true,-1.0,true)
	draw_arc(Vector2.ZERO,24.0,0.0,TAU,42,Color("#b76b45"),3.5,true)
	draw_circle(Vector2.ZERO,17.8,Color(1.23,0.34,0.13,0.76),true,-1.0,true)
	draw_set_transform(Vector2.ZERO)
	for index in range(5):
		var x := float(index-2)*6.4
		var flicker := sin(seconds*11.0+index*2.3)
		var tip := Vector2(x+4.5*flicker,-46.0-absf(flicker)*14.0-(2-absf(index-2))*5.0)
		var fire := PackedVector2Array([Vector2(x-5,-31),Vector2(x-5,-43),tip,Vector2(x+4,-45),Vector2(x+6,-31)])
		draw_colored_polygon(fire,Color(1.55,0.27+index*0.12,0.08,0.68))
	for index in range(FIRE_EMBERS):
		var rise := fposmod(seconds*(0.62+index%3*0.12)+index*0.147,1.0)
		var at := Vector2(sin(rise*4.0+index)*22.0*rise,-40.0-rise*79.0)
		draw_line(at+Vector2(-1.0,4.0),at,Color(1.42,0.48+rise*0.28,0.13,(1.0-rise)*0.58),1.1,true)
		draw_circle(at,1.0+(1.0-rise)*1.35,Color(1.65,0.58,0.17,(1.0-rise)*0.80),true,-1.0,true)

func _crystal_glow() -> Color:
	return Color("#5489ff") if biome in ["frost","coast"] else Color("#b36dff")

func _draw_crystal() -> void:
	var tone := _crystal_glow()
	var time := Time.get_ticks_msec()/1000.0
	var pulse := 0.5+0.5*sin(time*2.6+position.y*0.009)
	_shadow(Vector2(3,1),31.0,0.43)
	draw_set_transform(Vector2.ZERO,0.0,Vector2(1,0.43))
	draw_circle(Vector2.ZERO,23.0,Color("#252133"),true,-1.0,true)
	draw_arc(Vector2.ZERO,26.0,time*0.32,time*0.32+TAU*0.81,46,Color(tone,0.67),2.0,true)
	draw_set_transform(Vector2.ZERO)
	for i in range(3):
		var x := float(i-1)*14.0
		var height := 66.0 if i==1 else (42.0 if i==0 else 49.0)
		var crown := Vector2(x+(i-1)*4.0,-height-14.0)
		var center := Vector2(x,-height+6.0)
		var base := Vector2(x,-8.0)
		var left := center+Vector2(-8,0)
		var right := center+Vector2(9,0)
		draw_colored_polygon(PackedVector2Array([crown,left,base,center]),Color(tone.r*1.62,tone.g*1.62,tone.b*1.62,0.76))
		draw_colored_polygon(PackedVector2Array([crown,center,base,right]),Color(tone.darkened(0.35),0.91))
		draw_line(crown,center,Color(1.15,0.86,1.70,0.8),1.6,true)
		draw_line(center,base,Color(0.8,0.65,1.65,0.55+pulse*0.20),1.2,true)
	for i in range(7):
		var drift := fposmod(time*0.44+i*0.149,1.0)
		var at := Vector2(sin(drift*5.5+i)*25.0,-9.0-drift*93.0)
		draw_circle(at,1.7,Color(tone.r*1.55,tone.g*1.55,tone.b*1.55,0.65*(1.0-drift)),true,-1.0,true)

func _draw_torch() -> void:
	var seconds := Time.get_ticks_msec()/1000.0
	draw_line(Vector2(0,0),Vector2(0,-27),Color("#393639"),5,true)
	draw_arc(Vector2(0,-28),8,0,PI,14,Color("#af8763"),2)
	var flame := PackedVector2Array([Vector2(-5,-29),Vector2(-6,-40),Vector2(-1,-48+sin(seconds*12)*4),
		Vector2(3,-39),Vector2(6,-32),Vector2(3,-28)])
	draw_colored_polygon(flame,Color(1.65,0.86,0.37,1.0))
	for i in range(7):
		var pulse := fposmod(seconds*0.9+i*0.143,1.0)
		draw_circle(Vector2(sin(pulse*6.0+i)*8,-36-pulse*30),2.2-pulse*1.8,Color(1.5,0.63,0.24,1.0-pulse))

func _draw_rune() -> void:
	var tick := Time.get_ticks_msec()/1000.0
	var color := Color("#e3af63") if kind=="altar" else Color("#87ddeb")
	var radius := 42.0 if kind=="altar" else 28.0
	draw_set_transform(Vector2.ZERO,0,Vector2(1,0.54))
	draw_circle(Vector2.ZERO,radius,Color(color,0.17))
	draw_arc(Vector2.ZERO,radius,0,TAU,56,Color(color*1.3,0.8),2.4,true)
	draw_arc(Vector2.ZERO,radius-6,tick*0.8,tick*0.8+TAU*0.77,48,Color(color,0.85),1.5,true)
	for index in range(8):
		var angle := index*TAU/8+tick*0.6
		var at := Vector2.from_angle(angle)*radius
		draw_circle(at,2.9,Color(color*1.5,1))
	draw_set_transform(Vector2.ZERO)
	for i in range(4):
		var spread := fposmod(tick*0.7+i*0.25,1.0)
		draw_circle(Vector2(sin(i*2.2+tick)*15,-spread*37),2.3,Color(color,1.0-spread))
	if not label.is_empty():
		_label(label,Vector2(0,-42),color,14)

func _draw_npc() -> void:
	var costume: String = ["knight","jester","alchemist","priest","taoist","mage","archer"][variant%7]
	var sheet := PantheonArt.hero_cell(costume,2,0)
	_shadow(Vector2(2,1),26,0.40)
	if sheet.atlas!=null:
		draw_texture_rect(sheet,Rect2(PantheonArt.hero_anchor(costume)*0.82,sheet.get_size()*0.82),false,Color("#dfd0bb")*light_tone)
	_label("!",Vector2(0,-88),Color(1.33,0.93,0.43,1.0),25)
	_label(label,Vector2(0,-106),Color("#f4dfac"),15)

func _label(text: String, at: Vector2, color: Color, size: int) -> void:
	var font := ThemeDB.fallback_font
	var camera:=get_viewport().get_camera_2d()
	if is_instance_valid(camera):
		size=maxi(9,roundi(size/sqrt(maxf(1.0,camera.zoom.x))))
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var offset := at-Vector2(width/2.0,0)
	draw_string_outline(font,offset,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,2,Color("#141e26"))
	draw_string(font,offset,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

