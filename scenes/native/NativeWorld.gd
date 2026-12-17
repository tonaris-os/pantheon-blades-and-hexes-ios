class_name PantheonWorld
extends Node2D

signal entered_region
signal npc_requested(npc: Dictionary)
signal notice(line: String)
signal chat(speaker: String, line: String)
signal return_requested
signal player_aura(family: String, strength: float, hold: float)
signal ancient_arrived(hero: Dictionary)

const MAGIC_CIRCLE := preload("res://scenes/native/MagicCircleVFX.tscn")
const CIRCLE_LIMIT := 6
const AI_SLICES := 10
const AI_NAMES := ["霧港旅人","洛恩","銀風","青柳","暮色獵手","秋雨","雪石","弦月","紅珀","納卡","海燕","藍焰","霧羽","蘭汀","阿瓦"]
const AI_GUILDS := ["潮針旅團","遠帆行者","晨光之約"]
const ADVENTURER_SPACING := 1.65
const HARBOR_SERVICE_OFFSETS := {
	"guard":Vector2(10,-7), "merchant":Vector2(-7,5), "warehouse":Vector2(7,-4),
	"quest_board":Vector2(1,10), "smith":Vector2(-9,-6), "healer":Vector2(-14,1),
	"carter":Vector2(12,19),
}
const HARBOR_HOUSES := [Vector2(8,-9),Vector2(-9,3),Vector2(5,-6),Vector2(-1,8),
	Vector2(-11,-8),Vector2(-16,-1),Vector2(10,17),Vector2(-15,11)]
const ACTIVE_KEYS := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,KEY_0,KEY_Q,KEY_R,KEY_T,KEY_Y]
const KEY_NAMES := ["1","2","3","4","5","6","7","8","9","0","Q","R","T","Y"]

@onready var terrain: PantheonTerrain = $Terrain
@onready var actors: Node2D = $Actors
@onready var battle: PantheonBattle = $Battle
@onready var camera: Camera2D = $Camera
@onready var spell_effects: Node2D = $SpellEffects
var player: PantheonActor
var region: Dictionary = {}
var selected: PantheonActor
var npcs: Array = []
var portals: Array = []
var wild: Array[PantheonActor] = []
var adventurers: Array[PantheonActor] = []
var minions: Array[PantheonActor] = []
var party: HeroPartyFollower
var ancient_npcs := {}
var ancient_rebels := {}
var _ancients_dirty := false
var _next_loyalty_check := 0
var _props: Array[Node] = []
var _animated_props: Array[PantheonProp] = []
var _npc_marks: Array = []
var _travel_lock := 0
var _dash_ready := 0
var _shake := 0.0
var _path_active := false
var mobile_controls := false
var _wanted_zoom := 1.0
var _touch_axis := Vector2.ZERO
var _touch_target: PantheonActor
var _touch_repath := 0
var _touch_blocked := false
var _tap_id := -1
var _tap_at := Vector2.ZERO
var _tap_world := Vector2.ZERO
var _tap_until := 0
var _tap_committed := false
var _waypoint: Sprite2D
var _chat_ready := 0
var _chat_index := 0
var _respawns: Array[Dictionary] = []
var _revive_at := 0
var _last_location := 0
var _ai_slice := 0
var _next_ai_slot := 0
var _active_npc := ""
var _inspected_adventurer: PantheonActor
var _detailed_adventurer: PantheonActor
var _local_rng := RandomNumberGenerator.new()
var instance_kind := ""
var instance_floor := 0
var _instance_until := 0
var _instance_return: Dictionary = {}
var _rift_gate: Dictionary = {}
var _squads: Dictionary = {}
var _squad_ready: Dictionary = {}
var _delayed_shock_at := -1
var _delayed_shock := 0.0

func _ready() -> void:
	actors.child_entered_tree.connect(_light_actor)
	party=HeroPartyFollower.new(self)
	AncientHeroManager.changed.connect(_mark_ancients_dirty)
	AncientHeroManager.allegiance.connect(_ancient_oath)
	if OS.has_feature("web") or OS.has_feature("ios") or ProjectSettings.get_setting("rendering/renderer/rendering_method")=="gl_compatibility":
		var environment: Environment = $Environment.environment.duplicate()
		environment.glow_enabled=false
		$Environment.environment=environment
	for slot in range(CIRCLE_LIMIT):
		spell_effects.add_child(MAGIC_CIRCLE.instantiate())
	_waypoint=Sprite2D.new()
	_waypoint.texture=PantheonArt.combat_mark(0)
	_waypoint.modulate=Color("#8ce6d698")
	_waypoint.material=PantheonArt.additive()
	_waypoint.scale=Vector2(0.21,0.094)
	_waypoint.z_index=1
	_waypoint.hide()
	add_child(_waypoint)
	battle.terrain = terrain
	battle.defeated.connect(_on_defeat)
	battle.impact.connect(_on_impact)
	battle.spell_visual.connect(_on_spell_visual)
	battle.message.connect(func(line: String) -> void: notice.emit(line))
	_local_rng.randomize()
	if not SaveManager.current.is_empty():
		load_region(str(SaveManager.current.map), GameDatabase.point(SaveManager.current.position))

func load_region(id: String, landing := Vector2.INF, smooth := false) -> bool:
	if not GameDatabase.map_index.has(id):
		return false
	instance_kind=""
	instance_floor=0
	_rift_gate={}
	return _activate_region(GameDatabase.map_index[id],landing,smooth)

func _activate_region(record: Dictionary, landing: Vector2, smooth: bool) -> bool:
	var previous_offset := get_viewport().get_camera_2d().get_screen_center_position()-player.position if is_instance_valid(player) else Vector2.ZERO
	region = record
	terrain.load_region(region)
	npcs = _region_npcs()
	portals = region.get("portals", [])
	_active_npc = ""
	for node in actors.get_children():
		if node != player:
			node.queue_free()
	wild.clear()
	adventurers.clear()
	minions.clear()
	party.units.clear()
	ancient_npcs.clear()
	ancient_rebels.clear()
	_props.clear()
	_animated_props.clear()
	_next_ai_slot=0
	_respawns.clear()
	_squads.clear()
	_squad_ready.clear()
	_delayed_shock_at=-1
	_delayed_shock=0.0
	_shake=0.0
	clear_spell_effects()
	_npc_marks.clear()
	selected = null
	_clear_touch_chase()
	_tap_id=-1
	_waypoint.hide()
	_inspected_adventurer = null
	_detailed_adventurer = null
	battle.clear()
	if not is_instance_valid(player):
		player = PantheonActor.new()
		player.prepare_hero("player", SaveManager.current, "player")
		actors.add_child(player)
	player.set_world_light(terrain.light_tone())
	player.target = null
	player.path.clear()
	player.spectacle_combo=0
	_path_active = false
	_revive_at = 0
	var spawn := GameDatabase.point(region.spawn) if landing == Vector2.INF else landing
	player.set_tile(terrain.nearest_walkable(spawn))
	_spawn_objects()
	if instance_kind=="":
		_spawn_ecology()
		_spawn_adventurers()
	battle.units.append(player)
	_sync_ancient_encounters()
	party.sync(Time.get_ticks_msec())
	camera.position = player.position + previous_offset if smooth else player.position
	if smooth:
		camera.offset=Vector2.ZERO
	camera.reset_smoothing()
	_travel_lock = Time.get_ticks_msec()+1700
	if instance_kind=="":
		SaveManager.set_location(str(region.id),player.tile)
	entered_region.emit()
	return true

func _light_actor(node: Node) -> void:
	if node is PantheonActor:
		node.set_world_light(terrain.light_tone())

func trial() -> void:
	if instance_kind!="" or not terrain.safe(player.tile):
		notice.emit("請從安全區進入古文明無盡試煉塔")
		return
	var floor_number := mini(100,int(SaveManager.current.get("trialFloor",0))+1)
	_enter_instance("trial",floor_number)

func _enter_instance(kind: String, floor_number: int) -> void:
	_instance_return={"map":region.id,"tile":player.tile}
	instance_kind=kind
	instance_floor=floor_number
	_instance_until=Time.get_ticks_msec()+45000 if kind=="rift" else 0
	var data := GameDatabase.data
	var floor_row: Dictionary = data.maps.trialFloors[floor_number-1] if kind=="trial" else data.maps.secretRiftTemplate.regionsByLevel[floor_number-1]
	var wave: Dictionary = data.monsters.trialEnemiesByFloor[floor_number-1] if kind=="trial" else data.monsters.secretRiftEnemiesByInputLevel[floor_number-1]
	var definition: Dictionary = floor_row.region.duplicate()
	definition["layout"]={"flagsRows":floor_row.flagsRows}
	definition["zone"]=str(definition.get("core",{}).get("zone","COMBAT_ZONE"))
	_activate_region(definition,Vector2.INF,false)
	for target: Dictionary in wave.targets:
		var enemy := target.duplicate()
		enemy["skills"]=[]
		var spec: Variant = enemy.get("type")
		if GameDatabase.is_value(spec) and spec is Dictionary:
			for skill: Dictionary in spec.get("moves",[]):
				var base: Dictionary = data.monsters.baseMoves.get(skill.get("base",""),{})
				var move := skill.merged({"definition":base})
				enemy.skills.append(move)
		enemy["art"]=str(enemy.get("family","beast"))
		_spawn_monster(str(enemy.id),enemy,enemy.attrs,GameDatabase.point(enemy))

