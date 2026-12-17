extends Node

const LOBBY := preload("res://scenes/Lobby/CharacterLobby.tscn")
var failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, problem: String) -> void:
	if not ok:
		failures.append(problem)
		push_error(problem)

func _run() -> void:
	SaveManager.set_process(false)
	var lobby=LOBBY.instantiate()
	add_child(lobby)
	await get_tree().process_frame
	_check(lobby._stage.temple_mode and is_instance_valid(lobby._temple),"cinematic stage is active")
	_check(lobby._role_buttons.size()==12 and lobby._slot_buttons.size()==SaveManager.SLOT_COUNT,"12 role medallions and four crystals")
	_check(lobby._stat_lines.size()==6 and lobby._skill_buttons.size()==3,"compact stats and featured skills")
	var colors: Dictionary={}
	for role: String in GameDatabase.roles:
		lobby._select_role(role)
		_check(lobby._stage.rig.role_id==role and lobby._stage._circle.active and lobby._role_buttons[role].chosen,
			"changing role triggers arrival, selects badge and updates character")
		colors[lobby._stage.tint.to_html()]=true
	_check(colors.size()==12,"all classes get distinct stage light")
	lobby._read_skill(2)
	_check(lobby._skill_buttons[2].chosen and lobby._skill_title.text==lobby._featured[2].name,"featured skill opens its own detail")
	lobby._play_motion("combo")
	_check(lobby._stage.mode=="combo","existing motion preview is connected")
	lobby.resized.disconnect(lobby._resize_layout)
	lobby.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	lobby._portrait=true
	lobby._compact=true
	lobby.size=Vector2(390,844)
	lobby._arrange()
	_check(lobby._temple.portrait and lobby._stage.size==Vector2(390,844)
		and lobby._stage._altar().y<450.0,"portrait is framed near the altar")
	_check(lobby._entry.get_rect().end.y<=844.0 and lobby._details.get_rect().end.y<=lobby._entry.position.y,
		"portrait controls and native name entry fit")
	for phone_size: Vector2 in [Vector2(320,568),Vector2(390,844),Vector2(430,932)]:
		lobby.size=phone_size
		lobby._arrange()
		await get_tree().process_frame
		await get_tree().process_frame
		for icon in lobby._skill_buttons:
			_check(icon.get_global_rect().end.y<=lobby._details_scroll.get_global_rect().end.y
				and icon.get_global_rect().end.y<lobby._entry.get_global_rect().position.y,
				"all three portrait skill circles fit at %s"%phone_size)
	var available: int=SaveManager.slots.find({})
	if available<0:
		available=0
	SaveManager.slots[available]={}
	lobby._select_slot(available)
	lobby._select_role("samurai")
	lobby._name.text=""
	lobby._open_slot()
	_check(not lobby._leaving and not lobby._error.text.is_empty(),"empty name does not begin the portal")
	lobby._name.text="殿門驗證"
	var opened: Array[bool]=[false]
	lobby.character_opened.connect(func()->void:opened[0]=true)
	lobby._open_slot()
	_check(lobby._leaving and not opened[0] and lobby._stage._circle.active,"portal locks entry and delays world signal")
	await get_tree().create_timer(0.97).timeout
	_check(opened[0] and SaveManager.current.role=="samurai" and SaveManager.current.map=="core-harbor",
		"the portal opens the saved new character in the harbor")
	SaveManager.dirty=false
	print("Temple lobby: %d class accents, 12 medallions, four crystals, portrait and portal checks, %d failures"%[colors.size(),failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
