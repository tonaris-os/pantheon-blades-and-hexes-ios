class_name AncientHeroPreview
extends Control

const CIRCLE := preload("res://scenes/native/MagicCircleVFX.tscn")
var hero: Dictionary = {}
var _art: HeroCharacterRenderer
var _vfx: Node2D
var _cast_at := -5000
var _next_frame := 0

func _ready() -> void:
	custom_minimum_size.y=226
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	_art=HeroCharacterRenderer.new()
	_art.scale=Vector2.ONE*1.46
	add_child(_art)
	_vfx=CIRCLE.instantiate()
	add_child(_vfx)
	resized.connect(_place)
	visibility_changed.connect(_visibility)
	_place()
	_visibility()

func _place() -> void:
	_art.position=Vector2(size.x*0.5,size.y-29.0)
	_vfx.position=_art.position
	queue_redraw()

func select(profile: Dictionary) -> void:
	hero=profile
	_vfx.release()
	_cast_at=-5000
	_art.present(profile)
	queue_redraw()

func demo() -> void:
	if hero.is_empty():
		return
	_cast_at=Time.get_ticks_msec()
	_vfx.begin(str(hero.family),98.0,0.32,1.14,Color(str(hero.visual.aura)),int(hero.visual.rune))

func idle() -> void:
	_vfx.release()
	_cast_at=-5000

func _visibility() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		_vfx.release()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now<_next_frame or hero.is_empty():
		return
	_next_frame=now+33
	var elapsed := now-_cast_at
	var pose := 3 if elapsed<320 else 4 if elapsed<870 else 0
	var power := 1.0-smoothstep(320.0,870.0,elapsed) if pose==4 else 0.0
	_art.pose(Vector2.RIGHT,pose,0.0,power,0.0)

func _draw() -> void:
	draw_style_box(PantheonTheme.plate(Color("#121523"),Color("#625148"),11,0),Rect2(Vector2.ZERO,size))
	var tint := Color(str(hero.visual.aura)) if not hero.is_empty() else PantheonTheme.GOLD
	var floor_at := Vector2(size.x*0.5,size.y-28)
	var glow := Vector2(size.x*0.42,size.y*0.62)
	draw_texture_rect(PantheonArt.halo(),Rect2(floor_at-glow-Vector2(0,38),glow*2.0),false,Color(tint,0.23))
	var disc := Vector2(size.x*0.38,23.0)
	draw_texture_rect(PantheonArt.combat_mark(0),Rect2(floor_at-disc,disc*2.0),false,Color(tint,0.30))
	for side in [-1,1]:
		var x := size.x*0.5+float(side)*size.x*0.36
		draw_line(Vector2(x,29),Vector2(x,size.y-25),Color(tint,0.25),1.0)
		draw_circle(Vector2(x,31),2.5,Color(tint,0.77))