func leave_instance() -> void:
	if instance_kind!="" and not _instance_return.is_empty():
		var destination := _instance_return.duplicate()
		_instance_return={}
		load_region(str(destination.map),destination.tile)

func stored_location() -> Dictionary:
	if instance_kind!="" and not _instance_return.is_empty():
		return _instance_return
	return {"map":region.id,"tile":player.tile}

func _region_npcs() -> Array:
	var placements: Array = GameDatabase.npc_placements.get(region.id,[])
	if region.id!="core-harbor":
		return placements
	var origin := GameDatabase.point(region.spawn)
	var result: Array[Dictionary] = []
	for entry: Dictionary in placements:
		if HARBOR_SERVICE_OFFSETS.has(entry.id):
			var at := terrain.nearest_walkable(origin+HARBOR_SERVICE_OFFSETS[entry.id])
			var npc := entry.merged(GameDatabase.record_point(at),true)
			npc.approach=GameDatabase.record_point(terrain.nearest_walkable(at+Vector2(0,1)))
			result.append(npc)
		else:
			result.append(entry)
	return result

func _spawn_objects() -> void:
	for npc: Dictionary in npcs:
		_prop("npc", str(npc.get("title", npc.name)), GameDatabase.point(npc), _props.size())
		_npc_marks.append(GameDatabase.point(npc))
	for portal: Dictionary in portals:
		if portal.get("mode")!="boundary":
			_prop("portal", str(portal.get("label","傳送陣")), GameDatabase.point(portal))
	for marker: Dictionary in region.get("landmarks", []):
		_prop("altar", str(marker.get("label","")), GameDatabase.point(marker))
	for marker: Dictionary in region.layout.get("regionalSites", []):
		_prop("altar", str(marker.get("name","")), GameDatabase.point(marker))
	var origin := GameDatabase.point(region.spawn)
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = int(region.seed)
	if str(region.zone) == "SAFE_ZONE":
		_prop("landmark","",origin+Vector2(-11,-11),28)
		_prop("landmark","",origin+Vector2(14,6),10)
		_prop("landmark","",origin+Vector2(-16,7),16)
		var houses := HARBOR_HOUSES if region.id=="core-harbor" else [Vector2(-10,-7),Vector2(-8,-10),Vector2(7,10),Vector2(10,5),Vector2(11,-7),Vector2(-9,8),Vector2(13,2),Vector2(-15,11)]
		for offset: Vector2 in houses:
			_prop("house", "",origin+offset,_props.size())
		for offset in [Vector2(-4,-4),Vector2(4,-4),Vector2(-4,4),Vector2(4,4),Vector2(0,-13),Vector2(0,13),Vector2(-13,0),Vector2(13,0)]:
			_prop("brazier","",origin+offset)
		for offset in [Vector2(-6,-6),Vector2(6,6),Vector2(-12,4),Vector2(12,-4)]:
			_prop("crystal","",origin+offset)
	else:
		for anchor: Dictionary in region.layout.get("bossAnchors", []):
			var altar := GameDatabase.point(anchor)
			_prop("altar",str(anchor.get("label","首領祭壇")),altar)
			var monument: int = {"fuso":1,"huaxia":5,"lanna":17,"nordic":2,"greco_roman":14,"mesoamerica":19,"egypt_abyss":20}.get(region.get("block",""),4)
			_prop("landmark","",GameDatabase.point(anchor)+Vector2(-2,-2),monument)
			for n in [-2,2]:
				_prop("brazier","",altar+Vector2(n,0))
				_prop("crystal","",altar+Vector2(n,n))
		for offset in [Vector2(3,-5),Vector2(-4,5),Vector2(7,3),Vector2(-6,-3)]:
			var at := terrain.nearest_walkable(origin+offset)
			if at.distance_to(origin+offset)<2.5:
				_prop("brazier" if offset.x<0 else "crystal","",at)
	for n in range(145):
		var tile := Vector2(layout_rng.randi_range(2,terrain.world_width-3),layout_rng.randi_range(2,terrain.world_height-3))
		if not terrain.walkable(tile) and not terrain.harbor_water(tile):
			_prop("tree","",tile,n)
	for n in range(14):
		var at := origin+Vector2.from_angle(n*2.4)*(9.0+float(n%5)*2.2)
		if terrain.walkable(at) and not terrain.safe(at):
			_prop("tree","",at,n*2+1)

func _prop(kind: String, caption: String, tile: Vector2, type := 0) -> void:
	var prop := PantheonProp.new()
	var habitat := str(region.get("theme",""))
	if habitat not in ["frost","desert","jungle","swamp"]:
		habitat=str(region.get("core",{}).get("dress",habitat))
	prop.configure(kind,caption,tile,type,habitat,terrain.light_tone())
	actors.add_child(prop)
	_props.append(prop)
	if prop.animated():
		_animated_props.append(prop)

func _spawn_ecology() -> void:
	var records: Array[Dictionary] = []
	for raw: Dictionary in GameDatabase.region_ecology(str(region.id)):
		if raw.has("stages"):
			var boss_spawn: Dictionary = raw.get("sampleSpawn", {})
			if not boss_spawn.has("x"):
				continue
			var definition := raw.duplicate()
			var attrs: Dictionary = raw.stages[0].attributes
			records.append({"id":str(raw.id),"definition":definition,"attrs":attrs,"tile":GameDatabase.point(boss_spawn)})
			continue
		for level_row: Dictionary in raw.get("attributesBySpawnLevel", []):
			var definition := raw.duplicate()
			definition.level = int(level_row.level)
			definition.loot = level_row.loot
			for placement: Dictionary in level_row.instances:
				definition.mapNumber = int(placement.get("mapNumber",region.get("number",1)))
				definition.rank = placement.get("rank","normal")
				var spawn_id := str(placement.get("id","%s:%s:%s"%[raw.id,placement.x,placement.y]))
				records.append({"id":spawn_id,"definition":definition.duplicate(),"attrs":level_row.attributes,"tile":GameDatabase.point(placement)})
	for record: Dictionary in PantheonEnemySpawner.arrange(terrain,records):
		_spawn_monster(record.id,record.definition,record.attrs,record.tile,int(record.get("squad",-1)))

func _spawn_monster(id: String, definition: Dictionary, attrs: Dictionary, tile: Vector2, squad := -1) -> void:
	var unit := PantheonActor.new()
	unit.prepare_monster(id,definition,attrs)
	unit.home = tile if terrain.walkable(tile) and squad>=0 else terrain.nearest_walkable(tile)
	unit.set_tile(unit.home)
	unit.set_meta("next_ai",Time.get_ticks_msec()+_local_rng.randi_range(100,2500))
	_assign_ai_slot(unit)
	actors.add_child(unit)
	unit.set_render_active(false,false)
	wild.append(unit)
	battle.units.append(unit)
	if squad>=0:
		unit.set_meta("squad",squad)
		var members: Array = _squads.get(squad,[])
		members.append(unit)
		_squads[squad]=members

