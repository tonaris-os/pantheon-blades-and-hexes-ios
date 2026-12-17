extends Node

signal changed
signal alert(hero: Dictionary, kind: String)
signal allegiance(hero: Dictionary, restored: bool)

const MAX_RECRUITS := 50
const MAX_PARTY_SIZE := 5
const WILD := "WILD"
const RECRUITED := "RECRUITED"
const IN_PARTY := "IN_PARTY"
const BETRAYED := "BETRAYED"
const LODGE_WINE := "ancient_rice_wine"
const FEAST := "ancient_feast"
const PENITENCE := "ancient_penitent"
const DAY := 86400
const REALMS := {
	"fuso":[1,28,"扶桑朱印"],"huaxia":[29,56,"蓬萊玉璧"],"lanna":[57,84,"蘭納香木"],
	"nordic":[85,112,"北境琥珀"],"greco_roman":[113,142,"帝國桂冠章"],
	"mesoamerica":[143,172,"太陽黑曜片"],"egypt_abyss":[173,200,"冥河金符"],
}
const LABELS := {WILD:"未招募",RECRUITED:"已入陣營",IN_PARTY:"出戰小隊",BETRAYED:"叛逃"}

var catalog := {}
var homes := {}
var gift_names := {}
var gift_prices := {LODGE_WINE:18,FEAST:65,PENITENCE:120}

func _ready() -> void:
	_register_gift(LODGE_WINE,"潮汐米酒","可用來交涉，亦能贈送給陣營英雄。")
	_register_gift(FEAST,"萬國宴席","宴飲可提升一位英雄 18 點忠誠。")
	_register_gift(PENITENCE,"懺悔信物","交給原鄉的叛逃英雄，可完成和解。")
	for realm: String in REALMS:
		gift_prices[relic(realm)]=31
		_register_gift(relic(realm),str(REALMS[realm][2]),"當地古文明英雄偏好的古物。")
	var regions := {}
	for region: Dictionary in GameDatabase.map_index.values():
		if int(region.get("number",0))>0 and region.get("block","") in REALMS:
			regions[int(region.number)]=str(region.id)
	var counts := {}
	for hero: Dictionary in AncientHeroRegistry.profiles.values():
		var index := int(str(hero.id).get_slice("-",1))
		var realm := _realm(index)
		var limits: Array=REALMS[realm]
		var position := int(counts.get(realm,0))
		counts[realm]=position+1
		var number := int(limits[0])+position%(int(limits[1])-int(limits[0])+1)
		var home := str(regions.get(number,"core-bamboo"))
		var recruit_type := "QUEST" if (index%2==0 or index==1) else "AFFINITY"
		var preferred := relic(realm)
		var recipe := _trial(hero,home,index)
		var profile := hero.merged({"hero_id":hero.id,"title":str(hero.position)+"・"+str(hero.auraName),
			"realm":realm,"home":home,"recruit_type":recruit_type,"preferred_gifts":[preferred,LODGE_WINE],
			"appearance_profile":hero.visual,"trial":recipe,"loyalty":0,"status":WILD})
		catalog[hero.id]=profile
		if not homes.has(home):
			homes[home]=[]
		homes[home].append(hero.id)

func _realm(index: int) -> String:
	if index<=50:
		if index in [5,6,7,31,32,33,34,35,36,37,38,39,40]:
			return "fuso"
		return "lanna" if index in [44,45,46,47,48] else "huaxia"
	if index<=100:
		return "nordic" if index in [59,69,70,71,88,89,90,91,92,93,94,95] else "greco_roman"
	return "mesoamerica" if index<=150 else "egypt_abyss"

func _trial(hero: Dictionary, home: String, seed: int) -> Dictionary:
	var monsters := GameDatabase.region_ecology(home).filter(func(row: Dictionary)->bool:
		return row.get("tier","") in ["NORMAL","ELITE"])
	if monsters.is_empty():
		return {"type":"visit","target":"","label":"抵達交涉地點，接受英靈的問答。","count":1}
	var target: Dictionary = monsters[posmod(seed*7,monsters.size())]
	var amount := 1 if target.tier=="ELITE" else 2+seed%3
	return {"type":"kill","target":target.id,"label":"《%s・%s的考驗》 討伐 %s ×%d"%[
		hero.auraName,hero.name,target.name,amount],"count":amount}

