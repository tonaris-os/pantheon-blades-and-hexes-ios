class_name LobbyTempleBackdrop
extends Control

const WIDE := preload("res://assets/pantheon-native/lobby-temple-wide.webp")
const PORTRAIT := preload("res://assets/pantheon-native/lobby-temple-portrait.webp")
const FIRE := [Color("#ff7547"),Color("#597dff")]
var portrait := false
var tint := Color("#f3af58")
var _clock := 0.0
var _at := 0.0
var _band: GradientTexture2D

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shade := Gradient.new()
	shade.offsets=PackedFloat32Array([0.0,0.13,0.31,0.49,0.67,0.84,1.0])
	shade.colors=PackedColorArray([Color("#0b090edd"),Color("#100c14cc"),Color("#190f1777"),
		Color("#150d1433"),Color("#110c1310"),Color.TRANSPARENT,Color.TRANSPARENT])
	_band=GradientTexture2D.new()
	_band.gradient=shade
	_band.width=2
	_band.height=192
	_band.fill_from=Vector2(0,1)
	_band.fill_to=Vector2(0,0)

func _process(delta: float) -> void:
	_clock+=delta
	if _clock>=_at:
		_at=_clock+0.033
		queue_redraw()

func _draw() -> void:
	if size.x<=0.0 or size.y<=0.0:
		return
	var painting: Texture2D=PORTRAIT if portrait else WIDE
	draw_texture_rect(painting,Rect2(Vector2.ZERO,size),false,Color(0.91,0.88,0.9))
	draw_texture_rect(_band,Rect2(Vector2.ZERO,size),false)
	var center := size*Vector2(0.50,0.185 if portrait else 0.218)
	var radius := minf(size.x*0.27,size.y*0.243)
	var wisp := Vector2(radius*1.05,radius*1.05)
	draw_texture_rect(PantheonArt.halo(),Rect2(center-wisp,wisp*2.0),false,Color(tint,0.18))
	draw_set_transform(center,_clock*0.042)
	draw_texture_rect(PantheonArt.combat_mark(4),Rect2(Vector2.ONE*-radius,Vector2.ONE*radius*2.0),false,Color(tint.lightened(0.20),0.19))
	draw_set_transform(Vector2.ZERO)
	for column in range(2):
		var x: float = (0.085 if portrait else 0.052) if column==0 else (0.916 if portrait else 0.956)
		var base := size*Vector2(x,0.39 if portrait else 0.34)
		var ember: Color=FIRE[column]
		var pulse := 0.33+0.05*sin(_clock*5.0+column)+0.04*sin(_clock*8.0+column)
		var blaze := Vector2(size.x*0.047,size.y*0.098)
		draw_texture_rect(PantheonArt.halo(),Rect2(base-blaze,blaze*2.0),false,Color(ember,pulse))
		for index in range(8 if portrait else 11):
			var cycle := fposmod(_clock*(0.34+index*0.023)+index*0.382,1.0)
			var sway := sin(index*5.29+_clock*1.13)*blaze.x*(0.17+cycle*0.58)
			var spark := base+Vector2(sway,-cycle*blaze.y*1.68)
			var gap := (1.0+float(index%4)*0.44)*(1.0+size.y/1550.0)
			draw_texture_rect(PantheonArt.combat_mark(6),Rect2(spark-Vector2.ONE*gap,Vector2.ONE*gap*2.0),false,
				Color(ember.lightened(0.42),sin(cycle*PI)*0.88))
	for index in range(19 if portrait else 29):
		var depth := float(index%7)/6.0
		var cycle := fposmod(index*0.631+_clock*(0.09+depth*0.12),1.0)
		var x := fposmod(float(index)*0.618,1.0)
		var at := size*Vector2(x+sin(float(index)+_clock*0.33)*0.018,0.88-cycle*0.82)
		var extent := Vector2.ONE*(1.25+depth*2.2)
		draw_texture_rect(PantheonArt.combat_mark(6),Rect2(at-extent,extent*2.0),false,
			Color("#ffd38b",sin(cycle*PI)*(0.18+depth*0.48)))