func _spawn_adventurers() -> void:
	var classes: Array = GameDatabase.roles.values()
	for index in range(AI_NAMES.size()):
		var role: Dictionary = classes[index%classes.size()]
		var learned := {}
		for skill: Dictionary in role.activeSkills:
			learned[skill.id] = 1
		var gear := {}
		for slot in ["weapon", "body", "head", "feet"]:
			var choices: Array = GameDatabase.equipment.values().filter(func(item: Dictionary) -> bool:
				var restriction: Variant = item.get("role")
				return item.get("slot")==slot and (not GameDatabase.is_value(restriction) or str(restriction)==str(role.id)) and int(PantheonRules.value(item,"setTier",1.0))<=2)
			if not choices.is_empty():
				gear[slot] = choices[(index*7)%choices.size()].id
		var unit := PantheonActor.new()
		unit.prepare_hero("traveler-%s"%index, {"role":role.id,"name":AI_NAMES[index],
			"level":maxi(1,int(region.core.get("levels",[1])[0])),"skills":learned,"equipment":gear}, "adventurer")
		unit.title = "《%s》%s" % [AI_GUILDS[index/5],["見習行者","前線斥候","尋寶客","巡界護衛","祭壇調查員"][index%5]]
		unit.costume = [Color("#edf2ff"),Color("#fce8c4"),Color("#cef3de"),Color.WHITE][index%4]
		var center := GameDatabase.point(region.spawn)
		var delta := Vector2.from_angle(TAU*float(index)/15.0)*(4.7+float(index%5)*1.6)
		unit.home = terrain.nearest_walkable(center+delta)
		unit.set_tile(unit.home)
		unit.set_meta("phase",index%2)
		unit.set_meta("squad",index/5)
		unit.set_meta("next_ai",Time.get_ticks_msec()+600+index*170)
		_assign_ai_slot(unit)
		actors.add_child(unit)
		unit.set_render_active(false,false)
		adventurers.append(unit)
		battle.units.append(unit)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or region.is_empty():
		return
	var now := Time.get_ticks_msec()
	camera.zoom=camera.zoom.lerp(Vector2.ONE*_wanted_zoom,minf(1.0,delta*10.0))
	if _tap_id>=0 and not _tap_committed and now>=_tap_until:
		_tap_committed=true
		_touch_destination(_tap_world)
	battle.update(delta)
	if instance_kind=="rift" and now>=_instance_until:
		leave_instance()
		return
	if not _rift_gate.is_empty() and now>=int(_rift_gate.until):
		if is_instance_valid(_rift_gate.prop):
			_rift_gate.prop.queue_free()
		_rift_gate={}
	if _delayed_shock_at>=0 and now>=_delayed_shock_at:
		_shake=maxf(_shake,_delayed_shock)
		_delayed_shock_at=-1
		_delayed_shock=0.0
	_shake = move_toward(_shake,0.0,44.0*delta)
	var recoil := Vector2(sin(now*0.082),cos(now*0.097)*0.63)*_shake/camera.zoom.x
	camera.offset = camera.offset.lerp(recoil,minf(1,delta*40))
	if not player.alive() and _revive_at>0 and now>=_revive_at:
		player.hp = player.max_health()
		player.mp = player.max_mana()
		player.conditions.clear()
		load_region("core-harbor")
		return
	if player.alive():
		_control_player(delta)
		if now>=_travel_lock:
			for gate: Dictionary in portals:
				var at := GameDatabase.point(gate)
				var landing := Vector2(float(gate.toX),float(gate.toY))
				var seamless: bool = gate.get("mode")=="boundary"
				var crosses := player.tile.distance_to(at)<=0.85
				if seamless:
					var axis: Vector2 = {"east":Vector2.RIGHT,"west":Vector2.LEFT,"north":Vector2.UP,"south":Vector2.DOWN}.get(gate.direction,Vector2.ZERO)
					var lateral := (player.tile-at).dot(axis.orthogonal())
					var along := (player.tile-at).dot(axis)
					crosses = along>=-0.25 and absf(lateral)<=7.0
					landing+=axis*0.54+axis.orthogonal()*lateral
				if crosses:
					if load_region(str(gate.to),landing,seamless):
						return
		if instance_kind=="" and now-_last_location>=450:
			_last_location=now
			SaveManager.set_location(str(region.id),player.tile)
	_update_summons(now,delta)
	if now>=_next_loyalty_check:
		_next_loyalty_check=now+30000
		AncientHeroManager.apply_neglect()
	if _ancients_dirty:
		_ancients_dirty=false
		_sync_ancient_encounters()
		party.sync(now)
	party.update(now,delta,_ai_slice)
	var view := get_viewport().get_canvas_transform().affine_inverse()*get_viewport_rect()
	var art_bounds := view.grow(155.0)
	var ai_bounds := view.grow(340.0)
	_ai_slice=(_ai_slice+1)%AI_SLICES
	for unit in wild:
		_tick_ai(unit,now,delta,art_bounds,ai_bounds)
	for unit in adventurers:
		_tick_ai(unit,now,delta,art_bounds,ai_bounds)
	for index in range(_ai_slice,_animated_props.size(),AI_SLICES):
		var prop := _animated_props[index]
		if is_instance_valid(prop):
			prop.set_animation_visible(art_bounds.has_point(prop.global_position))
	if _ai_slice==0:
		_update_adventurer_label()
		_process_respawns(now)
	if now>=_chat_ready and not adventurers.is_empty():
		_chat_ready = now+9500
		var traveler := adventurers[_chat_index%adventurers.size()]
		var lines := ["我在廣場集合，準備出城解委託。","需要補給的先去商人那裡，出發後再集合。","有看到強化素材的話，我想交換。","剛才的精英掉了素材，下一趟一起去祭壇？","我去確認前方路線，有需要支援就到路口。"]
		chat.emit(traveler.display_name,lines[_chat_index%lines.size()])
		_chat_index+=1

func _assign_ai_slot(unit: PantheonActor) -> void:
	unit.ai_slot=_next_ai_slot%AI_SLICES
	_next_ai_slot+=1

func _tick_ai(unit: PantheonActor, now: int, delta: float, art_bounds: Rect2, ai_bounds: Rect2) -> void:
	if unit.ai_slot==_ai_slice:
		var distance := unit.tile.distance_squared_to(player.tile)
		unit.set_render_active(art_bounds.has_point(unit.position),distance<196.0)
		unit.ai_awake=unit.alive() and unit.visible and (distance<400.0 or ai_bounds.has_point(unit.position))
		if unit.ai_awake:
			unit.move_speed=0.0
			unit.steering=Vector2.ZERO
			if unit.team=="wild":
				if unit.has_meta("ancient_rebel"):
					_update_rebel(unit,now)
				else:
					_update_monster(unit,now)
					unit.steering=(_space_enemy(unit,unit.tile)-unit.tile)*10.0
			else:
				_update_adventurer(unit,now)
				unit.steering=_adventurer_steering(unit)
	if unit.ai_awake:
		_step_ai(unit,delta,now)

func _move_intent(unit: PantheonActor, speed: float, via_path: bool, point := Vector2.ZERO) -> void:
	unit.move_speed=speed
	unit.move_via_path=via_path
	unit.move_goal=point

func _step_ai(unit: PantheonActor, delta: float, now: int) -> void:
	if (unit.move_speed<=0.0 and unit.steering.is_zero_approx()) or now<unit.busy_until or not unit.can_walk() or not unit.visible:
		return
	var at := unit.tile
	if unit.move_speed>0.0:
		var goal := unit.move_goal
		if unit.move_via_path:
			if not unit.path.is_empty() and at.distance_squared_to(Vector2(unit.path[0]))<0.0144:
				unit.path.pop_front()
			goal=at if unit.path.is_empty() else Vector2(unit.path[0])
		var distance := at.distance_to(goal)
		if distance>0.005:
			var next := at.lerp(goal,minf(1.0,unit.move_speed*delta/distance))
			at=terrain.step(at,next-at,1.0)
	if not unit.steering.is_zero_approx():
		var shifted := terrain.step(at,unit.steering,delta)
		if unit.team!="wild" or not terrain.safe(shifted):
			at=shifted
	if not at.is_equal_approx(unit.tile):
		unit.set_tile(at,true)

func _chase_intent(unit: PantheonActor, at: Vector2, now: int, speed: float) -> void:
	var step := terrain.step(unit.tile,unit.tile.direction_to(at),0.22)
	if step.distance_squared_to(unit.tile)>0.0001:
		unit.path.clear()
		_move_intent(unit,speed,false,at)
		return
	if now>=unit.path_until:
		unit.path_until=now+1050
		_move_to(unit,at)
	_move_intent(unit,speed,true)

func _control_player(delta: float) -> void:
	camera.position = player.position
	if not player.can_walk() or player.is_casting():
		return
	if player.form == "backlash":
		var close := battle.enemies(player,10.0)
		if not close.is_empty():
			selected=close[0]
			if not battle.basic(player,selected):
				_walk(player,selected.tile,delta,5.9)
		return
	var axis := Input.get_vector("move_left","move_right","move_up","move_down")
	if mobile_controls and _touch_axis.length_squared()>axis.length_squared():
		axis=_touch_axis
	if axis.length_squared()>0.02:
		_clear_touch_chase()
		_path_active=false
		_waypoint.hide()
		player.path.clear()
		var direction := PantheonTerrain.unproject(axis).normalized()
		var speed := 5.1*PantheonRules.value(player.stats,"moveSpeed",1.0)*(1.0+player.boon("move")-player.status("slow"))
		var next := terrain.step(player.tile,direction,speed*delta*axis.length())
		if not next.is_equal_approx(player.tile):
			player.set_tile(next,true)
	elif is_instance_valid(_touch_target):
		_chase_touch_target(delta)
	elif _path_active:
		_follow_path(player,delta,_walking_speed())
		if player.path.is_empty():
			_path_active=false
			_waypoint.hide()

func _walking_speed() -> float:
	return 5.1*PantheonRules.value(player.stats,"moveSpeed",1.0)*maxf(0.0,1.0+player.boon("move")-player.status("slow"))

