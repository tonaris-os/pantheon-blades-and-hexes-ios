class_name HeroCharacterRenderer
extends Node2D

const RIM := preload("res://assets/pantheon-native/AncientHeroRim.gdshader")
const FOOT := Vector2(74,140)

var hero: Dictionary = {}
var _body := Sprite2D.new()
var _echo := Sprite2D.new()
var _cell := AtlasTexture.new()
var _rim := ShaderMaterial.new()
var _tint := Color.GOLD
var _pulse := 0.0
var _cadence := 1.0
var _shape := 6
var _last_frame := -1
var _rear := false
var _scale_factor := 0.85

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_cell.filter_clip=true
	_echo.centered=false
	_body.centered=false
	_echo.texture=_cell
	_body.texture=_cell
	_body.material=_rim
	_rim.shader=RIM
	add_child(_echo)
	add_child(_body)
	_echo.hide()

func present(profile: Dictionary) -> void:
	hero=profile
	if profile.is_empty():
		hide()
		return
	_cell.atlas=AncientHeroRegistry.sheet(hero)
	_last_frame=-1
	_tint=Color(str(hero.visual.aura))
	_cadence=float(hero.visual.cadence)
	_shape=int(hero.visual.rune)
	_scale_factor=float(hero.visual.scale)*0.82
	_rim.set_shader_parameter("rim_tint",_tint)
	var grade := str(hero.visual.grade)
	_rim.set_shader_parameter("rim_strength",0.94 if grade=="mythic" else 0.77 if grade=="legendary" else 0.46)
	show()
	pose(Vector2.RIGHT,0,0.0,0.0,0.0)

func set_faction_tint(tone: Color) -> void:
	_tint=tone
	_rim.set_shader_parameter("rim_tint",tone)
	_rim.set_shader_parameter("rim_strength",0.94)

func pose(facing: Vector2, state: int, stride: float, impact: float, flash: float, stowed := false) -> void:
	if hero.is_empty():
		return
	var now := Time.get_ticks_msec()
	var rear := facing.y < -0.26
	var swing := impact > 0.0
	var frame := state
	if state==1:
		frame=1+posmod(floori(stride*6.5*_cadence),2)
	if stowed and state<=1:
		frame+=5
	if frame!=_last_frame or rear!=_rear:
		_cell.region=AncientHeroRegistry.region(hero,rear,frame)
		_last_frame=frame
		_rear=rear
	var signed_facing := -1 if facing.x<0.0 else 1
	var footwork := sin(stride*15.0*_cadence)*2.5 if state==1 else sin(now*0.0031*_cadence)*1.4
	var lunge := (3.0+impact*7.0) if swing else (-2.0 if state==3 else 0.0)
	_body.flip_h=signed_facing<0
	_body.position=-FOOT*_scale_factor+Vector2(facing.x*lunge,footwork+facing.y*lunge*0.35)
	_body.scale=Vector2.ONE*_scale_factor
	_echo.visible=state==1 or swing
	if _echo.visible:
		_echo.flip_h=_body.flip_h
		_echo.scale=_body.scale
		_echo.position=_body.position-facing*(13.0 if swing else 7.5)
		_echo.modulate=Color(_tint,0.24 if swing else 0.12)
	_rim.set_shader_parameter("flash",flash)
	_pulse=impact
	queue_redraw()

func _draw() -> void:
	if hero.is_empty():
		return
	var at := Time.get_ticks_msec()*0.001
	var turn := at*(0.22+_cadence*0.17)
	var spread := _scale_factor*(1.0+_pulse*0.23)
	draw_set_transform_matrix(Transform2D(0.0,Vector2(spread,spread*0.45),0.0,Vector2(0,5))*Transform2D(turn,Vector2.ZERO))
	draw_texture_rect(PantheonArt.combat_mark(4 if _shape%2==0 else 5),Rect2(-42,-42,84,84),false,Color(_tint,0.55+_pulse*0.23))
	for index in range(_shape):
		var tip := Vector2.from_angle(index*TAU/_shape)*41.0
		draw_line(tip,tip*0.86,Color(_tint,0.68),1.25)
	draw_set_transform(Vector2.ZERO)
