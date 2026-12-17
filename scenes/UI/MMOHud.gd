extends CanvasLayer

signal lobby_requested
const AURA := preload("res://scenes/UI/ScreenAuraBorder.tscn")
const ZONE_BANNER_HOLD := 2000
const ZONE_BANNER_FADE := 550
const DECK_MARGIN := Vector2(27,28)

class Radar extends Control:
	var field: PantheonWorld
	func _draw() -> void:
		if not is_instance_valid(field) or not is_instance_valid(field.player):
			return
		var center := size*0.5
		var limit := minf(size.x,size.y)*0.47
		draw_circle(center,limit,Color(0.035,0.09,0.102,0.95),true,-1,true)
		for ring in [0.34,0.67,1.0]:
			draw_arc(center,limit*ring,0,TAU,56,Color("#526f69") if ring==1.0 else Color("#294744"),1.0,true)
		draw_line(center-Vector2(limit,0),center+Vector2(limit,0),Color("#294744"),1.0,true)
		draw_line(center-Vector2(0,limit),center+Vector2(0,limit),Color("#294744"),1.0,true)
		for npc: Dictionary in field.npcs:
			_mark(field.player.tile,GameDatabase.point(npc),center,limit,PantheonTheme.GOLD,3.5)
		for gate: Dictionary in field.portals:
			_mark(field.player.tile,GameDatabase.point(gate),center,limit,Color("#79b7ff"),4)
		for unit in field.wild:
			if is_instance_valid(unit) and unit.alive():
				var rebel:=unit.has_meta("ancient_rebel")
				_mark(field.player.tile,unit.tile,center,limit,Color("#ff3749") if rebel else Color("#e2726f"),
					5.0 if rebel else (2.2 if unit.monster.get("tier")=="NORMAL" else 3.8))
		for unit in field.adventurers:
			if unit.alive() and unit.visible:
				_mark(field.player.tile,unit.tile,center,limit,PantheonTheme.JADE,2.4)
		for ally: PantheonActor in field.party.units.values():
			if is_instance_valid(ally) and ally.alive():
				_mark(field.player.tile,ally.tile,center,limit,Color("#efc785"),3.5)
		draw_circle(center,4.0,Color.WHITE,true,-1,true)
		draw_line(center,center+field.player.aim*10,Color.WHITE,2.0,true)
		draw_string(ThemeDB.fallback_font,center+Vector2(-5,-limit+15),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,12,PantheonTheme.MUTED)
	func _mark(origin: Vector2, at: Vector2, center: Vector2, limit: float, color: Color, dot_size: float) -> void:
		var projected := PantheonTerrain.project(at-origin)
		var offset := Vector2(projected.x,projected.y*1.65)*0.115
		if offset.length()<limit-6.0:
			draw_circle(center+offset,dot_size,color,true,-1,true)