func set_mobile_view(enabled: bool, height: int, native_edition := false) -> void:
	var changed := mobile_controls!=enabled
	mobile_controls=enabled
	_wanted_zoom=(2.2 if native_edition else clampf(height*0.00238,2.2,2.6)) if enabled else 1.0
	terrain.set_close_camera(_wanted_zoom)
	if changed:
		camera.zoom=Vector2.ONE*_wanted_zoom
		set_touch_blocked(false)
		if not enabled:
			_clear_touch_chase()

func set_touch_axis(axis: Vector2) -> void:
	_touch_axis=axis
	if axis.length_squared()>0.02:
		_tap_id=-1

func set_touch_blocked(blocked: bool) -> void:
	if blocked==_touch_blocked:
		return
	_touch_blocked=blocked
	_tap_id=-1
	_touch_axis=Vector2.ZERO

func _clear_touch_chase() -> void:
	_touch_target=null
	_touch_repath=0

func _chase_touch_target(delta: float) -> void:
	var target := _touch_target
	if not target.alive() or terrain.safe(target.tile) or player.tile.distance_squared_to(target.tile)>784.0:
		_clear_touch_chase()
		player.path.clear()
		return
	var reach := PantheonRules.value(player.form_profile if player.form=="ancient" else player.role.roleDefinition,"range",1.95)
	if not terrain.safe(player.tile) and player.tile.distance_to(target.tile)<=reach+0.32:
		player.path.clear()
		battle.basic(player,target)
		return
	var now := Time.get_ticks_msec()
	if now>=_touch_repath:
		_touch_repath=now+280
		_move_to(player,target.tile)
	_follow_path(player,delta,_walking_speed())

func _touch_destination(at: Vector2) -> void:
	if not mobile_controls or _touch_blocked or not player.alive() or player.form=="backlash":
		return
	var nearest: PantheonActor
	var distance := INF
	for unit in wild:
		if not is_instance_valid(unit) or not unit.alive() or not unit.visible or terrain.safe(unit.tile):
			continue
		var height := 89.0 if unit.monster.get("tier","") in PantheonRules.BOSS else 60.0
		var anchor := unit.position-Vector2(0,height*0.48)
		var gap := (at-anchor).length_squared()
		if gap<distance and Rect2(unit.position-Vector2(28,height),Vector2(56,height+9)).has_point(at):
			distance=gap
			nearest=unit
	if nearest!=null:
		player.path.clear()
		_path_active=false
		_waypoint.hide()
		_touch_target=nearest
		_touch_repath=0
		selected=nearest
		_inspected_adventurer=null
	else:
		selected=null
		navigate(PantheonTerrain.unproject(at))
		if _path_active:
			_waypoint.position=PantheonTerrain.project(Vector2(player.path.back()))
			_waypoint.show()

func _follow_path(unit: PantheonActor, delta: float, speed: float) -> void:
	if unit.path.is_empty() or not unit.can_walk() or unit.is_casting():
		return
	var at := Vector2(unit.path[0])
	if unit.tile.distance_to(at)<0.12:
		unit.path.pop_front()
		return
	_walk(unit,at,delta,speed)

func _walk(unit: PantheonActor, at: Vector2, delta: float, speed: float) -> void:
	var direction := at-unit.tile
	var move := terrain.step(unit.tile,direction.normalized(),minf(speed*delta,direction.length()))
	unit.set_tile(_space_enemy(unit,move),true)

func _move_to(unit: PantheonActor, at: Vector2) -> void:
	unit.path = terrain.path_between(unit.tile,at)

func _chase(unit: PantheonActor, at: Vector2, now: int, delta: float, speed: float) -> void:
	var next := terrain.step(unit.tile,unit.tile.direction_to(at),speed*delta)
	if next.distance_to(unit.tile)>0.001:
		unit.set_tile(_space_enemy(unit,next),true)
		return
	if now>=unit.path_until:
		unit.path_until=now+1050
		_move_to(unit,at)
	_follow_path(unit,delta,speed)

func _space_enemy(unit: PantheonActor, at: Vector2) -> Vector2:
	if unit.team!="wild" or not unit.has_meta("squad"):
		return at
	return PantheonEnemySpawner.separate(terrain,unit,at,_squads.get(unit.get_meta("squad"),[]))

func _update_monster(unit: PantheonActor, now: int) -> void:
	if not unit.can_walk() or unit.is_casting():
		return
	var aggro := PantheonRules.value(unit.stats,"alert",5.0)
	var leash := PantheonRules.value(unit.stats,"leash",14.0)
	var target := battle.focus(unit,now)
	if not is_instance_valid(target) or not target.alive() or terrain.safe(target.tile) or target.tile.distance_to(unit.home)>leash+5.0:
		target=null
	if target==null and unit.tile.distance_to(player.tile)<28.0 and now>=int(unit.get_meta("next_ai",0)):
		unit.set_meta("next_ai",now+_local_rng.randi_range(450,750))
		var found := battle.enemies(unit,aggro)
		if not found.is_empty():
			target=found[0]
			battle.add_threat(unit,target,0.001,now)
		elif unit.has_meta("squad"):
			for neighbor: PantheonActor in _squads.get(unit.get_meta("squad"),[]):
				if is_instance_valid(neighbor) and is_instance_valid(neighbor.target) and neighbor.target.alive():
					if neighbor.tile.distance_to(unit.tile)<3.8 and neighbor.target.tile.distance_to(unit.home)<=leash and not terrain.safe(neighbor.target.tile):
						target=neighbor.target
						battle.add_threat(unit,target,0.001,now)
						break
	unit.target=target
	var speed := clampf(PantheonRules.value(unit.stats,"stride",250.0)/83.0,1.25,4.2)*(1.0-unit.status("slow"))
	if target==null:
		if unit.tile.distance_to(unit.home)>2.6:
			_chase_intent(unit,unit.home,now,speed)
		elif now>=int(unit.get_meta("patrol_at",0)):
			unit.threat.clear()
			unit.set_meta("patrol_at",now+_local_rng.randi_range(1900,4800))
			_move_to(unit,unit.home+Vector2.from_angle(_local_rng.randf_range(0,TAU))*1.7)
		else:
			_move_intent(unit,speed*0.42,true)
		return
	var distance := target.tile.distance_to(unit.tile)
	var skills: Array = unit.monster.get("skills",[])
	var squad := int(unit.get_meta("squad",-1))
	if not skills.is_empty() and now>=int(_squad_ready.get(squad,0)):
		var index := int(unit.get_meta("next_move",0))%skills.size()
		var raw: Dictionary = skills[index]
		var move: Dictionary = raw.get("definition",raw).duplicate()
		move.name=raw.name
		move.id="mob-%s"%index
		move.power=PantheonRules.value(move,"factor",1.18)
		move.cooldown=PantheonRules.value(move,"cooldown",7200.0)
		move.radius=PantheonRules.value(move,"size",1.8)
		move.kind={"charge":"line","fan":"cone","pool":"pool","ring":"selfRing","nova":"selfRing","line":"line"}.get(move.get("shape",move.get("kind","target")),"target")
		if move.get("kind")=="line":
			move.width=PantheonRules.value(move,"width",1.0)
		var elemental: bool = move.get("elemental",false) or unit.monster.get("damageType")=="magical"
		move.magical=elemental
		if index==0 or elemental:
			var condition: String = {"frost":"slow","venom":"poison","ember":"burn","storm":"stagger","shadow":"silence"}.get(unit.monster.get("elementId",""),"")
			if not condition.is_empty():
				move.conditionApplications=[{"type":condition,"duration":3800 if condition!="stagger" else 550,"value":0.25,"chance":0.8}]
		if battle.cast(unit,move,1,target,true):
			unit.set_meta("next_move",index+1)
			if squad>=0:
				_squad_ready[squad]=now+430
			return
	var ranged: bool = unit.monster.get("damageType")=="magical" or unit.monster.get("archetype") in ["ranged_sniper","ranged","occult"]
	if ranged and distance>2.0 and distance<7.0:
		var shot := {"id":"mob-projectile","name":str(unit.monster.name)+"・射擊","power":1.0,"range":7.0,"kind":"target",
			"cooldown":PantheonRules.value(unit.stats,"interval",1700),"windup":500,"magical":unit.monster.get("damageType")=="magical"}
		if battle.cast(unit,shot,1,target,true):
			return
	if distance<=2.15:
		battle.basic(unit,target)
	elif not ranged or distance>=6.3:
		_chase_intent(unit,target.tile,now,speed)

