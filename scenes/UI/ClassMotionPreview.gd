class_name ClassMotionPreview
extends Control

const CIRCLE := preload("res://scenes/native/MagicCircleVFX.tscn")
const MODES := [["收刀走路","walk"],["普攻連擊","combo"],["施展大招","ultimate"]]
const SHOWCASE_GLINT := {
	"greatsword":Vector2(168,33),"samurai":Vector2(82,88),"knight":Vector2(58,92),
	"taoist":Vector2(72,85),"hexer":Vector2(46,23),"alchemist":Vector2(67,60),
	"mage":Vector2(47,20),"priest":Vector2(49,21),"archer":Vector2(75,31),
	"berserker":Vector2(88,89),"ninja":Vector2(52,83),"jester":Vector2(39,49)
}

var role_id := "greatsword"
var tint := Color("#a3edf1")
var compact := false
var mode := "show"
var time := 0.0
var rig: CharacterMotionRig
var _circle: Node2D
var _temple_hero: Sprite2D
var _temple_glint: Sprite2D
var _caption: Label
var _cue := 0
var _next_cue := 0
var _paint_at := 0
var _facing := Vector2(0.83,0.38)
var temple_mode := false
var temple_portrait := false
var temple_altar_y := 0.0
var _entrance_at := -3000
var _portal_at := -3000

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	rig=CharacterMotionRig.new()
	add_child(rig)
	if temple_mode:
		_temple_hero=Sprite2D.new()
		_temple_hero.centered=false
		_temple_hero.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(_temple_hero)
		_temple_glint=Sprite2D.new()
		_temple_glint.texture=PantheonArt.combat_mark(6)
		_temple_glint.material=PantheonArt.additive()
		_temple_hero.add_child(_temple_glint)
	_circle=CIRCLE.instantiate()
	add_child(_circle)
	_caption=PantheonTheme.title("",17)
	if compact:
		_caption.add_theme_font_size_override("font_size",14)
	_caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	add_child(_caption)
	PantheonTheme.bind_rect(_caption,0,1,1,1,Vector4(4,-34,-4,-4))
	if temple_mode:
		_caption.hide()
	set_motion_role(role_id,tint)
	visibility_changed.connect(_wake)
	_wake()

func set_motion_role(id: String, color: Color) -> void:
	role_id=id
	tint=color
	if is_instance_valid(rig):
		rig.configure(role_id,tint)
		play_motion(mode)

func play_motion(which: String) -> void:
	mode=which
	_cue=0
	_next_cue=0
	time=0.0
	if not is_instance_valid(rig):
		return
	rig.stance.reset()
	rig.animation.reset()
	_circle.release()
	_caption.text="八方向收刀步態" if mode=="walk" else ""

func enter_temple() -> void:
	play_motion("show")
	_entrance_at=Time.get_ticks_msec()
	_facing=Vector2(0.84,0.53).normalized()
	var variant := "cleave" if role_id in ["knight","greatsword","berserker"] else "cross" if role_id in ["samurai","ninja"] else "aim" if role_id=="archer" else "seal"
	rig.begin(_entrance_at,_entrance_at+210,_entrance_at+210,_entrance_at+690,variant)
	_cast_circle(205,1.05,str(ClassMotionProfiles.ART[role_id][8]))

func activate_portal() -> void:
	_portal_at=Time.get_ticks_msec()
	_cast_circle(230,1.46,str(ClassMotionProfiles.ART[role_id][8]))

func _altar() -> Vector2:
	if temple_mode:
		return Vector2(size.x*0.50,temple_altar_y) if temple_portrait else size*Vector2(0.49,0.563)
	return Vector2(size.x*0.5,size.y*0.77)

