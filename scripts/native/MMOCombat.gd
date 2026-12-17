class_name PantheonBattle
extends Node2D

signal impact(actor: PantheonActor, amount: float, critical: bool)
signal defeated(actor: PantheonActor, source: PantheonActor)
signal message(text: String)
signal spell_visual(actor: PantheonActor, point: Vector2, family: String, windup: float, radius: float, strength: float)

var terrain: PantheonTerrain
var units: Array[PantheonActor] = []
var _actions: Array[Dictionary] = []
class Effect:
	var kind := ""
	var sprite := ""
	var from := Vector2.ZERO
	var at := Vector2.ZERO
	var radius := 0.0
	var color := Color.WHITE
	var start := 0
	var until := 0

const EFFECT_CAPACITY := 192
const HEAVY_HITSTOP_MS := 50
var _effects: Array[Effect] = []
var _effect_cursor := 0
var _effects_until := 0
var _effects_drawn := false
var _roll := RandomNumberGenerator.new()
const THREAT_RATE := {"knight":1.8,"greatsword":1.35,"ninja":0.85,"jester":0.85}
const STORM_STYLES := ["thunder","chainbolt","blizzard","frost","ice","lightning","chakralance","alchemyspire"]
const SHADOW_STYLES := ["bone","bind","hexburst","poison","curse","shadow","miasma","ritual","astralvoid"]

func _ready() -> void:
	_roll.randomize()
	for slot in range(EFFECT_CAPACITY):
		_effects.append(Effect.new())

func clear() -> void:
	_actions.clear()
	for effect in _effects:
		effect.until=0
	_effect_cursor=0
	_effects_until=0
	_effects_drawn=false
	units.clear()
	queue_redraw()

func enemies(actor: PantheonActor, range_limit: float) -> Array[PantheonActor]:
	var found: Array[PantheonActor] = []
	var limit_squared := range_limit*range_limit
	for unit in units:
		if is_instance_valid(unit) and (unit.team=="wild")!=(actor.team=="wild") and actor.tile.distance_squared_to(unit.tile)<=limit_squared and unit.alive() and not terrain.safe(unit.tile):
			if (actor.team=="adventurer" and unit.has_meta("ancient_rebel")) or (actor.has_meta("ancient_rebel") and unit.team=="adventurer"):
				continue
			found.append(unit)
	found.sort_custom(func(a: PantheonActor,b: PantheonActor)->bool:
		return actor.tile.distance_squared_to(a.tile)<actor.tile.distance_squared_to(b.tile)
	)
	return found

func basic(actor: PantheonActor, preferred: PantheonActor = null) -> bool:
	var now := Time.get_ticks_msec()
	if not can_act(actor, now) or actor.status("disarm")>0 or terrain.safe(actor.tile) or now<actor.attack_ready:
		return false
	if actor.form=="ancient":
		return _ancient_basic(actor,preferred,now)
	var wild := actor.role.is_empty()
	var reach := 1.8 if wild else PantheonRules.value(actor.role.roleDefinition,"range",1.95)
	if actor.form=="backlash":
		reach=PantheonRules.value(actor.form_profile,"range",reach)
	var target := _target(actor,preferred,reach+0.45)
	if target==null:
		return false
	actor.face_tile(target.tile)
	var frames: Array = [370,580,0] if wild else actor.role.roleDefinition.strike
	var rate := 1.0+PantheonRules.value(actor.stats,"attackSpeed")+actor.boon("speed")+actor.boon("knightTempo")
	if actor.form=="rage":
		rate+=_rage_rule("attackSpeed",0.25)
	var interval := PantheonRules.value(actor.stats,"interval",1600) if wild else PantheonRules.value(actor.stats,"cooldown",450)
	if actor.form=="backlash":
		interval=PantheonRules.value(actor.form_profile,"interval",interval)
	actor.attack_ready = now+roundi(interval/maxf(0.6,rate))
	var hit_at := now+roundi(float(frames[0])/rate+float(frames[2])*actor.tile.distance_to(target.tile))
	var length := 1 if wild else int(actor.role.basicAttack.chainLength)
	var reset_ms := 2200.0 if wild else PantheonRules.value(actor.role.basicAttack,"comboResetMs",2200.0)
	var fresh := now-actor.last_strike>reset_ms
	actor.combo = 0 if fresh else (actor.combo+1)%length
	# Four-hit spectacle cadence is independent of shorter authored damage chains.
	actor.spectacle_combo = 1 if fresh else actor.spectacle_combo % 4 + 1
	actor.last_strike=now
	var next_hit := hit_at+105
	var weights: Array = [1.0]
	var name := "普攻" if wild else str(actor.role.basicAttack.name)
	var motion_style := ""
	var attack_properties := {}
	if not wild:
		var motion := ClassMotionProfiles.combo(str(actor.role.id),actor.spectacle_combo-1)
		var source_step := actor.combo
		if actor.role.id=="samurai" and source_step in [1,2]:
			source_step=3-source_step
		var entry: Dictionary = actor.role.basicAttack.stages[source_step]
		if actor.role.id=="alchemist" and actor.tile.distance_to(target.tile)<=3.0:
			entry=actor.role.basicAttack.automail.stages[actor.combo]
		weights.assign(entry.contacts.map(func(row: Dictionary)->float:return float(row.weight)))
		name=str(motion[0])
		motion_style=str(motion[1])
		if motion_style=="dash" and actor.role.id in ["samurai","ninja"]:
			attack_properties["motionDash"]=0.64
		if actor.role.id=="knight" and actor.spectacle_combo in [2,4]:
			attack_properties["poise"]=0.38 if actor.spectacle_combo==2 else 0.55
			if actor.spectacle_combo==4:
				attack_properties["conditionApplications"]=[{"type":"fracture","value":0.12,"duration":2400,"guaranteed":true}]
		if weights.size()>1:
			next_hit=hit_at+roundi(float(entry.contacts[1].at)-float(entry.contacts[0].at))
		if entry.strike.get("activeUntil") is float and actor.role.id!="samurai":
			var authored_end := PantheonRules.value(entry.strike,"ends",440.0)
			hit_at=now+roundi(PantheonRules.value(entry.strike,"hitAt",210.0)/rate)
			next_hit=now+roundi(PantheonRules.value(entry.strike,"followHit",float(hit_at-now)+110.0)/rate)
			actor.start_action("attack",now+roundi(PantheonRules.value(entry.strike,"releaseAt",authored_end*0.25)/rate),now+roundi(authored_end/rate))
	if not actor.is_casting():
		actor.start_action("attack",hit_at,maxi(hit_at+roundi(float(frames[1])/rate),next_hit+95 if weights.size()>1 else hit_at+85))
	var launch_at := hit_at
	if not motion_style.is_empty():
		var projectile := _projectile_for(str(actor.role.id),target.tile.distance_to(actor.tile),motion_style)
		if projectile!="" and actor.form!="backlash":
			var travel := clampi(roundi(actor.tile.distance_to(target.tile)*25.0),45,240)
			launch_at=maxi(now,hit_at-travel)
			_queue_projectile(actor,target.tile,launch_at,maxi(70,hit_at-launch_at),projectile)
		actor.begin_motion(now,launch_at,next_hit if weights.size()>1 else hit_at,actor.busy_until,motion_style)
	_add_effect("windup",actor.tile,actor.tile,0.55,actor.combat_tint,hit_at-now)
	if actor.team=="player" and actor.spectacle_combo==4:
		var family := "shadow" if actor.form!="" or actor.role.id=="hexer" else "ember"
		spell_visual.emit(actor,target.tile,family,(hit_at-now)/1000.0,128.0,1.15)
	for i in range(weights.size()):
		_actions.append({"source":actor,"target":target,"at":hit_at if i==0 else next_hit,"weight":weights[i],"reach":reach,
			"basic":true,"name":name,"skill":attack_properties,"index":i,"count":weights.size(),"point":target.tile})
	return true