func _update_adventurer(unit: PantheonActor, now: int) -> void:
	if not unit.alive() or not unit.visible or not unit.can_walk() or unit.is_casting():
		return
	var at := unit.tile
	if not terrain.safe(at):
		var target := unit.target
		if not is_instance_valid(target) or not target.alive() or now>=int(unit.get_meta("next_ai",0)):
			unit.set_meta("next_ai",now+_local_rng.randi_range(600,1100))
			var found := battle.enemies(unit,12.0)
			target = found[0] if not found.is_empty() else null
			for ally in adventurers:
				if ally!=unit and ally.get_meta("squad",0)==unit.get_meta("squad",0) and ally.alive() and ally.tile.distance_to(unit.tile)<8.0:
					if is_instance_valid(ally.target) and ally.target.alive() and ally.target.tile.distance_to(unit.tile)<11.0:
						target=ally.target
						break
			unit.target=target
		if target!=null:
			var skills: Array = unit.role.activeSkills
			if unit.hp<unit.max_health()*0.56:
				for support: Dictionary in skills:
					if support.category=="support" and PantheonRules.value(support,"heal")>0 and battle.cast(unit,support,1):
						return
			var reach := PantheonRules.value(unit.role.roleDefinition,"range",2.1)
			if at.distance_to(target.tile)<=maxf(8.0,reach+0.5):
				var first := int(unit.get_meta("skill_turn",0))
				for offset in range(skills.size()):
					var i := (first+offset)%skills.size()
					var skill: Dictionary = skills[i]
					if skill.category=="attack" and battle.cast(unit,skill,1,target):
						unit.set_meta("skill_turn",i+1)
						return
			if not battle.basic(unit,target) and at.distance_to(target.tile)>reach:
				_chase_intent(unit,target.tile,now,4.0)
			return
	if unit.path.is_empty() and now>=int(unit.get_meta("route_at",0)):
		unit.set_meta("route_at",now+_local_rng.randi_range(3700,6800))
		var phase := int(unit.get_meta("phase",0))
		unit.set_meta("phase",phase+1)
		var destination := unit.home+Vector2.from_angle(phase*1.71)*6.0
		if not _npc_marks.is_empty() and phase%3!=2:
			var index := int(unit.actor_id.get_slice("-",1))
			destination=_npc_marks[(phase+index)%_npc_marks.size()]+Vector2.from_angle(index*2.4+phase)*1.85
		elif not portals.is_empty() and str(region.zone)=="SAFE_ZONE":
			var portal: Dictionary = portals[int(unit.actor_id.get_slice("-",1))%portals.size()]
			destination=GameDatabase.point(portal)
		elif terrain.safe(unit.tile) and not wild.is_empty():
			destination=wild[(int(unit.actor_id.get_slice("-",1))*7)%wild.size()].home
		_move_to(unit,destination)
	_move_intent(unit,3.7,true)
	if str(region.zone)=="SAFE_ZONE" and unit.path.is_empty() and now>=int(unit.get_meta("cross_at",0)):
		for gate: Dictionary in portals:
			if unit.tile.distance_to(GameDatabase.point(gate))<2.4:
				unit.set_meta("cross_at",now+16000)
				unit.set_meta("route_at",now+8500)
				unit.hide()
				get_tree().create_timer(8.0).timeout.connect(func() -> void:
					if is_instance_valid(unit):
						unit.set_tile(unit.home)
						unit.show()
				)
				break

func _adventurer_steering(unit: PantheonActor) -> Vector2:
	var offset := Vector2.ZERO
	for other in adventurers:
		if other==unit or not other.alive() or not other.visible:
			continue
		var gap := unit.tile-other.tile
		if gap.length_squared()>=ADVENTURER_SPACING*ADVENTURER_SPACING:
			continue
		var distance := gap.length()
		var away := gap/distance if distance>0.001 else Vector2.from_angle(float(unit.get_instance_id()+other.get_instance_id())*2.4)
		if distance<=0.001 and unit.get_instance_id()>other.get_instance_id():
			away=-away
		offset+=away*(1.0-distance/ADVENTURER_SPACING)
	return offset.limit_length(1.0)*2.8

func _adventurer_at(world_point: Vector2) -> PantheonActor:
	var closest: PantheonActor
	var best := 1.0
	for unit in adventurers:
		if not unit.alive() or not unit.visible:
			continue
		var relative := (world_point-unit.position+Vector2(0,58))/Vector2(29,55)
		var distance := relative.length_squared()
		if distance<best:
			closest=unit
			best=distance
	return closest

func _update_adventurer_label() -> void:
	var detail: PantheonActor
	if get_viewport().gui_get_hovered_control()==null:
		detail=_adventurer_at(get_global_mouse_position())
	if detail==null and is_instance_valid(_inspected_adventurer) and _inspected_adventurer.alive() and _inspected_adventurer.visible:
		detail=_inspected_adventurer
	if detail==_detailed_adventurer:
		return
	if is_instance_valid(_detailed_adventurer):
		_detailed_adventurer.set_nameplate_detail(false)
	_detailed_adventurer=detail
	if is_instance_valid(detail):
		detail.set_nameplate_detail(true)

func _update_summons(now: int, delta: float) -> void:
	if not player.alive():
		return
	var summon: Variant = player.role.special.get("summon")
	if not summon is Dictionary or not summon.has("summonInterval"):
		return
	if player.role.id=="hexer" and int(player.character.skills.get(summon.id,0))<1:
		return
	for i in range(minions.size()-1,-1,-1):
		var unit := minions[i]
		if not unit.alive() or unit.lifetime<=now:
			battle.units.erase(unit)
			unit.queue_free()
			minions.remove_at(i)
	if now>=player.summon_ready:
		player.summon_ready=now+int(summon.summonInterval)
		if minions.size()<int(summon.capacity):
			var unit := PantheonActor.new()
			var taoist: bool = player.role.id=="taoist"
			var attrs := {"hp":player.max_health()*float(summon.inheritance),"attack":player.damage_power(not taoist)*float(summon.inheritance),
				"armor":PantheonRules.value(player.stats,"armor")*float(summon.inheritance),
				"magicArmor":PantheonRules.value(player.stats,"magicArmor")*float(summon.inheritance),
				"interval":maxf(10000,20000-PantheonRules.value(player.stats.attributes,"spi")*75.0) if taoist else 1850}
			var monster := {"name":"茅山御靈・紫金屍衛" if taoist else "古曼童","tier":"NORMAL","art":"jiangshi" if taoist else "wisp",
				"id":"jiangshi" if taoist else "kuman-thong","level":player.stats.level}
			unit.prepare_monster("summon-%s"%now,monster,attrs)
			unit.team="summon"
			unit.owner_actor=player
			unit.lifetime=now+int(summon.lifetime)
			unit.set_tile(player.tile)
			_assign_ai_slot(unit)
			actors.add_child(unit)
			minions.append(unit)
			battle.units.append(unit)
		elif player.role.id=="hexer":
			var oldest := minions[0]
			for unit in minions:
				if unit.lifetime<oldest.lifetime:
					oldest=unit
			oldest.lifetime=now+int(summon.lifetime)
			oldest.hp=oldest.max_health()
	var heading := PantheonTerrain.unproject(player.aim).normalized()
	var side := heading.orthogonal()
	for i in range(minions.size()):
		var unit := minions[i]
		var distance := 1.2+int(i/2)*1.02 if player.role.id=="taoist" else (1.44 if i==2 else 0.92)
		var offset := (0.62 if i%2==0 else -0.62) if player.role.id=="taoist" else ([0.88,-0.88,0.0][i] as float)
		var home := player.tile-heading*distance+side*offset
		if unit.tile.distance_to(player.tile)>10:
			unit.set_tile(terrain.nearest_walkable(home))
		var target := selected
		var kuman: bool = player.role.id=="hexer"
		if not is_instance_valid(target) or not target.alive():
			if unit.ai_slot==_ai_slice:
				var nearby := battle.enemies(unit,8.2 if kuman else 3.0)
				unit.target=nearby[0] if not nearby.is_empty() else null
			target=unit.target if is_instance_valid(unit.target) and unit.target.alive() else null
		if target!=null:
			if kuman:
				battle.cast(unit,{"id":"wisp-orb","name":"幽綠鬼火彈","power":1.0,"range":8.2,"kind":"target",
					"cooldown":1850,"windup":320,"color":"#39ff88","magical":true},1,target,true)
			elif unit.tile.distance_to(target.tile)<2.15:
				battle.basic(unit,target)
			elif player.tile.distance_to(target.tile)<2.5:
				home=target.tile-heading*1.05+side*offset
		if unit.tile.distance_to(home)>0.18 and unit.can_walk() and not unit.is_casting():
			_chase(unit,home,now,delta,6.4)

func equipped_ancient() -> Dictionary:
	return AncientHeroManager.leader()

func equip_ancient(id: String) -> String:
	return AncientHeroManager.set_party(id,true)

func _mark_ancients_dirty() -> void:
	_ancients_dirty=true

func _ancient_oath(hero: Dictionary, restored: bool) -> void:
	var at := player.tile
	if ancient_npcs.has(hero.id):
		at=GameDatabase.point(ancient_npcs[hero.id].entry)
	_on_spell_visual(player,at,str(hero.family),0.21,155.0,1.1,Color(str(hero.visual.aura)),int(hero.visual.rune))
	ancient_arrived.emit(hero.merged({"oath":true,"restored":restored}))
	if restored:
		_record_campaign({})

