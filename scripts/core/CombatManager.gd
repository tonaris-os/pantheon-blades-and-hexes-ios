extends Node

signal damage_number(world_position: Vector2, caption: String, tone: Color, prominent: bool)
signal impact(strength: float)

var safe_area := Rect2()
var _hitstop_active := false
var _restore_time_scale := 1.0
var _hitstop_ticket := 0
var _hitstop_until := 0

func is_safe(point: Vector2) -> bool:
	return safe_area.has_point(point)

func statuses(actor: Node2D) -> DebuffSystem:
	return actor.get_node("Debuffs") as DebuffSystem

func strike(source: Node2D, target: Node2D, power: float, move: SkillData = null, dramatic: bool = true) -> float:
	if not is_instance_valid(source) or not is_instance_valid(target):
		return 0.0
	if not source.call("is_alive") or not target.call("is_alive"):
		return 0.0
	if is_safe(source.global_position) or is_safe(target.global_position):
		return 0.0

	var target_status := statuses(target)
	var source_status := statuses(source)
	if randf() < source_status.strength(DebuffData.Kind.BLIND):
		damage_number.emit(target.global_position + Vector2(0, -25), "未命中", Color("#a0b4c0"), false)
		return 0.0
	var multiplier := move.damage_multiplier if move != null else 1.0
	if move != null and move.backstab_multiplier > 1.0:
		var away := target.global_position.direction_to(source.global_position)
		var facing: Vector2 = target.call("get_facing")
		if facing.dot(away) < -0.25:
			multiplier *= move.backstab_multiplier

	var reacted := move != null and not move.reaction_requires.is_empty()
	if reacted:
		var had_existing_status := false
		for type: DebuffData.Kind in move.reaction_requires:
			if target_status.has_debuff(type):
				had_existing_status = true
			elif not move.effects.any(func(effect: DebuffData) -> bool: return effect.kind == type):
				reacted = false
				break
		reacted = reacted and had_existing_status
	if reacted:
		multiplier *= move.reaction_multiplier
		if move.reaction_consumes:
			for type: DebuffData.Kind in move.reaction_requires:
				target_status.remove_debuff(type)

	var critical := randf() < float(source.call("critical_chance"))
	# A reaction already defines the entire critical multiplier.
	if critical and not reacted:
		multiplier *= 1.55
	var defense: float = target.call("defense_value")
	var raw := power * multiplier * source_status.attack_scale()
	var amount := raw * (1.0 - clampf(defense, 0.0, 0.8)) * target_status.incoming_scale()
	amount += target_status.strength(DebuffData.Kind.MISFORTUNE)
	var dealt := _hurt(target, amount, Color("#ffda76") if reacted or critical else Color("#f3f6ef"), reacted or critical)
	if dealt <= 0.0:
		return 0.0
	if reacted:
		damage_number.emit(target.global_position + Vector2(0, -58), "狀態引爆！", Color("#ffca65"), true)

	if move != null and target.call("is_alive"):
		for effect: DebuffData in move.effects:
			target_status.apply_debuff(effect.kind, effect.duration, effect.power, source)

	var reflected: float = target.call("reflect_fraction")
	if reflected > 0.0 and source.call("is_alive"):
		_hurt(source, dealt * reflected, Color("#dd9df7"), false)
	if dramatic:
		trigger_hitstop(0.05)
		impact.emit(7.5 if reacted else (5.0 if critical else 3.8))
	return dealt

func deal_periodic(_source: Node2D, target: Node2D, amount: float, type: DebuffData.Kind) -> void:
	if not is_instance_valid(target) or not target.call("is_alive"):
		return
	var defense: float = target.call("defense_value") if type == DebuffData.Kind.BLEED else 0.0
	var scaled := amount * (1.0 - clampf(defense, 0.0, 0.8)) * statuses(target).incoming_scale()
	_hurt(target, scaled, DebuffData.TONES[type], false, false)

func healing(world_position: Vector2, amount: float) -> void:
	if amount >= 1.0:
		damage_number.emit(world_position, "+%d" % roundi(amount), Color("#8de6b0"), false)

func _hurt(target: Node2D, amount: float, tone: Color, prominent: bool, flash: bool = true) -> float:
	if amount <= 0.0:
		return 0.0
	var at := target.global_position
	var dealt: float = target.call("receive_damage", maxf(1.0, roundf(amount)), flash)
	if dealt > 0.0:
		damage_number.emit(at + Vector2(0, -25), "%d" % roundi(dealt), tone, prominent)
	return dealt

func trigger_hitstop(duration: float = 0.05) -> void:
	var until := Time.get_ticks_msec() + roundi(duration * 1000.0)
	if duration <= 0.0 or until <= _hitstop_until:
		return
	_hitstop_until = until
	if not _hitstop_active:
		_restore_time_scale = Engine.time_scale
		_hitstop_active = true
	_hitstop_ticket += 1
	var ticket := _hitstop_ticket
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	if ticket == _hitstop_ticket:
		clear_hitstop()

func clear_hitstop() -> void:
	_hitstop_ticket += 1
	_hitstop_until = 0
	if _hitstop_active:
		Engine.time_scale = _restore_time_scale
		_hitstop_active = false

func _exit_tree() -> void:
	clear_hitstop()
