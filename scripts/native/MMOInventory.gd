class_name PantheonInventory
extends RefCounted

static func display(id: String) -> String:
	return str(GameDatabase.items.get(id, GameDatabase.equipment.get(id, {})).get("name",id))

static func wearable(id: String) -> bool:
	var item: Dictionary = GameDatabase.equipment.get(id,{})
	var sheet := SaveManager.current
	if item.is_empty() or int(item.get("requiredLevel",1))>int(sheet.level):
		return false
	if GameDatabase.is_value(item.get("role")) and str(item.role)!=str(sheet.role):
		return false
	var armor: Variant = item.get("armorClass")
	if GameDatabase.is_value(armor) and not str(armor).is_empty() and str(armor)!=str(GameDatabase.data.items_and_progression.armorClasses.get(sheet.role)):
		return false
	return true

static func equip(id: String, actor: PantheonActor) -> String:
	var sheet := SaveManager.current
	if int(sheet.bag.get(id,0))<1 or not wearable(id):
		return "等級、職業或護甲專精不符"
	var item: Dictionary = GameDatabase.equipment[id]
	var slot: String = str(item.slot)
	if slot=="offhand":
		var main: Dictionary = GameDatabase.equipment.get(sheet.equipment.get("weapon",""),{})
		if main.get("twoHanded",false)==true:
			return "目前主手為雙手武器"
	if slot=="weapon" and item.get("twoHanded",false)==true:
		sheet.equipment.erase("offhand")
	if slot=="ring1" and sheet.equipment.has("ring1") and sheet.equipment.ring1!=id:
		slot="ring2"
	sheet.equipment[slot]=id
	actor.refresh_profile()
	SaveManager.mark()
	return "已裝備 "+display(id)

static func buy(id: String, fee: int) -> String:
	var sheet := SaveManager.current
	if not GameDatabase.items.has(id) and not GameDatabase.equipment.has(id):
		return "該商品目前無法供應"
	if int(sheet.coins)<fee:
		return "潮紋幣不足"
	sheet.coins-=fee
	SaveManager.add_item(sheet.bag,id,1)
	return "已購入 "+display(id)

static func has_cost(cost: Dictionary) -> bool:
	for id in cost:
		if int(SaveManager.current.bag.get(id,0))<int(cost[id]):
			return false
	return true

static func charge(cost: Dictionary) -> void:
	for id in cost:
		SaveManager.add_item(SaveManager.current.bag,id,-int(cost[id]))

static func forge(id: String, actor: PantheonActor) -> String:
	var recipe: Dictionary = GameDatabase.recipes.get(id,{})
	var sheet := SaveManager.current
	if recipe.is_empty() or int(sheet.level)<int(recipe.requiredLevel) or not wearable(id):
		return "未達鍛造條件"
	var cost := {}
	for material: Dictionary in recipe.materials:
		cost[material.id]=int(material.count)
	if not has_cost(cost):
		return "鍛造素材不足"
	if int(sheet.coins)<int(recipe.fee):
		return "潮紋幣不足"
	sheet.coins-=int(recipe.fee)
	charge(cost)
	SaveManager.add_item(sheet.bag,id,1)
	actor.refresh_profile()
	return "已鍛造 "+display(id)

static func enhance(id: String, actor: PantheonActor) -> String:
	var sheet := SaveManager.current
	if int(sheet.bag.get(id,0))<1:
		return "背包中沒有該裝備"
	var current := int(sheet.enhance.get(id,0))
	var quote := PantheonRules.enchant_quote(id,current,int(sheet.level))
	if quote.is_empty():
		return "已達強化上限"
	if int(sheet.coins)<int(quote.fee) or not has_cost({quote.scroll:1}):
		return "需要 %s 及 %s 潮紋幣"%[display(quote.scroll),int(quote.fee)]
	sheet.coins-=int(quote.fee)
	charge({quote.scroll:1})
	if randf()<=float(quote.chance):
		sheet.enhance[id]=current+1
		actor.refresh_profile()
		SaveManager.mark()
		return "%s 強化至 +%s"%[display(id),current+1]
	return "強化未成功"

static func learn(id: String, actor: PantheonActor, at_research := false) -> String:
	var skill: Dictionary = GameDatabase.skills.get(id,{})
	var sheet := SaveManager.current
	if skill.is_empty() or not id.begins_with(str(sheet.role)+"-"):
		return "技能不屬於目前職業"
	var rank := int(sheet.skills.get(id,0))
	if rank>=int(skill.get("rankCap",1)):
		return "技能已達最高階"
	var cost := {}
	if skill.category=="passive":
		if not at_research:
			return "請至萬國研究所研習職業被動"
		var gate := clampi(int(PantheonRules.value(skill,"academyGate",PantheonRules.value(skill,"academyLevel",1))),1,8)
		var min_level: int = [1,10,18,26,34,42,50,60][gate-1]
		if int(sheet.level)<min_level:
			return "需要角色 Lv. %s"%min_level
		cost=PantheonRules.training_cost(skill,rank)
	else:
		cost["skillbook_"+id]=1
	if not has_cost(cost):
		return "研習所需物品不足"
	charge(cost)
	sheet.skills[id]=rank+1
	actor.refresh_profile()
	SaveManager.mark()
	return "%s 升至 Lv. %s"%[skill.name,rank+1]

static func use_item(id: String, world: PantheonWorld) -> String:
	var actor := world.player
	var sheet := SaveManager.current
	var item: Dictionary = GameDatabase.items.get(id,{})
	if int(sheet.bag.get(id,0))<1 or item.is_empty():
		return "沒有可用物品"
	var now := Time.get_ticks_msec()
	var effect := str(item.get("effect",""))
	match effect:
		"heal","midHeal","greaterHeal":
			actor.hp=minf(actor.max_health(),actor.hp+actor.max_health()*(0.45 if effect=="heal" else 0.65))
		"mana","midMana","greaterMana":
			actor.mp=minf(actor.max_mana(),actor.mp+actor.max_mana()*(0.35 if effect=="mana" else 0.55))
		"ward":
			if int(actor.cooldowns.get("ward-item",0))>now:
				return "守護藥劑冷卻中"
			for tag in ["poison","bleed","burn"]:
				actor.conditions.erase(tag)
			actor.boons["ward"]={"until":now+6000,"value":0.25}
			actor.cooldowns["ward-item"]=now+10000
		"return":
			if actor.form=="backlash":
				return "反噬暴走中，無法回城"
			world.load_region("core-harbor")
		_:
			return "請在對應服務或技能面板使用此物品"
	SaveManager.add_item(sheet.bag,id,-1)
	return "已使用 "+display(id)