func _sync_ancient_encounters() -> void:
	if instance_kind!="" or not is_instance_valid(player):
		return
	var ids: Array=AncientHeroManager.homes.get(str(region.id),[])
	for slot in range(ids.size()):
		var id:=str(ids[slot])
		var state:=AncientHeroManager.row_of(id)
		var hero: Dictionary=AncientHeroManager.catalog[id]
		var station: bool=state.status==AncientHeroManager.WILD or (state.status==AncientHeroManager.BETRAYED and state.redeem)
		if not station and ancient_npcs.has(id):
			var old: Dictionary=ancient_npcs[id]
			npcs.erase(old.entry)
			old.node.queue_free()
			ancient_npcs.erase(id)
		elif station and not ancient_npcs.has(id):
			_place_ancient_npc(hero,slot,bool(state.redeem) and state.status==AncientHeroManager.BETRAYED)
		var hostile: bool=state.status==AncientHeroManager.BETRAYED and not state.redeem
		if not hostile and ancient_rebels.has(id):
			var rebel: PantheonActor=ancient_rebels[id]
			wild.erase(rebel)
			battle.units.erase(rebel)
			rebel.queue_free()
			ancient_rebels.erase(id)
		elif hostile and not ancient_rebels.has(id):
			_spawn_ancient_rebel(hero,slot)

func _encounter_tile(slot: int, combat: bool) -> Vector2:
	var base:=GameDatabase.point(region.spawn)
	for index in range(36):
		var offset:=Vector2.from_angle(0.38+slot*1.67+index*0.58)*(4.5+float(index/6)*2.0)
		var at: Vector2=terrain.nearest_walkable(base+offset)
		if combat and terrain.safe(at):
			continue
		if npcs.any(func(npc: Dictionary)->bool:return at.distance_squared_to(GameDatabase.point(npc))<4.0):
			continue
		return at
	return terrain.nearest_walkable(base+Vector2(13+slot,10))

func _place_ancient_npc(hero: Dictionary, slot: int, redemption: bool) -> void:
	var at:=_encounter_tile(slot,false)
	var entry:=GameDatabase.record_point(at).merged({"id":"negotiate-"+str(hero.id),"name":hero.name,"ancient_id":hero.id})
	var figure:=HeroCharacterRenderer.new()
	figure.position=PantheonTerrain.project(at)
	actors.add_child(figure)
	figure.present(hero)
	figure.pose(Vector2(0.7,-0.2),0,0.0,0.0,0.0,true)
	var nameplate:=PantheonTheme.title(str(hero.name)+(" · 待感化" if redemption else ""),14)
	nameplate.add_theme_font_override("font",ThemeDB.fallback_font)
	nameplate.add_theme_color_override("font_outline_color",Color("#21171c"))
	nameplate.add_theme_constant_override("outline_size",4)
	nameplate.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	nameplate.position=Vector2(-90,-122)
	nameplate.size.x=180
	figure.add_child(nameplate)
	var scroll:=Node2D.new()
	scroll.position=Vector2(0,-133)
	figure.add_child(scroll)
	for layer in [
		[PackedVector2Array([Vector2(-9,-5),Vector2(8,-5),Vector2(9,6),Vector2(-9,6)]),Color("#412c29")],
		[PackedVector2Array([Vector2(-6,-5),Vector2(6,-5),Vector2(5,4),Vector2(-5,4)]),Color("#f2c872")],
	]:
		var segment:=Polygon2D.new()
		segment.polygon=layer[0]
		segment.color=layer[1]
		scroll.add_child(segment)
	for y in [-5,5]:
		var roll:=Line2D.new()
		roll.width=2.0
		roll.default_color=Color("#ffe9a6")
		roll.points=PackedVector2Array([Vector2(-7,y),Vector2(7,y)])
		scroll.add_child(roll)
	var script:=Line2D.new()
	script.width=1.0
	script.default_color=Color("#8a5a36")
	script.points=PackedVector2Array([Vector2(-3,-2),Vector2(3,-2),Vector2(1,1),Vector2(-3,1)])
	scroll.add_child(script)
	npcs.append(entry)
	ancient_npcs[hero.id]={"entry":entry,"node":figure}

func _spawn_ancient_rebel(hero: Dictionary, slot: int) -> void:
	var at:=_encounter_tile(slot,true)
	var level:=maxi(int(player.stats.level),int(region.get("core",{}).get("level",1)))
	var profile:=PantheonRules.profile(GameDatabase.roles[hero.role],{"level":level,"skills":{},"equipment":{},"points":{}})
	var power:=maxf(18.0,PantheonRules.value(profile,"power"))
	var magic:=maxf(18.0,PantheonRules.value(profile,"spellPower"))
	var unit:=PantheonActor.new()
	unit.prepare_monster("rebel-"+str(hero.id),{"id":"rebel-"+str(hero.id),"name":hero.name,"tier":"ELITE",
		"role":hero.role,"race":"humanoid","level":level,"damageType":"hybrid","element":"叛將","color":"#f06773"},
		{"hp":maxf(470.0,float(profile.maxHp)*2.4),"maxMp":999.0,"attack":power*0.92,"focus":magic*0.92,
		"armor":24.0+level*1.8,"magicArmor":21.0+level*1.7,"interval":1180,"poise":28+level,"leash":18})
	unit.title="紅名叛將 · 精英"
	unit.set_meta("ancient_rebel",hero.id)
	unit.home=at
	unit.set_tile(at)
	_assign_ai_slot(unit)
	actors.add_child(unit)
	unit.set_ancient_appearance(hero)
	unit.ancient_art.set_faction_tint(Color("#f46578"))
	wild.append(unit)
	battle.units.append(unit)
	ancient_rebels[hero.id]=unit

func _update_rebel(unit: PantheonActor, now: int) -> void:
	var candidate:=battle.focus(unit,now)
	if not is_instance_valid(candidate) and player.alive() and not terrain.safe(player.tile) and player.tile.distance_squared_to(unit.tile)<121.0:
		candidate=player
	if not is_instance_valid(candidate) or candidate.tile.distance_squared_to(unit.home)>324.0:
		if unit.tile.distance_squared_to(unit.home)>0.1:
			_chase_intent(unit,unit.home,now,5.2)
		return
	var hero: Dictionary=AncientHeroManager.catalog[unit.get_meta("ancient_rebel")]
	var attack: Dictionary=hero.arts[0].merged({"color":"#f46578"},true)
	if not battle.cast(unit,attack,1,candidate,true) and not battle.basic(unit,candidate):
		var gap:=unit.tile.distance_to(candidate.tile)
		if gap>minf(float(hero.range),5.0):
			_chase_intent(unit,candidate.tile,now,5.5)

func can_negotiate_ancient(id: String) -> bool:
	if not is_instance_valid(player) or not player.alive():
		return false
	if ancient_npcs.has(id):
		return player.tile.distance_to(GameDatabase.point(ancient_npcs[id].entry))<=3.4
	if ancient_rebels.has(id):
		var unit: PantheonActor=ancient_rebels[id]
		return is_instance_valid(unit) and unit.alive() and player.tile.distance_to(unit.tile)<=4.0
	return false

func can_care_for(id: String) -> bool:
	if not is_instance_valid(player) or not player.alive():
		return false
	var unit: PantheonActor=party.units.get(id)
	return terrain.safe(player.tile) or (is_instance_valid(unit) and unit.alive() and unit.tile.distance_to(player.tile)<=5.0)

func rebellion_notice(region_id := "") -> String:
	var ids:=AncientHeroManager.rebels_at(str(region.id) if region_id=="" else region_id)
	if ids.is_empty():
		return ""
	var names:=PackedStringArray()
	for id: String in ids:
		names.append(str(AncientHeroManager.catalog[id].name))
	return "任務受阻：需先平息叛將【%s】的阻撓"%"、".join(names)

func activate_awakening() -> void:
	if not is_instance_valid(player) or not player.alive() or player.is_casting() or not player.form.is_empty():
		return
	var hero := equipped_ancient()
	var now := Time.get_ticks_msec()
	if hero.is_empty():
		if not battle.activate_form(player,"rage",now):
			notice.emit("怒氣累積至 100 後可覺醒")
		return
	if player.rage<100.0:
		notice.emit("怒氣累積至 100 後可與%s合體"%hero.name)
		return
	party.remove(str(hero.id))
	player.form="ancient"
	player.form_profile=hero
	player.form_until=now+AncientHeroRegistry.RAGE_DURATION
	player.rage=0.0
	player.combo=-1
	player.last_strike=-10000
	player.conditions.clear()
	player.set_ancient_appearance(hero)
	_on_spell_visual(player,player.tile,str(hero.family),0.10,208.0,1.45)
	_shake=maxf(_shake,17.0)
	ancient_arrived.emit(hero)

func current_skillbar() -> Array:
	return player.form_profile.arts if player.form=="ancient" else player.role.activeSkills