func _ancient_basic(actor: PantheonActor, preferred: PantheonActor, now: int) -> bool:
	var hero := actor.form_profile
	var reach := float(hero.range)
	var target := _target(actor,preferred,reach+0.35)
	if target==null:
		return false
	actor.face_tile(target.tile)
	actor.combo=0 if now-actor.last_strike>1600 else (actor.combo+1)%4
	actor.last_strike=now
	var tempo := float(hero.visual.cadence)
	var contact := now+roundi((310.0 if actor.combo==3 else 210.0)/tempo)
	actor.attack_ready=contact+roundi(290.0/tempo)
	actor.start_action("attack",contact,actor.attack_ready)
	var stage := [0.64,0.78,0.91,1.16][actor.combo] as float
	var art: Dictionary = hero.arts[0].merged({
		"kind":"line" if reach>4.0 else "strike","power":float(hero.power)*stage,
		"conditionApplications":hero.arts[0].conditionApplications if actor.combo==3 else [],
		"buff":null,"requiresAncient":true,
	},true)
	_add_effect("windup",actor.tile,actor.tile,0.64,Color(str(hero.visual.aura)),contact-now)
	if actor.combo==3:
		spell_visual.emit(actor,target.tile,str(hero.family),(contact-now)/1000.0,120.0,1.13)
	_actions.append({"source":actor,"target":target,"at":contact,"weight":1.0,"reach":reach,
		"point":target.tile,"index":0,"count":1,"basic":false,"skill":art,"name":str(hero.visual.weaponName)})
	return true

