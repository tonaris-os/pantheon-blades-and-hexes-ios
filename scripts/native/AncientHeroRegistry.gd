extends Node

const VISUALS := "res://assets/pantheon-native/ancient/visuals.json"
const FRAME_SIZE := Vector2i(148,156)
const RAGE_DURATION := 15000
const SHEET_CACHE_SIZE := 3
const STYLES := {
	"greatsword":["fracture",0.20,5.0,"arc","ember"],
	"knight":["weaken",0.22,5.0,"selfRing","ember"],
	"samurai":["bleed",0.10,4.0,"arc","shadow"],
	"archer":["root",1.0,1.4,"line","storm"],
	"mage":["magicArmor",0.22,5.0,"pool","storm"],
	"priest":["exposed",0.18,5.0,"pool","ember"],
	"taoist":["silence",1.0,1.5,"line","ember"],
	"ninja":["blind",0.26,4.0,"strike","shadow"],
	"berserker":["stagger",1.0,0.75,"selfRing","ember"],
	"hexer":["poison",0.10,4.0,"pool","shadow"],
	"alchemist":["burn",0.10,4.0,"pool","storm"],
}
const SPECIAL_STYLES := {
	"ancient-14":["slow",0.35,4.0,"cone","storm"],
	"ancient-182":["exposed",0.24,5.0,"selfRing","shadow"],
}
const SYNERGIES := {
	"greatsword":["fracture","exposed","破甲或易傷後接巨劍重斬"],
	"samurai":["bleed","exposed","先鋪流血，再以雙刀連斬追擊"],
	"berserker":["bleed","burn","讓敵人帶有流血或灼燒，再投入雙斧爆發"],
	"knight":["root","weaken","用定身或降攻聚穩敵群，再反震清場"],
	"mage":["root","slow","在敵人被控制時落下範圍術式"],
	"priest":["weaken","exposed","先降低敵人威脅，再接治療與審判"],
	"archer":["root","fracture","先定住目標或拆甲，再拉開距離輸出"],
	"ninja":["blind","poison","利用視野受限或帶毒的目標切入"],
	"alchemist":["burn","magicArmor","先鋪狀態，再用鍊金術做連鎖輸出"],
	"taoist":["silence","fracture","先打斷施法或拆甲，讓屍衛接戰"],
	"hexer":["poison","exposed","疊毒或易傷後接詛咒與古曼童追擊"],
	"jester":["root","slow","用定身或緩速啟動控場增傷"],
}
var profiles: Dictionary = {}
var _sheets: Dictionary = {}
var _sheet_order: Array[String] = []

func _ready() -> void:
	var visual: Variant = JSON.parse_string(FileAccess.get_file_as_string(VISUALS))
	if not visual is Array:
		push_error("古代英雄外觀索引無法讀取")
		return
	var visuals := {}
	for row: Dictionary in visual:
		visuals[row.id]=row
	var roster: Array = GameDatabase.constant_from("map-ancient-heroes.js","ancientHeroes",[])
	for record: Dictionary in roster:
		if not visuals.has(record.id):
			push_error("缺少古代英雄美術 "+str(record.id))
			continue
		var look: Dictionary = visuals[record.id]
		var hero := record.merged({"visual":look})
		var style: Array = SPECIAL_STYLES.get(hero.id,STYLES[hero.role])
		hero["effect"]=str(style[0])
		hero["family"]=str(style[4])
		hero["arts"]=_arts(hero,style)
		profiles[hero.id]=hero

func get_hero(id: String) -> Dictionary:
	return profiles.get(id,{})

func sheet(hero: Dictionary) -> Texture2D:
	var path := str(hero.visual.sheet)
	if not _sheets.has(path):
		_sheets[path]=load(path)
		if _sheet_order.size()>=SHEET_CACHE_SIZE:
			_sheets.erase(_sheet_order.pop_front())
	else:
		_sheet_order.erase(path)
	_sheet_order.append(path)
	return _sheets[path]

func region(hero: Dictionary, rear: bool, pose: int) -> Rect2:
	return Rect2(Vector2((int(rear)*8+clampi(pose,0,7))*FRAME_SIZE.x,int(hero.visual.row)*FRAME_SIZE.y),Vector2(FRAME_SIZE))