class CooldownKey extends Button:
	var fraction := 0.0
	var seconds := 0.0
	func set_cooldown(left: float, total: float) -> void:
		var display := snappedf(left,0.1)
		var ratio := snappedf(clampf(left/maxf(0.05,total),0.0,1.0),0.0125)
		if display==seconds and ratio==fraction:
			return
		seconds=display
		fraction=ratio
		queue_redraw()
	func _draw() -> void:
		if fraction<=0.001:
			return
		var center := size*0.5
		var points := PackedVector2Array([center])
		for part in range(23):
			points.append(center+Vector2.from_angle(-PI/2.0+TAU*fraction*float(part)/22.0)*minf(size.x,size.y)*0.48)
		draw_colored_polygon(points,Color(0.01,0.04,0.06,0.80))
		var label := "%.1f"%seconds
		var font := get_theme_font("font","Button")
		var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		draw_string(font,center+Vector2(-width/2.0,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color.WHITE)

var world: PantheonWorld
var _root: Control
var _portrait: TextureRect
var _header: Label
var _hp: ProgressBar
var _mp: ProgressBar
var _xp: ProgressBar
var _hp_text: Label
var _mp_text: Label
var _xp_text: Label
var _states: Label
var _zone: Label
var _radar: Radar
var _profile_panel: PanelContainer
var _navigation_panel: PanelContainer
var _fps: Label
var _fps_at := 0
var _note: Label
var _region_banner: Label
var _region_until := 0
var _arrival: Label
var _arrival_line: Label
var _arrival_until := 0
var _revolt: Label
var _revolt_tint: ColorRect
var _revolt_until := 0
var _hero_alerts: Array = []
var _roster: HeroRosterUI
var _target_panel: PanelContainer
var _target_name: Label
var _target_health: ProgressBar
var _target_tags: Label
var _chat: RichTextLabel
var _chat_plate: PanelContainer
var _deck: PanelContainer
var _links: HBoxContainer
var _skill_grid: GridContainer
var _keys: Array[CooldownKey] = []
var _attack: CooldownKey
var _dash: CooldownKey
var _panel: PanelContainer
var _window_title: Label
var _window_list: ItemList
var _window_text: Label
var _window_query: LineEdit
var _window_actions: HBoxContainer
var _preview: AncientHeroPreview
var _motion_preview: ClassMotionPreview
var _skillbar_id := ""
var _rows: Array[Dictionary] = []
var _tab := ""
var _npc: Dictionary = {}
var _section := ""
var _message_for := 0
var _next_draw := 0
var _lines: Array[String] = []
var _window_selected := -1
var _edge: PantheonScreenAura
var _damage: PantheonDamagePopups
var _mobile := false
var _touch: MobileAdventureControls
var _fold: Button
var _fold_panel: PanelContainer
var _touch_indexes: Array[int]=[]

func bind_world(map: PantheonWorld) -> void:
	world=map
	_build()
	world.notice.connect(_notice)
	world.entered_region.connect(_entered)
	world.npc_requested.connect(_show_npc)
	world.chat.connect(_chat_line)
	world.battle.impact.connect(_float_number)
	world.player_aura.connect(_edge.flare)
	world.ancient_arrived.connect(_announce_ancient)
	AncientHeroManager.alert.connect(_receive_hero_alert)
	AncientHeroManager.apply_neglect()
	_hero_alerts.append_array(AncientHeroManager.take_alerts())
	_entered()
	_chat_line("世界","已進入大世界。綠色雷達光點是模擬冒險者。")

func _build() -> void:
	_root=Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_root.theme=PantheonTheme.interface_theme()
	add_child(_root)
	_edge=AURA.instantiate()
	_root.add_child(_edge)
	_damage=PantheonDamagePopups.new()
	_root.add_child(_damage)
	_damage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var profile := PantheonTheme.panel()
	_profile_panel=profile
	_root.add_child(profile)
	PantheonTheme.bind_rect(profile,0,0,0,0,Vector4(27,22,362,164))
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation",10)
	profile.add_child(status)
	_portrait=TextureRect.new()
	_portrait.custom_minimum_size=Vector2(71,90)
	_portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture=PantheonArt.hero_cell(str(world.player.role.id),1,0)
	_portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	status.add_child(_portrait)
	var vitals := VBoxContainer.new()
	vitals.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	vitals.add_theme_constant_override("separation",4)
	status.add_child(vitals)
	_header=PantheonTheme.title("",18)
	vitals.add_child(_header)
	var hp := _meter(vitals,Color("#a84b57"),18)
	_hp=hp[0]
	_hp_text=hp[1]
	var mp := _meter(vitals,Color("#3f81b0"),17)
	_mp=mp[0]
	_mp_text=mp[1]
	var xp := _meter(vitals,Color("#8b8454"),13)
	_xp=xp[0]
	_xp_text=xp[1]
	_states=PantheonTheme.title("",12,PantheonTheme.MUTED)
	_states.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	vitals.add_child(_states)
	var top := PantheonTheme.panel()
	_navigation_panel=top
	_root.add_child(top)
	PantheonTheme.bind_rect(top,1,0,1,0,Vector4(-267,22,-26,276))
	var navigation := VBoxContainer.new()
	top.add_child(navigation)
	_fps=PantheonTheme.title("— FPS",14,PantheonTheme.JADE)
	_fps.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	navigation.add_child(_fps)
	_zone=PantheonTheme.paragraph("",16)
	_zone.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	navigation.add_child(_zone)
	_radar=Radar.new()
	_radar.field=world
	_radar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_radar.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_radar.custom_minimum_size=Vector2(190,175)
	navigation.add_child(_radar)
	_target_panel=PantheonTheme.panel()
	_root.add_child(_target_panel)
	PantheonTheme.bind_rect(_target_panel,0.5,0,0.5,0,Vector4(-196,23,196,107))
	var target := VBoxContainer.new()
	_target_panel.add_child(target)
	_target_name=PantheonTheme.title("",17)
	_target_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_target_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	target.add_child(_target_name)
	_target_health=_meter(target,Color("#a15355"),14)[0]
	_target_tags=PantheonTheme.title("",13,PantheonTheme.MUTED)
	_target_tags.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_target_tags.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	target.add_child(_target_tags)
	_target_panel.hide()
	_note=_banner_label(24)
	_region_banner=_banner_label(32)
	_arrival=_banner_label(54)
	_arrival_line=_banner_label(21)
	_revolt=_banner_label(41)
	_revolt.add_theme_color_override("font_color",Color("#ff818b"))
	_revolt_tint=ColorRect.new()
	_revolt_tint.color=Color(0.46,0.018,0.045,0.21)
	_revolt_tint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_root.add_child(_revolt_tint)
	_revolt_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_revolt_tint.hide()
	_chat_plate=PantheonTheme.panel()
	_root.add_child(_chat_plate)
	PantheonTheme.bind_rect(_chat_plate,0,1,0,1,Vector4(27,-198,430,-28))
	var chat_box := VBoxContainer.new()
	_chat_plate.add_child(chat_box)
	chat_box.add_child(PantheonTheme.title("世界頻道",16))
	_chat=RichTextLabel.new()
	_chat.bbcode_enabled=true
	_chat.fit_content=false
	_chat.scroll_following=true
	_chat.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_chat.add_theme_font_size_override("normal_font_size",14)
	chat_box.add_child(_chat)
	_deck=PantheonTheme.panel()
	_root.add_child(_deck)
	_deck.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	var skills := VBoxContainer.new()
	skills.add_theme_constant_override("separation",5)
	_deck.add_child(skills)
	_links=HBoxContainer.new()
	_links.alignment=BoxContainer.ALIGNMENT_END
	_links.add_theme_constant_override("separation",6)
	skills.add_child(_links)
	for link: Array in [["背包 B","bag"],["技能 K","skills"],["圖鑑 C","codex"],["世界 M","maps"],["交談 E","npc"],["英靈 H","heroes"],["覺醒 F","rage"]]:
		_links.add_child(PantheonTheme.button(link[0],_menu.bind(link[1])))
	_skill_grid=GridContainer.new()
	_skill_grid.columns=8
	_skill_grid.add_theme_constant_override("h_separation",4)
	_skill_grid.add_theme_constant_override("v_separation",4)
	skills.add_child(_skill_grid)
	_attack=_key(_skill_grid,"普攻\nJ",str(world.player.role.basicAttack.name),world.attack)
	for i in range(world.player.role.activeSkills.size()):
		var skill: Dictionary = world.player.role.activeSkills[i]
		var key_name: String = PantheonWorld.KEY_NAMES[i] if i<PantheonWorld.KEY_NAMES.size() else ""
		var label := str(skill.name).get_slice("・",0).left(4)
		var button := _key(_skill_grid,label+"\n"+key_name,str(skill.name)+"\n"+str(skill.get("description","")),world.cast_index.bind(i))
		_keys.append(button)
	_dash=_key(_skill_grid,"衝刺\nSpace","沿目前方向衝刺",world.dash)
	_build_window()
	_roster=HeroRosterUI.new()
	_roster.world=world
	_root.add_child(_roster)
	_build_mobile()
	_root.move_child(_revolt_tint,-1)
	_root.move_child(_revolt,-1)
	_root.resized.connect(_layout_hud)
	_deck.minimum_size_changed.connect(_layout_hud)
	_target_panel.resized.connect(_layout_banners)
	_region_banner.minimum_size_changed.connect(_layout_banners)
	_note.minimum_size_changed.connect(_layout_banners)
	_layout_hud()

func set_mobile(enabled: bool) -> void:
	if _mobile==enabled:
		return
	_mobile=enabled
	if _root!=null:
		_layout_hud()

func _build_mobile() -> void:
	_touch=MobileAdventureControls.new()
	_touch.hide()
	_root.add_child(_touch)
	_touch.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_touch.steering_changed.connect(world.set_touch_axis)
	_touch.action_pressed.connect(_mobile_action)
	_fold=PantheonTheme.button("選單  ▾",_toggle_fold)
	_fold.custom_minimum_size=Vector2(108,45)
	_root.add_child(_fold)
	_fold.hide()
	_fold_panel=PantheonTheme.panel()
	_root.add_child(_fold_panel)
	_fold_panel.hide()
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",5)
	grid.add_theme_constant_override("v_separation",5)
	_fold_panel.add_child(grid)
	for entry: Array in [["背包","bag"],["技能","skills"],["英靈","heroes"],["世界","maps"],
		["圖鑑","codex"],["交談","npc"],["覺醒","rage"]]:
		var button:=PantheonTheme.button(entry[0],_fold_action.bind(entry[1]))
		button.custom_minimum_size=Vector2(108,51)
		grid.add_child(button)
	for panel: Control in [_panel,_roster,_fold_panel]:
		panel.visibility_changed.connect(_update_touch_block)

func _toggle_fold() -> void:
	if _fold_panel.visible:
		_fold_panel.hide()
	else:
		_close()
		_fold_panel.show()

func _fold_action(key: String) -> void:
	_fold_panel.hide()
	_menu(key)

func _update_touch_block() -> void:
	if _touch!=null:
		var blocked:=_mobile and (_panel.visible or _roster.visible or _fold_panel.visible)
		_touch.visible=_mobile and not blocked
		world.set_touch_blocked(blocked)

func _mobile_action(action: int) -> void:
	match action:
		MobileAdventureControls.ATTACK:
			world.attack()
		MobileAdventureControls.DASH:
			world.dash()
		MobileAdventureControls.SUMMON:
			var state:=AncientHeroManager.state()
			if state.party.is_empty():
				_menu("heroes")
			else:
				_notice(AncientHeroManager.deploy(not state.deployed))
		_:
			var slot:=action-MobileAdventureControls.SKILL_FIRST
			if slot>=0 and slot<_touch_indexes.size():
				world.cast_index(_touch_indexes[slot])

func _banner_label(font_size: int) -> Label:
	var label := PantheonTheme.title("",font_size)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_color_override("font_shadow_color",Color("#101b22"))
	label.add_theme_constant_override("shadow_offset_y",2)
	label.hide()
	_root.add_child(label)
	return label

func _layout_hud() -> void:
	var view := _root.size
	if view.x<=0 or view.y<=0:
		return
	var portrait := view.x<view.y
	_deck.visible=not _mobile
	_fold.visible=_mobile
	if not _mobile:
		_fold_panel.hide()
	_update_touch_block()
	if _mobile:
		_layout_mobile(view)
		return
	_profile_panel.scale=Vector2.ONE
	_navigation_panel.scale=Vector2.ONE
	_target_panel.scale=Vector2.ONE
	_chat_plate.scale=Vector2.ONE
	_profile_panel.position=Vector2(27,22)
	_navigation_panel.position=Vector2(view.x-267,22)
	_chat_plate.position.x=27.0
	var compact := portrait or view.x<850.0
	for key: Control in _skill_grid.get_children():
		key.custom_minimum_size.y=70.0 if compact else 52.0
		key.add_theme_font_size_override("font_size",18 if compact else 13)
	for link: Control in _links.get_children():
		link.custom_minimum_size.y=51.0 if compact else 0.0
		link.add_theme_font_size_override("font_size",21 if compact else 17)
		link.size_flags_horizontal=Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL
	var design := _deck.get_combined_minimum_size().max(Vector2(695,224 if compact else 182))
	var desired_scale := 2.15 if portrait else 1.0
	var fit := minf((view.x-2.0*DECK_MARGIN.x)/design.x,(view.y-DECK_MARGIN.y)/design.y)
	_deck.scale=Vector2.ONE*maxf(0.01,minf(desired_scale,fit))
	_deck.size=design
	_deck.position=view-DECK_MARGIN-_deck.size*_deck.scale
	var chat_bottom := view.y-DECK_MARGIN.y
	if _deck.position.x<_chat_plate.position.x+_chat_plate.size.x+12.0:
		chat_bottom=_deck.position.y-12.0
	_chat_plate.position.y=chat_bottom-_chat_plate.size.y
	var panel_fit := minf((view.x-2.0*DECK_MARGIN.x)/_panel.size.x,(view.y-2.0*DECK_MARGIN.y)/_panel.size.y)
	_panel.scale=Vector2.ONE*maxf(0.01,minf(1.65 if portrait else 1.0,panel_fit))
	_panel.pivot_offset=_panel.size*0.5
	if _roster!=null:
		_roster.layout(view)
	_region_banner.add_theme_font_size_override("font_size",44 if portrait else 32)
	_layout_banners()

func _layout_mobile(view: Vector2) -> void:
	var inset:=MobileAdventureControls.safe_padding(get_window(),view)
	var left:=inset.x+12.0
	var top:=inset.y+12.0
	var edge:=view.x-inset.z-12.0
	var bottom:=view.y-inset.w
	var wide:=view.x>view.y
	var touch_scale:=1.62 if wide else 1.0
	_touch.position=Vector2(inset.x,inset.y)
	_touch.scale=Vector2.ONE*touch_scale
	_touch.size=(view-Vector2(inset.x+inset.z,inset.y+inset.w))/touch_scale
	_profile_panel.scale=Vector2.ONE*(1.38 if wide else 0.70)
	_profile_panel.position=Vector2(left,top)
	var radar_scale:=0.84 if wide else 0.60
	_navigation_panel.scale=Vector2.ONE*radar_scale
	_navigation_panel.position=Vector2(edge-_navigation_panel.size.x*radar_scale,top)
	var menu_scale:=1.9 if wide else 1.0
	_fold.scale=Vector2.ONE*menu_scale
	_fold.position=Vector2(_navigation_panel.position.x-108.0*menu_scale-10.0,top) if wide else +		Vector2(edge-108.0*menu_scale,top+_navigation_panel.size.y*radar_scale+6)
	_fold_panel.scale=Vector2.ONE*(1.5 if wide else 1.0)
	var menu_edge:=_fold.position.x+108.0*menu_scale
	_fold_panel.position=Vector2(menu_edge-_fold_panel.get_combined_minimum_size().x*_fold_panel.scale.x,_fold.position.y+49.0*menu_scale)
	var target_scale:=1.26 if wide else 0.79
	_target_panel.scale=Vector2.ONE*target_scale
	_target_panel.position=Vector2((view.x-_target_panel.size.x*target_scale)*0.5,top+(8.0 if wide else 112.0))
	var chat_scale:=1.17 if wide else 0.69
	_chat_plate.scale=Vector2.ONE*chat_scale
	_chat_plate.position=Vector2(left,bottom-153.0*touch_scale-_chat_plate.size.y*chat_scale)
	var fit:=minf((edge-left)/_panel.size.x,(bottom-top)/_panel.size.y)
	_panel.scale=Vector2.ONE*minf(1.0,fit)
	_panel.pivot_offset=_panel.size*0.5
	_roster.layout(view-Vector2(inset.x+inset.z,inset.y+inset.w))
	_region_banner.add_theme_font_size_override("font_size",25)
	_layout_banners()

func _layout_banners() -> void:
	var view := _root.size
	var width := maxf(1.0,minf(1240.0,view.x-42.0))
	var region_size := Vector2(width,maxf(60.0,_region_banner.get_combined_minimum_size().y))
	var note_height := maxf(42.0,_note.get_combined_minimum_size().y)
	var y := maxf(view.y*0.22,_target_panel.position.y+_target_panel.size.y*_target_panel.scale.y+8.0+region_size.y*0.5)
	_region_banner.size=region_size
	_region_banner.position=Vector2((view.x-width)*0.5,y-region_size.y*0.5)
	_note.size=Vector2(width,note_height)
	_note.position=Vector2(_region_banner.position.x,y+region_size.y*0.5+5.0 if _region_banner.visible else y-note_height*0.5)
	_arrival.size=Vector2(width,88)
	_arrival.position=Vector2((view.x-width)*0.5,view.y*0.30)
	_arrival_line.size=Vector2(width,32)
	_arrival_line.position=_arrival.position+Vector2(0,81)
	_revolt.size=Vector2(width,86)
	_revolt.position=Vector2((view.x-width)*0.5,view.y*0.26)

func _key(grid: GridContainer, label: String, detail: String, action: Callable) -> CooldownKey:
	var button := CooldownKey.new()
	button.text=label
	button.tooltip_text=detail
	button.custom_minimum_size=Vector2(77,52)
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size",13)
	button.pressed.connect(action)
	grid.add_child(button)
	return button

func _meter(box: VBoxContainer, color: Color, height: int) -> Array:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y=height
	bar.show_percentage=false
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",PantheonTheme.plate(Color("#15242b"),Color("#455153"),4,0))
	bar.add_theme_stylebox_override("fill",PantheonTheme.plate(color,color.lightened(0.16),4,0))
	box.add_child(bar)
	var text := PantheonTheme.title("",12,PantheonTheme.CREAM)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(text)
	return [bar,text]

func _build_window() -> void:
	_panel=PantheonTheme.panel()
	_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)
	PantheonTheme.bind_rect(_panel,0.5,0.5,0.5,0.5,Vector4(-412,-303,412,303))
	var outline := VBoxContainer.new()
	outline.add_theme_constant_override("separation",8)
	_panel.add_child(outline)
	var headline := HBoxContainer.new()
	outline.add_child(headline)
	_window_title=PantheonTheme.title("",24)
	_window_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	headline.add_child(_window_title)
	headline.add_child(PantheonTheme.button("關閉 Esc",_close))
	_window_query=LineEdit.new()
	_window_query.placeholder_text="搜尋名稱或 ID"
	_window_query.text_changed.connect(func(_text: String) -> void: _refresh_window())
	outline.add_child(_window_query)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",14)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	outline.add_child(body)
	_window_list=ItemList.new()
	_window_list.custom_minimum_size.x=353
	_window_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_window_list.item_selected.connect(_select_row)
	body.add_child(_window_list)
	var details := VBoxContainer.new()
	details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(details)
	_preview=AncientHeroPreview.new()
	details.add_child(_preview)
	_preview.hide()
	_motion_preview=ClassMotionPreview.new()
	_motion_preview.custom_minimum_size.y=295
	_motion_preview.clip_contents=true
	details.add_child(_motion_preview)
	_motion_preview.hide()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	details.add_child(scroll)
	_window_text=PantheonTheme.paragraph("",16)
	_window_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(_window_text)
	_window_actions=HBoxContainer.new()
	_window_actions.add_theme_constant_override("separation",6)
	outline.add_child(_window_actions)
	_panel.hide()