func cast(actor: PantheonActor, raw: Dictionary, rank: int, preferred: PantheonActor = null, monster_cast: bool = false) -> bool:
	var now := Time.get_ticks_msec()
	if rank<1 or not can_act(actor,now) or actor.status("silence")>0 or actor.status("confusion")>0:
		return false
	if raw.has("id") and int(actor.cooldowns.get(raw.id,0))>now:
		return false
	var skill := PantheonRules.skill_at(raw,rank)
	var key := str(skill.get("id",skill.get("name","skill")))
	var power := PantheonRules.value(skill,"power",PantheonRules.value(skill,"factor",0.0))
	var kind := str(skill.get("kind","target"))
	var reach := PantheonRules.value(skill,"range",2.5)
	var radius := PantheonRules.value(skill,"radius",PantheonRules.value(skill,"size",2.0))
	var conditions: Variant = skill.get("conditionApplications",skill.get("afflictions",[]))
	var targets_enemies: bool = power>0 or (conditions is Array and not conditions.is_empty()) or PantheonRules.value(skill,"taunt")>0
	var target: PantheonActor
	if targets_enemies:
		if terrain.safe(actor.tile):
			return false
		target=_target(actor,preferred,maxf(reach,radius if kind=="selfRing" else 0.0)+0.25)
		if target==null and kind!="selfRing":
			return false
	elif kind!="self" and kind!="selfRing" and not monster_cast:
		target=_target(actor,preferred,reach+0.25)
	var cost := PantheonRules.value(skill,"mp")*(1.0-PantheonRules.value(actor.stats,"manaReduction"))*(1.0+actor.status("manaCost"))
	if int(actor.cooldowns.get(key,0))>now or actor.mp<cost:
		return false
	actor.mp-=cost
	var windup := roundi(PantheonRules.value(skill,"windup",350.0)*(1.0-PantheonRules.value(actor.stats,"castHaste")))
	var recovery := roundi(PantheonRules.value(skill,"recovery",230.0))
	var strike_at := now+windup
	var count := maxi(1,int(PantheonRules.value(skill,"hits",PantheonRules.value(skill,"pulses",1.0))))
	var separation := maxi(70,int(PantheonRules.value(skill,"hitInterval",PantheonRules.value(skill,"pulseInterval",110))))
	var cooldown := PantheonRules.value(skill,"cooldown",7800.0)
	if actor.form=="rage":
		cooldown*=1.0-_rage_rule("cooldown",0.30)
	actor.cooldowns[key]=now+roundi(cooldown)
	actor.start_action("skill",strike_at,strike_at+recovery+(count-1)*separation)
	var point := actor.tile
	if target!=null:
		point=target.tile
		actor.face_tile(point)
	if kind=="selfRing" or kind=="self":
		point=actor.tile
	if target!=null and (skill.has("travel") or skill.has("meleeRush") or skill.has("ninjaBlink")) and reach<5.0:
		var delta := point-actor.tile
		actor.set_tile(terrain.step(actor.tile,delta.normalized(),maxf(0,minf(delta.length()-1.1,2.2))))
	if not actor.role.is_empty() and not skill.get("ancient",false):
		var motion := ClassMotionProfiles.cast_style(str(actor.role.id),skill)
		var cast_release := strike_at
		if target!=null and kind in ["target","line","strike","volley"] and (str(actor.role.id) in ClassMotionProfiles.CASTERS or actor.role.id=="ninja"):
			var bolt := _projectile_for(str(actor.role.id),actor.tile.distance_to(point),motion)
			if bolt!="":
				var travel := clampi(roundi(actor.tile.distance_to(point)*23.0),60,220)
				cast_release=maxi(now,strike_at-travel)
				_queue_projectile(actor,point,cast_release,maxi(60,strike_at-cast_release),bolt)
		actor.begin_motion(now,cast_release,strike_at+(count-1)*separation,actor.busy_until,motion)
	if targets_enemies:
		_add_effect("windup",point,point,radius if kind in ["selfRing","pool","domain"] else 0.65,
			Color("#ed7770") if actor.team=="wild" else actor.combat_tint,windup)
	if skill.get("ancient",false):
		spell_visual.emit(actor,point,str(skill.ancientFamily),windup/1000.0,
			clampf(86.0+radius*20.0,100.0,170.0),1.1 if actor.form=="ancient" else 0.72)
	elif actor.team=="player" and not monster_cast:
		var family := visual_element(skill)
		var slots: Array = actor.role.activeSkills
		var showcase: bool = PantheonRules.value(raw,"initialRank")>0 or (slots.size()>0 and key==str(slots[0].id)) or (slots.size()>1 and key==str(slots[1].id))
		var world_radius := clampf(87.0 + maxf(radius,PantheonRules.value(skill,"meleeRadius")) * 25.0,108.0,213.0)
		var full := showcase or ClassMotionProfiles.uses_circle(str(actor.role.id),skill,radius)
		spell_visual.emit(actor,point,family,windup/1000.0,world_radius if full else 0.0,1.08 if family=="shadow" else 0.95)
	for i in range(count):
		var weights: Variant = skill.get("hitWeights",[])
		var weight := 1.0/float(count)
		if weights is Array and i<weights.size():
			weight=float(weights[i])
		_actions.append({"source":actor,"target":target,"at":strike_at+i*separation,"reach":reach,"radius":radius,
			"weight":weight,"basic":false,"name":str(skill.get("name","技能")),"skill":skill,
			"index":i,"count":count,"point":point,"wild":monster_cast})
	return true

static func visual_element(skill: Dictionary) -> String:
	var style := str(skill.get("style","")).to_lower()
	var name := str(skill.get("name",""))
	if SHADOW_STYLES.has(style) or str(skill.get("id","")).begins_with("hexer-") or _contains_label(name,["詛咒","巫蠱","暗影","咒詛","血咒","鬼咒","反噬","覺醒","變身"]):
		return "shadow"
	if STORM_STYLES.has(style) or _contains_label(name,["冰","霜","雷","電","極寒"]):
		return "storm"
	return "ember"

static func _contains_label(label: String, terms: Array) -> bool:
	for term: String in terms:
		if label.contains(term):
			return true
	return false

func can_act(actor: PantheonActor, now: int) -> bool:
	return is_instance_valid(actor) and actor.alive() and now>=actor.busy_until and not actor.controlled()

func _target(actor: PantheonActor, preferred: PantheonActor, distance: float) -> PantheonActor:
	if is_instance_valid(preferred) and preferred.alive() and (preferred.team=="wild")!=(actor.team=="wild") and not terrain.safe(preferred.tile) and actor.tile.distance_to(preferred.tile)<=distance:
		if not (actor.has_meta("ancient_rebel") and preferred.team=="adventurer") and not (actor.team=="adventurer" and preferred.has_meta("ancient_rebel")):
			return preferred
	var options := enemies(actor,distance)
	return options[0] if not options.is_empty() else null

func add_threat(enemy: PantheonActor, source: PantheonActor, amount: float, now: int) -> void:
	if not is_instance_valid(source) or not source.alive() or amount<=0 or enemy.team!="wild":
		return
	var entry: Dictionary = enemy.threat.get(source.actor_id,{"actor":source,"value":150.0,"at":now})
	entry.value=threat_value(entry,now)+amount
	entry.at=now
	enemy.threat[source.actor_id]=entry

func threat_value(row: Dictionary, now: int) -> float:
	return float(row.value)*pow(0.96,maxf(0.0,now-int(row.at)-4000)/1000.0)

func focus(enemy: PantheonActor, now: int) -> PantheonActor:
	if enemy.taunt_until>now and is_instance_valid(enemy.taunt_source) and enemy.taunt_source.alive() and not terrain.safe(enemy.taunt_source.tile):
		return enemy.taunt_source
	var current: PantheonActor = enemy.target if is_instance_valid(enemy.target) else null
	var rival: PantheonActor
	var top := 0.0
	var current_value := 0.0
	var leash := PantheonRules.value(enemy.stats,"leash",14.0)
	for id in enemy.threat.keys():
		var entry: Dictionary = enemy.threat[id]
		if not is_instance_valid(entry.actor) or not entry.actor.alive() or terrain.safe(entry.actor.tile) or entry.actor.tile.distance_to(enemy.home)>leash+5.0:
			enemy.threat.erase(id)
			continue
		var value := threat_value(entry,now)
		if value>top:
			rival=entry.actor
			top=value
		if entry.actor==current:
			current_value=value
	if not is_instance_valid(current) or current_value<=0:
		return rival
	if rival!=null and rival!=current:
		var ratio := 1.15 if enemy.tile.distance_to(rival.tile)<=2.5 else 1.30
		if top>current_value*ratio:
			_add_effect("impact",enemy.tile,enemy.tile,0.62,Color("#f37669"),260)
			return rival
	return current

