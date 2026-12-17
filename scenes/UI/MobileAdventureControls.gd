class_name MobileAdventureControls
extends Control

signal steering_changed(axis: Vector2)
signal action_pressed(action: int)

const ATTACK := 0
const SKILL_FIRST := 1
const DASH := 5
const SUMMON := 6
const JADE := Color("#85d9d2")
const GOLD := Color("#efca8e")
const POSITIONS := [Vector2.ZERO,Vector2(-153,-4),Vector2(-143,-76),Vector2(-87,-128),
	Vector2(-13,-150),Vector2(-76,35),Vector2(5,-77)]
const MARKS := [1,6,5,4,2,3,0]

var _stick_id := -1
var _direction := Vector2.ZERO
var _pressed := {}
var _cooldowns := PackedFloat32Array([0,0,0,0,0,0,0])
var _available := [true,false,false,false,false,true,true]
var _active_summons := false
var _labels := ["普攻","技能","技能","技能","技能","閃避","英靈"]
var _tints := [GOLD,Color("#9ecdf2"),Color("#d99fef"),Color("#f5b887"),JADE,JADE,Color("#e9c17f")]

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(func() -> void: reset())
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			reset())

func reset() -> void:
	_stick_id=-1
	_pressed.clear()
	_set_direction(Vector2.ZERO)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			var touch:=InputEventScreenTouch.new()
			touch.index=32
			touch.pressed=event.pressed
			touch.position=event.position
			_input(touch)
			return
		if event is InputEventMouseMotion and _stick_id==32:
			var drag:=InputEventScreenDrag.new()
			drag.index=32
			drag.position=event.position
			_input(drag)
			return
	if event is InputEventScreenTouch:
		var at: Vector2 = get_global_transform_with_canvas().affine_inverse()*event.position
		if not event.pressed or event.canceled:
			if event.index==_stick_id:
				_stick_id=-1
				_set_direction(Vector2.ZERO)
			elif not _pressed.erase(event.index):
				return
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if _stick_id<0 and at.distance_to(stick_center())<=67.0:
			_stick_id=event.index
			_track(at)
			get_viewport().set_input_as_handled()
			return
		for action in range(POSITIONS.size()):
			if at.distance_to(button_center(action))<=_radius(action)+3.0:
				_pressed[event.index]=action
				action_pressed.emit(action)
				queue_redraw()
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventScreenDrag:
		if event.index==_stick_id:
			_track(get_global_transform_with_canvas().affine_inverse()*event.position)
		elif not _pressed.has(event.index):
			return
		get_viewport().set_input_as_handled()

func stick_center() -> Vector2:
	return Vector2(82.0,size.y-82.0)

func button_center(action: int) -> Vector2:
	return Vector2(size.x-69.0,size.y-87.0)+POSITIONS[action]

func _radius(action: int) -> float:
	return 41.0 if action==ATTACK else 32.0 if action<DASH else 29.0

func _track(at: Vector2) -> void:
	var offset := at-stick_center()
	_set_direction(offset.normalized()*clampf((offset.length()-8.0)/49.0,0.0,1.0))

func _set_direction(axis: Vector2) -> void:
	_direction=axis
	steering_changed.emit(axis)
	queue_redraw()

func slot(action: int, caption: String, ready: bool, cooldown: float) -> void:
	if _labels[action]==caption and _available[action]==ready and absf(_cooldowns[action]-cooldown)<0.012:
		return
	_labels[action]=caption
	_available[action]=ready
	_cooldowns[action]=cooldown
	queue_redraw()

func summons(active: bool) -> void:
	if _active_summons!=active:
		_active_summons=active
		queue_redraw()

func _draw() -> void:
	_draw_stick()
	var font := get_theme_font("font")
	for action in range(POSITIONS.size()):
		var at := button_center(action)
		var radius := _radius(action)
		var pressed := action in _pressed.values()
		var tone: Color=_tints[action]
		if not _available[action]:
			tone=tone.lerp(Color("#75898e"),0.72)
		if pressed or (action==SUMMON and _active_summons):
			_halo(at,Vector2.ONE*radius*1.45,Color(tone,0.48))
		draw_circle(at,radius,Color("#19222be6") if not pressed else Color("#536b68ea"),true,-1,true)
		draw_circle(at,radius-3,Color(tone,0.10),true,-1,true)
		draw_circle(at,radius,Color(tone,0.86),false,2.0,true)
		draw_arc(at,radius-4,PI,TAU,30,Color(tone,0.42),1.1,true)
		var extent := Vector2.ONE*(radius*0.61)
		var glyph_color := Color(tone.lightened(0.30),0.93 if _available[action] else 0.43)
		draw_texture_rect(PantheonArt.combat_mark(MARKS[action]),Rect2(at-extent-Vector2(0,6),extent*2),false,glyph_color)
		if _cooldowns[action]>0.0:
			draw_arc(at,radius-3,-PI/2,-PI/2+TAU*_cooldowns[action],32,Color("#080d18db"),5.0,true)
		var font_size := 16 if action==ATTACK else 13
		var caption: String = _labels[action]
		var x := at.x-font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x/2.0
		draw_string(font,Vector2(x,at.y+radius*0.66),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#faecd6"))

func _draw_stick() -> void:
	var center := stick_center()
	_halo(center,Vector2.ONE*76,Color(JADE,0.16))
	draw_circle(center,59,Color("#0f1b24ad"),true,-1,true)
	draw_circle(center,59,Color("#8fbab9b5"),false,2.0,true)
	draw_circle(center,44,Color("#6d9c9c73"),false,1.0,true)
	for index in range(8):
		var dir := Vector2.from_angle(float(index)*TAU/8.0)
		draw_line(center+dir*51,center+dir*57,Color(GOLD,0.54),1.8,true)
	if _direction.length_squared()>0.02:
		var heading := _direction.normalized()
		var wing := heading.orthogonal()
		draw_colored_polygon(PackedVector2Array([center+heading*69,center+heading*56-wing*6,
			center+heading*60,center+heading*56+wing*6]),JADE)
	var grip := center+_direction*40.0
	_halo(grip,Vector2.ONE*32,Color(JADE,0.27))
	draw_circle(grip,22,Color("#233a43e5"),true,-1,true)
	draw_circle(grip,21,Color("#b0e4d9bd"),false,1.8,true)
	draw_circle(grip-Vector2(2,3),12,Color("#597c8091"),true,-1,true)

func _halo(at: Vector2, extent: Vector2, tint: Color) -> void:
	draw_texture_rect(PantheonArt.halo(),Rect2(at-extent,extent*2),false,tint)

static func safe_padding(window: Window, view: Vector2) -> Vector4:
	if not (OS.has_feature("ios") or OS.has_feature("android")):
		return Vector4.ZERO
	var safe:=DisplayServer.get_display_safe_area()
	var bounds:=Rect2i(window.position,window.size)
	if not safe.has_area() or not bounds.has_area() or not safe.intersects(bounds):
		return Vector4.ZERO
	var visible:=bounds.intersection(safe)
	var unit:=view/Vector2(bounds.size)
	var start:=Vector2(visible.position-bounds.position)*unit
	var end:=Vector2(bounds.end-visible.end)*unit
	return Vector4(start.x,start.y,end.x,end.y)
