extends Node
## Canonical records are retained verbatim. The native rules consume their indexes.

const DATA_PATH := "res://data/game_database.json"
const WALKABLE := 1
const BLOCKED := 2
const SAFE := 4
const COMBAT := 8
const PVP := 16

var data: Dictionary = {}
var roles: Dictionary = {}
var skills: Dictionary = {}
var conditions: Dictionary = {}
var creatures: Dictionary = {}
var map_index: Dictionary = {}
var equipment: Dictionary = {}
var items: Dictionary = {}
var recipes: Dictionary = {}
var npc_placements: Dictionary = {}
var xp: Array = []
var creatures_by_region: Dictionary = {}
var error_message := ""

func _ready() -> void:
	if not FileAccess.file_exists(DATA_PATH):
		error_message = "找不到遊戲資料檔"
		return
	var reader := JSON.new()
	var error := reader.parse(FileAccess.get_file_as_string(DATA_PATH))
	if error != OK or not reader.data is Dictionary:
		error_message = "遊戲資料讀取失敗 · %s" % reader.get_error_message()
		return
	data = reader.data
	for key in ["classes", "debuffs_and_buffs", "monsters", "maps", "items_and_progression", "formulas"]:
		if not data.has(key):
			error_message = "資料缺少 %s" % key
			return
	roles = _index(data.classes)
	conditions = _index(data.debuffs_and_buffs.conditions)
	map_index = _index(data.maps.regions)
	for region: Dictionary in map_index.values():
		npc_placements[region.id] = region.get("npcs",[])
	equipment = _index(data.items_and_progression.equipmentTemplates)
	recipes = _index(data.items_and_progression.forgeRecipes, "itemId")
	items = data.items_and_progression.itemCatalog
	xp = data.formulas.heroXp.cumulativeAndNext
	for role: Dictionary in roles.values():
		for skill: Dictionary in role.activeSkills + role.passiveSkills:
			skills[skill.id] = skill
	for monster: Dictionary in data.monsters.species + data.monsters.bosses:
		creatures[monster.id] = monster
		if not creatures_by_region.has(monster.regionId):
			creatures_by_region[monster.regionId] = []
		creatures_by_region[monster.regionId].append(monster)
	if roles.size() != int(data.metadata.counts.classes) or skills.size() != int(data.metadata.counts.active_skills + data.metadata.counts.passive_skills):
		error_message = "職業與技能索引數量不符"
	elif conditions.size()!=int(data.metadata.counts.conditions) or map_index.size()!=int(data.metadata.counts.world_regions+data.metadata.counts.transit_stop_maps):
		error_message = "狀態或地圖索引數量不符"
	elif equipment.size()!=int(data.metadata.counts.equipment_templates) or items.size()!=int(data.metadata.counts.item_catalog_entries) or recipes.size()!=int(data.metadata.counts.forge_recipes):
		error_message = "裝備、物品或鍛造配方索引數量不符"

func _index(rows: Array, key: String = "id") -> Dictionary:
	var indexed := {}
	for row: Dictionary in rows:
		indexed[row[key]] = row
	return indexed

func point(value: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if value is Dictionary and value.has("x") and value.has("y"):
		return Vector2(float(value.x), float(value.y))
	return fallback

func record_point(at: Vector2) -> Dictionary:
	return {"x": at.x, "y": at.y}

func is_value(value: Variant) -> bool:
	return value != null and not (value is Dictionary and value.get("$kind") == "undefined")

func role_label(role: Dictionary) -> String:
	var value: Variant = role.get("shortName")
	return str(value) if value is String and not value.is_empty() else str(role.get("name",""))

func reference(value: Variant) -> Variant:
	if not value is Dictionary or not value.has("$ref"):
		return value
	var pointer := String(value["$ref"])
	if not pointer.begins_with("#/"):
		return null
	var result: Variant = data
	for segment in pointer.substr(2).split("/"):
		if not result is Dictionary or not result.has(segment):
			return null
		result = result[segment]
	match value.get("$kind", ""):
		"Object.values":
			return result.values()
		"indexById":
			return _index(result)
	return result

func constant_from(file: String, key: String, fallback: Variant = null) -> Variant:
	var value: Variant = data.get("runtime_bindings", {}).get(file, {}).get(key, fallback)
	return reference(value) if is_value(value) else fallback

func level_at(total_xp: int, cap: int = 60) -> int:
	var current := 1
	for row: Dictionary in xp:
		if int(row.level) > cap or total_xp < int(row.cumulative):
			break
		current = int(row.level)
	return current

func experience(level: int) -> Dictionary:
	if xp.is_empty():
		return {"cumulative": 0, "nextAtDefaultCap": 0}
	return xp[clampi(level - 1, 0, xp.size() - 1)]

func decode_flags(region: Dictionary) -> PackedByteArray:
	var width := int(region.width)
	var height := int(region.height)
	var out := PackedByteArray()
	out.resize(width * height)
	out.fill(BLOCKED)
	var rows: Variant = region.get("layout", {}).get("flagsRows", null)
	if not rows is Array:
		return out
	for y in range(mini(height, rows.size())):
		var x := 0
		for run: Array in rows[y]:
			var last := mini(width, x + int(run[1]))
			while x < last:
				out[y * width + x] = int(run[0])
				x += 1
	return out

func region_ecology(region_id: String) -> Array:
	return creatures_by_region.get(region_id, [])