func _taunt(enemy: PantheonActor, source: PantheonActor, duration: float, now: int) -> void:
	if enemy.team!="wild" or duration<=0.0:
		return
	var high := 150.0
	for row: Dictionary in enemy.threat.values():
		high=maxf(high,threat_value(row,now))
	enemy.threat[source.actor_id]={"actor":source,"value":high*1.2,"at":now}
	enemy.taunt_until=now+roundi(duration)
	enemy.taunt_source=source

func apply(actor: PantheonActor, entry: Dictionary, attacker: PantheonActor) -> void:
	var kind := str(entry.get("type",""))
	var duration := PantheonRules.value(entry,"duration")
	if kind.is_empty() or duration<=0.0 or not actor.alive():
		return
	if actor.form=="backlash" and kind in ["stagger","root","silence"]:
		return
	if actor.boon("immunity")>0 and kind in ["stagger","root","petrify","silence","fear"]:
		return
	if (actor.boon("wallCounter")>0 or actor.boon("priestMiracle")>0) and kind in ["stagger","root","petrify","silence","fear"]:
		return
	if actor.monster.get("race")=="construct" and kind in ["poison","bleed"]:
		return
	var resisted := PantheonRules.value(actor.stats,"statusResistance")
	if not entry.get("guaranteed",false) and _roll.randf()>clampf(0.93+PantheonRules.value(attacker.stats,"statusHitBonus")-resisted,0.05,1.0):
		return
	var boss: bool = actor.monster.get("tier","") in PantheonRules.BOSS
	var strength := PantheonRules.value(entry,"value",1.0)
	if boss and kind in ["stagger","root","fear","petrify"]:
		duration*=0.25
	elif boss and kind in ["weaken","fracture","magicArmor","attackSpeed","slow","accuracy","blind","evasion","exposed"]:
		strength*=0.55
	var now := Time.get_ticks_msec()
	var dot := PantheonRules.value(entry,"factor")*PantheonRules.value(attacker.stats,"dotPower",attacker.damage_power(true))*PantheonRules.value(attacker.stats,"dotMultiplier",1.0)
	dot *= PantheonRules.value(entry,"rankScale",1.0)
	var list: Array = actor.conditions.get(kind,[])
	var item := {"until":now+roundi(duration*(1.0-PantheonRules.value(actor.stats,"vitalityReduction"))),
		"tick":now+1000,"value":strength,"damage":dot,"source":attacker}
	match str(entry.get("stackMode","refresh")):
		"stack","independent":
			list.append(item)
			var cap := maxi(1,int(PantheonRules.value(entry,"maxStacks",3)))
			while list.size()>cap:
				list.pop_front()
		_:
			if not list.is_empty():
				item.value=maxf(strength,float(list.back().value))
				item.damage=maxf(dot,float(list.back().damage))
			list=[item]
	actor.conditions[kind]=list

func _support(actor: PantheonActor, skill: Dictionary, now: int) -> void:
	var hold := PantheonRules.value(skill,"duration",5000)
	for key in ["buff","linkedBuff","windupBuff"]:
		var settings: Variant=skill.get(key)
		var rows: Array=settings if settings is Array else [settings]
		for row: Variant in rows:
			if row is Dictionary and row.has("type"):
				actor.boons[row.type]={"value":PantheonRules.value(row,"value",1.0),"until":now+roundi(PantheonRules.value(row,"duration",hold))}
	if skill.has("lifeShield"):
		var build: Variant=skill.lifeShield
		var fraction := PantheonRules.value(build,"hp",0.22) if build is Dictionary else PantheonRules.number(build,0.22)
		var mana := PantheonRules.value(build,"mana") if build is Dictionary else 0.0
		var shield_at := now+roundi(PantheonRules.value(build,"duration",hold) if build is Dictionary else hold)
		var defense := PantheonRules.value(build,"defense") if build is Dictionary else 0.0
		var dual := PantheonRules.value(actor.stats,"armor")+PantheonRules.value(actor.stats,"magicArmor")
		actor.shield=maxf(actor.shield,fraction*actor.max_health()+mana*actor.max_mana()+dual*defense)
		actor.shield_until=shield_at
		if build is Dictionary and PantheonRules.value(build,"resistance")>0:
			actor.boons["shieldGuard"]={"value":PantheonRules.value(build,"resistance"),"until":shield_at}
	var heal := PantheonRules.value(skill,"heal")
	var mana := PantheonRules.value(skill,"mana")
	if heal>0:
		_heal(actor,actor,heal)
	if mana>0:
		actor.mp=minf(actor.max_mana(),actor.mp+mana*actor.max_mana())
	if skill.get("purge",false):
		actor.conditions.clear()
	if PantheonRules.value(skill,"wallCounter")>0:
		actor.boons["wallCounter"]={"value":skill.wallCounter,"until":now+roundi(hold)}
	if skill.get("mageField",false)==true:
		actor.boons["mageField"]={"value":0.18,"until":now+roundi(hold),"origin":actor.tile,"tick":now+1000}
		_add_effect("windup",actor.tile,actor.tile,PantheonRules.value(skill,"radius",4),Color("#aad9fc"),roundi(hold))
	if PantheonRules.value(skill,"retreat")>0:
		var direction := -PantheonTerrain.unproject(actor.aim).normalized()
		for step in range(ceili(PantheonRules.value(skill,"retreat")*4.0)):
			actor.set_tile(terrain.step(actor.tile,direction,0.25))
	if skill.get("clearStrain",false):
		actor.strain=0
	actor.strain=maxf(0,actor.strain-PantheonRules.value(skill,"reduceStrain"))
	if PantheonRules.value(skill,"rageGain")>0:
		actor.rage=minf(100,actor.rage+PantheonRules.value(skill,"rageGain"))
	var costs: Variant=skill.get("resourceCosts")
	if costs is Array:
		for cost: Dictionary in costs:
			match cost.type:
				"strain":
					actor.strain+=PantheonRules.value(cost,"value")
				"selfDamage":
					var basis := actor.hp if cost.get("basis")=="currentHp" else actor.max_health()
					actor.hp=maxf(1.0,actor.hp-basis*PantheonRules.value(cost,"value"))
				_:
					apply(actor,cost,actor)
	if actor.strain>=100 and GameDatabase.is_value(actor.role.get("special",{}).get("backlash")):
		activate_form(actor,"backlash",now)
	if actor.role.id=="knight" and PantheonRules.value(skill,"guardianGain")>0:
		actor.guardian=mini(5,actor.guardian+roundi(PantheonRules.value(skill,"guardianGain")))
	if heal>0 or mana>0 or skill.has("buff") or skill.has("lifeShield"):
		_add_effect("impact",actor.tile,actor.tile,1.6,Color("#b9f5bf"),450)

