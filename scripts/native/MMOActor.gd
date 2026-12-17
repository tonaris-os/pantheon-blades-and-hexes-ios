class_name PantheonActor
extends Node2D

const FLASH := preload("res://assets/pantheon-native/HitFlash.gdshader")
var actor_id := ""
var display_name := ""
var title := ""
var team := "wild"
var role: Dictionary = {}
var character: Dictionary = {}
var monster: Dictionary = {}
var stats: Dictionary = {}
var tile := Vector2.ZERO
var home := Vector2.ZERO
var aim := Vector2.RIGHT
var hp := 1.0
var mp := 0.0
var shield := 0.0
var shield_until := 0
var conditions: Dictionary = {}
var boons: Dictionary = {}
var cooldowns: Dictionary = {}
var attack_ready := 0
var busy_until := 0
var windup_until := 0
var last_strike := -10000
var combo := -1
var spectacle_combo := 0
var summon_ready := 0
var strain := 0.0
var rage := 0.0
var form_until := 0
var form := ""
var form_profile: Dictionary = {}
var guardian := 0
var path: Array[Vector2i] = []
var path_until := 0
var action := "idle"
var moving_time := 0.0
var last_step := 0
var target: PantheonActor
var last_source: PantheonActor
var boss_phase := 1
var threat: Dictionary = {}
var taunt_source: PantheonActor
var taunt_until := 0
var poise := 0.0
var lifetime := 0
var owner_actor: PantheonActor
var combat_tint := Color("#f3d692")
var costume := Color.WHITE
var _draw_body: Sprite2D
var _material: ShaderMaterial
var _flash_start := -1000
var _render_direction := -1
var _render_frame := -1
var _render_form := ""
var _pose_at := 0
var pose_stop_until := 0
var _paint_at := 0
var _nameplate_detail := false
var _show_secondary := true
var _plate: Node2D
var _main_label: Label
var _title_label: Label
var _health_bg: ColorRect
var _health_fill: ColorRect
var _windup_fill: ColorRect
var _last_flash := -1.0
var _frame_art := AtlasTexture.new()
var move_goal := Vector2.ZERO
var move_speed := 0.0
var move_via_path := false
var steering := Vector2.ZERO
var ai_awake := true
var ai_slot := 0
var ancient_art: HeroCharacterRenderer
var ancient_stance := CharacterCombatStance.new()
var motion_rig: CharacterMotionRig
var world_light := Color.WHITE

func set_world_light(tone: Color) -> void:
	world_light=tone.lerp(Color.WHITE,0.37)
	if is_instance_valid(motion_rig):
		motion_rig.configure(str(role.id),combat_tint,costume*world_light)
	if is_instance_valid(ancient_art):
		ancient_art.modulate=world_light

func set_ancient_appearance(hero: Dictionary) -> void:
	if hero.is_empty():
		if is_instance_valid(ancient_art):
			ancient_art.present({})
		_render_frame=-1
		return
	if not is_instance_valid(ancient_art):
		ancient_art=HeroCharacterRenderer.new()
		add_child(ancient_art)
		move_child(ancient_art,_draw_body.get_index()+1)
	ancient_art.present(hero)
	ancient_art.modulate=world_light
	_draw_body.hide()

func _ready() -> void:
	_draw_body = Sprite2D.new()
	_draw_body.centered = false
	_draw_body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_material = ShaderMaterial.new()
	_material.shader = FLASH
	add_child(_draw_body)
	_frame_art.filter_clip=true

func prepare_hero(id: String, data: Dictionary, faction: String) -> void:
	_render_frame=-1
	actor_id = id
	character = data
	role = GameDatabase.roles[data.role]
	stats = PantheonRules.profile(role,data)
	hp = stats.maxHp
	mp = stats.maxMp
	display_name = str(data.name)
	team = faction
	combat_tint = Color(role.roleDefinition.color)
	summon_ready = Time.get_ticks_msec()+5000
	if is_inside_tree():
		_ensure_motion()

func _ensure_motion() -> void:
	if role.is_empty() or team=="companion":
		return
	if not is_instance_valid(motion_rig):
		motion_rig=CharacterMotionRig.new()
		motion_rig.detailed=team=="player"
		add_child(motion_rig)
		move_child(motion_rig,_draw_body.get_index()+1)
	motion_rig.configure(str(role.id),combat_tint,costume*world_light)

func engage_weapon(now: int) -> void:
	if is_instance_valid(ancient_art) and not ancient_art.hero.is_empty():
		ancient_stance.engage(now)
		return
	if not role.is_empty() and team!="companion":
		_ensure_motion()
		motion_rig.engage(now)

