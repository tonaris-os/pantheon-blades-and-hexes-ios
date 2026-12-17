extends Node

signal changed
signal saved
signal save_failed(message: String)

const STORE := "user://pantheon-native-v1.json"
const TEMP := STORE + ".tmp"
const BACKUP := STORE + ".bak"
const SLOT_COUNT := 4
const AUTOSAVE_SECONDS := 10.0
const STAT_KEYS := ["str", "vit", "agi", "dex", "int", "spi"]

var slots: Array = []
var warehouse: Dictionary = {}
var active_slot := -1
var current: Dictionary = {}
var dirty := false
var _since_save := 0.0

func _ready() -> void:
	var record := _read(STORE)
	if record.is_empty():
		record = _read(BACKUP)
	warehouse = record.get("warehouse", {}) if record.get("warehouse") is Dictionary else {}
	var source: Array = record.get("slots", []) if record.get("slots") is Array else []
	for index in range(SLOT_COUNT):
		var value: Variant = source[index] if index < source.size() else null
		slots.append(_normalize(value) if value is Dictionary and not value.is_empty() else {})

func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	return value if value is Dictionary else {}

func _normalize(raw: Dictionary) -> Dictionary:
	var result := raw.duplicate(true)
	var role_id := str(result.get("role", ""))
	if not GameDatabase.roles.has(role_id):
		return {}
	var home: Dictionary = GameDatabase.map_index.get("core-harbor", {})
	var role: Dictionary = GameDatabase.roles[role_id]
	result["name"] = str(result.get("name", role.name)).strip_edges().left(16)
	result["role"] = role_id
	result["ancientRoster"]=AncientHeroManager.normalize(result.get("ancientRoster"),result.get("ancient"),result.get("ancientProgress"))
	result.erase("ancient")
	result.erase("ancientProgress")
	for key in ["bag", "equipment", "points", "skills", "enhance", "kills", "quests"]:
		if not result.get(key) is Dictionary:
			result[key] = {}
	if not result.get("visited") is Array:
		result["visited"] = ["core-harbor"]
	for key in STAT_KEYS:
		result.points[key] = maxi(0, int(result.points.get(key, 0)))
	for skill: Dictionary in role.activeSkills + role.passiveSkills:
		var initial := int(skill.get("initialRank", 0))
		result.skills[skill.id] = clampi(int(result.skills.get(skill.id, initial)), initial, int(skill.get("rankCap", 1)))
	if not GameDatabase.map_index.has(result.get("map", "")):
		result["map"] = "core-harbor"
	if not result.get("position") is Dictionary:
		result["position"] = GameDatabase.map_index.get(result.map, home).get("spawn", {"x":46,"y":46})
	result["xp"] = maxi(0, int(result.get("xp", 0)))
	result["coins"] = maxi(0, int(result.get("coins", 0)))
	result["trialFloor"] = clampi(int(result.get("trialFloor",0)),0,100)
	result["levelCap"] = int(result.get("levelCap", 60))
	if result.levelCap not in [60,65,70]:
		result.levelCap = 60
	result["level"] = GameDatabase.level_at(result.xp, result.levelCap)
	return result

func open_slot(index: int) -> bool:
	if index < 0 or index >= slots.size() or slots[index].is_empty():
		return false
	if dirty and not current.is_empty() and not flush():
		return false
	active_slot = index
	current = slots[index]
	changed.emit()
	return true

func create_slot(index: int, character_name: String, role_id: String) -> bool:
	if index < 0 or index >= slots.size() or not slots[index].is_empty() or not GameDatabase.roles.has(role_id):
		return false
	var label := character_name.strip_edges().left(16)
	if label.is_empty():
		return false
	var weapon := "gear_weapon_" + role_id
	var equipment := {}
	var bag := {"red_potion": 4, "blue_potion": 3}
	if GameDatabase.equipment.has(weapon):
		equipment["weapon"] = weapon
		bag[weapon] = 1
	slots[index] = _normalize({
		"name": label, "role": role_id, "coins": 150, "equipment": equipment, "bag": bag,
	})
	if not open_slot(index):
		slots[index] = {}
		return false
	mark()
	return flush()

func mark(notify: bool = true) -> void:
	dirty = true
	if notify:
		changed.emit()

func set_location(map_id: String, position: Vector2) -> void:
	if current.is_empty():
		return
	var encoded := GameDatabase.record_point(position)
	if current.map == map_id and current.position == encoded:
		return
	current.map = map_id
	current.position = encoded
	if map_id not in current.visited:
		current.visited.append(map_id)
	mark(false)

func amount(container: Dictionary, id: String) -> int:
	return int(container.get(id, 0))

func add_item(container: Dictionary, id: String, change: int) -> bool:
	var quantity := amount(container, id) + change
	if quantity < 0:
		return false
	if quantity == 0:
		container.erase(id)
	else:
		container[id] = quantity
	mark()
	return true

func move_item(id: String, deposit: bool) -> bool:
	if current.is_empty() or (deposit and id in current.equipment.values()):
		return false
	var from: Dictionary = current.bag if deposit else warehouse
	var to: Dictionary = warehouse if deposit else current.bag
	if amount(from, id) <= 0:
		return false
	var result := amount(from, id) - 1
	if result == 0:
		from.erase(id)
	else:
		from[id] = result
	to[id] = amount(to, id) + 1
	mark()
	return true

func _process(delta: float) -> void:
	if not dirty:
		return
	_since_save += delta
	if _since_save >= AUTOSAVE_SECONDS:
		flush()

func flush() -> bool:
	_since_save = 0.0
	if not dirty:
		return true
	var file := FileAccess.open(TEMP, FileAccess.WRITE)
	if file == null:
		save_failed.emit("無法寫入存檔")
		return false
	file.store_string(JSON.stringify({"version": 1, "slots": slots, "warehouse": warehouse}))
	file.flush()
	file.close()
	if FileAccess.file_exists(STORE):
		if FileAccess.file_exists(BACKUP):
			DirAccess.remove_absolute(BACKUP)
		if DirAccess.rename_absolute(STORE, BACKUP) != OK:
			save_failed.emit("無法備份存檔")
			return false
	if DirAccess.rename_absolute(TEMP, STORE) != OK:
		if FileAccess.file_exists(BACKUP):
			DirAccess.rename_absolute(BACKUP, STORE)
		save_failed.emit("無法更新存檔")
		return false
	dirty = false
	saved.emit()
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		flush()