func _heal(subject: PantheonActor, source: PantheonActor, fraction: float) -> void:
	var before := subject.hp
	subject.hp=minf(subject.max_health(),subject.hp+fraction*subject.max_health()*(1.0-subject.status("antiheal")))
	if subject.hp<=before:
		return
	var now := Time.get_ticks_msec()
	for candidate in enemies(subject,16):
		if candidate.target==subject or candidate.threat.has(subject.actor_id):
			add_threat(candidate,source,(subject.hp-before)*0.45,now)

func activate_form(actor: PantheonActor, kind: String, now: int) -> bool:
	if actor.role.is_empty() or not actor.form.is_empty() or not actor.alive():
		return false
	var form_profile: Variant=actor.role.special.get(kind)
	if not form_profile is Dictionary or not form_profile.has("name"):
		return false
	if kind=="rage" and actor.rage<100:
		return false
	actor.form=kind
	actor.form_profile=form_profile
	actor.form_until=now+(12000 if kind=="backlash" else roundi(_rage_rule("duration",15000.0)))
	if kind=="rage":
		actor.rage=0.0
	else:
		actor.strain=0.0
		actor.hp*=3.0
	actor.conditions.clear()
	_add_effect("impact",actor.tile,actor.tile,4.0,Color(form_profile.color),750)
	if actor.team=="player":
		spell_visual.emit(actor,actor.tile,"shadow",0.19,181.0,1.34)
	message.emit(str(actor.display_name)+" · "+str(form_profile.name))
	return true

func _rage_rule(key: String, fallback: float) -> float:
	var rules: Dictionary = GameDatabase.constant_from("map-rage-awakening.js","rageRules",{})
	return PantheonRules.value(rules,key,fallback)