func relic(realm: String) -> String:
	return "ancient_gift_"+realm

func _register_gift(id: String, label: String, description: String) -> void:
	gift_names[id]=label
	GameDatabase.items[id]={"id":id,"name":label,"description":description,"category":"gift","rarity":"common"}

func normalize(raw: Variant, old: Variant = null, history: Variant = null) -> Dictionary:
	var record := {"heroes":{},"party":[],"deployed":false,"lead":"","alerts":[]}
	var now:=clock_seconds()
	if raw is Dictionary:
		var rows: Variant=raw.get("heroes")
		var count:=0
		if rows is Dictionary:
			for id: String in rows:
				if not catalog.has(id) or not rows[id] is Dictionary:
					continue
				var entry: Dictionary=rows[id]
				var saved:=str(entry.get("status",WILD))
				if saved in [RECRUITED,IN_PARTY]:
					if count>=MAX_RECRUITS:
						continue
					count+=1
				elif saved!=BETRAYED:
					saved=WILD
				record.heroes[id]=_row(saved,entry,now)
		var party: Variant=raw.get("party")
		if party is Array:
			for id: Variant in party:
				if record.party.size()<MAX_PARTY_SIZE and id is String and not id in record.party and record.heroes.get(id,{}).get("status")==RECRUITED:
					record.party.append(id)
		record.deployed=bool(raw.get("deployed",false))
		record.lead=str(raw.get("lead",""))
		var queue: Variant=raw.get("alerts",[])
		if queue is Array:
			for note: Variant in queue:
				if note is Dictionary and catalog.has(note.get("id","")) and note.get("kind") in ["warning","betrayal"]:
					record.alerts.append({"id":note.id,"kind":note.kind})
	else:
		if history is Dictionary:
			for id: String in history:
				if catalog.has(id):
					record.heroes[id]=_row(WILD,{"xp":history[id]},now)
		var former:=AncientHeroRegistry.normalize_state(old)
		if catalog.has(former.id):
			var source: Variant=old.get("hero",old) if old is Dictionary else {}
			record.heroes[former.id]=_row(RECRUITED,{"xp":former.xp,"loyalty":clampi(_integer(source,"loyalty",65),15,100)},now)
			record.party.append(former.id)
			record.lead=former.id
			record.deployed=true
	if not record.lead in record.party:
		record.lead="" if record.party.is_empty() else record.party[0]
	if record.party.is_empty():
		record.deployed=false
	_sync_states(record)
	return record

func _integer(source: Dictionary, key: String, fallback: int) -> int:
	return int(PantheonRules.value(source,key,fallback))

func _row(status: String, data: Dictionary, now: int) -> Dictionary:
	return {"status":RECRUITED if status==IN_PARTY else status,
		"loyalty":clampi(_integer(data,"loyalty",0 if status==WILD else 65),0,100),"affinity":clampi(_integer(data,"affinity",0),0,100),
		"xp":clampi(_integer(data,"xp",0),0,10000000),"last_care":clampi(_integer(data,"last_care",now),0,now),
		"decay_at":clampi(_integer(data,"decay_at",now),0,now),"talk_at":clampi(_integer(data,"talk_at",0),0,now),
		"quest":bool(data.get("quest",false)),"progress":clampi(_integer(data,"progress",0),0,20),
		"redeem":bool(data.get("redeem",false))}

func clock_seconds() -> int:
	return floori(Time.get_unix_time_from_system())

func state() -> Dictionary:
	return SaveManager.current.get("ancientRoster",{})

func row_of(id: String) -> Dictionary:
	return state().get("heroes",{}).get(id,{"status":WILD,"affinity":0,"loyalty":0,"xp":0,"quest":false,"progress":0,"redeem":false})

func active_count() -> int:
	var count:=0
	for entry: Dictionary in state().get("heroes",{}).values():
		count+=int(entry.status in [RECRUITED,IN_PARTY])
	return count

func leader() -> Dictionary:
	var record:=state()
	return catalog.get(record.get("lead",""),{}) if bool(record.get("deployed",false)) else {}

