extends Node

const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")
var failures := PackedStringArray()

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	SaveManager.set_process(false)
	SaveManager.current=SaveManager._normalize({"name":"英靈測試","role":"mage"})
	var records: Array = GameDatabase.constant_from("map-ancient-heroes.js","ancientHeroes",[])
	_check(records.size()==200 and AncientHeroRegistry.profiles.size()==records.size(),"archived roster is complete")
	var cells := {}
	var lines := {}
	var palettes := {}
	var synergies := 0
	for source: Dictionary in records:
		var hero := AncientHeroRegistry.get_hero(str(source.id))
		if hero.is_empty():
			_check(false,"missing "+str(source.id))
			continue
		_check(source.keys().all(func(key): return hero[key]==source[key]),"archived properties match "+str(source.id))
		var key := "%s:%s"%[hero.visual.sheet,hero.visual.row]
		_check(not cells.has(key) and not lines.has(hero.visual.line),"unique sprite and dialogue "+str(hero.id))
		cells[key]=true
		lines[hero.visual.line]=true
		palettes[hero.visual.aura]=true
		_check(ResourceLoader.exists(str(hero.visual.sheet)) and hero.arts.size()==4 and GameDatabase.conditions.has(hero.effect),"visual and combat definitions "+str(hero.id))
		for role: Dictionary in GameDatabase.roles.values():
			_check(not AncientHeroRegistry.synergy(hero,role).is_empty(),"available synergy for "+str(role.id))
			synergies+=1
	_check(palettes.size()==records.size(),"200 distinct aura colors")
	_check(SaveManager.current.ancientRoster.party.is_empty(),"new saves have no recruited hero")
	SaveManager.current=SaveManager._normalize({"role":"mage","name":"英靈測試","ancient":{"hero":{"id":"ancient-1","xp":88}}})
	_check(SaveManager.current.ancientRoster.heroes["ancient-1"].xp==88,"old saves normalize")
	var world: PantheonWorld = WORLD.instantiate()
	add_child(world)
	world.set_physics_process(false)
	var hud = HUD.instantiate()
	add_child(hud)
	hud.bind_world(world)
	hud._open("ancient")
	_check(hud._rows.size()==200 and hud._preview.is_visible_in_tree(),"hero codex renders")
	hud._preview.demo()
	_check(hud._preview._vfx.active,"codex signature demo")
	hud._close()
	_check(not hud._preview._vfx.active,"hidden previews stop")
	var guan := AncientHeroRegistry.get_hero("ancient-1")
	_check(world.party.units.has(guan.id),"migrated follower follows in safe zone")
	_check(world.party.units[guan.id].ancient_art.hero.id==guan.id and world.party.units[guan.id].owner_actor==world.player,"follower render and attribution")
	_check(world.load_region("core-bamboo") and world.party.units[guan.id].ancient_art.hero.id==guan.id,"follower persists across regions")
	var player := world.player
	var victim: PantheonActor = world.wild[0]
	var at := victim.tile
	victim.hp=10000000
	player.set_tile(at)
	var foe: PantheonActor=world.party.units[guan.id]
	foe.set_tile(at)
	world.selected=victim
	world._ai_slice=foe.ai_slot
	world.party.update(Time.get_ticks_msec(),0.016,foe.ai_slot)
	_check(foe.cooldowns.has(guan.arts[0].id),"companion AI casts signature from data")
	await get_tree().create_timer(0.46).timeout
	world.battle.update(0.016)
	_check(victim.status(guan.effect)>0.0,"signature inflicts authored debuff")
	player.rage=99
	world.activate_awakening()
	_check(player.form=="" and world.party.units.has(guan.id),"rage gate preserved")
	player.rage=100
	world.activate_awakening()
	_check(player.form=="ancient" and player.rage==0 and player.ancient_art.hero.id==guan.id and not world.party.units.has(guan.id),"fusion changes look without duplicate escort")
	_check(hud._arrival.visible and hud._arrival.text.contains("關羽") and world._shake>10.0,"arrival banner and recoil")
	_check(world.current_skillbar().size()==4 and world.current_skillbar()[0].id==guan.arts[0].id,"fusion replaces player skills")
	_check(world.battle.basic(player,victim),"fusion uses divine weapon basic")
	_check(world.battle._actions.back().skill.requiresAncient and world.battle._actions.back().skill.ancient,"fused damage is tagged")
	player.form_until=Time.get_ticks_msec()-1
	world.battle.update(0.016)
	_check(player.form.is_empty() and player.ancient_art.hero.is_empty() and world.current_skillbar().size()>4,"form and base arsenal restore")
	world.party.sync(Time.get_ticks_msec())
	_check(world.party.units.has(guan.id) and world.party.units[guan.id].ancient_art.hero.id==guan.id,"escort returns when fusion ends")
	print("Ancient heroes: %d unique sprites, %d dialogues, %d synergy entries, %d failures"%[
		cells.size(),lines.size(),synergies,failures.size()])
	SaveManager.dirty=false
	get_tree().quit(0 if failures.is_empty() else 1)