func _resolve(hit: Dictionary, now: int) -> void:
	if not is_instance_valid(hit.source):
		return
	var source: PantheonActor=hit.source
	if not source.alive() or source.controlled():
		if is_instance_valid(source.motion_rig) and source.windup_until>=now-25:
			source.motion_rig.animation.reset()
		return
	if hit.has("projectile"):
		_add_effect("projectile",source.tile,hit.point,0.0,ClassMotionProfiles.tint(str(source.role.id),source.combat_tint),int(hit.life),str(hit.projectile))
		return
	var skill: Dictionary=hit.skill
	if skill.get("requiresAncient",false) and source.form!="ancient":
		return
	var style := str(skill.get("kind","target"))
	if not source.role.is_empty() and not bool(hit.basic) and int(hit.index)==0:
		_support(source,skill,now)
	if terrain.safe(source.tile):
		return
	var chosen: Array[PantheonActor]=[]
	var point: Vector2=hit.point
	var direct: PantheonActor=hit.target if is_instance_valid(hit.target) else null
	if (bool(hit.basic) or style in ["target","strike","charge","volley","bash","aid","wisp"]) and is_instance_valid(direct) and direct.alive():
		if source.tile.distance_to(direct.tile)<=float(hit.reach)+0.8:
			var dash := PantheonRules.value(skill,"motionDash")
			var distance := source.tile.distance_to(direct.tile)
			if dash>0.0 and distance>1.15:
				var at := terrain.step(source.tile,source.tile.direction_to(direct.tile),minf(dash,distance-1.15))
				if not terrain.safe(at):
					source.set_tile(at)
			chosen.append(direct)
			var sweep := PantheonRules.value(skill,"meleeSweep")
			var area := PantheonRules.value(skill,"meleeRadius")
			if area>0.0 or sweep>0.0:
				for candidate in enemies(source,area if area>0.0 else 1.8+PantheonEnemySpawner.BODY_GAP):
					if candidate==direct:
						continue
					if area>0.0 or candidate.tile.distance_to(direct.tile)<=sweep:
						chosen.append(candidate)
						if area==0.0 and chosen.size()>=6:
							break
	elif style!="self":
		var radial := PantheonRules.value(hit,"radius",1.3)
		var gap := maxf(float(hit.reach),source.tile.distance_to(point)+radial)+1.0
		for candidate in enemies(source,gap):
			if style in ["line","arc","cone"]:
				if Geometry2D.get_closest_point_to_segment(candidate.tile,source.tile,point).distance_to(candidate.tile)<=maxf(0.8,PantheonRules.value(skill,"width",0.8)):
					chosen.append(candidate)
			elif candidate.tile.distance_to(point)<=radial+0.45:
				chosen.append(candidate)
	if chosen.is_empty():
		return
	var magic: bool = source.stats.get("attackType","physical")=="magic" and not skill.get("physicalSkill",false)
	if skill.get("ancient",false):
		magic=bool(skill.magical)
	if source.role.is_empty():
		magic=bool(skill.get("magical",skill.get("elemental",source.monster.get("damageType")=="magical")))
	var primary := PantheonRules.value(skill,"power",PantheonRules.value(skill,"factor",1.0))
	if bool(hit.basic):
		primary=1.0
	var contact := Color(str(skill.get("color",source.combat_tint.to_html())))
	for target in chosen:
		if terrain.safe(target.tile):
			continue
		if not bool(hit.basic) and skill.get("openingConditions") is Array:
			for entry: Dictionary in skill.openingConditions:
				apply(target,entry,source)
		var stat := "magicArmor" if magic else "armor"
		var fracture := "magicArmor" if magic else "fracture"
		var boss: bool = target.monster.get("tier","") in PantheonRules.BOSS
		var defense := PantheonRules.value(target.stats,stat)*(1.0+target.boon("defenseRate"))
		if target.form=="backlash":
			defense*=3.0
		var reduction := PantheonRules.defense_reduction(defense,int(source.stats.level),target.status(fracture),
			PantheonRules.value(source.stats.get("passives",{}),"penetration"),0.0 if magic else PantheonRules.value(source.stats,"armorBreak"),
			PantheonRules.value(skill,"armor",1.0),boss)
		var critical_extra := source.boon("crit")+PantheonRules.value(skill,"criticalBonus")+float(hit.index)*PantheonRules.value(skill,"criticalPerHit")
		if source.form=="rage":
			critical_extra+=PantheonRules.value(source.form_profile,"critical")
		if magic and source.boon("mageField")>0 and source.tile.distance_to(source.boons.mageField.origin)<=4.0:
			critical_extra+=source.boon("mageField")
		var critical := bool(skill.get("alwaysCritical",false)) or _roll.randf()<clampf(PantheonRules.value(source.stats,"magicCritical" if magic else "critical")+critical_extra,0.0,0.8)
		var force := source.damage_power(magic)
		if source.form=="ancient":
			force=maxf(force,source.damage_power(not magic)*0.90)
		var guard_power := PantheonRules.value(source.stats,"armor")+PantheonRules.value(source.stats,"magicArmor")
		force+=guard_power*PantheonRules.value(skill,"defensePower")
		var dose := force*primary+guard_power*PantheonRules.value(skill,"defenseHit")
		if not hit.basic:
			dose+=guard_power*PantheonRules.value(source.stats.get("passives",{}),"knightDefenseHit")
		if source.guardian>0 and skill.has("guardianBurst"):
			dose+=guard_power*source.guardian*PantheonRules.value(skill,"guardianBurst")
		var combo: Variant=skill.get("comboRules",skill.get("bonusAgainst"))
		if combo is Dictionary and combo.has("condition") and target.status(combo.condition)>0:
			dose*=PantheonRules.value(combo,"multiplier",1.0)
		if PantheonRules.value(skill,"markedBonus")>0 and maxf(target.status("poison"),maxf(target.status("exposed"),target.status("fracture")))>0:
			dose*=PantheonRules.value(skill,"markedBonus",1.0)
		if PantheonRules.value(skill,"holy")>0 and target.monster.get("race") in ["undead","demon"]:
			dose*=PantheonRules.value(skill,"holy",1.0)
		dose *= (1.0-reduction)*(1.0+target.status("exposed"))*(1.0+source.boon("power"))*(1.0-source.status("weaken"))*float(hit.weight)
		if source.form=="rage":
			dose*=1.0+PantheonRules.value(source.form_profile,"damage",_rage_rule("damage",0.30))
		if critical:
			dose*=PantheonRules.value(source.stats,"criticalDamage" if magic else "physicalCriticalDamage",1.55)+PantheonRules.value(skill,"critDamage")
		if PantheonRules.value(skill,"execute")>0 and target.monster.get("tier")=="NORMAL" and target.hp<target.max_health()*PantheonRules.value(skill,"execute"):
			dose=target.hp
		if dose>0:
			var dealt := harm(target,maxf(1.0,roundf(dose)),source,critical)
			if dealt>0 and not source.role.is_empty() and source.form not in ["rage","ancient"]:
				source.rage=minf(100.0,source.rage+(_rage_rule("critical",7.0) if critical else _rage_rule("hit",4.0)))
			if dealt>0 and (source.role.get("id") in ["greatsword","berserker","knight"] or (source.role.get("id")=="samurai" and source.spectacle_combo==4)):
				source.pose_stop_until=now+HEAVY_HITSTOP_MS
			var drain := PantheonRules.value(skill,"drain")
			if drain>0:
				source.hp=minf(source.max_health(),source.hp+dealt*drain*(0.4 if boss else 1.0))
			var ranged := source.tile.distance_to(target.tile)>3.6
			_add_effect("beam" if ranged else "slash",source.tile,target.tile,0.85,contact,330)
		var status_rows: Variant=skill.get("conditionApplications",skill.get("afflictions",[]))
		if status_rows is Array:
			for entry: Dictionary in status_rows:
				if int(PantheonRules.value(entry,"hitIndex"))==int(hit.index):
					apply(target,entry,source)
		if PantheonRules.value(skill,"taunt")>0 and target.alive():
			_taunt(target,source,PantheonRules.value(skill,"taunt"),now)
		if PantheonRules.value(skill,"healPerTarget")>0 and target.alive():
			_heal(source,source,PantheonRules.value(skill,"healPerTarget"))
		if target.alive() and target.team=="wild" and target.poise>0:
			var crush := (3.0+PantheonRules.value(source.stats,"armorBreak")*0.7)*float(hit.weight)
			crush*=1.0+PantheonRules.value(skill,"poise")
			target.poise=maxf(0.0,target.poise-crush)
			if target.poise<=0.0:
				apply(target,{"type":"brokenGuard","duration":2100,"value":0.2,"guaranteed":true},source)
		var pull := PantheonRules.value(skill,"pull")
		if pull>0 and target.alive() and not boss:
			target.set_tile(terrain.step(target.tile,target.tile.direction_to(source.tile),minf(pull,3.0)))
	if skill.has("guardianBurst"):
		source.guardian=0