func _process(_delta: float) -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.player) or _root==null:
		return
	var now := Time.get_ticks_msec()
	_update_banners(now)
	if now>=_fps_at:
		_fps_at=now+250
		_fps.text="%d FPS"%Engine.get_frames_per_second()
	if now<_next_draw:
		return
	_next_draw=now+85
	var actor := world.player
	var sheet := SaveManager.current
	_header.text="%s · Lv.%s %s"%[sheet.name,sheet.level,GameDatabase.role_label(actor.role)]
	_hp.max_value=actor.max_health()
	_hp.value=actor.hp
	_hp_text.text="%s / %s"%( [roundi(actor.hp),roundi(actor.max_health())] )
	_mp.max_value=actor.max_mana()
	_mp.value=actor.mp
	_mp_text.text="%s / %s"%[roundi(actor.mp),roundi(actor.max_mana())]
	var xp: Dictionary = GameDatabase.experience(int(sheet.level))
	_xp.max_value=maxf(1,PantheonRules.value(xp,"nextAtDefaultCap",1))
	_xp.value=int(sheet.xp)-int(xp.cumulative)
	_xp_text.text="XP %s%%"%roundi(_xp.value/_xp.max_value*100)
	var icons := PackedStringArray()
	for type in actor.conditions:
		var stack: Array = actor.conditions[type]
		if stack.is_empty():
			continue
		var row: Dictionary = stack.back()
		var meta: Dictionary = GameDatabase.conditions.get(type,{})
		icons.append("%s %.1f"%[meta.get("name",meta.get("label",type)),maxf(0,PantheonRules.value(row,"until",now)-now)/1000.0])
	for type in actor.boons:
		if actor.boon(type)!=0:
			icons.append({"guard":"護體","ward":"守護","haste":"迅捷","damage":"增傷","evade":"閃避"}.get(type,type))
	if actor.form!="":
		var form_name := str(actor.form_profile.name) if actor.form=="ancient" else "反噬" if actor.form=="backlash" else "覺醒"
		icons.insert(0,"%s %.1fs"%[form_name,maxf(0,actor.form_until-now)/1000.0])
	elif actor.rage>0:
		icons.insert(0,"怒氣 %s"%roundi(actor.rage))
	_states.text="　".join(icons) if not icons.is_empty() else ("安全區" if world.terrain.safe(actor.tile) else "戰鬥區")
	_radar.queue_redraw()
	_target_panel.visible=is_instance_valid(world.selected) and world.selected.alive()
	if _target_panel.visible:
		var target: PantheonActor = world.selected
		_target_name.text="%s · Lv.%s　%s"%[target.display_name,target.stats.level,target.title]
		_target_health.max_value=target.max_health()
		_target_health.value=target.hp
		var race: String = {"spirit":"妖靈","undead":"不死","beast":"野獸","construct":"機關","insect":"蟲豸",
			"demon":"惡魔","humanoid":"人形","dragon":"龍族"}.get(target.monster.get("race",""),"")
		var damage: String = {"physical":"物理系","magical":"法術系","hybrid":"雙修"}.get(target.monster.get("damageType",""),"")
		var tags := PackedStringArray([race,str(target.monster.get("element","")),damage])
		for condition in target.conditions:
			var entry: Dictionary = GameDatabase.conditions.get(condition,{})
			tags.append(str(entry.get("name",condition)))
		_target_tags.text=" · ".join(tags)
	_attack.set_cooldown(maxf(0,actor.attack_ready-now)/1000.0,PantheonRules.value(actor.stats,"cooldown",450)/1000.0)
	_dash.set_cooldown(world.dash_left()*1.4,1.4)
	var ancient := actor.form=="ancient"
	var skillbar_id := str(actor.form_profile.id) if ancient else str(actor.role.id)
	var refresh_keys := skillbar_id!=_skillbar_id
	if refresh_keys:
		_skillbar_id=skillbar_id
		_portrait.texture=AncientHeroRegistry.portrait(actor.form_profile) if ancient else PantheonArt.hero_cell(str(actor.role.id),1,0)
		_attack.tooltip_text=str(actor.form_profile.visual.weaponName)+"・神兵四連" if ancient else str(actor.role.basicAttack.name)
	var skills := world.current_skillbar()
	if _mobile:
		_sync_mobile_actions(skills,actor,sheet,ancient,now)
	for i in range(_keys.size()):
		if refresh_keys:
			_keys[i].visible=i<skills.size()
		if i>=skills.size():
			continue
		var skill: Dictionary = skills[i]
		if refresh_keys:
			var short := str(skill.name).get_slice("・",0) if not ancient or i==0 else str(skill.name).get_slice("・",1)
			_keys[i].text=short.left(4)+"\n"+PantheonWorld.KEY_NAMES[i]
			_keys[i].tooltip_text=str(skill.name)+"\n"+str(skill.get("description",""))
		var rank := 1 if ancient else int(sheet.skills.get(skill.id,0))
		_keys[i].modulate=Color.WHITE if rank>0 else Color("#82918e")
		_keys[i].set_cooldown(maxf(0,int(actor.cooldowns.get(skill.id,0))-now)/1000.0,PantheonRules.value(skill,"cooldown",8000)/1000.0)

