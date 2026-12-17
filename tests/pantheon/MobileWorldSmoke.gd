extends Node

const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")
var failures: Array[String]=[]

func _ready() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)

func _finger(id: int, position_at: Vector2, down: bool) -> InputEventScreenTouch:
	var event:=InputEventScreenTouch.new()
	event.index=id
	event.position=position_at
	event.pressed=down
	return event

func _run() -> void:
	SaveManager.set_process(false)
	var slot:=SaveManager.slots.find({})
	if slot<0:
		slot=0
		SaveManager.slots[slot]={}
	_check(SaveManager.create_slot(slot,"觸控驗證","knight"),"can create an isolated test character")
	var map: PantheonWorld=WORLD.instantiate()
	add_child(map)
	map.set_mobile_view(true,1039)
	var hud=HUD.instantiate()
	add_child(hud)
	hud.set_mobile(true)
	hud.bind_world(map)
	await get_tree().process_frame
	hud._root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	hud._root.size=Vector2(480,1039)
	hud._layout_hud()
	_check(map.camera.zoom.x>=2.2 and map.camera.zoom.x<=2.6 and hud._touch.visible and not hud._deck.visible,
		"mobile zoom and touch-only deck")
	var control: MobileAdventureControls=hud._touch
	var pointer:=control.get_global_transform_with_canvas()
	var stick:=pointer*control.stick_center()
	for action in range(7):
		_check(Rect2(Vector2.ZERO,control.size).grow(-28.0).has_point(control.button_center(action)),
			"all seven action touch targets fit inside the view")
	control._input(_finger(1,stick,true))
	var drag:=InputEventScreenDrag.new()
	drag.position=pointer*(control.stick_center()+Vector2(52,0))
	drag.index=1
	control._input(drag)
	var before:=map.player.tile
	var dash_at:=pointer*control.button_center(MobileAdventureControls.DASH)
	control._input(_finger(2,dash_at,true))
	_check(map.dash_left()>0.0 and map._touch_axis.x>0.85,
		"dash and joystick accept independent fingers (dash=%s, axis=%s)"%[map.dash_left(),map._touch_axis])
	control._input(_finger(2,dash_at,false))
	map._control_player(0.08)
	_check(map.player.tile.distance_to(before)>0.12,"joystick movement reaches the world")
	control._input(_finger(1,drag.position,false))
	_check(map._touch_axis==Vector2.ZERO,"lifting the driving finger stops movement")
	map.player.set_tile(map.terrain.nearest_walkable(GameDatabase.point(map.region.spawn)))
	var choice:=map.terrain.nearest_walkable(map.player.tile+Vector2(0,4))
	var screen:=map.get_canvas_transform()*PantheonTerrain.project(choice)
	map._unhandled_input(_finger(3,screen,true))
	map._unhandled_input(_finger(3,screen,false))
	_check(map._path_active and map._waypoint.visible,"ground tap starts A* and displays destination")
	map._unhandled_input(_finger(4,screen,true))
	map._tap_until=0
	map._physics_process(0.001)
	_check(map._tap_committed and map._path_active,"held touch commits the same destination")
	map._unhandled_input(_finger(4,screen,false))
	hud._toggle_fold()
	_check(hud._fold_panel.visible and not control.visible and map._touch_blocked,"menu consumes map touch")
	hud._toggle_fold()
	_check(control.visible and not map._touch_blocked,"closing the menu restores movement")
	_check(map.load_region("core-bamboo"),"field region loads from the canonical database")
	var enemy: PantheonActor
	for unit in map.wild:
		if unit.alive() and not map.terrain.safe(unit.tile):
			enemy=unit
			break
	_check(is_instance_valid(enemy),"field spawns hostile targets")
	if is_instance_valid(enemy):
		enemy.show()
		map.player.set_tile(map.terrain.nearest_walkable(enemy.tile+Vector2(1,0)))
		map._touch_destination(enemy.position-Vector2(0,25))
		_check(map.selected!=null and map._touch_target==map.selected,"tapping a hostile locks chase")
		if is_instance_valid(map.selected):
			map.player.set_tile(map.selected.tile)
			map.player.attack_ready=0
			map._control_player(0.016)
			_check(map.player.is_casting(),"touch chase starts a real basic attack in reach")
	map.set_mobile_view(false,900)
	hud.set_mobile(false)
	_check(hud._deck.visible and not control.visible,"desktop restores its keyboard controls")
	SaveManager.dirty=false
	print("Mobile world: zoom, multitouch, A*, target chase, menu, desktop fallback; %d failures"%failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