func harm(actor: PantheonActor, requested: float, source: PantheonActor, critical: bool = false, counter := false) -> float:
	if not actor.alive() or terrain.safe(actor.tile):
		return 0.0
	if actor.boon("archerImmune")>0 or actor.boon("ninjaImmune")>0 or actor.boon("jesterImmune")>0:
		return 0.0
	var now := Time.get_ticks_msec()
	actor.engage_weapon(now)
	var shield_guard := actor.boon("shieldGuard") if actor.shield>0 else 0.0
	var dealt := maxf(0.0,requested*(1.0-clampf(actor.boon("guard")+shield_guard,0.0,0.9)))
	if not counter and actor.boon("wallCounter")>0:
		actor.guardian=mini(5,actor.guardian+1)
		var counter_force := (PantheonRules.value(actor.stats,"armor")+PantheonRules.value(actor.stats,"magicArmor"))*actor.boon("wallCounter")
		for foe in enemies(actor,3.7):
			if not is_instance_valid(source) or actor.tile.direction_to(foe.tile).dot(actor.tile.direction_to(source.tile))>=0.3:
				harm(foe,counter_force,actor,false,true)
		_add_effect("impact",actor.tile,actor.tile,2.1,Color("#8aceff"),420)
	if actor.shield>0:
		var covered := minf(dealt,actor.shield)
		actor.shield-=covered
		dealt-=covered
	if dealt<=0:
		return 0.0
	if actor.team=="wild" and is_instance_valid(source):
		var rate := PantheonRules.value(THREAT_RATE,str(source.role.get("id","")),1.0)
		if source.team=="summon" and source.monster.get("id")=="jiangshi":
			rate=1.8
		add_threat(actor,source,dealt*rate,now)
	elif actor.role.get("id")=="knight" and actor.boon("wallCounter")<=0 and int(actor.character.skills.get("knight-pas-1",0))>0:
		actor.guardian=mini(5,actor.guardian+1)
	var miracle := actor.boon("priestMiracle")
	if miracle>0 and dealt>=actor.hp:
		actor.boons.erase("priestMiracle")
		actor.hp=minf(actor.max_health(),1.0+miracle*actor.max_health())
		_add_effect("impact",actor.tile,actor.tile,2.0,Color("#ffe6b1"),650)
		return dealt
	actor.hp=maxf(0.0,actor.hp-dealt)
	actor.last_source=source
	actor.flash_hit()
	impact.emit(actor,dealt,critical)
	if actor.hp<=0:
		defeated.emit(actor,source)
	elif not actor.role.is_empty():
		actor.rage=minf(100,actor.rage+_rage_rule("received",5.0))
	return dealt