func begin_motion(now: int, impact: int, last: int, end: int, style: String) -> void:
	if is_instance_valid(ancient_art) and not ancient_art.hero.is_empty():
		ancient_stance.engage(now)
		return
	if not role.is_empty() and not form in ["ancient","backlash"] and team!="companion":
		_ensure_motion()
		motion_rig.begin(now,impact,last,end,style)

func prepare_monster(id: String, definition: Dictionary, attributes: Dictionary) -> void:
	_render_frame=-1
	actor_id = id
	monster = definition
	stats = attributes.duplicate()
	stats["maxHp"] = float(stats.hp)
	stats["level"] = int(definition.level)
	hp = stats.maxHp
	poise=PantheonRules.value(stats,"poise")
	mp = PantheonRules.value(stats,"maxMp")
	display_name = str(definition.name)
	if definition.tier != "NORMAL":
		title = {"ELITE":"精英","MAP_BOSS":"地圖首領","REGION_BOSS":"區域首領","WORLD_BOSS":"世界首領"}.get(definition.tier,"")
	var encoded: Variant = definition.get("color")
	combat_tint = Color(encoded) if encoded is String else Color("#e4ab82")

func refresh_profile() -> void:
	if role.is_empty():
		return
	var prior := max_health()
	stats = PantheonRules.profile(role,character)
	hp = minf(max_health(),hp+maxf(0,max_health()-prior))
	mp = minf(mp,max_mana())

func set_tile(value: Vector2, walking: bool = false) -> void:
	var movement := value-tile
	tile = value
	position = PantheonTerrain.project(tile)
	if walking and movement.length_squared()>0.00001:
		aim = PantheonTerrain.project(movement).normalized()
		moving_time += movement.length()
		last_step = Time.get_ticks_msec()
		if not is_casting():
			action = "walk"

func face_tile(at: Vector2) -> void:
	var delta := PantheonTerrain.project(at-tile)
	if not delta.is_zero_approx():
		aim = delta.normalized()

func is_casting() -> bool:
	return Time.get_ticks_msec() < busy_until

func alive() -> bool:
	return hp > 0.0 and not is_queued_for_deletion()

func max_health() -> float:
	return PantheonRules.value(stats,"maxHp",1.0)*(3.0 if form=="backlash" else 1.0)

func max_mana() -> float:
	return PantheonRules.value(stats,"maxMp")

func damage_power(magic: bool) -> float:
	var key := ("spellPower" if magic else "power") if not role.is_empty() else ("focus" if magic and team=="wild" else "attack")
	return maxf(1.0,PantheonRules.value(stats,key,stats.get("attack",1.0)))*(3.0 if form=="backlash" else 1.0)

func flash_hit() -> void:
	_flash_start = Time.get_ticks_msec()
	engage_weapon(_flash_start)

func set_nameplate_detail(expanded: bool) -> void:
	if _nameplate_detail!=expanded:
		_nameplate_detail=expanded
		_paint_at=0

func set_render_active(on_screen: bool, secondary: bool) -> void:
	if _show_secondary!=secondary:
		_show_secondary=secondary
		_paint_at=0
	set_process(on_screen)
	if not on_screen:
		_draw_body.hide()
		if is_instance_valid(motion_rig):
			motion_rig.hide()
		if is_instance_valid(ancient_art):
			ancient_art.hide()
		if _plate!=null:
			_plate.hide()

func status(kind: String) -> float:
	if not conditions.has(kind):
		return 0.0
	var active: Array = conditions[kind]
	var score := 0.0
	var now := Time.get_ticks_msec()
	for row: Dictionary in active:
		if now < int(row.until):
			score = maxf(score,float(row.value))
	return score

func boon(kind: String) -> float:
	if not boons.has(kind):
		return 0.0
	var current: Dictionary = boons[kind]
	return float(current.value) if int(current.get("until",0))>Time.get_ticks_msec() else 0.0

func controlled() -> bool:
	return maxf(status("stagger"),maxf(status("petrify"),status("fear")))>0

func can_walk() -> bool:
	return conditions.is_empty() or (not controlled() and status("root")==0.0)

func start_action(kind: String, windup: int, end: int) -> void:
	action = kind
	windup_until = windup
	busy_until = end