func _sync_mobile_actions(skills: Array, actor: PantheonActor, sheet: Dictionary, ancient: bool, now: int) -> void:
	_touch_indexes.clear()
	for learned: bool in [true,false]:
		for index in range(skills.size()):
			if _touch_indexes.size()==4:
				break
			if (ancient or int(sheet.skills.get(skills[index].id,0))>0)==learned:
				_touch_indexes.append(index)
	var interval:=maxf(1.0,PantheonRules.value(actor.stats,"cooldown",450))
	_touch.slot(MobileAdventureControls.ATTACK,"普攻",true,clampf((actor.attack_ready-now)/interval,0.0,1.0))
	_touch.slot(MobileAdventureControls.DASH,"閃避",true,world.dash_left())
	_touch.summons(AncientHeroManager.state().deployed)
	for slot in range(4):
		if slot>=_touch_indexes.size():
			_touch.slot(MobileAdventureControls.SKILL_FIRST+slot,"技能",false,0.0)
			continue
		var skill: Dictionary=skills[_touch_indexes[slot]]
		var known:=ancient or int(sheet.skills.get(skill.id,0))>0
		var remaining:=clampf((int(actor.cooldowns.get(skill.id,0))-now)/maxf(1.0,PantheonRules.value(skill,"cooldown",8000)),0.0,1.0)
		_touch.slot(MobileAdventureControls.SKILL_FIRST+slot,str(skill.name).get_slice("・",0).left(4),known,remaining)