static func controls(receiver: Callable, small := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",4 if small else 7)
	for definition: Array in MODES:
		var button := PantheonTheme.button(str(definition[0]),receiver.bind(str(definition[1])))
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y=42 if small else 39
		button.add_theme_font_size_override("font_size",14 if small else 17)
		row.add_child(button)
	return row

func _wake() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		_circle.release()

func _process(delta: float) -> void:
	time+=delta
	var now := Time.get_ticks_msec()
	if now<_paint_at:
		return
	_paint_at=now+24
	var center := _altar()
	# Allow for long weapons and raised late-combo poses on a narrow stage.
	var zoom := minf(size.y/(235.0 if role_id=="greatsword" else 193.0),size.x/232.0)
	if temple_mode:
		if temple_portrait:
			zoom=minf(size.y/214.0,size.x/(182.0 if role_id=="greatsword" else 153.0))
		else:
			zoom=minf(size.y/(226.0 if role_id=="greatsword" else 185.0),size.x/302.0)
	var role: Dictionary=GameDatabase.roles[role_id]
	var body_scale := PantheonRules.value(role.roleDefinition,"bodyScale",1.0)
	rig.scale=Vector2.ONE*zoom*body_scale
	var walk := mode=="walk"
	if walk or mode=="show":
		var heading := posmod(1+floori(time/(1.08 if walk else 1.72)),8)
		if walk or not temple_mode:
			_facing=Vector2.from_angle(heading*TAU/8.0)
		var sway := _facing*clampf(sin(time*3.2)*12.0,-10.0,10.0) if walk else Vector2.ZERO
		rig.position=center+sway*zoom
	elif mode=="combo" or mode=="ultimate":
		_facing=Vector2(0.86,0.44).normalized()
		rig.position=center-Vector2(13,0)*zoom
		if now>=_next_cue:
			if mode=="combo":
				_play_combo(role,now)
			else:
				_play_ultimate(role,now)
	rig.pose(now,_facing,time*2.7,walk)
	if temple_mode:
		var age := maxf(0.0,float(now-_entrance_at)/1000.0)
		var shine := 1.0-smoothstep(0.25,0.67,age)
		var exposure := Color(1.0+shine*0.32,1.0+shine*0.24,1.0+shine*0.18,lerpf(0.34,1.0,smoothstep(0.0,0.25,age)))
		rig.modulate=exposure
		rig.visible=walk
		_temple_hero.visible=not walk
		if not walk:
			_pose_temple_hero(now,center,zoom*body_scale,exposure)
		if _circle.active:
			_circle.position=center
			_circle.scale=Vector2.ONE*clampf(size.x/430.0,0.66,1.8)
	queue_redraw()

func _pose_temple_hero(now: int, altar: Vector2, zoom: float, exposure: Color) -> void:
	# Keep the original painted costume and its hand-held weapon together on the large showcase.
	var motion := rig.animation
	var frame := 7 if role_id=="greatsword" else 0
	var cast := mode=="ultimate" or (mode=="show" and role_id in ClassMotionProfiles.CASTERS)
	if motion.phase==SkillCastAnimator.Phase.ANTICIPATION:
		frame=9 if cast else 7
	elif motion.phase==SkillCastAnimator.Phase.RELEASE or (
		motion.phase==SkillCastAnimator.Phase.RECOVERY and now-motion.active_until<108):
		frame=10 if cast else 8
	var high_greatsword := role_id=="greatsword" and frame in [7,9]
	var heading := 0 if high_greatsword and not temple_portrait else PantheonArt.direction(_facing)
	_temple_hero.texture=PantheonArt.hero_cell(role_id,heading,frame)
	var settling := sin(time*2.5)
	var step := Vector2(motion.thrust*0.44,motion.lift*0.40-absf(settling)*0.63)
	var tilt := settling*0.011+motion.thrust*0.003
	var shoulder := -23.0 if temple_portrait and role_id=="greatsword" else 0.0
	var transform := Transform2D(tilt,Vector2(zoom,zoom*(1.0+settling*0.007)),0.0,Vector2.ZERO)
	transform.origin=altar+Vector2(shoulder,0)+step*zoom+transform.basis_xform(PantheonArt.hero_anchor(role_id))
	_temple_hero.transform=transform
	_temple_hero.modulate=exposure.lerp(Color(1.40,1.28,1.22,exposure.a),motion.flash*0.62)
	var is_showcase := frame==0 or (frame==7 and role_id=="greatsword")
	_temple_glint.visible=is_showcase
	if is_showcase:
		var glimmer := pow(0.5+sin(time*2.6)*0.5,6.0)
		_temple_glint.position=Vector2(200,56) if role_id=="greatsword" and heading==0 else SHOWCASE_GLINT[role_id]
		_temple_glint.scale=Vector2.ONE*(0.052+glimmer*0.028)
		_temple_glint.modulate=Color(tint.lightened(0.50),0.25+glimmer*0.52)

func _play_combo(role: Dictionary, now: int) -> void:
	var stage := posmod(_cue,4)
	var info: Array=ClassMotionProfiles.combo(role_id,stage)
	var strike: Array=role.roleDefinition.strike
	var anticipation := maxi(145,int(strike[0]))
	var duration := anticipation+maxi(280,int(strike[1]))+(70 if stage==3 else 0)
	rig.begin(now,now+anticipation,now+anticipation,now+duration,str(info[1]))
	_caption.text="%d / 4　%s"%[stage+1,info[0]]
	if stage==3 and role_id in ClassMotionProfiles.CASTERS:
		_cast_circle(anticipation,0.87)
	_next_cue=now+duration+(580 if stage==3 else 50)
	_cue+=1

func _play_ultimate(role: Dictionary, now: int) -> void:
	var skills: Array=role.activeSkills
	var attacks := skills.filter(func(skill: Dictionary) -> bool: return skill.get("category","attack")=="attack")
	var raw: Dictionary=attacks.back() if not attacks.is_empty() else skills[0]
	var skill := PantheonRules.skill_at(raw,1)
	var windup := maxi(290,roundi(PantheonRules.value(skill,"windup",500)))
	var finish := windup+maxi(350,roundi(PantheonRules.value(skill,"recovery",300)))
	rig.begin(now,now+windup,now+windup,now+finish,ClassMotionProfiles.cast_style(role_id,skill))
	_caption.text=str(skill.name)
	_cast_circle(windup,1.2,PantheonBattle.visual_element(skill))
	_next_cue=now+finish+1500

func _cast_circle(windup: int, power: float, family := "") -> void:
	_circle.position=_altar() if temple_mode else rig.position+Vector2(36,0)*rig.scale.x
	_circle.scale=Vector2.ONE*(clampf(size.x/430.0,0.66,1.8) if temple_mode else minf(1.0,size.y/260.0))
	var shade := str(ClassMotionProfiles.ART[role_id][8]) if family.is_empty() else family
	_circle.begin(shade,88.0,windup/1000.0,power,tint if temple_mode else ClassMotionProfiles.tint(role_id,tint))

func _draw() -> void:
	if temple_mode:
		_draw_temple()
		return
	var center := _altar()
	var radius := minf(size.x*0.39,size.y*0.44)
	var light := Vector2(radius*1.17,radius*0.76)
	draw_texture_rect(PantheonArt.halo(),Rect2(center-light-Vector2(0,radius*0.5),light*2.0),false,Color(tint,0.19))
	draw_set_transform_matrix(Transform2D(0.0,Vector2(1.0,0.39),0.0,center)*Transform2D(time*0.23,Vector2.ZERO))
	draw_texture_rect(PantheonArt.combat_mark(4),Rect2(Vector2.ONE*-radius,Vector2.ONE*radius*2.0),false,Color(PantheonTheme.GOLD,0.39))
	draw_set_transform(Vector2.ZERO)

func _draw_temple() -> void:
	var center := _altar()+Vector2(0,3)
	var radius := minf(size.x*0.38,size.y*0.218) if temple_portrait else minf(size.x*0.155,size.y*0.248)
	if radius<=0.0:
		return
	var now := Time.get_ticks_msec()
	var portal := clampf(float(now-_portal_at)/760.0,0.0,1.0)
	var entered := clampf(float(now-_entrance_at)/710.0,0.0,1.0)
	var wave := 1.0-smoothstep(0.19,1.0,entered)
	var energy := 0.16+wave*0.24+sin(time*1.8)*0.035
	var shade := tint.lightened(0.37)
	var beam_width := radius*(0.44+sin(time*1.3)*0.035)
	var height := center.y*0.89
	draw_texture_rect(PantheonArt.combat_mark(3),Rect2(center.x-beam_width,center.y-height,beam_width*2.0,height),false,
		Color(shade,energy+sin(portal*PI)*0.28))
	var aura:=Vector2(radius*1.15,radius*0.40)
	draw_texture_rect(PantheonArt.halo(),Rect2(center-aura,aura*2.0),false,Color(tint,0.54+wave*0.19))
	var floor_axis := Transform2D(0.0,Vector2(1.0,0.285),0.0,center)
	draw_set_transform_matrix(floor_axis)
	var base := Vector2.ONE*radius
	draw_texture_rect(PantheonArt.combat_mark(0),Rect2(-base,base*2.0),false,Color(tint,0.78))
	draw_set_transform_matrix(floor_axis*Transform2D(time*0.22,Vector2.ZERO))
	draw_texture_rect(PantheonArt.combat_mark(4),Rect2(-base,base*2.0),false,Color(shade,0.86))
	draw_set_transform_matrix(floor_axis*Transform2D(-time*0.34+0.26,Vector2.ZERO))
	var inner := base*0.76
	draw_texture_rect(PantheonArt.combat_mark(5),Rect2(-inner,inner*2.0),false,Color(tint,0.70+wave*0.23))
	if wave>0.02:
		var shock := base*(0.85+entered*0.72)
		draw_texture_rect(PantheonArt.combat_mark(0),Rect2(-shock,shock*2.0),false,Color(shade,wave*0.80))
	draw_set_transform(Vector2.ZERO)
	if is_instance_valid(rig) and mode=="walk":
		var sparkle := 0.18+pow(0.5+sin(time*2.6)*0.5,7.0)*0.55+wave*0.46
		var at := get_global_transform().affine_inverse()*rig.weapon_glint()
		var fleck:=Vector2.ONE*(3.5+radius*0.031)
		draw_texture_rect(PantheonArt.combat_mark(6),Rect2(at-fleck,fleck*2.0),false,Color(shade,sparkle))
	for index in range(12):
		var cycle := fposmod(float(index)*0.613+time*(0.31+float(index%4)*0.041),1.0)
		var angle := float(index)*2.399+time*0.26
		var at := center+Vector2.from_angle(angle)*Vector2(radius*0.63,radius*0.18)*(0.60+cycle*0.50)
		at.y-=cycle*radius*(0.28+float(index%3)*0.28)
		var spark := Vector2.ONE*(1.5+float(index%4)*0.47)*minf(1.25,size.y/620.0)
		draw_texture_rect(PantheonArt.combat_mark(6),Rect2(at-spark,spark*2.0),false,Color(shade,sin(cycle*PI)*0.79))
