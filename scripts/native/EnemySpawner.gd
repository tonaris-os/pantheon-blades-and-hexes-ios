class_name PantheonEnemySpawner
extends RefCounted

const MIN_MEMBERS := 5
const MAX_MEMBERS := 8
const BODY_GAP := 0.44
const FORMATION_GAP := 0.60

static func arrange(terrain: PantheonTerrain, authored: Array[Dictionary]) -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	var result: Array[Dictionary] = []
	for spawn: Dictionary in authored:
		if spawn.definition.tier == "NORMAL":
			pending.append(spawn)
		else:
			result.append(spawn)
	if pending.is_empty():
		return result

	# Keep the number, identity and drops of authored encounters. Only positions change.
	var occupied: Array[Vector2] = []
	var sizes := _squad_sizes(pending.size(), int(terrain.region.seed))
	for group in range(sizes.size()):
		var leader: Dictionary = pending.pop_front()
		var ref: Vector2 = leader.tile
		var origin := _open_center(terrain, ref, occupied)
		pending.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
			return ref.distance_squared_to(left.tile) < ref.distance_squared_to(right.tile)
		)
		var heading := fposmod(ref.x * 0.73 + ref.y * 1.47, TAU)
		for index in range(sizes[group]):
			var entry: Dictionary = leader if index == 0 else pending.pop_front()
			var at := _fit(terrain, origin, heading, index, occupied)
			occupied.append(at)
			result.append(entry.merged({"tile":at,"squad":group}, true))
	return result

static func _squad_sizes(count: int, seed: int) -> PackedInt32Array:
	var sizes := PackedInt32Array()
	var remaining := count
	var random := RandomNumberGenerator.new()
	random.seed=seed
	while remaining>MAX_MEMBERS:
		var choices := PackedInt32Array()
		for size in range(MIN_MEMBERS,MAX_MEMBERS+1):
			var remainder := remaining-size
			if remainder>=2*MIN_MEMBERS or (remainder>=MIN_MEMBERS and remainder<=MAX_MEMBERS):
				choices.append(size)
		if choices.is_empty():
			# A small custom encounter may not be partitionable. Retain its authored count.
			break
		var pick := choices[random.randi_range(0,choices.size()-1)]
		sizes.append(pick)
		remaining-=pick
	if remaining>0:
		sizes.append(remaining)
	return sizes

static func _open_center(terrain: PantheonTerrain, reference: Vector2, occupied: Array[Vector2]) -> Vector2:
	for radius in range(0, 6):
		for index in range(1 if radius == 0 else 12):
			var offset := Vector2.from_angle(TAU * index / 12.0) * radius
			var at := (reference + offset).round()
			if not terrain.walkable(at) or terrain.safe(at) or not _clear_of(at, occupied, 2.65):
				continue
			var room := 0
			for heading in range(8):
				var candidate := at + Vector2.from_angle(TAU * heading / 8.0)
				if terrain.walkable(candidate) and not terrain.safe(candidate):
					room += 1
			if room >= MIN_MEMBERS:
				return at
	return terrain.nearest_walkable(reference)

static func _fit(terrain: PantheonTerrain, origin: Vector2, heading: float, slot: int, occupied: Array[Vector2]) -> Vector2:
	if slot == 0 and terrain.walkable(origin) and not terrain.safe(origin) and _clear_of(origin, occupied, FORMATION_GAP):
		return origin
	for ring in range(1, 6):
		for step in range(16):
			var angle := heading + (slot * 0.83) + TAU * step / 16.0
			var at := origin + Vector2.from_angle(angle) * (0.28 + ring * 0.51)
			if terrain.walkable(at) and not terrain.safe(at) and _clear_of(at, occupied, FORMATION_GAP):
				return at
	return origin

static func _clear_of(at: Vector2, occupied: Array[Vector2], gap: float) -> bool:
	var squared := gap * gap
	for existing in occupied:
		if at.distance_squared_to(existing) < squared:
			return false
	return true

static func separate(terrain: PantheonTerrain, actor: PantheonActor, desired: Vector2, squad: Array) -> Vector2:
	var push := Vector2.ZERO
	for neighbor: PantheonActor in squad:
		if neighbor == actor or not is_instance_valid(neighbor) or not neighbor.alive():
			continue
		var difference := desired - neighbor.tile
		var length := difference.length()
		if length < BODY_GAP:
			var away := difference / length if length > 0.001 else Vector2.from_angle(actor.get_instance_id() * 0.73)
			push += away * (BODY_GAP - length)
	var corrected := desired + push.limit_length(0.18) * 0.54
	return corrected if terrain.walkable(corrected) and not terrain.safe(corrected) else desired

