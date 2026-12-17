class_name PantheonScreenAura
extends Control

const COLORS := {
	"ember": Color("#fb512f"),
	"storm": Color("#45b8ff"),
	"shadow": Color("#bf62ff"),
}

var family := "ember"
var _tint := Color("#fb512f")
var _surge := 0.0
var _arc := 0.0
var _remaining := 0.0
@export var pattern: Texture2D

func _ready() -> void:
	resized.connect(queue_redraw)
	_sync_material()
	set_process(false)

func flare(element: String, power: float, hold: float) -> void:
	family = element if COLORS.has(element) else "ember"
	_surge = maxf(_surge, power)
	_remaining = hold
	set_process(true)

func reset() -> void:
	family = "ember"
	_remaining = 0.0
	_surge = 0.0
	_arc = 0.0
	_tint = COLORS.ember
	_sync_material()
	set_process(false)

func _process(delta: float) -> void:
	_remaining = maxf(0.0, _remaining - delta)
	if _remaining == 0.0:
		family = "ember"
	_tint = _tint.lerp(COLORS[family], 1.0 - exp(-delta * 11.0))
	_arc = lerpf(_arc, 1.0 if family == "storm" else 0.0, 1.0 - exp(-delta * 12.0))
	_surge = move_toward(_surge, 0.0, delta * 1.7)
	if _remaining==0.0 and _arc<0.003 and _surge<0.003 and absf(_tint.r-COLORS.ember.r)+absf(_tint.b-COLORS.ember.b)<0.005:
		reset()
		return
	_sync_material()

func _sync_material() -> void:
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("aura_color", _tint)
	shader_material.set_shader_parameter("lightning", _arc)
	shader_material.set_shader_parameter("surge", _surge)

func _draw() -> void:
	var depth := size.y*0.135
	draw_texture_rect(pattern,Rect2(0,0,size.x,depth),false)
	draw_set_transform(Vector2(0,size.y),0.0,Vector2(1,-1))
	draw_texture_rect(pattern,Rect2(0,0,size.x,depth),false)
	draw_set_transform(Vector2.ZERO)

