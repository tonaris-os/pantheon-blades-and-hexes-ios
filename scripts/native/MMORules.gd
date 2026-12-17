class_name PantheonRules
extends RefCounted

const BOSS := ["MAP_BOSS", "REGION_BOSS", "WORLD_BOSS"]

static func number(value: Variant, fallback: float = 0.0) -> float:
	return float(value) if value is float or value is int else fallback

static func value(data: Dictionary, key: String, fallback: float = 0.0) -> float:
	return number(data.get(key), fallback)

static func defense_reduction(defense: float, attacker_level: int, fracture: float = 0.0, penetration: float = 0.0, armor_break: float = 0.0, factor: float = 1.0, boss: bool = false) -> float:
	var baseline := maxf(0.0, defense * (1.0 - fracture))
	var bypassed := maxf(0.0, baseline * factor - armor_break) * (1.0 - clampf(penetration, 0.0, 0.80))
	var effective := maxf(baseline * 0.55, bypassed) if boss else bypassed
	return effective / (effective + 80.0 + 12.0 * maxi(1, attacker_level))

static func profile(role: Dictionary, character: Dictionary) -> Dictionary:
	var stats: Dictionary = role.levelOneUnmodifiedProfile.duplicate(true)
	var grown := maxi(0, int(character.get("level", 1)) - 1)
	var points: Dictionary = character.get("points", {})
	var learned: Dictionary = character.get("skills", {})
	var passives := {}
	for skill: Dictionary in role.passiveSkills:
		var rank := int(learned.get(skill.id, 0))
		if rank > 0 and skill.get("rankEffects", []).size() >= rank:
			for key: String in skill.rankEffects[rank - 1].attributes:
				passives[key] = value(passives, key) + float(skill.rankEffects[rank - 1].attributes[key])
	var gear_bonus := {}
	var owned: Dictionary = character.get("equipment", {})
	for id: String in owned.values():
		var item: Dictionary = GameDatabase.equipment.get(id, {})
		var bonus: Dictionary = item.get("base", {})
		for key: String in bonus:
			gear_bonus[key] = value(gear_bonus,key) + value(bonus,key)
		var enchant := int(character.get("enhance", {}).get(id, 0))
		if enchant > 0:
			var key := "attack" if item.get("slot") == "weapon" else "armor"
			gear_bonus[key] = value(gear_bonus,key) + enchant
	var strength := value(points,"str")
	var vitality := value(points,"vit")
	var agility := value(points,"agi")
	var dexterity := value(points,"dex")
	var intelligence := value(points,"int")
	var spirit := value(points,"spi")
	for key: String in stats.attributes:
		stats.attributes[key] = value(stats.attributes,key) + value(points,key)
	var magic: bool = stats.attackType == "magic"
	var ranged: bool = stats.attackType == "bow" or role.id == "alchemist"
	var physical_base := grown * 1.38 + (dexterity if ranged else strength) * 2.5 + value(gear_bonus,"attack") + value(passives,"power")
	var magic_base := grown * 1.38 + intelligence * 2.5 + value(gear_bonus,"magicAttack") + value(passives,"spell")
	stats.level = grown + 1
	stats.passives = passives
	stats.gear = gear_bonus
	stats.maxHp = roundf((value(stats,"maxHp") + grown * value(stats,"hpGain") + vitality * 25.0 + value(passives,"hp") + value(gear_bonus,"hp")) * (1.0 + value(passives,"hpRate")))
	stats.maxMp = roundf(value(stats,"maxMp") + grown * value(stats,"mpGain") + intelligence * 15.0 + value(passives,"mp"))
	stats.power = roundf(value(stats,"power") + (magic_base if magic else physical_base))
	stats.physicalPower = roundf(value(stats,"physicalPower") + physical_base)
	stats.spellPower = roundf(value(stats,"spellPower") + (magic_base if magic else physical_base + value(passives,"spell")))
	stats.dotPower = roundf(value(stats,"dotPower") + magic_base)
	stats.dotMultiplier = 1.0 + value(stats.attributes,"int") * 0.006
	stats.armor = (value(stats,"armor") + vitality * 1.2 + grown * 0.30 + value(gear_bonus,"armor") + value(passives,"armor")) * (1.0 + value(passives,"armorRate"))
	stats.magicArmor = value(stats,"magicArmor") + intelligence + grown * 0.26 + value(gear_bonus,"magicArmor") + value(passives,"magicArmor")
	stats.attackSpeed = value(stats,"attackSpeed") + agility * 0.004 + value(gear_bonus,"attackSpeed")
	stats.armorBreak = value(stats,"armorBreak") + strength * 0.50
	stats.critical = minf(0.80, value(stats,"critical") + agility * 0.0025 + value(passives,"critical") + value(gear_bonus,"critical"))
	stats.magicCritical = minf(0.80, value(stats,"magicCritical") + value(passives,"magicCritical") + value(gear_bonus,"critical"))
	stats.physicalCriticalDamage = value(stats,"physicalCriticalDamage",1.55) + dexterity * 0.005 + value(passives,"physicalCritDamage")
	stats.criticalDamage = value(stats,"criticalDamage",1.55) + dexterity * 0.005 + value(passives,"spellCritDamage")
	stats.manaRegen = value(stats,"manaRegen") + spirit * 0.24 + value(passives,"manaRegen")
	stats.healthRegen = value(stats,"healthRegen") + vitality * 0.10
	stats.statusHitBonus = value(stats,"statusHitBonus") + spirit * 0.005 + value(passives,"statusChance")
	stats.statusResistance = minf(0.95,value(stats,"statusResistance") + spirit * 0.004 + value(passives,"statusResistance"))
	return stats