func _sync_states(record: Dictionary) -> void:
	for id in record.heroes:
		var entry: Dictionary=record.heroes[id]
		if entry.status in [RECRUITED,IN_PARTY]:
			entry.status=IN_PARTY if record.deployed and id in record.party else RECRUITED

func _commit() -> void:
	SaveManager.mark()
	changed.emit()

func set_party(id: String, add: bool) -> String:
	var record:=state()
	if row_of(id).status not in [RECRUITED,IN_PARTY]:
		return "請先招募這位英雄"
	if add and not id in record.party:
		if record.party.size()>=MAX_PARTY_SIZE:
			return "小隊已達 5 位英雄上限"
		record.party.append(id)
	elif not add:
		record.party.erase(id)
	if not record.lead in record.party:
		record.lead="" if record.party.is_empty() else record.party[0]
	if record.party.is_empty():
		record.deployed=false
	_sync_states(record)
	_commit()
	return "小隊編組已更新"

func set_leader(id: String) -> String:
	if not id in state().get("party",[]):
		return "請先將英雄編入小隊"
	state().lead=id
	_commit()
	return "合體英靈已變更"

func deploy(value: bool) -> String:
	if value and state().party.is_empty():
		return "請先編入至少一位英雄"
	state().deployed=value
	_sync_states(state())
	_commit()
	return "小隊已召喚" if value else "小隊已收回"

func release(id: String) -> String:
	var entry:=row_of(id)
	if entry.status!=RECRUITED or id in state().party:
		return "請先讓英雄離開編組"
	entry.status=WILD
	entry.affinity=0
	entry.quest=false
	entry.progress=0
	_commit()
	return "已解除盟約"

func negotiate(id: String, action: String, item := "") -> String:
	var hero: Dictionary=catalog.get(id,{})
	if hero.is_empty():
		return "此英雄不在名冊中"
	var record:=state()
	if not record.heroes.has(id):
		record.heroes[id]=_row(WILD,{},clock_seconds())
	var entry: Dictionary=record.heroes[id]
	if entry.status==BETRAYED:
		if action=="redeem" and (entry.redeem or item==PENITENCE):
			if active_count()>=MAX_RECRUITS:
				return "陣營已滿 50 位，請先留下空位"
			if not entry.redeem and not _take(PENITENCE):
				return "需要一枚懺悔信物"
			return _join(id,true)
		return "需擊敗並感化叛將，或獻上懺悔信物"
	if entry.status!=WILD:
		return "這位英雄已加入陣營"
	if active_count()>=MAX_RECRUITS:
		return "陣營已滿 50 位，請先留下空位"
	if hero.recruit_type=="AFFINITY":
		if action!="gift" or not item in hero.preferred_gifts or not _take(item):
			return "準備對應古物或潮汐米酒再交涉"
		entry.affinity=mini(100,int(entry.affinity)+(34 if item==hero.preferred_gifts[0] else 18))
		if entry.affinity==100:
			return _join(id,false)
		_commit()
		return "好感度 %d / 100"%entry.affinity
	if action!="quest":
		return "請接取這位英雄的考驗"
	if entry.quest and int(entry.progress)>=int(hero.trial.count):
		return _join(id,false)
	entry.quest=true
	if hero.trial.type=="visit":
		entry.progress=1
		return _join(id,false)
	_commit()
	return "已接取考驗 · "+str(hero.trial.label)

func _join(id: String, restored: bool) -> String:
	var hero: Dictionary=catalog[id]
	var entry: Dictionary=state().heroes[id]
	entry.status=RECRUITED
	entry.loyalty=50 if restored else 65
	entry.redeem=false
	entry.quest=false
	entry.last_care=clock_seconds()
	entry.decay_at=entry.last_care
	_commit()
	allegiance.emit(hero,restored)
	return str(hero.name)+("重歸陣營" if restored else "宣誓加入陣營")

func _take(id: String) -> bool:
	var bag: Dictionary=SaveManager.current.bag
	var amount:=int(bag.get(id,0))
	if amount<1:
		return false
	if amount==1:
		bag.erase(id)
	else:
		bag[id]=amount-1
	return true

