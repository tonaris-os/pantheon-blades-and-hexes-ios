class_name HeroRosterUI
extends PanelContainer

var world: PantheonWorld
var selected := ""
var _browse := false
var _building := false
var _body: BoxContainer
var _shell_scroll: ScrollContainer
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _squad: VBoxContainer
var _detail: VBoxContainer
var _count: Label
var _filter: LineEdit
var _preview: AncientHeroPreview
var _feedback: Label
var _status: Label
var _summary: Label
var _progress: ProgressBar
var _actions: VBoxContainer
var _browser_button: Button
var _portrait := false
var _panel_font: FontFile

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	theme=PantheonTheme.interface_theme()
	var default_font:=ThemeDB.fallback_font
	if default_font is FontVariation and default_font.base_font is FontFile:
		var local_font:=default_font.duplicate() as FontVariation
		_panel_font=default_font.base_font.duplicate() as FontFile
		_panel_font.multichannel_signed_distance_field=true
		_panel_font.msdf_size=40
		local_font.base_font=_panel_font
		theme.default_font=local_font
	add_theme_stylebox_override("panel",PantheonTheme.plate(Color("#101c25"),Color("#8d7955"),12,14))
	var shell:=VBoxContainer.new()
	shell.add_theme_constant_override("separation",9)
	add_child(shell)
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",6)
	shell.add_child(head)
	var title:=PantheonTheme.title("古文明英靈",25)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_browser_button=PantheonTheme.button("野外名冊",_switch_list)
	head.add_child(_browser_button)
	head.add_child(PantheonTheme.button("關閉 Esc",hide))
	_feedback=PantheonTheme.paragraph("",15)
	_feedback.add_theme_color_override("font_color",PantheonTheme.JADE)
	shell.add_child(_feedback)
	_shell_scroll=ScrollContainer.new()
	_shell_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_shell_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(_shell_scroll)
	_body=BoxContainer.new()
	_body.add_theme_constant_override("separation",10)
	_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_shell_scroll.add_child(_body)
	_squad=_column(190)
	var center:=_column(255)
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_count=PantheonTheme.title("",18)
	center.add_child(_count)
	_filter=LineEdit.new()
	_filter.placeholder_text="搜尋英雄或文明"
	_filter.text_changed.connect(func(_value: String)->void:_refresh_list())
	center.add_child(_filter)
	_list_scroll=ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	center.add_child(_list_scroll)
	_list=VBoxContainer.new()
	_list.add_theme_constant_override("separation",5)
	_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_list_scroll.add_child(_list)
	_detail=_column(330)
	_detail.get_parent().size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var detail_scroll:=ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_detail.add_child(detail_scroll)
	var detail:=VBoxContainer.new()
	detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(detail)
	_preview=AncientHeroPreview.new()
	detail.add_child(_preview)
	_status=PantheonTheme.paragraph("",17)
	detail.add_child(_status)
	_progress=_meter(PantheonTheme.GOLD)
	detail.add_child(_progress)
	_summary=PantheonTheme.paragraph("",15)
	detail.add_child(_summary)
	_actions=VBoxContainer.new()
	_actions.add_theme_constant_override("separation",5)
	detail.add_child(_actions)
	AncientHeroManager.changed.connect(_on_roster_changed)
	hide()

func _column(width: int) -> VBoxContainer:
	var panel:=PantheonTheme.panel()
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x=width
	_body.add_child(panel)
	var inner:=VBoxContainer.new()
	inner.add_theme_constant_override("separation",7)
	panel.add_child(inner)
	return inner

func _meter(color: Color) -> ProgressBar:
	var bar:=ProgressBar.new()
	bar.max_value=100
	bar.show_percentage=false
	bar.custom_minimum_size.y=7
	bar.add_theme_stylebox_override("background",PantheonTheme.plate(Color("#26333a"),Color("#38454a"),3,0))
	bar.add_theme_stylebox_override("fill",PantheonTheme.plate(color,color,3,0))
	return bar

func layout(view: Vector2) -> void:
	_portrait=view.x<view.y or view.x<900.0
	_body.vertical=_portrait
	_squad.get_parent().custom_minimum_size.x=0 if _portrait else 192
	_list.get_parent().custom_minimum_size.y=218 if _portrait else 0
	_detail.get_parent().custom_minimum_size=Vector2(0,450) if _portrait else Vector2(355,0)
	var requested:=Vector2(400,760) if _portrait else Vector2(1100,690)
	var fit:=minf(view.x*0.94/requested.x,view.y*0.81/requested.y) if _portrait else minf(1.0,minf((view.x-24)/requested.x,(view.y-24)/requested.y))
	scale=Vector2.ONE*maxf(0.01,fit)
	size=requested
	position=(view-size*scale)*0.5

