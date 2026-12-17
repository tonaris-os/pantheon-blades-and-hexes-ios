extends Node

const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")
var failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, text: String) -> void:
	if not ok:
		failures.append(text)
		push_error(text)

func _run() -> void:
	SaveManager.set_process(false)
	SaveManager.current=SaveManager._normalize({"role":"knight","name":"英靈編隊驗證"})
	var registry:=AncientHeroManager.catalog
	var realms := {}
	for hero: Dictionary in registry.values():
		var map: Dictionary=GameDatabase.map_index[hero.home]
		_check(map.block==hero.realm and hero.appearance_profile.has("weaponSockets"),"hero home and weapon mount "+str(hero.id))
		realms[hero.realm]=true
	_check(registry.size()==200 and realms.size()==7,"200 heroes spread across seven civilizations")
	var quest_id:="ancient-1"
	var gift_id:="ancient-5"
	var gift: String=registry[gift_id].preferred_gifts[0]
	_check(registry[gift_id].home=="core-bamboo","starter negotiation has a physical home")
	SaveManager.current.bag[gift]=3
	for count in range(3):
		AncientHeroManager.negotiate(gift_id,"gift",gift)
	_check(AncientHeroManager.row_of(gift_id).affinity==100 and AncientHeroManager.row_of(gift_id).loyalty==65,"100 affinity recruits at loyalty 65")
	_check(SaveManager.amount(SaveManager.current.bag,gift)==0,"gifts consume real inventory")
	var trial: Dictionary=registry[quest_id].trial
	AncientHeroManager.negotiate(quest_id,"quest")
	AncientHeroManager.record_kill("core-bamboo",trial.target)
	_check(AncientHeroManager.row_of(quest_id).progress==0,"test kills must be in the correct region")
	for i in range(int(trial.count)):
		AncientHeroManager.record_kill(registry[quest_id].home,trial.target)
	_check(AncientHeroManager.row_of(quest_id).status==AncientHeroManager.RECRUITED,"trial auto-recruits after the final objective")
	var data:=AncientHeroManager.state()
	var extras:=["ancient-2","ancient-3","ancient-4","ancient-6"]
	for id: String in extras:
		data.heroes[id]=AncientHeroManager._row(AncientHeroManager.RECRUITED,{},AncientHeroManager.clock_seconds())
	var ids:=[gift_id,quest_id]+extras
	for id: String in ids:
		AncientHeroManager.set_party(id,true)
	_check(data.party.size()==5 and not "ancient-6" in data.party,"five follower slot cap")
	AncientHeroManager.deploy(true)
	var world: PantheonWorld=WORLD.instantiate()
	add_child(world)
	world.set_physics_process(false)
	var hud=HUD.instantiate()
	add_child(hud)
	hud.bind_world(world)
	hud._menu("heroes")
	_check(hud._roster.visible and hud._roster._count.text.contains("6 / 50"),"H opens the roster and reports capacity")
	hud._roster.layout(Vector2(1600,3460))
	_check(hud._roster.size.x*hud._roster.scale.x>1280.0,"portrait roster fills the touch viewport")
	hud._roster.hide()
	_check(world.party.units.size()==5,"five followers spawn in the safe hub")
	_check(world.party.formation(Vector2.ZERO,Vector2.RIGHT,1).y>0 and world.party.formation(Vector2.ZERO,Vector2.RIGHT,2).y<0,
		"fan offsets occupy opposite sides behind the hero")
	await get_tree().process_frame
	for follower: PantheonActor in world.party.units.values():
		_check(follower.ancient_art._last_frame>=5,"followers use sheathed poses in town")
	AncientHeroManager.deploy(false)
	world.party.sync(Time.get_ticks_msec())
	_check(world.party.units.is_empty() and data.party.size()==5,"recall retains assignments")
	AncientHeroManager.deploy(true)
	world.load_region("core-bamboo")
	_check(world.party.units.size()==5,"party follows across maps")
	var potion:=AncientHeroManager.LODGE_WINE
	SaveManager.current.bag[potion]=1
	AncientHeroManager.care(gift_id,"gift",potion)
	_check(AncientHeroManager.row_of(gift_id).loyalty==73,"gifting raises loyalty by eight")
	data.heroes[gift_id].loyalty=33
	AncientHeroManager.on_player_defeat()
	_check(AncientHeroManager.row_of(gift_id).loyalty==27 and hud._hero_alerts.any(func(note: Dictionary)->bool:return note.kind=="warning"),"death triggers warning below 30")
	data.heroes[gift_id].loyalty=15
	AncientHeroManager.on_player_defeat()
	world._sync_ancient_encounters()
	world.party.sync(Time.get_ticks_msec())
	_check(data.heroes[gift_id].status==AncientHeroManager.BETRAYED and not data.party.has(gift_id) and world.party.units.size()==4,
		"below fifteen removes the renegade from deployed party")
	_check(world.ancient_rebels.has(gift_id) and not world.rebellion_notice().is_empty(),"renegade spawns in the original region and blocks its quest")
	var target: PantheonActor=world.ancient_rebels[gift_id]
	_check(target.team=="wild" and target.monster.tier=="ELITE" and not world.terrain.safe(target.tile),"renegade is a hostile elite outside the refuge")
	world.player.set_tile(target.tile)
	world._update_rebel(target,Time.get_ticks_msec())
	_check(target.cooldowns.has(registry[gift_id].arts[0].id),"hostile hero uses signature attacks")
	hud._update_banners(Time.get_ticks_msec())
	hud._update_banners(Time.get_ticks_msec())
	_check(hud._revolt.visible and hud._revolt.text.contains(str(registry[gift_id].name)),"red fullscreen notification is shown")
	SaveManager.current.kills["exp-1-kappa"]=10
	world._record_campaign({})
	_check(not SaveManager.current.quests.has("campaign-001"),"campaign rewards wait until rebellion clears")
	world.battle.harm(target,100000,world.player)
	world._sync_ancient_encounters()
	_check(data.heroes[gift_id].redeem and world.ancient_npcs.has(gift_id),"defeat creates a reconciliation NPC")
	AncientHeroManager.negotiate(gift_id,"redeem")
	_check(data.heroes[gift_id].loyalty==50 and world.rebellion_notice().is_empty() and SaveManager.current.quests.has("campaign-001"),
		"redemption rejoins at 50 and grants earned campaign progress")
	var time:=AncientHeroManager.clock_seconds()
	data.heroes[quest_id].last_care=time-4*AncientHeroManager.DAY
	data.heroes[quest_id].decay_at=time-4*AncientHeroManager.DAY
	var before:=int(data.heroes[quest_id].loyalty)
	AncientHeroManager.apply_neglect(time)
	AncientHeroManager.apply_neglect(time)
	_check(data.heroes[quest_id].loyalty==before-4,"neglect applies once per elapsed day after grace")
	data.heroes[quest_id].loyalty=15
	AncientHeroManager._adjust(quest_id,-2)
	SaveManager.current.bag[AncientHeroManager.PENITENCE]=1
	AncientHeroManager.negotiate(quest_id,"redeem",AncientHeroManager.PENITENCE)
	_check(data.heroes[quest_id].loyalty==50 and SaveManager.amount(SaveManager.current.bag,AncientHeroManager.PENITENCE)==0,"penitence token provides a second redemption path")
	var many:={}
	for id: String in registry:
		many[id]={"status":AncientHeroManager.RECRUITED,"loyalty":65}
	var cap:=AncientHeroManager.normalize({"heroes":many,"party":registry.keys(),"deployed":true})
	_check(cap.heroes.size()==50 and cap.party.size()==5,"load-time caps clamp to fifty and five")
	var saved:=SaveManager._normalize(SaveManager.current.duplicate(true))
	_check(saved.ancientRoster.heroes[gift_id].loyalty==50 and saved.ancientRoster.party==data.party,"party and restored loyalty persist on reload")
	SaveManager.dirty=false
	print("Hero party: 200 heroes, 7 civilizations, caps 50/5, both recruitment and redemption paths, %d failures"%failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