func _entered() -> void:
	_edge.reset()
	_damage.clear()
	_zone.text=str(world.region.name)
	_region_banner.text=_zone.text
	_region_banner.modulate.a=1.0
	_region_banner.show()
	_region_until=Time.get_ticks_msec()+ZONE_BANNER_HOLD+ZONE_BANNER_FADE
	_layout_banners()
	_message_for=0
	_note.hide()
	_arrival_until=0
	_arrival.hide()
	_arrival_line.hide()
	_close()
	var obstruction:=world.rebellion_notice()
	if not obstruction.is_empty():
		_notice(obstruction)

func _update_banners(now: int) -> void:
	if _revolt.visible and now>=_revolt_until:
		_revolt.hide()
		_revolt_tint.hide()
	if not _revolt.visible and not _hero_alerts.is_empty():
		var pending: Dictionary=_hero_alerts.pop_front()
		var hero: Dictionary=AncientHeroManager.catalog[pending.id]
		if pending.kind=="warning":
			_notice("忠誠動搖 · %s的忠誠度已低於 30"%hero.name)
		else:
			_revolt.text="【%s】因心生不滿已叛逃陣營！"%hero.name
			_revolt.show()
			_revolt_tint.show()
			_revolt_until=now+4300
	_note.visible=now<_message_for
	if _arrival.visible:
		var time_left := _arrival_until-now
		var alpha := smoothstep(0.0,1.0,time_left/540.0)
		_arrival.modulate.a=alpha
		_arrival_line.modulate.a=alpha
		if time_left<=0:
			_arrival.hide()
			_arrival_line.hide()
	if _region_banner.visible:
		var left := _region_until-now
		_region_banner.modulate.a=smoothstep(0.0,1.0,float(left)/ZONE_BANNER_FADE)
		if left<=0:
			_region_banner.hide()
			_layout_banners()

