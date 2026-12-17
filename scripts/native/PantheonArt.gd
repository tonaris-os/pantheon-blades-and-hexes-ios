class_name PantheonArt
extends RefCounted

const ROOT := "res://assets/pantheon-native/"
const CELLS := {
	"greatsword":Vector3i(236,232,159),"samurai":Vector3i(132,120,103),"knight":Vector3i(124,120,103),
	"mage":Vector3i(124,120,103),"priest":Vector3i(116,120,103),"archer":Vector3i(116,120,103),"berserker":Vector3i(116,120,103),
}
static var cache: Dictionary = {}
static var _hero_cells: Dictionary = {}
static var _combat_marks: Dictionary = {}
static var _halo: GradientTexture2D
static var _additive: CanvasItemMaterial

static func halo() -> Texture2D:
	if _halo==null:
		var fade := Gradient.new()
		fade.offsets=PackedFloat32Array([0.0,0.35,0.68,1.0])
		fade.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.50),Color(1,1,1,0.13),Color(1,1,1,0)])
		_halo=GradientTexture2D.new()
		_halo.gradient=fade
		_halo.width=128
		_halo.height=128
		_halo.fill=GradientTexture2D.FILL_RADIAL
		_halo.fill_from=Vector2(0.5,0.5)
		_halo.fill_to=Vector2(1.0,0.5)
	return _halo

static func additive() -> CanvasItemMaterial:
	if _additive==null:
		_additive=CanvasItemMaterial.new()
		_additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
		_additive.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _additive

static func texture(file: String) -> Texture2D:
	if not cache.has(file):
		var uri := ROOT + file
		cache[file] = load(uri) as Texture2D if ResourceLoader.exists(uri) else null
	return cache[file]

static func combat_mark(index: int) -> AtlasTexture:
	if not _combat_marks.has(index):
		var mark := AtlasTexture.new()
		mark.atlas=texture("world-combat-marks.png")
		mark.region=Rect2(index%4*192,floori(index/4.0)*192,192,192)
		mark.filter_clip=true
		_combat_marks[index]=mark
	return _combat_marks[index]

static func hero_cell(role: String, direction: int, row: int) -> AtlasTexture:
	var key := Vector2i(posmod(direction,8),row)
	if not _hero_cells.has(role):
		_hero_cells[role]={}
	var cells: Dictionary = _hero_cells[role]
	if cells.has(key):
		return cells[key]
	var file := "world-hero-" + ("priest-seraph" if role == "priest" else role) + ".webp"
	var sheet := texture(file)
	var dimensions: Vector3i = CELLS.get(role,Vector3i(108,112,99))
	var cel := AtlasTexture.new()
	cel.atlas = sheet
	cel.region = Rect2(posmod(direction,8)*dimensions.x,row*dimensions.y,dimensions.x,dimensions.y)
	cel.filter_clip = true
	cells[key]=cel
	return cel

static func hero_anchor(role: String) -> Vector2:
	var cell: Vector3i = CELLS.get(role,Vector3i(108,112,99))
	return Vector2(-cell.x / 2.0, -cell.z)

static func direction(screen_direction: Vector2) -> int:
	return posmod(roundi(screen_direction.angle() / (TAU/8.0)),8)

static func special_cell(id: String, direction_index: int, frame: int) -> Dictionary:
	var rear := int(direction_index in [5,6,7])
	var attack := int(frame>=7)
	match id:
		"jiangshi":
			var column := 0 if frame==0 else frame+2
			return {"sheet":texture("world-taoist-jiangshi.webp"),"region":Rect2(column*104,(direction_index/2)*96,104,96),
				"anchor":81,"scale":1.02,"flipped":false}
		"kuman-thong":
			return {"sheet":texture("world-summoned-kuman-thong.webp"),"region":Rect2(attack*128,rear*144,128,144),
				"anchor":134,"scale":0.47,"flipped":direction_index in [3,4,5]}
		"krasue","jiangshi-king":
			return {"sheet":texture("world-backlash-"+id+".webp"),"region":Rect2(attack*176,rear*176,176,176),
				"anchor":162,"scale":0.54 if id=="krasue" else 0.77,"flipped":direction_index in [3,4,5]}
	return {}

static func monster_cell(monster: Dictionary, striking: bool, step: int) -> Dictionary:
	var myth: Dictionary = monster.get("myth",{}) if monster.get("myth") is Dictionary else {}
	var template: Dictionary = monster.get("type",{}) if monster.get("type") is Dictionary else {}
	if monster.get("id") == "leviathan":
		return {"sheet":texture("world-monster-boss-world-leviathan-32.webp"),"region":Rect2((23 if striking else 0)*84,0,84,88),"anchor":69}
	var authored: Dictionary = GameDatabase.constant_from("map-monster-raster.js","cels",{})
	var key: String = str(monster.get("art",template.get("art","")))
	var art: Variant = authored.get(key)
	if art is Array and (myth.is_empty() or myth.get("legacyArt",false)):
		var index := int(art[0])
		if striking and art.size() > 3 and art[3] is float:
			index = int(art[3])
		elif step % 3 == 1 and art.size() > 1 and art[1] is float:
			index = int(art[1])
		return {"sheet":texture("world-monster-painted.webp"),"region":Rect2((index%8)*128,floori(index/8.0)*128,128,128),"anchor":108}
	if not myth.is_empty():
		var nation := str(myth.get("nation","fuso"))
		var cel := clampi(int(myth.get("cell",0)),0,5)
		return {"sheet":texture("world-monster-myth-"+nation+".webp"),"region":Rect2((cel%3)*256,floori(cel/3.0)*256,256,256),"anchor":244}
	if art is Array:
		var index := int(art[0])
		return {"sheet":texture("world-monster-painted.webp"),"region":Rect2((index%8)*128,floori(index/8.0)*128,128,128),"anchor":108}
	return {"sheet":texture("world-monster-painted.webp"),"region":Rect2(0,0,128,128),"anchor":108}