func _on_impact(actor: PantheonActor, _amount: float, critical: bool) -> void:
	if actor==player or actor.last_source==player:
		_shake=maxf(_shake, 3.2 if critical else 1.45)

func _on_spell_visual(actor: PantheonActor, tile: Vector2, family: String, windup: float, radius: float, strength: float, custom_tint := Color.TRANSPARENT, custom_seal := 0) -> void:
	var ally := actor.team=="companion"
	var rebel := actor.has_meta("ancient_rebel")
	if actor!=player and not ally and not rebel:
		return
	if actor==player:
		player_aura.emit(family,strength,windup+1.55)
	if radius>0.0:
		var effect := spell_effects.get_child(0)
		for slot in range(CIRCLE_LIMIT):
			var candidate := spell_effects.get_child(slot)
			if not candidate.active:
				effect=candidate
				break
			if candidate.activated_at<effect.activated_at:
				effect=candidate
		effect.position=PantheonTerrain.project(tile)
		var ancient_id := str(actor.get_meta("ancient_id",actor.get_meta("ancient_rebel","")))
		var ancient: Dictionary = actor.form_profile if actor.form=="ancient" else AncientHeroManager.catalog.get(ancient_id,{})
		var tint := Color(str(ancient.visual.aura)) if not ancient.is_empty() else ClassMotionProfiles.tint(str(actor.role.id),actor.combat_tint) if not actor.role.is_empty() else Color.TRANSPARENT
		var seal := int(ancient.visual.rune) if not ancient.is_empty() else 0
		if custom_tint.a>0.0:
			tint=custom_tint
			seal=custom_seal
		elif rebel:
			tint=Color("#f46578")
		effect.begin(family,radius*0.65 if ally else radius,windup,strength,tint,seal)
	if actor==player and (family=="shadow" or radius>0.0):
		var now := Time.get_ticks_msec()
		_delayed_shock_at=now+roundi(windup*1000.0)
		_delayed_shock=(18.0 if strength>1.2 else 13.5) if family=="shadow" else (7.5 if radius>110.0 else 5.0)

func clear_spell_effects() -> void:
	for effect in spell_effects.get_children():
		effect.release()

func _on_defeat(actor: PantheonActor, killer: PantheonActor) -> void:
	if actor==player:
		AncientHeroManager.on_player_defeat(str(player.form_profile.get("id","")) if player.form=="ancient" else "")
		if player.form=="ancient":
			player.form=""
			player.form_profile={}
			player.set_ancient_appearance({})
		party.clear()
		_revive_at=Time.get_ticks_msec()+2600
		notice.emit("你倒下了 · 即將返回潮汐港鎮")
		return
	if actor.team=="companion":
		party.defeated(actor,Time.get_ticks_msec())
		notice.emit("%s暫時退場，12 秒後重返隊伍"%actor.display_name)
		return
	if actor.team=="adventurer":
		actor.hide()
		actor.set_meta("recover_at",Time.get_ticks_msec()+5000)
		return
	if actor.team!="wild":
		return
	if actor.has_meta("ancient_rebel"):
		var id:=str(actor.get_meta("ancient_rebel"))
		if is_instance_valid(killer) and (killer==player or killer.owner_actor==player):
			AncientHeroManager.mark_rebel_defeated(id)
			notice.emit("%s放下武器了 · 靠近卷軸標記按 E 感化"%actor.display_name)
			wild.erase(actor)
			battle.units.erase(actor)
			ancient_rebels.erase(id)
			if selected==actor:
				selected=null
			actor.queue_free()
		else:
			actor.hp=actor.max_health()
			actor.conditions.clear()
		return
	wild.erase(actor)
	battle.units.erase(actor)
	var squad := int(actor.get_meta("squad",-1))
	if _squads.has(squad):
		_squads[squad].erase(actor)
	if instance_kind=="":
		_respawns.append({"id":actor.actor_id,"monster":actor.monster,"stats":actor.stats,"tile":actor.home,"squad":squad,
			"at":Time.get_ticks_msec()+(18000 if actor.monster.tier=="NORMAL" else 38000)})
	if is_instance_valid(killer) and (killer==player or killer.owner_actor==player):
		var sheet := SaveManager.current
		var old_level: int = sheet.level
		var grant := PantheonRules.reward_xp(actor.monster,old_level,int(sheet.levelCap))
		var hero_id:=str(killer.get_meta("ancient_id","")) if killer.team=="companion" else str(player.form_profile.get("id","")) if player.form=="ancient" else ""
		if instance_kind=="":
			AncientHeroManager.record_kill(str(region.id),str(actor.monster.id),hero_id,grant)
			var realm:=str(region.get("block",""))
			if actor.monster.tier in ["ELITE","MAP_BOSS","REGION_BOSS"] and AncientHeroManager.REALMS.has(realm) and _local_rng.randf()<0.30:
				_drop(AncientHeroManager.relic(realm))
		sheet.xp+=grant
		sheet.kills[actor.monster.id] = int(sheet.kills.get(actor.monster.id,0))+1
		_roll_rewards(actor.monster)
		_record_campaign(actor.monster)
		if instance_kind=="trial" and wild.is_empty():
			var reward: Dictionary = GameDatabase.data.maps.trialFloors[instance_floor-1].reward
			sheet.trialFloor=maxi(int(sheet.get("trialFloor",0)),instance_floor)
			sheet.coins+=int(reward.gold)
			for id in reward.items:
				SaveManager.add_item(sheet.bag,id,int(reward.items[id]))
			notice.emit("第 %s 層試煉完成 · 按 E 離開"%instance_floor)
		elif instance_kind=="rift":
			sheet.coins+=maxi(2,int(actor.monster.level)*2)
			if _local_rng.randf()<0.20:
				_drop("enchant_dust")
		elif actor.monster.tier in ["ELITE","MAP_BOSS"] and _rift_gate.is_empty() and _local_rng.randf()<PantheonRules.number(GameDatabase.constant_from("map-region-events.js","riftChance"),0.05):
			_prop("portal","黃金秘境裂隙",actor.tile)
			_rift_gate={"tile":actor.tile,"until":Time.get_ticks_msec()+60000,"prop":_props.back()}
			notice.emit("黃金秘境裂隙已開啟 · 靠近後按 E")
		sheet.level=GameDatabase.level_at(int(sheet.xp),int(sheet.levelCap))
		if sheet.level>old_level:
			player.refresh_profile()
			player.hp=player.max_health()
			player.mp=player.max_mana()
			notice.emit("升級 · Lv. %s"%sheet.level)
		elif grant>0:
			notice.emit("擊敗 %s · 經驗 +%s"%[actor.display_name,grant])
		SaveManager.mark()
	elif is_instance_valid(killer) and killer.team=="adventurer" and actor.monster.tier!="NORMAL":
		chat.emit(killer.display_name,"隊伍打倒了 %s，準備前往下一處。"%actor.display_name)
	if selected==actor:
		selected=null
	var echo := actor
	get_tree().create_timer(0.75).timeout.connect(func() -> void:
		if is_instance_valid(echo):
			echo.queue_free()
	)

func _process_respawns(now: int) -> void:
	for i in range(_respawns.size()-1,-1,-1):
		var row := _respawns[i]
		if int(row.at)<=now and row.tile.distance_to(player.tile)>2.0:
			_spawn_monster(str(row.id),row.monster,row.stats,row.tile,int(row.squad))
			_respawns.remove_at(i)
	for unit in adventurers:
		if not unit.alive() and now>=int(unit.get_meta("recover_at",now+1000)):
			unit.hp=unit.max_health()
			unit.conditions.clear()
			unit.set_tile(unit.home)
			unit.show()

func _roll_rewards(monster: Dictionary) -> void:
	var reward: Variant = GameDatabase.reference(monster.get("loot",{}))
	if not reward is Dictionary or not reward.has("rates"):
		return
	var rates: Dictionary = reward.rates
	var sheet := SaveManager.current
	var pool: Dictionary = reward.get("forgingPool",{})
	var qty: Dictionary = reward.get("quantities",{})
	if _roll(rates,"coin"):
		var bounds: Array = qty.get("coins",[1,1])
		sheet.coins+=_local_rng.randi_range(int(bounds[0]),int(bounds[1]))
	if _roll(rates,"material"):
		var mats: Array = pool.get("materials",[])
		var key := str(reward.get("familyMaterial",""))
		if not mats.is_empty() and _local_rng.randf()<0.55:
			key=str(mats[_local_rng.randi_range(0,mats.size()-1)])
		_drop(key)
	if _roll(rates,"dust"):
		_drop("enchant_dust")
	if _roll(rates,"trophy"):
		_drop(str(reward.get("collectionTrophy","")))
	if _roll(rates,"gear") and not pool.get("equipment",[]).is_empty():
		var gear: Array = pool.equipment
		_drop(str(gear[_local_rng.randi_range(0,gear.size()-1)]))
	if _roll(rates,"scroll"):
		_drop("enchant_weapon" if _local_rng.randf()<0.5 else "enchant_armor")
	if _roll(rates,"books"):
		var skills: Array = player.role.activeSkills
		var id := str(skills[_local_rng.randi_range(0,skills.size()-1)].id)
		_drop("skillbook_"+id)
	_research_drop(str(monster.get("tier","")),int(region.get("number",0)))

