extends Node

const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")

var _failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_failures.append(problem)
		push_error(problem)

func _run() -> void:
	SaveManager.set_process(false)
	SaveManager.current=SaveManager._normalize({"name":"結界驗證","role":"mage"})
	var world: PantheonWorld = WORLD.instantiate()
	add_child(world)
	world.set_physics_process(false)
	var hud = HUD.instantiate()
	add_child(hud)
	hud.bind_world(world)
	await get_tree().process_frame
	var environment: Environment = world.get_node("Environment").environment
	_check(not environment.glow_enabled and PantheonArt.additive().blend_mode==CanvasItemMaterial.BLEND_MODE_ADD,
		"mobile Compatibility uses additive sprites instead of post-processing glow")
	_check(hud._edge.family=="ember" and hud._edge.mouse_filter==Control.MOUSE_FILTER_IGNORE,"default aura and click-through")
	_check(hud._edge.size==get_viewport().get_visible_rect().size,"full-screen aura")
	_check(hud._fps.text.ends_with(" FPS"),"live FPS label")
	_check(world.spell_effects.get_child_count()==world.CIRCLE_LIMIT,"circles are preallocated")
	await _check_presentation(world,hud)
	world.load_region("core-bamboo")
	await get_tree().process_frame

	var normal_count := 0
	var data_count := 0
	for kind in GameDatabase.region_ecology("core-bamboo"):
		if kind.tier=="NORMAL":
			for level in kind.attributesBySpawnLevel:
				data_count+=level.instances.size()
	for squad: Array in world._squads.values():
		_check(squad.size()>=5 and squad.size()<=8,"squad contains 5–8 monsters")
		normal_count+=squad.size()
		for i in range(squad.size()):
			var member: PantheonActor = squad[i]
			_check(world.terrain.walkable(member.tile) and not world.terrain.safe(member.tile),"squad tile is combat-walkable")
			for j in range(i):
				_check(member.tile.distance_to(squad[j].tile)>=PantheonEnemySpawner.BODY_GAP,"squad members are separate")
	_check(normal_count==data_count,"squad planning retains all authored spawns")
	world.load_region("pantheon-005")
	_check(world.wild.any(func(unit):return unit.monster.tier=="MAP_BOSS" and not unit.has_meta("squad")),"boss stays independent")
	world.load_region("core-bamboo")
	var formed: Array = world._squads.values()[0]
	var center: Vector2 = formed[0].tile
	var hero := world.player
	var target: PantheonActor = formed[0]
	for enemy: PantheonActor in formed:
		enemy.hp=10000000.0
	world.camera.position=PantheonTerrain.project(center)
	world.camera.reset_smoothing()
	world.camera.force_update_scroll()
	await get_tree().process_frame
	var cast_count := 0
	var finishers := 0
	for key: String in GameDatabase.roles:
		var role: Dictionary = GameDatabase.roles[key]
		var sheet := {"role":key,"name":"結界驗證","skills":{},"level":70}
		hero.prepare_hero("player",sheet,"player")
		hero.form=""
		for slot in range(2):
			_reset_attack(world,center)
			var skill: Dictionary = role.activeSkills[slot]
			_check(world.battle.cast(hero,skill,1,target),"accept skill "+str(skill.id))
			var effect = _active_circle(world)
			if effect!=null:
				_check(effect.element==PantheonBattle.visual_element(skill),"skill tint is routed "+str(skill.id))
				_check(effect.material.blend_mode==CanvasItemMaterial.BLEND_MODE_ADD,"circle uses additive blending")
				cast_count+=1
		hero.combo=-1
		hero.last_strike=-10000
		for combo in range(4):
			_reset_attack(world,center)
			_check(world.battle.basic(hero,target),"accept combo %s %s"%[key,combo+1])
			_check(hero.combo==combo%int(role.basicAttack.chainLength),"authored damage combo remains intact")
			_check(hero.spectacle_combo==combo+1,"visual finisher counts four")
			if combo<3:
				_check(_active_circle(world)==null,"only fourth basic creates a finisher circle")
		if _active_circle(world)!=null:
			finishers+=1
	_check(cast_count==24 and finishers==12,"all 12 roles emit both skill effects and a fourth-hit visual")

	hero.prepare_hero("player",{"role":"mage","name":"結界驗證","skills":{},"level":70},"player")
	_reset_attack(world,center)
	var ice: Dictionary = hero.role.activeSkills[1]
	_check(world.battle.cast(hero,ice,1,target) and hud._edge.family=="storm","ice switches to blue")
	var impacts: Array[Dictionary] = []
	world.battle.impact.connect(func(actor: PantheonActor,_amount: float,_critical: bool) -> void:
		impacts.append({"target":actor.actor_id})
	)
	var wave := world.battle._actions.duplicate()
	for hit: Dictionary in wave:
		world.battle._resolve(hit,int(hit.at))
	var hit_ids := {}
	for hit in impacts:
		hit_ids[hit.target]=true
	_check(hit_ids.size()>=5,"one area cast connects with a squad")
	_check(impacts.size()>hit_ids.size() and hud._damage.active_count()>=hit_ids.size(),"multi-hit numbers remain separate")
	for i in range(hud._damage.CAPACITY+8):
		hud._damage.push(target,100.0+i,i%2==0)
	_check(hud._damage.active_count()==hud._damage.CAPACITY and hud._damage.get_child_count()==hud._damage.CAPACITY,"damage labels reuse a bounded pool")
	for i in range(world.CIRCLE_LIMIT+2):
		world._on_spell_visual(hero,center,"storm",0.2,90.0,1.0)
	_check(world.spell_effects.get_child_count()==world.CIRCLE_LIMIT,"burst reuses circle nodes")

	hero.prepare_hero("player",{"role":"hexer","name":"結界驗證","skills":{},"level":70},"player")
	_reset_attack(world,center)
	var curse: Dictionary = hero.role.activeSkills[0]
	_check(world.battle.cast(hero,curse,1,target) and hud._edge.family=="shadow","curse switches to violet")
	_check(world._delayed_shock>=13.0,"curse schedules strong camera shake")
	hero.rage=100.0
	_check(world.battle.activate_form(hero,"rage",Time.get_ticks_msec()),"activate awakening")
	_check(world._delayed_shock>=17.0 and hud._edge.family=="shadow","awakening has violet aura and enhanced shake")
	hero.prepare_hero("player",SaveManager.current,"player")
	world.load_region("core-harbor")
	_check(hud._edge.family=="ember" and _active_circle(world)==null,"region change releases effects")
	SaveManager.dirty=false
	print("Dark magic: ",cast_count," skill visuals, ",finishers," combo finishers, ",normal_count,
		" grouped monsters, ",hit_ids.size()," unique squad targets, ",_failures.size()," failures")
	get_tree().quit(0 if _failures.is_empty() else 1)