func portrait(hero: Dictionary) -> AtlasTexture:
	var cell := AtlasTexture.new()
	cell.atlas=sheet(hero)
	cell.region=region(hero,false,0)
	cell.filter_clip=true
	return cell

func title_of(id: String) -> String:
	var meta: Dictionary = GameDatabase.conditions.get(id,{})
	return str(meta.get("name",meta.get("label",id)))

func level_of(state: Dictionary) -> int:
	return mini(60,1+floori(sqrt(float(state.get("xp",0))/22.0)))

func max_hp(state: Dictionary) -> float:
	return 155.0+level_of(state)*19.0

func normalize_state(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {"id":"","xp":0}
	var prior: Variant = raw.get("hero",raw)
	if not prior is Dictionary or not profiles.has(str(prior.get("id",""))):
		return {"id":"","xp":0}
	return {"id":str(prior.id),"xp":clampi(int(PantheonRules.number(prior.get("xp"),0)),0,10000000)}

func synergy(hero: Dictionary, role: Dictionary) -> String:
	var tips: Array = SYNERGIES[role.id]
	if hero.effect in tips.slice(0,2):
		return "優先 · %s先施加%s，%s。"%[hero.name,title_of(hero.effect),tips[2]]
	for skill: Dictionary in role.activeSkills:
		var effects: Variant = skill.get("conditionApplications",[])
		if effects is Array:
			for item: Dictionary in effects:
				if item.get("type")==hero.effect:
					return "接力 · 用《%s》延續%s的%s。"%[skill.name,hero.name,title_of(hero.effect)]
	return "互補 · 請在%s的《%s》命中後，%s。"%[hero.name,hero.skill,tips[2]]

func _arts(hero: Dictionary, style: Array) -> Array[Dictionary]:
	var id := str(hero.id)
	var effect := _status(style[0],float(style[1]),float(style[2]))
	var range_limit := float(hero.range)
	var form := str(style[3])
	var power := float(hero.power)
	var color := str(hero.visual.aura)
	var family := str(style[4])
	var magic: bool = hero.role in ["mage","priest","taoist","hexer","alchemist"]
	var signature: Dictionary = {
		"id":id+"-signature","name":hero.skill,"power":power,"range":range_limit,
		"kind":form,"radius":maxf(2.2,minf(range_limit,3.2)),"width":1.1,
		"mp":9,"cooldown":5200,"windup":350,"recovery":330,
		"color":color,"ancientFamily":family,"physicalSkill":not magic,"magical":magic,
		"conditionApplications":[effect],"ancient":true,
	}
	if hero.guard:
		signature["buff"]={"type":"guard","value":float(hero.aura),"duration":4200}
	if hero.id in ["ancient-6","ancient-5","ancient-8"]:
		signature["hits"]=2 if hero.id=="ancient-6" else 3
		signature["hitInterval"]=110
	var second := signature.merged({
		"id":id+"-rush","name":str(hero.visual.weaponName)+"・追式","power":power*0.83,"mp":7,
		"cooldown":3800,"windup":210,"kind":"line" if range_limit>4 else "strike",
		"hits":2,"hitInterval":105,"poise":0.24,
		"conditionApplications":[_status("slow",0.23,2.4)],
	},true)
	var guard := signature.merged({
		"id":id+"-ward","name":str(hero.auraName)+"・護陣","kind":"self","power":0.0,"mp":5,
		"cooldown":6300,"windup":200,"hits":1,"conditionApplications":[],
		"buff":{"type":"guard","value":float(hero.aura)+0.15,"duration":4500},
	},true)
	var finish := signature.merged({
		"id":id+"-oath","name":str(hero.auraName)+"・神兵合擊","power":power*1.48,"mp":14,
		"cooldown":7500,"windup":510,"hits":3,"hitInterval":125,"poise":0.48,
		"comboRules":{"condition":effect.type,"multiplier":1.22},"radius":3.35,
	},true)
	return [signature,second,guard,finish]

func _status(kind: String, amount: float, seconds: float) -> Dictionary:
	var data := {"type":kind,"value":amount,"duration":roundi(seconds*1000),"guaranteed":true}
	if kind in ["poison","bleed","burn"]:
		data["factor"]=amount
	return data