func _announce_ancient(hero: Dictionary) -> void:
	var tint := Color(str(hero.visual.aura))
	var phrase := "英靈重歸" if hero.get("restored",false) else "英靈宣誓" if hero.get("oath",false) else "英靈降臨"
	_arrival.text=phrase+"　"+str(hero.name)
	_arrival_line.text=str(hero.visual.line)
	_arrival.add_theme_color_override("font_color",tint.lightened(0.30))
	_arrival_line.add_theme_color_override("font_color",tint.lightened(0.52))
	_arrival_until=Time.get_ticks_msec()+2600
	_arrival.modulate.a=1.0
	_arrival_line.modulate.a=1.0
	_arrival.show()
	_arrival_line.show()
	_layout_banners()

func _receive_hero_alert(_hero: Dictionary, _kind: String) -> void:
	if _roster!=null:
		_hero_alerts.append_array(AncientHeroManager.take_alerts())

func _notice(line: String) -> void:
	if _note!=null:
		_note.text=line
		_note.show()
		_message_for=Time.get_ticks_msec()+2700

func _chat_line(speaker: String, line: String) -> void:
	_lines.append("[color=#d6ba83]%s[/color]　%s"%[speaker,line])
	if _lines.size()>18:
		_lines.pop_front()
	_chat.text="\n".join(_lines)

func _float_number(actor: PantheonActor, amount: float, critical: bool) -> void:
	_damage.push(actor,amount,critical)

func _menu(key: String) -> void:
	if key=="heroes":
		if _roster.visible:
			_roster.hide()
		else:
			_close()
			_roster.open()
		return
	if key=="npc":
		world.interact()
		return
	if key=="rage":
		world.activate_awakening()
		return
	if _panel.visible and (_tab==key or (key=="codex" and _tab=="ancient")):
		_close()
		return
	_section=""
	_open(key)

func _open(key: String) -> void:
	_roster.hide()
	_tab=key
	_window_query.clear()
	_panel.show()
	_refresh_window()

func _close() -> void:
	if _panel!=null:
		_panel.hide()
	_tab=""
	if _preview!=null:
		_preview.hide()
		_motion_preview.hide()
	if _roster!=null:
		_roster.hide()
	_npc={}

func _show_npc(npc: Dictionary) -> void:
	if npc.has("ancient_id"):
		_close()
		_roster.open(str(npc.ancient_id),true)
		return
	_npc=npc
	_section=""
	_open("npc")

func _entry(label: String, detail: String, id := "", action := "", fee := 0) -> void:
	var query := _window_query.text.strip_edges().to_lower()
	if query.is_empty() or label.to_lower().contains(query) or id.to_lower().contains(query):
		_rows.append({"label":label,"detail":detail,"id":id,"action":action,"fee":fee})

func _refresh_window() -> void:
	if _tab=="":
		return
	var previous := str(_rows[_window_selected].id) if _tab=="ancient" and _window_selected>=0 and _window_selected<_rows.size() else ""
	_rows.clear()
	_preview.hide()
	_motion_preview.hide()
	var sheet := SaveManager.current
	var role: Dictionary = world.player.role
	match _tab:
		"bag":
			_window_title.text="背包與裝備 · %s 潮紋幣"%int(sheet.coins)
			for slot in GameDatabase.data.items_and_progression.equipmentSlots:
				var id := str(sheet.equipment.get(slot,""))
				_entry("%s · %s"%[GameDatabase.data.items_and_progression.equipmentSlots[slot],PantheonInventory.display(id) if id!="" else "空"], _item_detail(id))
			var ids: Array = sheet.bag.keys()
			ids.sort()
			for id: String in ids:
				var count: int = sheet.bag[id]
				_entry("%s　×%s"%[PantheonInventory.display(id),count],_item_detail(id),id,"equip" if GameDatabase.equipment.has(id) else "item")
		"skills":
			_window_title.text="技能與屬性 · %s"%GameDatabase.role_label(role)
			for skill: Dictionary in role.activeSkills+role.passiveSkills:
				_add_skill(skill,"learn")
			var used := 0
			for amount in sheet.points.values():
				used+=int(amount)
			var points_per_level := int(PantheonRules.number(GameDatabase.constant_from("map-hero-progression.js","pointsPerLevel"),3))
			var available := maxi(0,(int(sheet.level)-1)*points_per_level-used)
			for i in range(6):
				var id: String = SaveManager.STAT_KEYS[i]
				_entry("屬性 · "+["力量","體質","敏捷","靈巧","智力","精神"][i],"%s　可用點數 %s"%[roundi(PantheonRules.value(world.player.stats.attributes,id)),available],id,"stat",available)
		"codex":
			_window_title.text="怪物圖鑑 · %s 種"%GameDatabase.creatures.size()
			for unit: Dictionary in GameDatabase.creatures.values():
				var raw: Dictionary = GameDatabase.map_index.get(unit.regionId,{})
				var name := str(raw.get("name",""))
				if _window_query.text.is_empty() and unit.regionId!=world.region.id:
					continue
				if not _window_query.text.is_empty() and not (str(unit.name).contains(_window_query.text) or str(unit.id).contains(_window_query.text)):
					continue
				var description := "%s\n%s · %s · %s\nAI：%s\n招式：%s"%[name,unit.tier,unit.race,unit.element,
					unit.get("archetype",""),"、".join(PackedStringArray(unit.skills.map(func(skill: Dictionary)->String:return str(skill.name))))]
				var stats: Array = unit.get("attributesBySpawnLevel",unit.get("stages",[]))
				if not stats.is_empty():
					description+="\n生命 %s　物防 %s　魔防 %s"%[roundi(stats[0].attributes.hp),roundi(stats[0].attributes.armor),roundi(stats[0].attributes.magicArmor)]
				_entry(str(unit.name),description,str(unit.id))
		"ancient":
			_window_title.text="古代英雄 · %d 位"%AncientHeroRegistry.profiles.size()
			var active := str(world.equipped_ancient().get("id",""))
			for hero: Dictionary in AncientHeroRegistry.profiles.values():
				var grade: String = {"heroic":"英傑","legendary":"傳說","mythic":"神話"}[hero.visual.grade]
				var detail := "%s · %s · %s\n神兵　%s\n招牌技　%s · %s\n倍率 ×%.2f　光環 %d%%　射程 %s 格\n\n職業搭配\n"%[
					hero.civilization,hero.position,grade,hero.visual.weaponName,hero.skill,AncientHeroRegistry.title_of(hero.effect),
					hero.power,roundi(float(hero.aura)*100.0),hero.range]
				for job: Dictionary in GameDatabase.roles.values():
					detail+="%s%s　%s\n"%["› " if job.id==role.id else "",GameDatabase.role_label(job),AncientHeroRegistry.synergy(hero,job)]
				_entry(("%s  "%("◆" if hero.id==active else "◇"))+str(hero.name)+" · "+str(hero.civilization),detail,str(hero.id),"ancient_roster")
		"motion":
			_window_title.text="動作預覽 · %s"%GameDatabase.role_label(role)
			_motion_preview.set_motion_role(str(role.id),world.player.combat_tint)
			_motion_preview.show()
			for definition: Array in ClassMotionPreview.MODES:
				_entry(str(definition[0]),str(role.weapon),str(definition[1]))
		"maps":
			_window_title.text="世界地圖 · %s 個區域"%GameDatabase.map_index.size()
			var quest := world.campaign()
			if not quest.is_empty():
				var blockade:=world.rebellion_notice(str(quest.zone))
				_entry("遠征 · "+str(quest.title),str(quest.story)+"\n\n"+str(quest.steps[0].label)+"\n"+blockade,str(quest.zone),"travel")
			for zone: String in AncientHeroManager.homes:
				var blockade:=world.rebellion_notice(zone)
				if not blockade.is_empty():
					_entry(str(GameDatabase.map_index[zone].name)+" · 任務受阻",blockade,zone,"travel")
			for raw: Dictionary in GameDatabase.map_index.values():
				var visited: bool = raw.id in sheet.visited
				_entry(("◇ " if visited else "· ")+str(raw.name),"%s　%s\n%s"%[raw.get("area","航路中繼站"),raw.zone,"已造訪 · 可於安全區直達" if visited else "從相連的區域或主城陸橋前往"],str(raw.id),"travel")
		"npc":
			_fill_npc()
	_window_list.clear()
	for row in _rows:
		_window_list.add_item(str(row.label))
	_window_selected=-1
	var initial := str(_npc.get("dialogue",_npc.get("reply",""))) if _tab=="npc" else ""
	_window_text.text=initial if not initial.is_empty() else ("選擇條目查看詳細資料。" if not _rows.is_empty() else "目前沒有相符資料。")
	_buttons()
	if _tab=="ancient" and not _rows.is_empty():
		var index := 0
		for row_index in range(_rows.size()):
			if _rows[row_index].id==previous:
				index=row_index
				break
		_window_list.select(index)
		_window_list.ensure_current_is_visible()
		_select_row(index)
	elif _tab=="motion" and not _rows.is_empty():
		_window_list.select(0)
		_select_row(0)