func _process(_delta: float) -> void:
	if _draw_body == null or not is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if team!="player" and OS.has_feature("web"):
		if now<_pose_at:
			return
		_pose_at=now+29
	var body_scale := 1.0
	var frame := 0
	var striking := false
	if now<pose_stop_until:
		frame=8 if action=="attack" else 10
		striking=true
	elif now < busy_until:
		striking = now >= windup_until
		frame = (7 if not striking else 8) if action == "attack" else (9 if not striking else 10)
	elif action == "walk" and now-last_step<130:
		frame = 1 + posmod(floori(moving_time*7.0),6)
	if is_instance_valid(ancient_art) and not ancient_art.hero.is_empty():
		if is_instance_valid(motion_rig):
			motion_rig.hide()
		var state := (4 if striking else 3) if frame>=7 else int(frame>0)
		ancient_stance.update(now,state==1,state>=3)
		var follow := clampf((busy_until-now)/220.0,0.0,1.0) if striking else 0.0
		ancient_art.visible=alive()
		if ancient_art.visible:
			ancient_art.pose(aim,state,moving_time,follow,clampf(1.0-(now-_flash_start)/125.0,0.0,1.0),
				team=="companion" and ancient_stance.grip<0.56)
		_refresh_plate(now,alive())
		return
	if not role.is_empty() and form!="backlash" and team!="companion":
		_ensure_motion()
		_draw_body.hide()
		motion_rig.visible=alive()
		if motion_rig.visible:
			motion_rig.pose(now,aim,moving_time,now-last_step<140,pose_stop_until,clampf(1.0-(now-_flash_start)/125.0,0.0,1.0))
		_refresh_plate(now,alive())
		return
	if is_instance_valid(motion_rig):
		motion_rig.hide()
	var direction := PantheonArt.direction(aim)
	var special_id := ""
	if form=="backlash":
		special_id="krasue" if role.get("id")=="hexer" else "jiangshi-king"
	elif team=="summon":
		special_id=str(monster.get("id",""))
	if direction!=_render_direction or frame!=_render_frame or form!=_render_form:
		if _render_frame<0 or form!=_render_form:
			queue_redraw()
		_render_direction=direction
		_render_frame=frame
		_render_form=form
		_draw_body.flip_h=false
		var special := PantheonArt.special_cell(special_id,direction,frame)
		if not special.is_empty():
			var cel := _frame_art
			cel.atlas=special.sheet
			cel.region=special.region
			cel.filter_clip=true
			_draw_body.texture=cel
			_draw_body.position=Vector2(-cel.get_width()*0.5,-float(special.anchor))
			body_scale=float(special.scale)
			_draw_body.flip_h=bool(special.flipped)
		elif not role.is_empty():
			var id: String = role.id
			_draw_body.texture = PantheonArt.hero_cell(id,direction,frame)
			_draw_body.position = PantheonArt.hero_anchor(id)
			body_scale = PantheonRules.value(role.roleDefinition,"bodyScale",1.0)
			if form=="backlash":
				body_scale *= 1.35
		else:
			var art := PantheonArt.monster_cell(monster,striking,frame)
			var cel := _frame_art
			cel.atlas = art.sheet
			cel.region = art.region
			cel.filter_clip = true
			var rect: Rect2 = art.region
			_draw_body.texture = cel
			_draw_body.position = Vector2(-rect.size.x*0.5,-float(art.anchor))
			body_scale = PantheonRules.value(monster,"bodyScale",1.0) * (0.53 if rect.size.x>=256.0 else 0.84)
			if monster.get("id")=="leviathan":
				body_scale *= 1.18
		_draw_body.scale = Vector2.ONE*body_scale
		_draw_body.position *= body_scale
		_draw_body.modulate = costume*world_light
	if special_id!="":
		var source: AtlasTexture = _draw_body.texture as AtlasTexture
		if source!=null:
			var lift := 0.0
			var anchor := 81.0
			if special_id in ["jiangshi","jiangshi-king"] and frame in [1,2,3,4,5,6]:
				lift=sin(PI*fposmod(moving_time,0.9)/0.9)*13.0
			if special_id in ["krasue","kuman-thong"]:
				lift=6.0+sin(now*0.005+tile.x)*3.0
				anchor=162.0 if special_id=="krasue" else 134.0
			elif special_id=="jiangshi-king":
				anchor=162.0
			_draw_body.position.y=-anchor*_draw_body.scale.y-lift
	var flash := clampf(1.0-(now-_flash_start)/125.0,0.0,1.0)
	if flash!=_last_flash:
		_last_flash=flash
		if flash>0.0:
			_draw_body.material=_material
			_material.set_shader_parameter("flash",flash)
		else:
			_draw_body.material=null
	_draw_body.visible = alive()
	_refresh_plate(now,_draw_body.visible)

func _refresh_plate(now: int, show_plate: bool) -> void:
	if _plate==null:
		_make_plate()
	_plate.visible=show_plate
	if now>=_paint_at:
		_paint_at=now+(40 if not form.is_empty() or team=="summon" else 90)
		_update_plate(now)
		if not form.is_empty() or team=="summon":
			queue_redraw()

