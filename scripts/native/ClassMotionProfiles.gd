class_name ClassMotionProfiles
extends RefCounted

# Weapon, offhand, carry mount, gait length/rhythm, stance pitch, sleeves, glove, element.
const ART := {
	"greatsword":["greatsword","","back",0.93,1.10,0.07,"#334655","#c6976d","storm"],
	"samurai":["katana","wakizashi","hip",1.14,1.22,0.10,"#4c303c","#b6a085","shadow"],
	"knight":["sword","tower","back",0.85,0.94,0.04,"#536677","#bec0bf","ember"],
	"taoist":["peach","talisman","back",0.96,0.98,0.03,"#645245","#c3a578","ember"],
	"hexer":["bone","bowl","back",0.92,0.93,0.05,"#65525e","#b48661","shadow"],
	"alchemist":["automail","flask","hip",1.06,1.13,0.07,"#813b35","#afb5c4","storm"],
	"mage":["crescent","","back",0.91,0.94,0.025,"#b6a797","#e0c6a3","storm"],
	"priest":["sunstaff","book","back",0.89,0.90,0.025,"#b69a60","#dec6a0","ember"],
	"archer":["bow","","back",1.14,1.11,0.11,"#633e3d","#a98265","storm"],
	"berserker":["fireaxe","iceaxe","back",0.94,0.90,0.09,"#85503e","#b17a67","ember"],
	"ninja":["kunai","kunai","hip",1.23,1.30,0.16,"#454754","#9995a0","shadow"],
	"jester":["card","wheel","hip",1.11,1.24,0.10,"#704761","#c5a1ac","shadow"],
}
const COMBOS := {
	"greatsword":[["破陣橫掃","sweep"],["反手撩斬","reverse"],["連肩斬","cross"],["巨鋒崩地","cleave"]],
	"samurai":[["居合拔刀斬","thrust"],["交叉雙連斬","cross"],["迴旋斬","spin"],["瞬步突進終結","dash"]],
	"knight":[["盾後水平橫斬","sweep"],["塔盾前推","shield"],["盾隙突刺","thrust"],["躍起碎甲重劈","cleave"]],
	"taoist":[["劍指引符","invoke"],["反腕飛符","toss"],["七星劍印","cross"],["天師敕符","seal"]],
	"hexer":[["骨杖蝕魂","invoke"],["鬼缽揚焰","toss"],["雙器聚咒","seal"],["蝕魂鬼火","surge"]],
	"alchemist":[["反腕投瓶","toss"],["鋼臂突刺","thrust"],["交掌鍊成","seal"],["爆裂催化","surge"]],
	"mage":[["星尖貫光","invoke"],["旋杖星流","spin"],["抬杖交輝","seal"],["蒼穹裁線","surge"]],
	"priest":[["啟典祈光","seal"],["晨光杖擊","invoke"],["聖頁迴音","toss"],["太陽審判","surge"]],
	"archer":[["平射","aim"],["轉身反射","reverse"],["三分連射","cross"],["滿弦劍矢","surge"]],
	"berserker":[["左斧重劈","reverse"],["右斧橫掃","sweep"],["雙斧迴旋","spin"],["交斧裂地","cleave"]],
	"ninja":[["低身斜割","thrust"],["反握回削","reverse"],["雙苦無交牙","cross"],["暗步突刺","dash"]],
	"jester":[["黑桃擲牌","toss"],["紅心反擲","reverse"],["輪盤飛牌","spin"],["雙手鬼牌","surge"]],
}
const WEAPONS := ["greatsword","katana","wakizashi","sword","tower","peach","talisman","bone","bowl",
	"automail","flask","crescent","sunstaff","book","bow","fireaxe","iceaxe","kunai","card","wheel"]
const CASTERS := ["taoist","hexer","alchemist","mage","priest","archer","jester"]
const STRIKES := ["sweep","reverse","cross","spin","cleave","thrust","dash","shield"]
const KEYS := {
	"sweep":[-1.12,-2.33,0.53,1.08,4.0],
	"reverse":[0.72,1.29,-1.65,-1.48,3.0],
	"cross":[-0.44,-1.84,0.87,0.68,5.0],
	"spin":[-0.76,-2.42,1.37,2.65,4.0],
	"cleave":[-0.88,-1.72,1.24,1.40,8.0],
	"thrust":[-0.78,-0.46,-0.14,-0.18,12.0],
	"dash":[-0.79,-1.80,0.35,0.53,16.0],
	"shield":[-0.52,-0.38,-0.29,-0.30,10.0],
	"invoke":[-0.96,-1.72,-0.72,-0.89,4.0],
	"seal":[-0.97,-1.54,-0.22,-0.63,6.0],
	"surge":[-0.80,-1.77,-0.13,-0.54,10.0],
	"toss":[-0.78,-1.92,-0.05,0.39,8.0],
	"aim":[-1.15,-1.17,-1.57,-1.42,6.0],
	"ward":[-0.85,-1.75,-1.64,-1.39,2.0],
}

static func combo(role: String, step: int) -> Array:
	return COMBOS[role][posmod(step,4)]

static func cast_style(role: String, skill: Dictionary) -> String:
	var style := str(skill.get("style",""))
	var kind := str(skill.get("kind",""))
	if kind=="self":
		return "ward"
	if role=="archer" and not style.contains("blade"):
		return "aim"
	if role=="ninja" and PantheonRules.value(skill,"range")>=5.0 and not skill.has("ninjaBlink"):
		return "toss"
	if role in CASTERS and not skill.get("physicalSkill",false):
		return "seal" if kind in ["pool","domain","selfRing"] else "surge" if role in ["mage","priest","hexer"] else "toss"
	if skill.has("meleeRush") or skill.has("ninjaBlink") or kind=="charge":
		return "dash"
	if style.contains("shield") or kind=="bash":
		return "shield"
	if kind in ["line","thrust"]:
		return "thrust"
	return "spin" if kind=="selfRing" else "cleave" if style.contains("quake") else "sweep"

static func uses_circle(role: String, skill: Dictionary, radius: float) -> bool:
	return role in CASTERS and cast_style(role,skill) not in STRIKES or radius>=2.45 or skill.get("kind","") in ["pool","domain","selfRing"]

static func tint(role: String, base: Color) -> Color:
	if role=="samurai":
		return Color("#f34d83")
	if role=="hexer":
		return Color("#62dc99")
	return base