static func reward_xp(mob: Dictionary, player_level: int, cap: int) -> int:
	var level := int(mob.get("level",1))
	var difference := level - player_level
	if difference <= -11 or player_level >= cap:
		return 0
	var modifier := maxf(0.10,1.0 + difference * 0.085) if difference < 0 else 1.0 + mini(6,difference) * 0.043
	var rank: String = mob.get("bodyTier",mob.get("rank","normal"))
	var tier_xp: Dictionary = GameDatabase.constant_from("map-hero-progression.js","tierXP",{})
	var map_number := value(mob,"mapNumber",1.0)
	return maxi(1, roundi((18.0 + level * 3.3 + maxf(0.0,map_number - 1.0) * 0.6) * value(tier_xp,rank,5.5 if rank == "boss" else 1.0) * modifier * 2.0))

static func skill_at(skill: Dictionary, rank: int) -> Dictionary:
	var options: Array = skill.get("masteryRanks",[])
	if rank < 1 or options.is_empty():
		return skill
	var row: Dictionary = options[clampi(rank - 1,0,options.size()-1)]
	return row.fields.merged({"conditionApplications":row.conditionApplications,"resourceCosts":row.resourceCosts},true)

static func training_cost(skill: Dictionary, rank: int) -> Dictionary:
	if rank<0 or rank>4:
		return {}
	var threshold := int(number(skill.get("academyGate"),1))
	if skill.id == "hexer-passive-9":
		return [{"academy_rune":2,"academy_boss":1},{"academy_rune":3,"academy_boss":1},{"academy_rune":4,"academy_boss":2},
			{"academy_rune":6,"academy_boss":3},{"academy_rune":8,"academy_boss":4}][rank]
	if threshold>=4:
		return [{"academy_elite":2,"academy_boss":1},{"academy_elite":3,"academy_boss":2},{"academy_elite":4,"academy_boss":3,"academy_region":1},
			{"academy_elite":5,"academy_boss":4,"academy_region":2},{"academy_elite":6,"academy_boss":5,"academy_region":3}][rank]
	return [{"academy_rune":1},{"academy_rune":2,"academy_heart":1},{"academy_rune":3,"academy_heart":2,"academy_obsidian":1},
		{"academy_heart":3,"academy_obsidian":2,"academy_core":1},{"academy_rune":4,"academy_heart":4,"academy_obsidian":3,"academy_core":3}][rank]

static func enchant_quote(item_id: String, enchant: int, player_level: int) -> Dictionary:
	var item: Dictionary = GameDatabase.equipment.get(item_id,{})
	if item.is_empty() or enchant < 0 or enchant >= 20:
		return {}
	var tier := int(item.get("setTier",1))
	var safe := 0 if tier >= 6 else (0 if item.slot in ["neck","ring1","ring2"] else 4) if tier == 5 else 6
	var next := enchant + 1
	var rates: Array = GameDatabase.constant_from("map-equipment-rules.js","rateByTarget",[])
	if rates.size() <= next:
		return {}
	var weapon: bool = item.slot == "weapon" or (item.slot == "offhand" and (item.get("weaponKind") == "wakizashi" or value(item.base,"attack") >= 4))
	return {"next":next,"safe":safe,"chance":1.0 if next <= safe else minf(0.99,float(rates[next])),
		"fee":roundi(9.0+next*next*1.8+player_level*0.55),"scroll":"enchant_weapon" if weapon else "enchant_armor"}