func open(id := "", negotiation := false) -> void:
	_browse=id!="" and AncientHeroManager.row_of(id).status==AncientHeroManager.WILD
	selected=id if id!="" else str(AncientHeroManager.state().get("lead",""))
	_feedback.text=""
	_filter.set_text("")
	_shell_scroll.scroll_vertical=0
	show()
	_refresh()
	if negotiation and _portrait:
		_shell_scroll.ensure_control_visible.call_deferred(_detail)

func _switch_list() -> void:
	_browse=not _browse
	_refresh()

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _on_roster_changed() -> void:
	if visible:
		_refresh.call_deferred()

func _refresh() -> void:
	if _building or not visible:
		return
	_building=true
	var data:=AncientHeroManager.state()
	_clear(_squad)
	_squad.add_child(PantheonTheme.title("護衛小隊",18))
	var slots: Array=data.party
	for i in range(AncientHeroManager.MAX_PARTY_SIZE):
		if i>=slots.size():
			_squad.add_child(PantheonTheme.title("%d　空位"%(i+1),16,PantheonTheme.MUTED))
		else:
			var id:=str(slots[i])
			var hero: Dictionary=AncientHeroManager.catalog[id]
			var badge: String=" ★" if id==data.lead else ""
			_squad.add_child(PantheonTheme.button("%d　%s%s"%[i+1,hero.name,badge],_choose.bind(id)))
	_squad.add_child(PantheonTheme.button("全體收回" if data.deployed else "全體召喚",_run.bind("deploy",str(not data.deployed))))
	_squad.add_child(PantheonTheme.paragraph("★ 為 F 鍵合體英靈",14))
	_count.text="陣營　%d / 50"%AncientHeroManager.active_count()
	_browser_button.text="我的陣營" if _browse else "野外名冊"
	_refresh_list()
	_refresh_detail()
	_building=false

func _refresh_list() -> void:
	_clear(_list)
	var query:=_filter.text.strip_edges().to_lower()
	for id: String in AncientHeroManager.catalog:
		var hero: Dictionary=AncientHeroManager.catalog[id]
		var row:=AncientHeroManager.row_of(id)
		if (row.status==AncientHeroManager.WILD)!=_browse:
			continue
		if not query.is_empty() and not (str(hero.name)+str(hero.civilization)+str(hero.realm)+id).to_lower().contains(query):
			continue
		var box:=VBoxContainer.new()
		box.add_theme_constant_override("separation",2)
		_list.add_child(box)
		var text: String="%s　%s"%[hero.name,AncientHeroManager.LABELS[row.status]]
		var button:=PantheonTheme.button(text,_choose.bind(id))
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT
		button.modulate=PantheonTheme.GOLD if id==selected else Color.WHITE
		box.add_child(button)
		var subtitle := str(hero.civilization) + ("　忠誠 %d"%row.loyalty if row.status!=AncientHeroManager.WILD else "　"+("考驗" if hero.recruit_type=="QUEST" else "好感交涉"))
		box.add_child(PantheonTheme.title(subtitle,13,PantheonTheme.MUTED))
		if row.status!=AncientHeroManager.WILD:
			var bar:=_meter(Color("#e27379") if int(row.loyalty)<30 else PantheonTheme.JADE)
			bar.value=int(row.loyalty)
			box.add_child(bar)
	if _list.get_child_count()==0:
		_list.add_child(PantheonTheme.paragraph("目前沒有符合的英雄。"))

func _choose(id: String) -> void:
	selected=id
	_feedback.text=""
	_refresh_list()
	_refresh_detail()
	if _portrait:
		_shell_scroll.ensure_control_visible.call_deferred(_detail)

func _action(label: String, command: String, arg := "", enabled := true) -> void:
	var button:=PantheonTheme.button(label,_run.bind(command,arg))
	button.disabled=not enabled
	_actions.add_child(button)