func care(id: String, action: String, item := "", now := -1) -> String:
	var entry:=row_of(id)
	if entry.status not in [RECRUITED,IN_PARTY]:
		return "只能和已招募的英雄培養忠誠"
	now=clock_seconds() if now<0 else now
	var gain:=4
	if action=="talk":
		if now-int(entry.talk_at)<60:
			return "請過一分鐘再與這位英雄談心"
		entry.talk_at=now
	elif action=="gift" or action=="feast":
		var gift:=FEAST if action=="feast" else item
		if (action=="gift" and not gift in catalog[id].preferred_gifts) or not _take(gift):
			return "背包中沒有相應的禮物"
		gain=18 if action=="feast" else 12 if item==catalog[id].preferred_gifts[0] else 8
	else:
		return "未知的互動選項"
	entry.loyalty=mini(100,int(entry.loyalty)+gain)
	entry.last_care=now
	entry.decay_at=now
	_commit()
	return "%s的忠誠度 %d / 100"%[catalog[id].name,entry.loyalty]

func apply_neglect(now := -1) -> void:
	now=clock_seconds() if now<0 else now
	var dirty:=false
	for id: String in state().get("heroes",{}):
		var entry:=row_of(id)
		if entry.status not in [RECRUITED,IN_PARTY]:
			continue
		var since:=maxi(int(entry.last_care)+2*DAY,int(entry.decay_at))
		var elapsed:=floori(float(now-since)/DAY)
		if elapsed>0:
			entry.decay_at=since+elapsed*DAY
			_adjust(id,-elapsed*2)
			dirty=true
	if dirty:
		_commit()

func on_player_defeat(fused_id := "") -> void:
	var record:=state()
	var team: Array=record.get("party",[]).duplicate() if record.get("deployed",false) else []
	if fused_id!="" and not fused_id in team:
		team.append(fused_id)
	for id: String in team:
		_adjust(id,-6)
	if not team.is_empty():
		_commit()

func _adjust(id: String, delta: int) -> void:
	var entry:=row_of(id)
	if entry.status not in [RECRUITED,IN_PARTY]:
		return
	var previous:=int(entry.loyalty)
	entry.loyalty=clampi(previous+delta,0,100)
	if entry.loyalty<15:
		var record:=state()
		entry.status=BETRAYED
		entry.redeem=false
		record.party.erase(id)
		if record.lead==id:
			record.lead="" if record.party.is_empty() else record.party[0]
		if record.party.is_empty():
			record.deployed=false
		_queue_alert(id,"betrayal")
	elif entry.loyalty<30 and previous>=30:
		_queue_alert(id,"warning")

func _queue_alert(id: String, kind: String) -> void:
	state().alerts.append({"id":id,"kind":kind})
	alert.emit(catalog[id],kind)

func take_alerts() -> Array:
	var record:=state()
	var alerts: Array=record.get("alerts",[])
	if not alerts.is_empty():
		record.alerts=[]
		SaveManager.mark(false)
	return alerts

func rebels_at(region_id: String) -> Array:
	return homes.get(region_id,[]).filter(func(id: String)->bool: return row_of(id).status==BETRAYED)

func mark_rebel_defeated(id: String) -> void:
	if row_of(id).status==BETRAYED:
		state().heroes[id].redeem=true
		_commit()

func record_kill(region_id: String, monster_id: String, hero_id := "", xp := 0) -> void:
	var dirty:=false
	if hero_id!="" and row_of(hero_id).status in [RECRUITED,IN_PARTY]:
		var entry:=row_of(hero_id)
		entry.xp=mini(10000000,int(entry.xp)+maxi(1,xp))
		dirty=true
	for id: String in homes.get(region_id,[]):
		var entry:=row_of(id)
		var requirement: Dictionary=catalog[id].trial
		if entry.status==WILD and entry.quest and requirement.target==monster_id and int(entry.progress)<int(requirement.count):
			entry.progress+=1
			dirty=true
			if int(entry.progress)>=int(requirement.count) and active_count()<MAX_RECRUITS:
				_join(id,false)
	if dirty:
		SaveManager.mark()
