class_name DebuffSystem
extends Node

class Entry:
	var remaining: float
	var power: float
	var stacks := 1
	var until_tick: float
	var source: WeakRef

var _active: Dictionary = {}

func apply_debuff(type: DebuffData.Kind, duration: float, power: float, source: Node = null) -> void:
	if duration <= 0.0:
		return
	if is_zero_approx(power):
		match type:
			DebuffData.Kind.SLOW:
				power = 0.50
			DebuffData.Kind.CURSE:
				power = 0.25
			DebuffData.Kind.ARMOR_BREAK:
				power = 0.30
	var entry := _active.get(type) as Entry
	if entry == null:
		entry = Entry.new()
		entry.power = maxf(0.0, power)
		entry.until_tick = _interval(type)
		_active[type] = entry
	else:
		entry.power = maxf(entry.power, power)
		if type == DebuffData.Kind.POISON:
			entry.stacks = mini(3, entry.stacks + 1)
	entry.remaining = duration
	if is_instance_valid(source):
		entry.source = weakref(source)

func remove_debuff(type: DebuffData.Kind) -> void:
	_active.erase(type)

func clear_all_debuffs() -> void:
	_active.clear()

func has_debuff(type: DebuffData.Kind) -> bool:
	return _active.has(type)

func strength(type: DebuffData.Kind) -> float:
	var entry := _active.get(type) as Entry
	return entry.power if entry != null else 0.0

func stack_count(type: DebuffData.Kind) -> int:
	var entry := _active.get(type) as Entry
	return entry.stacks if entry != null else 0

func can_move() -> bool:
	return not has_debuff(DebuffData.Kind.STUN) and not has_debuff(DebuffData.Kind.ROOT)

func can_attack() -> bool:
	return not has_debuff(DebuffData.Kind.STUN)

func move_scale() -> float:
	return 1.0 - clampf(strength(DebuffData.Kind.SLOW), 0.0, 0.85)

func attack_scale() -> float:
	return 1.0 - clampf(strength(DebuffData.Kind.CURSE), 0.0, 0.8)

func heal_scale() -> float:
	return 1.0 - clampf(strength(DebuffData.Kind.HEAL_BLOCK), 0.0, 0.95)

func incoming_scale() -> float:
	return (1.0 + strength(DebuffData.Kind.ARMOR_BREAK)) * (1.0 + strength(DebuffData.Kind.VULNERABLE))

func before_attack() -> void:
	var entry := _active.get(DebuffData.Kind.INNER_WOUND) as Entry
	if entry != null:
		CombatManager.deal_periodic(_source(entry), get_parent() as Node2D, entry.power, DebuffData.Kind.INNER_WOUND)

func tags() -> Array[String]:
	var labels: Array[String] = []
	for type: int in _active:
		var entry := _active[type] as Entry
		var stacks := "x%d" % entry.stacks if entry.stacks > 1 else ""
		labels.append("[%s%s %.1fs]" % [DebuffData.NAMES[type], stacks, entry.remaining])
	return labels

func draw_tags(canvas: CanvasItem, offset: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var labels := tags()
	for first in range(0, labels.size(), 2):
		var line := labels[first]
		if first + 1 < labels.size():
			line += " " + labels[first + 1]
		var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var y := offset.y - float(first) * 9.5
		var at := Vector2(offset.x - width * 0.5, y)
		canvas.draw_rect(Rect2(at + Vector2(-4, -14), Vector2(width + 8, 18)), Color("#101921e8"))
		canvas.draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffe0a6"))

func _physics_process(delta: float) -> void:
	var actor := get_parent() as Node2D
	if actor == null or not actor.call("is_alive"):
		return
	for type: int in _active.keys():
		if not actor.call("is_alive"):
			break
		var entry := _active[type] as Entry
		var interval := _interval(type)
		if interval > 0.0:
			entry.until_tick -= minf(delta, entry.remaining)
			while entry.until_tick <= 0.00001 and actor.call("is_alive"):
				entry.until_tick += interval
				CombatManager.deal_periodic(_source(entry), actor, entry.power * entry.stacks, type)
		entry.remaining -= delta
		if entry.remaining <= 0.00001:
			_active.erase(type)

func _source(entry: Entry) -> Node2D:
	if entry.source != null:
		return entry.source.get_ref() as Node2D
	return null

func _interval(type: DebuffData.Kind) -> float:
	match type:
		DebuffData.Kind.BLEED, DebuffData.Kind.POISON:
			return 1.0
		DebuffData.Kind.BURN:
			return 0.35
	return 0.0