func _item_detail(id: String) -> String:
	if id=="":
		return "尚未裝備"
	var item: Dictionary = GameDatabase.equipment.get(id,GameDatabase.items.get(id,{}))
	var detail := str(item.get("description",""))
	var bonus: Dictionary = item.get("base",{})
	for key in bonus:
		var labels: Dictionary = GameDatabase.data.items_and_progression.affixes.labels
		detail+="\n%s +%s"%[labels.get(key,key),bonus[key]]
	var enhancement := int(SaveManager.current.enhance.get(id,0))
	if enhancement>0:
		detail+="\n強化 +%s"%enhancement
	return detail

func _add_skill(skill: Dictionary, action: String) -> void:
	var rank := int(SaveManager.current.skills.get(skill.id,0))
	var detail := str(skill.get("description",""))
	var effective := PantheonRules.skill_at(skill,maxi(1,rank))
	if skill.category!="passive":
		detail+="\n\n消耗 %s MP　冷卻 %.1f 秒　射程 %s"%[PantheonRules.value(effective,"mp"),PantheonRules.value(effective,"cooldown")/1000.0,PantheonRules.value(effective,"range")]
	elif rank<int(skill.rankCap):
		var cost := PantheonRules.training_cost(skill,rank)
		var names := PackedStringArray()
		for id in cost:
			names.append("%s ×%s"%[PantheonInventory.display(id),cost[id]])
		detail+="\n\n下階素材 "+ "、".join(names)
	_entry("%s　Lv.%s/%s"%[skill.name,rank,int(skill.rankCap)],detail,str(skill.id),action)