func update(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for index in range(_actions.size()-1,-1,-1):
		if int(_actions[index].at)<=now:
			var hit: Dictionary=_actions.pop_at(index)
			_resolve(hit,now)
	for actor in units.duplicate():
		if not is_instance_valid(actor) or not actor.alive():
			continue
		if actor.shield_until<=now:
			actor.shield=0.0
		if actor.team=="wild" and actor.poise<=0 and actor.status("brokenGuard")<=0:
			actor.poise=PantheonRules.value(actor.stats,"poise")
		if not actor.form.is_empty() and actor.form_until<=now:
			if actor.form=="backlash":
				actor.hp=maxf(1.0,actor.hp/3.0)
			elif actor.form=="ancient":
				actor.set_ancient_appearance({})
				actor.combo=-1
				actor.spectacle_combo=0
				actor.last_strike=-10000
			actor.form=""
			actor.form_profile={}
			actor.strain=0.0
		elif actor.form=="backlash":
			if terrain.safe(actor.tile):
				actor.hp=maxf(1.0,actor.hp/3.0)
				actor.form=""
				actor.form_profile={}
				actor.strain=0.0
			else:
				actor.strain=clampf((actor.form_until-now)/120.0,0.0,100.0)
		if not actor.role.is_empty():
			actor.mp=minf(actor.max_mana(),actor.mp+PantheonRules.value(actor.stats,"manaRegen")*delta)
			if actor.boon("mageField")>0:
				var field: Dictionary = actor.boons.mageField
				if now>=int(field.tick) and actor.tile.distance_to(field.origin)<=4.0:
					field.tick=now+1000
					actor.mp=minf(actor.max_mana(),actor.mp+0.03*actor.max_mana())
			if terrain.safe(actor.tile):
				actor.hp=minf(actor.max_health(),actor.hp+PantheonRules.value(actor.stats,"restingHealthRegen")*delta)
		for key: String in actor.conditions.keys():
			var entries: Array=actor.conditions[key]
			for i in range(entries.size()-1,-1,-1):
				var row: Dictionary=entries[i]
				if int(row.until)<=now:
					entries.remove_at(i)
				elif now>=int(row.tick) and float(row.damage)>0:
					row.tick=now+1000
					harm(actor,float(row.damage),row.source if is_instance_valid(row.source) else null)
			if entries.is_empty():
				actor.conditions.erase(key)
	if _effects_until>now or _effects_drawn:
		_effects_drawn=_effects_until>now
		queue_redraw()

func _projectile_for(role: String, distance: float, style: String) -> String:
	if distance<2.5 or style in ["shield","dash","cleave","thrust","sweep"]:
		return ""
	return str({"taoist":"talisman","hexer":"orb","alchemist":"flask","mage":"beam","priest":"orb",
		"archer":"arrow","jester":"card","ninja":"kunai"}.get(role,""))

func _queue_projectile(source: PantheonActor, point: Vector2, at: int, duration: int, sprite: String) -> void:
	_actions.append({"source":source,"point":point,"at":at,"life":duration,"projectile":sprite})

func _add_effect(kind: String, from: Vector2, at: Vector2, radius: float, color: Color, duration: int, sprite := "") -> void:
	var now := Time.get_ticks_msec()
	var index := _effect_cursor
	for offset in range(EFFECT_CAPACITY):
		var candidate := (_effect_cursor+offset)%EFFECT_CAPACITY
		if _effects[candidate].until<=now:
			index=candidate
			break
		if _effects[candidate].start<_effects[index].start:
			index=candidate
	var entry := _effects[index]
	_effect_cursor=(index+1)%EFFECT_CAPACITY
	entry.kind=kind
	entry.sprite=sprite
	entry.from=PantheonTerrain.project(from)-Vector2(0,25)
	entry.at=PantheonTerrain.project(at)
	entry.radius=radius
	entry.color=color
	entry.start=now
	entry.until=now+maxi(1,duration)
	_effects_until=maxi(_effects_until,entry.until)
	queue_redraw()

func _draw() -> void:
	var now := Time.get_ticks_msec()
	if _effects_until<=now:
		return
	var bounds := get_viewport_rect().grow(280.0)
	var screen := get_global_transform_with_canvas()
	var baked := OS.has_feature("web")
	for entry in _effects:
		if entry.until<=now or (not bounds.has_point(screen*entry.at) and not bounds.has_point(screen*entry.from)):
			continue
		var phase := clampf(float(now-entry.start)/float(entry.until-entry.start),0,1)
		if entry.kind=="projectile":
			_draw_projectile(entry,phase)
			continue
		if baked:
			_draw_baked_effect(entry, phase)
			continue
		var at := entry.at
		var color: Color=entry.color
		if entry.kind in ["impact","beam","slash"]:
			var initial := entry.from
			var finish := at-Vector2(0,32)
			if entry.kind=="beam":
				draw_line(initial,finish,Color(color*1.55,(1-phase)*0.24),20.0,true)
				draw_line(initial,finish,Color(color*1.85,(1-phase)*0.61),7.0,true)
				draw_line(initial,finish,Color(color.lightened(0.50)*2.0,(1-phase)*0.88),2.0,true)
			elif entry.kind=="slash":
				var direction := initial.angle_to_point(finish)
				var blade := clampf(initial.distance_to(finish)*0.55,16.0,64.0)
				draw_arc(finish,blade,direction+1.3,direction+4.7,25,Color(color*1.72,(1-phase)*0.63),8.0*(1-phase)+1.0,true)
				draw_arc(finish,blade+5,direction+1.35,direction+4.4,18,Color(color.lightened(0.70)*1.85,(1-phase)*0.59),1.7,true)
			for index in range(7):
				var point := at+Vector2.from_angle(index*TAU/7+0.4)*35*phase-Vector2(0,16+phase*10)
				draw_circle(point,2.9*(1-phase),Color(color*1.35,1-phase))
		draw_set_transform(at,0,Vector2(1.0,0.5))
		var radius := float(entry.radius)*39*(0.53+phase*0.47)
		draw_circle(Vector2.ZERO,radius,Color(color,0.12*(1-phase)))
		draw_arc(Vector2.ZERO,radius,0,TAU,36,Color(color*1.55,0.75*(1-phase)),2.0,true)
		draw_set_transform(Vector2.ZERO)

func _draw_projectile(entry: Effect, phase: float) -> void:
	var origin := entry.from
	var finish := entry.at-Vector2(0,27)
	var at := origin.lerp(finish,phase)
	var vector := (finish-origin).normalized()
	var tint := entry.color.lightened(0.25)
	draw_set_transform(at,vector.angle())
	var elongated := entry.sprite in ["arrow","beam"]
	var tail := 52.0 if elongated else 27.0
	draw_texture_rect(PantheonArt.combat_mark(2),Rect2(-tail,-9,tail+8,18),false,Color(tint,0.69))
	if elongated or entry.sprite=="orb":
		draw_texture_rect(PantheonArt.combat_mark(6),Rect2(-9,-9,18,18),false,tint)
	else:
		var charm := CharacterMotionRig.weapon_texture(entry.sprite)
		var size := charm.get_size()*0.84
		draw_texture_rect(charm,Rect2(-Vector2(43,56)*0.84,size),false,Color.WHITE)
	draw_set_transform(Vector2.ZERO)

func _draw_baked_effect(entry: Effect, phase: float) -> void:
	var at := entry.at
	var color := entry.color
	var fade := 1.0-phase
	var radius := entry.radius*39.0*(0.53+phase*0.47)
	var ring := Vector2(radius*1.27,radius*0.64)
	draw_texture_rect(PantheonArt.combat_mark(0),Rect2(at-ring,ring*2.0),false,Color(color*1.55,fade*0.82))
	if entry.kind=="beam" or entry.kind=="slash":
		var finish := at-Vector2(0,32)
		var reach := entry.from.distance_to(finish)
		var direction := entry.from.angle_to_point(finish)
		if entry.kind=="beam":
			draw_set_transform(entry.from,direction)
			draw_texture_rect(PantheonArt.combat_mark(2),Rect2(0,-13,reach,26),false,Color(color.lightened(0.30)*1.6,fade*0.85))
		else:
			var blade := clampf(reach*0.55,16.0,64.0)*1.17
			draw_set_transform(finish,direction+PI)
			draw_texture_rect(PantheonArt.combat_mark(1),Rect2(-blade,-blade,blade*2.0,blade*2.0),false,Color(color.lightened(0.12)*1.58,fade*0.9))
		draw_set_transform(Vector2.ZERO)
	if entry.kind=="impact" or entry.kind=="beam" or entry.kind=="slash":
		var spark := Vector2.ONE*(3.8*fade)
		for index in range(5):
			var point := at+Vector2.from_angle(index*TAU/5.0+0.4)*35.0*phase-Vector2(0,16+phase*10)
			draw_texture_rect(PantheonArt.combat_mark(6),Rect2(point-spark,spark*2.0),false,Color(color.lightened(0.15)*1.35,fade))