func _refresh_detail() -> void:
	_clear(_actions)
	var hero: Dictionary=AncientHeroManager.catalog.get(selected,{})
	_preview.visible=not hero.is_empty()
	_progress.visible=not hero.is_empty()
	if hero.is_empty():
		_status.text="從陣營或野外名冊選擇英雄"
		_summary.text="在各文明的金色卷軸標記旁按 E，可以接取考驗或贈送禮物。"
		return
	if _preview.hero.get("id")!=hero.id:
		_preview.select(hero)
	var row:=AncientHeroManager.row_of(selected)
	var flag: String=AncientHeroManager.LABELS[row.status]
	if row.status in [AncientHeroManager.RECRUITED,AncientHeroManager.IN_PARTY] and int(row.loyalty)<30:
		flag+=" · 忠誠動搖"
	var location_name:=str(GameDatabase.map_index[hero.home].name)
	_status.text="%s · %s　%s"%[hero.name,hero.title,flag]
	_summary.text="%s\n%s　%s\n專屬技《%s》　%s\n%s"%[
		location_name,hero.civilization,hero.visual.weaponName,hero.skill,AncientHeroRegistry.title_of(hero.effect),
		AncientHeroRegistry.synergy(hero,world.player.role)]
	var data:=AncientHeroManager.state()
	var near:=world.can_negotiate_ancient(selected)
	var care_near:=world.can_care_for(selected)
	_action("試看招牌技","demo")
	if row.status==AncientHeroManager.WILD:
		_progress.value=int(row.affinity)
		if hero.recruit_type=="QUEST":
			_summary.text+="\n\n%s\n進度 %d / %d"%[hero.trial.label,row.progress,hero.trial.count]
			_action("完成考驗並招募" if row.quest else "接取英靈考驗","quest","",near)
		else:
			_summary.text+="\n\n好感度 %d / 100"%row.affinity
			for gift: String in hero.preferred_gifts:
				_action("贈送 %s（%d）"%[PantheonInventory.display(gift),SaveManager.amount(SaveManager.current.bag,gift)],"affinity",gift,near)
		_action("前往交涉地點","guide")
		if near:
			_show_shop(hero.preferred_gifts)
	elif row.status==AncientHeroManager.BETRAYED:
		_progress.value=int(row.loyalty)
		_summary.text+="\n\n贖罪任務 · 回到原鄉擊敗紅名叛將，再與他交談。也可獻上懺悔信物。"
		_action("感化並讓英雄回歸" if row.redeem else "獻上懺悔信物","redeem","",near)
		_action("查看贖罪地點","guide")
		if near:
			_show_shop([AncientHeroManager.PENITENCE])
	else:
		_progress.value=int(row.loyalty)
		_summary.text+="\n\n忠誠度 %d / 100"%row.loyalty
		var included: bool=selected in data.party
		_action("移出小隊" if included else "編入小隊","party",str(not included))
		if included and data.lead!=selected:
			_action("指定為合體英靈","leader")
		_action("交談鼓勵","talk","",care_near)
		for gift: String in hero.preferred_gifts:
			_action("贈送 %s（%d）"%[PantheonInventory.display(gift),SaveManager.amount(SaveManager.current.bag,gift)],"care",gift,care_near)
		_action("宴飲（%d）"%SaveManager.amount(SaveManager.current.bag,AncientHeroManager.FEAST),"feast","",care_near)
		if world.terrain.safe(world.player.tile):
			_show_shop(hero.preferred_gifts+[AncientHeroManager.FEAST])
			if not included:
				_action("解除盟約","release")

func _show_shop(goods: Array) -> void:
	for item: String in goods:
		_action("購買 %s · %d 潮紋幣"%[PantheonInventory.display(item),AncientHeroManager.gift_prices[item]],"buy",item)

func _run(command: String, arg: String) -> void:
	var hero: Dictionary=AncientHeroManager.catalog.get(selected,{})
	var result:=""
	match command:
		"demo":
			_preview.demo()
			return
		"deploy": result=AncientHeroManager.deploy(arg=="true")
		"party": result=AncientHeroManager.set_party(selected,arg=="true")
		"leader": result=AncientHeroManager.set_leader(selected)
		"guide":
			if hero.home==world.region.id:
				var point: Vector2=world._encounter_tile(AncientHeroManager.homes[hero.home].find(selected),false)
				if world.ancient_npcs.has(selected):
					point=GameDatabase.point(world.ancient_npcs[selected].entry)
				elif world.ancient_rebels.has(selected):
					point=world.ancient_rebels[selected].tile
				world.navigate(point)
				hide()
				return
			world.travel(str(hero.home))
			result="目的地 · "+str(GameDatabase.map_index[hero.home].name)
		"quest","affinity","redeem":
			if not world.can_negotiate_ancient(selected):
				result="請靠近英靈卷軸或叛將按 E 交涉"
			else:
				result=AncientHeroManager.negotiate(selected,"gift" if command=="affinity" else command,
					AncientHeroManager.PENITENCE if command=="redeem" else arg)
		"talk","care","feast":
			if world.can_care_for(selected):
				result=AncientHeroManager.care(selected,"gift" if command=="care" else command,arg)
			else:
				result="請在安全區，或靠近出戰中的英雄"
		"buy":
			if world.can_negotiate_ancient(selected) or world.terrain.safe(world.player.tile):
				result=PantheonInventory.buy(arg,int(AncientHeroManager.gift_prices[arg]))
			else:
				result="請靠近英靈或在安全區購買"
		"release":
			var confirm:=ConfirmationDialog.new()
			var released:=selected
			confirm.dialog_text="解除與%s的盟約？他會回到原鄉，需重新完成招募。"%hero.name
			add_child(confirm)
			confirm.confirmed.connect(func()->void:
				_feedback.text=AncientHeroManager.release(released)
				confirm.queue_free())
			confirm.canceled.connect(confirm.queue_free)
			confirm.popup_centered()
			return
	_feedback.text=result
	if command in ["quest","affinity"] and AncientHeroManager.row_of(selected).status!=AncientHeroManager.WILD:
		_browse=false
	_refresh()