func _fill_npc() -> void:
	var sheet := SaveManager.current
	_window_title.text="%s · %s 潮紋幣"%[_npc.get("name","服務"),int(sheet.coins)]
	var npc_id := str(_npc.get("id",""))
	var role_offers: Dictionary = _npc.get("shopOffersByRole",{})
	if not role_offers.is_empty():
		if _section=="equipment":
			for item: Dictionary in GameDatabase.equipment.values():
				var id := str(item.id)
				if PantheonRules.value(item,"setTier",1)>1 or not PantheonInventory.wearable(id):
					continue
				var level := int(PantheonRules.value(item,"requiredLevel",1))
				var fee := 14+level*2
				_entry("%s　%s 幣"%[item.name,fee],_item_detail(id),id,"buy",fee)
		else:
			for offer: Dictionary in role_offers.get(sheet.role,[]):
				var id := str(offer.itemId)
				var fee := int(offer.unitPrice)
				_entry("%s　%s 幣"%[PantheonInventory.display(id),fee],_item_detail(id),id,"buy",fee)
	if npc_id=="warehouse":
		for id: String in sheet.bag.keys():
			_entry("存入 · %s ×%s"%[PantheonInventory.display(id),sheet.bag[id]],_item_detail(id),id,"deposit")
		for id: String in SaveManager.warehouse.keys():
			_entry("領出 · %s ×%s"%[PantheonInventory.display(id),SaveManager.warehouse[id]],_item_detail(id),id,"withdraw")
	elif npc_id=="smith" or npc_id.contains("smith"):
		if _section=="forge":
			for recipe: Dictionary in GameDatabase.recipes.values():
				var id := str(recipe.itemId)
				var item: Dictionary = GameDatabase.equipment[id]
				if GameDatabase.is_value(item.get("role")) and item.role!=sheet.role:
					continue
				var materials := PackedStringArray()
				for material: Dictionary in recipe.materials:
					materials.append("%s ×%s"%[PantheonInventory.display(str(material.id)),int(material.count)])
				_entry("T%s · %s"%[int(recipe.tier),item.name],_item_detail(id)+"\n\n需要 Lv.%s　%s 潮紋幣\n%s"%[int(recipe.requiredLevel),int(recipe.fee),"、".join(materials)],id,"forge")
		else:
			for id: String in sheet.bag:
				if GameDatabase.equipment.has(id):
					var q := PantheonRules.enchant_quote(id,int(sheet.enhance.get(id,0)),int(sheet.level))
					var detail := "" if q.is_empty() else "\n\n成功率 %s%%　費用 %s 潮紋幣\n消耗 %s"%[roundi(float(q.chance)*100),q.fee,PantheonInventory.display(str(q.scroll))]
					_entry("強化 · "+PantheonInventory.display(id),_item_detail(id)+detail,id,"enhance")
	elif npc_id=="researcher" or npc_id.contains("research"):
		for skill: Dictionary in world.player.role.passiveSkills:
			_add_skill(skill,"research")
	elif npc_id in ["quest_board","guild"]:
		var quest := world.campaign()
		if not quest.is_empty():
			_entry(str(quest.title),str(quest.story)+"\n\n"+str(quest.steps[0].label),str(quest.zone),"travel")
		_entry("古文明無盡試煉塔","已通關 %s / 100 層。進入後可按 E 返回原地。"%int(sheet.get("trialFloor",0)),"trial-tower","trial")
	elif npc_id=="route_keeper" or npc_id.begins_with("transport"):
		for gate: Dictionary in world.portals:
			_entry(str(gate.label),"在此導航至實際陸橋或邊境入口。",str(gate.to),"guide")

func _select_row(index: int) -> void:
	_window_selected=index
	if index>=0 and index<_rows.size():
		_window_text.text=str(_rows[index].detail)
		if _tab=="ancient":
			_preview.select(AncientHeroRegistry.get_hero(str(_rows[index].id)))
			_preview.show()
		elif _tab=="motion":
			_motion_preview.play_motion(str(_rows[index].id))
	_buttons()

func _buttons() -> void:
	for child in _window_actions.get_children():
		_window_actions.remove_child(child)
		child.queue_free()
	if _tab=="codex":
		_window_actions.add_child(PantheonTheme.button("古代英雄與編隊",_open.bind("ancient")))
	elif _tab=="ancient":
		_window_actions.add_child(PantheonTheme.button("怪物圖鑑",_open.bind("codex")))
		if _window_selected>=0:
			_window_actions.add_child(PantheonTheme.button("待機",_preview.idle))
			_window_actions.add_child(PantheonTheme.button("試看降臨",_preview.demo))
	if _tab=="npc":
		var npc_id := str(_npc.get("id",""))
		if not _npc.get("shopOffersByRole",{}).is_empty():
			_window_actions.add_child(PantheonTheme.button("補給",_switch_service.bind("supplies")))
			_window_actions.add_child(PantheonTheme.button("裝備",_switch_service.bind("equipment")))
		if npc_id.contains("smith"):
			_window_actions.add_child(PantheonTheme.button("強化",_switch_service.bind("enhance")))
			_window_actions.add_child(PantheonTheme.button("鍛造",_switch_service.bind("forge")))
	if _tab=="bag":
		_window_actions.add_child(PantheonTheme.button("回角色大廳",func()->void:lobby_requested.emit()))
	if _tab in ["bag","skills"]:
		_window_actions.add_child(PantheonTheme.button("動作預覽",_open.bind("motion")))
	elif _tab=="motion":
		_window_actions.add_child(PantheonTheme.button("技能與屬性",_open.bind("skills")))
	if _window_selected<0 or _window_selected>=_rows.size():
		return
	var row := _rows[_window_selected]
	var labels := {"buy":"購買","equip":"裝備","item":"使用","forge":"鍛造","enhance":"強化","deposit":"存入",
		"withdraw":"領取","learn":"研習","research":"研究","travel":"傳送","stat":"分配一點","guide":"導航","trial":"進入試煉",
		"ancient_roster":"查看陣營資料"}
	if labels.has(row.action):
		_window_actions.add_child(PantheonTheme.button(labels[row.action],_perform.bind(row)))

func _switch_service(mode: String) -> void:
	_section=mode
	_refresh_window()

func _perform(row: Dictionary) -> void:
	if _tab=="npc" and not world.at_service(_npc):
		_notice("請靠近 NPC 使用服務")
		return
	var id: String = row.id
	var result := ""
	match row.action:
		"buy": result=PantheonInventory.buy(id,int(row.fee))
		"equip": result=PantheonInventory.equip(id,world.player)
		"item": result=PantheonInventory.use_item(id,world)
		"forge": result=PantheonInventory.forge(id,world.player)
		"enhance": result=PantheonInventory.enhance(id,world.player)
		"deposit","withdraw":
			result="倉庫已更新" if SaveManager.move_item(id,row.action=="deposit") else "該物品目前無法移動"
		"learn","research": result=PantheonInventory.learn(id,world.player,row.action=="research")
		"stat":
			if int(row.fee)>0:
				SaveManager.current.points[id]=int(SaveManager.current.points.get(id,0))+1
				world.player.refresh_profile()
				SaveManager.mark()
				result="屬性點已分配"
		"travel": world.travel(id)
		"trial": world.trial()
		"ancient_roster":
			_close()
			_roster.open(id)
			return
		"guide":
			for gate: Dictionary in world.portals:
				if gate.to==id:
					world.navigate(GameDatabase.point(gate))
					_close()
					return
	if result!="":
		_notice(result)
	if _tab!="":
		_refresh_window()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_instance_valid(world) or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_B: _menu("bag")
		KEY_K: _menu("skills")
		KEY_C: _menu("codex")
		KEY_M: _menu("maps")
		KEY_H: _menu("heroes")
		KEY_ESCAPE:
			if _panel.visible or _roster.visible:
				_close()
			else:
				_menu("bag")
		_: return
	get_viewport().set_input_as_handled()

