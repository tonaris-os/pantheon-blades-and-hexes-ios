class_name CharacterCombatStance
extends RefCounted

enum State { IDLE, WALK_SHEATHED, DRAWING, COMBAT_READY, WALK_COMBAT, SHEATHING }

const COMBAT_MS := 4000
const DRAW_MS := 155
const SHEATHE_MS := 210

var state := State.IDLE
var last_exchange := -COMBAT_MS-1
var changed_at := 0
var grip := 0.0
var _from := 0.0

func engage(now: int) -> void:
	last_exchange=now
	if state in [State.IDLE,State.WALK_SHEATHED,State.SHEATHING]:
		_from=grip
		changed_at=now
		state=State.DRAWING

func reset() -> void:
	state=State.IDLE
	grip=0.0
	last_exchange=-COMBAT_MS-1
	_from=0.0

func update(now: int, walking: bool, action_active: bool) -> void:
	if action_active:
		last_exchange=now
	if state==State.DRAWING:
		grip=lerpf(_from,1.0,smoothstep(0.0,1.0,float(now-changed_at)/DRAW_MS))
		if grip<1.0:
			return
		state=State.COMBAT_READY
	if now-last_exchange<COMBAT_MS:
		state=State.WALK_COMBAT if walking else State.COMBAT_READY
		grip=1.0
		return
	if state in [State.COMBAT_READY,State.WALK_COMBAT]:
		state=State.SHEATHING
		changed_at=now
	if state==State.SHEATHING:
		grip=1.0-smoothstep(0.0,1.0,float(now-changed_at)/SHEATHE_MS)
		if grip>0.0:
			return
	state=State.WALK_SHEATHED if walking else State.IDLE
	grip=0.0
