extends Node

const WORLD := preload("res://scenes/native/NativeWorld.tscn")
const HUD := preload("res://scenes/UI/MobileHUD.tscn")
const LOBBY := preload("res://scenes/Lobby/CharacterLobby.tscn")
var failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	SaveManager.set_process(false)
	SaveManager.current=SaveManager._normalize({"name":"動作測試","role":"knight"})
	var world: PantheonWorld = WORLD.instantiate()
	add_child(world)
	world.set_physics_process(false)
	var hud=HUD.instantiate()
	add_child(hud)
	hud.bind_world(world)
	hud._open("motion")
	_check(hud._rows.size()==3 and hud._motion_preview.mode=="walk","HUD has the three motion modes")
	hud._select_row(1)
	_check(hud._motion_preview.mode=="combo","HUD draws with the combo renderer")
	hud._close()
	world.load_region("core-bamboo")
	var actor:=world.player
	var target: PantheonActor=world.wild[0]
	var tile:=target.tile
	var combos := 0
	var skills := 0
	for role: Dictionary in GameDatabase.roles.values():
		var id:=str(role.id)
		actor.prepare_hero("player",{"role":id,"name":str(role.name),"level":70,"points":{},"skills":{},"equipment":{}},"player")
		actor.set_tile(tile)
		var rig:=actor.motion_rig
		var styles: Dictionary = {}
		for direction in range(8):
			rig.pose(5000,Vector2.from_angle(direction*TAU/8.0),0.0,false)
			_check(rig._body.texture.atlas!=null and rig._body_slot.x==direction,"registered 8-way body "+id)
		rig.pose(5000,Vector2.RIGHT,0.9,true)
		_check(rig.stance.state==CharacterCombatStance.State.WALK_SHEATHED and rig._weapons[0].get_parent()==rig._seats[0],"walk is on sheathed socket "+id)
		rig.engage(5100)
		rig.pose(5200,Vector2.RIGHT,1.1,true)
		_check(rig.stance.state==CharacterCombatStance.State.DRAWING,"draw transition "+id)
		rig.pose(5300,Vector2.RIGHT,1.3,true)
		_check(rig.stance.state==CharacterCombatStance.State.WALK_COMBAT and rig._weapons[0].get_parent()==rig._grips[0],"walk in combat uses the hand socket "+id)
		rig.pose(9100,Vector2.RIGHT,1.5,true)
		_check(rig.stance.state==CharacterCombatStance.State.SHEATHING,"automatically stows at 4 seconds "+id)
		rig.pose(9340,Vector2.RIGHT,1.8,false)
		_check(rig._weapons[0].get_parent()==rig._seats[0] and rig.stance.state==CharacterCombatStance.State.IDLE,"idle weapon is stowed "+id)
		actor.last_strike=-10000
		for step in range(4):
			actor.busy_until=0
			actor.attack_ready=0
			actor.pose_stop_until=0
			world.battle._actions.clear()
			_check(world.battle.basic(actor,target),"battle accepts stage "+id)
			var timeline:=rig.animation
			var expected := ClassMotionProfiles.combo(id,step)
			_check(timeline.style==expected[1] and actor.spectacle_combo==step+1,"battle routes the correct combo stage "+id)
			styles[str(expected[0])]=true
			if timeline.released>timeline.started:
				rig.pose(timeline.released-1,Vector2.RIGHT,18.0,true)
				_check(timeline.phase==SkillCastAnimator.Phase.ANTICIPATION and rig._body_slot.y==0,"charge plants feet "+id)
			timeline.sample(timeline.released)
			_check(timeline.phase==SkillCastAnimator.Phase.RELEASE,"release uses combat timestamp "+id)
			timeline.sample(timeline.active_until)
			_check(timeline.phase==SkillCastAnimator.Phase.RECOVERY,"follow-through phase "+id)
			combos+=1
		_check(styles.size()==4,"four distinct attack poses "+id)
		for skill: Dictionary in role.activeSkills:
			actor.mp=actor.max_mana()
			actor.busy_until=0
			actor.cooldowns.clear()
			world.battle._actions.clear()
			_check(world.battle.cast(actor,skill,1,target),"casts on timeline "+str(skill.id))
			_check(rig.animation.ends==actor.busy_until and rig.animation.active_until>rig.animation.released,"cast motion drives recovery "+str(skill.id))
			skills+=1
	var lobby=LOBBY.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	lobby._select_role("samurai")
	lobby._stage.play_motion("combo")
	await get_tree().process_frame
	_check(lobby._stage.rig.role_id=="samurai" and lobby._stage.mode=="combo","lobby uses the same renderer")
	SaveManager.dirty=false
	print("Class motion: 12 roles, 96 directions, %d combo stages, %d active skills, %d failures"%[combos,skills,failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