func _check_presentation(world: PantheonWorld, hud: CanvasLayer) -> void:
	var origin := GameDatabase.point(world.region.spawn)
	var original: Array = GameDatabase.npc_placements["core-harbor"]
	var services := {}
	for npc: Dictionary in world.npcs:
		services[npc.id]=GameDatabase.point(npc)
	_check(services.size()==original.size(),"harbor keeps all service NPCs")
	for id in ["merchant","quest_board","carter"]:
		var tile: Vector2 = services[id]
		_check(tile.distance_to(origin)>8.0 and world.terrain.safe(tile) and world.terrain.walkable(tile),"service accessible outside plaza: "+id)
		_check(not world.terrain.path_between(origin,tile).is_empty(),"service reachable from plaza: "+id)
	var newcomers := [world.adventurers[0],world.adventurers[1]]
	for unit: PantheonActor in newcomers:
		unit.set_tile(origin)
		_check(not unit._nameplate_detail,"adventurer starts with a short name")
	for frame in range(30):
		for neighbor: PantheonActor in newcomers:
			if frame%world.AI_SLICES==neighbor.ai_slot:
				neighbor.steering=world._adventurer_steering(neighbor)
			world._step_ai(neighbor,1.0/60,Time.get_ticks_msec())
	_check(newcomers[0].tile.distance_to(newcomers[1].tile)>1.15,"adventurers separate from the same position")
	var unit: PantheonActor = newcomers[0]
	_check(world._adventurer_at(unit.position-Vector2(0,58))==unit,"adventurer uses its visible body for hit testing")
	unit.set_render_active(false,false)
	_check(not unit.is_processing(),"off-screen sprite updates sleep")
	unit.set_render_active(true,true)
	_check(unit.is_processing(),"sprite updates resume in camera")

	var original_size: Vector2 = hud._root.size
	for view in [Vector2(1600,900),Vector2(1600,3400),Vector2(560,1040)]:
		hud._root.size=view
		await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO,view).grow(0.01)
		var buttons: Array = hud._links.get_children()+hud._skill_grid.get_children()
		_check(buttons.size()==hud._keys.size()+9 and hud._links.get_children().any(func(item: Button)->bool:return item.text=="英靈 H"),
			"all seven menus and every action remain in the deck")
		for button: Button in buttons:
			var transform := button.get_global_transform()
			_check(bounds.has_point(transform.origin) and bounds.has_point(transform*button.size),"visible hotbar button: "+button.text)
		var center: float = hud._region_banner.position.y+hud._region_banner.size.y*0.5
		_check(absf(center-view.y*0.22)<1.0,"region banner centers at 22% of the viewport")
		_check(hud._region_banner.position.y>hud._target_panel.get_rect().end.y,"region banner clears target details")
	hud._root.size=original_size
	hud._entered()
	var finish: int = hud._region_until
	hud._notice("測試戰鬥資訊")
	hud._update_banners(finish-hud.ZONE_BANNER_FADE-1)
	_check(hud._region_banner.visible and is_equal_approx(hud._region_banner.modulate.a,1.0),"region banner holds without being replaced by combat messages")
	hud._update_banners(finish-hud.ZONE_BANNER_FADE/2)
	_check(hud._region_banner.visible and hud._region_banner.modulate.a<1.0 and hud._region_banner.modulate.a>0.0,"region banner fades smoothly")
	hud._update_banners(finish)
	_check(not hud._region_banner.visible,"region banner clears after fade")

func _reset_attack(world: PantheonWorld, at: Vector2) -> void:
	var hero := world.player
	hero.set_tile(at)
	hero.busy_until=0
	hero.attack_ready=0
	hero.mp=10000
	hero.cooldowns.clear()
	hero.conditions.clear()
	world.battle._actions.clear()
	world.clear_spell_effects()

func _active_circle(world: PantheonWorld) -> Node:
	for effect in world.spell_effects.get_children():
		if effect.active:
			return effect
	return null