func _make_plate() -> void:
	_plate=Node2D.new()
	add_child(_plate)
	_main_label=_plate_label(15,combat_tint.lightened(0.34))
	_title_label=_plate_label(13,Color("#e8c47d"))
	_health_bg=_bar(Color("#12212c"),4)
	_health_fill=_bar(Color("#d26c63") if team=="wild" else Color("#75c19a"),4)
	_windup_fill=_bar(Color("#e4a3eb") if team=="wild" else combat_tint,3)

func _plate_label(pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.size=Vector2(224,24)
	label.add_theme_font_override("font",ThemeDB.fallback_font)
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_outline_color",Color("#121d23"))
	label.add_theme_constant_override("outline_size",4)
	_plate.add_child(label)
	return label

func _bar(tint: Color, height: float) -> ColorRect:
	var bar := ColorRect.new()
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.color=tint
	bar.size.y=height
	_plate.add_child(bar)
	return bar

func _update_plate(now: int) -> void:
	var height := 91.0*(1.3 if monster.get("tier","") in PantheonRules.BOSS else 1.0)
	if is_instance_valid(ancient_art) and not ancient_art.hero.is_empty():
		height*=float(ancient_art.hero.visual.scale)
	var camera:=get_viewport().get_camera_2d()
	var text_scale:=1.0/sqrt(maxf(1.0,camera.zoom.x)) if is_instance_valid(camera) else 1.0
	_plate.scale=Vector2.ONE*text_scale
	_plate.position.y=-height*(1.0-text_scale)
	var width := 64.0 if team=="wild" else 74.0
	var compact := team=="adventurer" and not _nameplate_detail
	var pixels := 13 if compact else 15
	if _main_label.get_theme_font_size("font_size")!=pixels:
		_main_label.add_theme_font_size_override("font_size",pixels)
	var label := display_name if not role.is_empty() else "%s  Lv.%d"%[display_name,int(stats.level)]
	if _main_label.text!=label:
		_main_label.text=label
	if _title_label.text!=title:
		_title_label.text=title
	_main_label.position=Vector2(-112,-height-25)
	_title_label.position=Vector2(-112,-height-44)
	_title_label.visible=_show_secondary and not compact and not title.is_empty()
	var fraction := clampf(hp/max_health(),0.0,1.0)
	_health_bg.visible=_show_secondary and (not compact or fraction<1.0)
	_health_fill.visible=_health_bg.visible
	_health_bg.position=Vector2(-width*0.5,-height)
	_health_bg.size.x=width
	_health_fill.position=_health_bg.position
	_health_fill.size.x=roundf(width*fraction)
	_windup_fill.visible=_show_secondary and windup_until>now and busy_until>now
	if _windup_fill.visible:
		_windup_fill.position=_health_bg.position+Vector2(0,6)
		_windup_fill.size.x=roundf(width*clampf((windup_until-now)/750.0,0.0,1.0))

func _draw() -> void:
	if not alive():
		return
	var body := 1.3 if monster.get("tier","") in PantheonRules.BOSS else 1.0
	var shadow_extent := Vector2(37.0,14.0)*body
	draw_texture_rect(PantheonArt.halo(),Rect2(Vector2(8,5)-shadow_extent,shadow_extent*2.0),false,Color(0.024,0.030,0.047,0.49))
	shadow_extent=Vector2(18.0,6.0)*body
	draw_texture_rect(PantheonArt.halo(),Rect2(Vector2(1,3)-shadow_extent,shadow_extent*2.0),false,Color(0.014,0.019,0.025,0.68))
	draw_set_transform(Vector2(0,4),0,Vector2(body,body*0.46))
	var ancient := is_instance_valid(ancient_art) and not ancient_art.hero.is_empty()
	if (team != "wild" or not form.is_empty()) and not ancient:
		draw_arc(Vector2.ZERO,22.0,0,TAU,32,Color(combat_tint,0.55),1.6,true)
	if team=="summon" and monster.get("id")=="jiangshi":
		var phase := Time.get_ticks_msec()*0.0007
		draw_arc(Vector2.ZERO,26.0,phase,phase+TAU*0.89,45,Color("#eeb95c"),1.3,true)
		for i in range(8):
			var direction := Vector2.from_angle(phase+TAU*float(i)/8.0)
			draw_line(direction*19,direction*24,Color("#f6c883"),2.0,true)
	draw_set_transform(Vector2.ZERO)
	if not role.is_empty() and form!="" and not ancient:
		var form_color := Color(str(form_profile.get("color","#f7db8d")))
		draw_set_transform(Vector2.ZERO,0,Vector2(1,0.47))
		var phase := Time.get_ticks_msec()*0.002
		draw_arc(Vector2.ZERO,29,phase,phase+TAU*0.82,42,Color(form_color,0.8),2.2,true)
		draw_arc(Vector2.ZERO,34,-phase,-phase+TAU*0.72,42,Color(form_color,0.55),1.3,true)
		draw_set_transform(Vector2.ZERO)