func _research_drop(tier: String, map_number: int) -> void:
	if map_number<1 or map_number>200:
		return
	var advanced := {"ELITE":["academy_elite",0.30],"MAP_BOSS":["academy_boss",0.65],
		"REGION_BOSS":["academy_region",0.90],"WORLD_BOSS":["academy_region",1.0]}
	if advanced.has(tier) and _local_rng.randf()<float(advanced[tier][1]):
		_drop(str(advanced[tier][0]))
		return
	var chance := {"NORMAL":0.045,"ELITE":0.19,"MAP_BOSS":0.38,"REGION_BOSS":0.64,"WORLD_BOSS":1.0}
	if _local_rng.randf()<PantheonRules.value(chance,tier):
		var material: String = ["academy_rune","academy_heart","academy_obsidian","academy_core"][(map_number-1)/50]
		var amount := {"NORMAL":1,"ELITE":1,"MAP_BOSS":2,"REGION_BOSS":3,"WORLD_BOSS":4}
		SaveManager.add_item(SaveManager.current.bag,material,int(amount[tier]))

func _drop(key: String) -> void:
	if GameDatabase.items.has(key) or GameDatabase.equipment.has(key):
		SaveManager.add_item(SaveManager.current.bag,key,1)

func _roll(data: Dictionary, key: String) -> bool:
	return _local_rng.randf()<PantheonRules.value(data,key)

func campaign() -> Dictionary:
	var list: Array = GameDatabase.data.items_and_progression.quests.numberedCampaign
	for quest: Dictionary in list:
		if quest.id not in SaveManager.current.quests:
			return quest
	return {}

func _record_campaign(monster: Dictionary) -> void:
	var quest := campaign()
	if quest.is_empty() or quest.zone!=region.id:
		return
	var hit_tier:=str(monster.get("tier",""))
	if not hit_tier.is_empty() and quest.steps.any(func(step: Dictionary)->bool:
		return step.event=="kill" and step.match.get("species","")=="" and step.match.get("tier","")==hit_tier):
		var tier_key: String="tier-%s-%s"%[quest.zone,hit_tier]
		SaveManager.current.kills[tier_key]=int(SaveManager.current.kills.get(tier_key,0))+1
	if not rebellion_notice().is_empty():
		return
	for step: Dictionary in quest.steps:
		if step.event!="kill":
			return
		var id := str(step.match.get("species",""))
		var value := int(SaveManager.current.kills.get(id,0))
		if id.is_empty():
			value=int(SaveManager.current.kills.get("tier-%s-%s"%[quest.zone,step.match.get("tier","")],0))
		if value<int(step.count):
			return
	SaveManager.current.quests[quest.id]=true
	SaveManager.current.xp+=int(quest.reward.xp)
	SaveManager.current.coins+=int(quest.reward.gold)
	for id in quest.reward.items:
		SaveManager.add_item(SaveManager.current.bag,id,int(quest.reward.items[id]))
	notice.emit("遠征完成 · %s"%quest.title)

func attack() -> void:
	if is_instance_valid(player) and player.form!="backlash":
		player.engage_weapon(Time.get_ticks_msec())
		if battle.basic(player,selected):
			var options := battle.enemies(player,12.0)
			if not options.is_empty():
				selected=options[0]

func cast_index(index: int) -> void:
	if not is_instance_valid(player) or player.form=="backlash":
		return
	var skills := current_skillbar()
	if index<0 or index>=skills.size():
		return
	var skill: Dictionary = skills[index]
	var rank := 1 if player.form=="ancient" else int(player.character.skills.get(skill.id,0))
	if player.form=="ancient":
		skill=skill.merged({"requiresAncient":true},true)
	if rank<1:
		notice.emit("需要先研習 %s"%skill.name)
		return
	player.engage_weapon(Time.get_ticks_msec())
	if not battle.cast(player,skill,rank,selected):
		var available := int(player.cooldowns.get(skill.id,0)) <= Time.get_ticks_msec()
		if available and not player.is_casting():
			notice.emit("目前無法施放 · 確認目標、距離與法力")

func dash() -> void:
	if not is_instance_valid(player) or not player.can_walk() or player.is_casting() or player.form=="backlash":
		return
	var now := Time.get_ticks_msec()
	if now<_dash_ready:
		return
	_dash_ready=now+1400
	var direction := PantheonTerrain.unproject(player.aim).normalized()
	for index in range(8):
		player.set_tile(terrain.step(player.tile,direction,0.34),true)
	player.path.clear()
	_path_active=false
	_clear_touch_chase()
	_waypoint.hide()

func dash_left() -> float:
	return maxf(0,_dash_ready-Time.get_ticks_msec())/1400.0

func interact() -> void:
	if not is_instance_valid(player):
		return
	if instance_kind!="":
		leave_instance()
		return
	if not _rift_gate.is_empty() and player.tile.distance_to(_rift_gate.tile)<=3.1:
		_enter_instance("rift",clampi(int(player.stats.level),1,70))
		return
	var near := {}
	var distance := 3.1
	for npc: Dictionary in npcs:
		var gap := player.tile.distance_to(GameDatabase.point(npc))
		if gap<distance:
			distance=gap
			near=npc
	for id: String in ancient_rebels:
		var rebel: PantheonActor=ancient_rebels[id]
		if is_instance_valid(rebel) and rebel.alive() and player.tile.distance_to(rebel.tile)<distance:
			distance=player.tile.distance_to(rebel.tile)
			near=GameDatabase.record_point(rebel.tile).merged({"id":"reconcile-"+id,"ancient_id":id,"name":rebel.display_name})
	if not near.is_empty():
		_active_npc=str(near.id)
		npc_requested.emit(near)
	else:
		notice.emit("靠近頭頂有驚嘆號的 NPC 後按 E")

func at_service(npc: Dictionary) -> bool:
	return is_instance_valid(player) and _active_npc==str(npc.get("id","")) and player.tile.distance_to(GameDatabase.point(npc))<=3.4

func travel(id: String) -> void:
	if id==str(region.get("id","")):
		return
	if not terrain.safe(player.tile):
		notice.emit("請先回到安全區使用傳送")
	elif id=="core-harbor" or id in SaveManager.current.visited:
		load_region(id)
	else:
		notice.emit("請先沿道路或陸橋抵達該區域")

func navigate(tile: Vector2) -> void:
	if is_instance_valid(player):
		_clear_touch_chase()
		_waypoint.hide()
		_move_to(player,tile)
		_path_active=not player.path.is_empty()

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player) or not player.alive():
		return
	if mobile_controls and event is InputEventScreenTouch and not _touch_blocked:
		if event.pressed and not event.canceled and _tap_id<0 and _touch_axis.length_squared()<0.02:
			_tap_id=event.index
			_tap_at=event.position
			_tap_world=get_canvas_transform().affine_inverse()*event.position
			_tap_until=Time.get_ticks_msec()+240
			_tap_committed=false
			get_viewport().set_input_as_handled()
		elif event.index==_tap_id:
			_tap_id=-1
			if not event.canceled and not _tap_committed:
				_touch_destination(_tap_world)
			get_viewport().set_input_as_handled()
		return
	if mobile_controls and event is InputEventScreenDrag and event.index==_tap_id:
		if event.position.distance_to(_tap_at)>20.0 and not _tap_committed:
			_tap_id=-1
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if mobile_controls and (event.device==InputEvent.DEVICE_ID_EMULATION or _touch_blocked):
			return
		var world_tile := PantheonTerrain.unproject(get_global_mouse_position())
		if mobile_controls and event.button_index==MOUSE_BUTTON_LEFT:
			_touch_destination(get_global_mouse_position())
			return
		if event.button_index==MOUSE_BUTTON_RIGHT:
			navigate(world_tile)
		elif event.button_index==MOUSE_BUTTON_LEFT:
			for unit in wild:
				if unit.alive() and unit.tile.distance_to(world_tile)<1.8:
					_inspected_adventurer=null
					selected=unit
					attack()
					return
			_inspected_adventurer=_adventurer_at(get_global_mouse_position())
			if is_instance_valid(_inspected_adventurer):
				_update_adventurer_label()
				return
			attack()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode==KEY_E:
		interact()
	elif event.physical_keycode==KEY_F:
		activate_awakening()
	elif event.is_action_pressed("dash"):
		dash()
	elif event.is_action_pressed("attack"):
		attack()
	elif event.physical_keycode in ACTIVE_KEYS:
		cast_index(ACTIVE_KEYS.find(event.physical_keycode))

