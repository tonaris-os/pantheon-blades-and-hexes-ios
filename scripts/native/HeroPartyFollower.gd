class_name HeroPartyFollower
extends RefCounted

const FAN := [0.0,-0.48,0.48,-0.93,0.93]
var world: Node
var units: Dictionary = {}
var recover_at: Dictionary = {}

func _init(field: Node) -> void:
	world=field

func formation(at: Vector2, heading: Vector2, slot: int) -> Vector2:
	return at-heading.rotated(float(FAN[slot]))*(2.0+float(slot/2)*0.56)

func remove(id: String) -> void:
	var unit: PantheonActor=units.get(id)
	units.erase(id)
	if is_instance_valid(unit):
		world.battle.units.erase(unit)
		unit.queue_free()

func clear() -> void:
	for id: String in units.keys():
		remove(id)

func defeated(unit: PantheonActor, now: int) -> void:
	var id:=str(unit.get_meta("ancient_id",""))
	remove(id)
	recover_at[id]=now+12000

func sync(now: int) -> void:
	var owner: PantheonActor=world.player
	var record:=AncientHeroManager.state()
	var planned: Array=record.get("party",[]) if record.get("deployed",false) and owner.alive() else []
	var fused:=str(owner.form_profile.get("id","")) if owner.form=="ancient" else ""
	for id: String in units.keys():
		if not id in planned or id==fused or AncientHeroManager.row_of(id).status!=AncientHeroManager.IN_PARTY:
			remove(id)
	var heading:=PantheonTerrain.unproject(owner.aim).normalized()
	for slot in range(planned.size()):
		var id:=str(planned[slot])
		if id==fused or units.has(id) or int(recover_at.get(id,0))>now:
			continue
		var hero: Dictionary=AncientHeroManager.catalog[id]
		var entry:=AncientHeroManager.row_of(id)
		var role_state := {"name":hero.name,"role":hero.role,"level":AncientHeroRegistry.level_of(entry),
			"xp":0,"equipment":{},"skills":{},"points":{}}
		var unit:=PantheonActor.new()
		unit.prepare_hero("escort-"+id,role_state,"companion")
		unit.stats["maxHp"]=AncientHeroRegistry.max_hp(entry)
		unit.stats["maxMp"]=60.0
		unit.hp=unit.max_health()
		unit.mp=unit.max_mana()
		for key in ["power","spellPower"]:
			unit.stats[key]=maxf(unit.damage_power(key=="spellPower"),owner.damage_power(key=="spellPower")*0.50)
		unit.title=str(hero.position)
		unit.owner_actor=owner
		unit.combat_tint=Color(str(hero.visual.aura))
		unit.set_meta("ancient_id",id)
		unit.set_tile(world.terrain.nearest_walkable(formation(owner.tile,heading,slot)))
		world._assign_ai_slot(unit)
		world.actors.add_child(unit)
		unit.set_ancient_appearance(hero)
		unit.ancient_art.pose(owner.aim,0,0.0,0.0,0.0,true)
		units[id]=unit
		world.battle.units.append(unit)

func update(now: int, delta: float, slice: int) -> void:
	var owner: PantheonActor=world.player
	if slice==0:
		sync(now)
	if units.is_empty() or not owner.alive():
		return
	var heading:=PantheonTerrain.unproject(owner.aim).normalized()
	var slots: Array=AncientHeroManager.state().party
	for id: String in units:
		var unit: PantheonActor=units[id]
		var slot:=slots.find(id)
		if slot<0 or not unit.alive():
			continue
		var home:=formation(owner.tile,heading,slot)
		if unit.tile.distance_squared_to(owner.tile)>144.0:
			unit.set_tile(world.terrain.nearest_walkable(home))
		if unit.ai_slot==slice:
			_choose(unit,id,home,owner,slot,now)
		world._step_ai(unit,delta,now)

func _choose(unit: PantheonActor, id: String, home: Vector2, owner: PantheonActor, slot: int, now: int) -> void:
	unit.move_speed=0.0
	var hero: Dictionary=AncientHeroManager.catalog[id]
	var reach:=float(hero.range)
	if not world.terrain.safe(owner.tile):
		var foe: PantheonActor=world.selected
		if not is_instance_valid(foe) or not foe.alive() or world.terrain.safe(foe.tile) or foe.tile.distance_squared_to(owner.tile)>81.0:
			var nearby: Array=world.battle.enemies(unit,minf(9.5,reach+3.0))
			foe=nearby[0] if not nearby.is_empty() else null
		if is_instance_valid(foe):
			unit.engage_weapon(now)
			var gap:=unit.tile.distance_to(foe.tile)
			if not world.terrain.safe(unit.tile) and gap<=reach+0.25:
				if not world.battle.cast(unit,hero.arts[0],1,foe) and gap<2.25:
					world.battle.basic(unit,foe)
				return
			var flank:=foe.tile.direction_to(owner.tile).rotated(float(FAN[slot])*0.76)
			home=foe.tile+flank*maxf(1.05,reach*0.72)
	if unit.tile.distance_squared_to(home)>0.09:
		world._chase_intent(unit,home,now,5.8)
