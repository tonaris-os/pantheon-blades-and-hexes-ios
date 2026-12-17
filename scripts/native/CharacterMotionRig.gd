class_name CharacterMotionRig
extends Node2D

class Arm extends Node2D:
	var shoulder := Vector2.ZERO
	var elbow := Vector2.ZERO
	var glove := Color.WHITE
	var sleeve := Color.GRAY
	var width := 5.0
	var endpoint := Vector2.ZERO
	func _draw() -> void:
		var points := PackedVector2Array([shoulder,elbow,endpoint])
		draw_polyline(points,Color("#191920"),width+1.2,true)
		draw_polyline(points,sleeve.darkened(0.21),width,true)
		draw_line(elbow,endpoint,sleeve.lightened(0.13),width-2.9,true)
		draw_circle(endpoint,width*0.36+0.55,Color("#151b22"),true,-1,true)
		draw_circle(endpoint-Vector2(0.35,0.5),width*0.36,glove.darkened(0.20),true,-1,true)

const PIVOT := Vector2(43,56)
const LENGTH := {"greatsword":121.0,"katana":76.0,"wakizashi":48.0,"sword":69.0,"peach":60.0,
	"fireaxe":48.0,"iceaxe":48.0,"kunai":29.0,"automail":32.0,"tower":21.0,"bow":40.0}
const HIT_FLASH := preload("res://assets/pantheon-native/HitFlash.gdshader")
static var _body_cells: Dictionary = {}
static var _weapon_cells: Dictionary = {}

var role_id := ""
var detailed := true
var stance := CharacterCombatStance.new()
var animation := SkillCastAnimator.new()
var sheathed_socket := Node2D.new()
var hand_socket := Node2D.new()
var _seats: Array[Node2D] = []
var _grips: Array[Node2D] = []
var _weapons: Array[Sprite2D] = []
var _scabbards: Array[Polygon2D] = []
var _arms: Array[Arm] = []
var _body := Sprite2D.new()
var _flash_material := ShaderMaterial.new()
var _trail := Line2D.new()
var _second_trail := Line2D.new()
var _keys: Array = []
var _root_color := Color.WHITE
var _costume := Color.WHITE
var _body_slot := Vector2i(-1,-1)
var _started := -1
var _last_trail_point := -1
var _render_flash := 0.0
var _trail_angles := PackedFloat32Array([0.0,0.0])
var _trail_centers := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	sheathed_socket.name="SheathedSocket"
	hand_socket.name="HandSocket"
	add_child(sheathed_socket)
	add_child(_body)
	add_child(hand_socket)
	_body.centered=false
	_flash_material.shader=HIT_FLASH
	for i in range(2):
		var seat := Node2D.new()
		var grip := Node2D.new()
		seat.name="Main" if i==0 else "OffHand"
		grip.name=seat.name
		sheathed_socket.add_child(seat)
		hand_socket.add_child(grip)
		_seats.append(seat)
		_grips.append(grip)
		var weapon := Sprite2D.new()
		weapon.centered=false
		weapon.position=-PIVOT
		seat.add_child(weapon)
		_weapons.append(weapon)
		var sheath := Polygon2D.new()
		sheath.hide()
		seat.add_child(sheath)
		_scabbards.append(sheath)
		var arm := Arm.new()
		hand_socket.add_child(arm)
		_arms.append(arm)
	for item in [_trail,_second_trail]:
		item.width=7.0
		item.antialiased=true
		item.joint_mode=Line2D.LINE_JOINT_ROUND
		item.end_cap_mode=Line2D.LINE_CAP_ROUND
		item.width_curve=Curve.new()
		item.width_curve.add_point(Vector2(0.0,0.04))
		item.width_curve.add_point(Vector2(0.78,1.0))
		item.width_curve.add_point(Vector2(1.0,0.15))
		item.material=PantheonArt.additive()
		add_child(item)

func configure(id: String, color := Color.WHITE, costume := Color.WHITE) -> void:
	if role_id==id and _root_color==color and _costume==costume:
		return
	role_id=id
	_root_color=color
	_costume=costume
	_keys=ClassMotionProfiles.ART[id]
	var base: Dictionary=GameDatabase.roles[id].roleDefinition
	scale=Vector2.ONE*PantheonRules.value(base,"bodyScale",1.0)
	_body.position=PantheonArt.hero_anchor(id)
	_body_slot=Vector2i(-1,-1)
	for i in range(2):
		var key := str(_keys[i])
		var weapon := _weapons[i]
		weapon.visible=not key.is_empty()
		weapon.texture=null if key.is_empty() else weapon_texture(key)
		var length: float = LENGTH.get(key,23.0)
		var bend := -9.0 if key=="katana" else -6.0 if key=="wakizashi" else 0.0
		_scabbards[i].polygon=PackedVector2Array([Vector2(2,-3),Vector2(length*0.7,bend*0.5-4),Vector2(length,bend-3),
			Vector2(length+2,bend+1),Vector2(length*0.73,bend*0.5+4),Vector2(2,4)])
		_scabbards[i].vertex_colors=PackedColorArray([Color("#b99161"),Color("#63504a"),Color("#826451"),Color("#453143"),Color("#342834"),Color("#876044")])
		var tint := Color(str(_keys[6]))
		_arms[i].glove=Color(str(_keys[7]))
		_arms[i].sleeve=tint
		_arms[i].width=6.6 if id in ["knight","berserker","greatsword"] else 4.7
	stance.reset()
	animation.reset()
	_clear_trails()

static func body_texture(id: String, direction: int, frame: int) -> AtlasTexture:
	var role: Dictionary = _body_cells.get(id,{})
	var key := Vector2i(direction,frame)
	if not role.has(key):
		var source := PantheonArt.hero_cell(id,direction,frame)
		var cell := AtlasTexture.new()
		cell.atlas=PantheonArt.texture("motion/"+id+"-body.webp")
		cell.region=source.region
		cell.filter_clip=true
		role[key]=cell
		_body_cells[id]=role
	return role[key]

static func weapon_texture(id: String) -> AtlasTexture:
	if not _weapon_cells.has(id):
		var i: int = ClassMotionProfiles.WEAPONS.find(id)
		var cell := AtlasTexture.new()
		cell.atlas=PantheonArt.texture("motion/weapons.png")
		cell.region=Rect2(i%5*184,floori(i/5.0)*112,184,112)
		cell.filter_clip=true
		_weapon_cells[id]=cell
	return _weapon_cells[id]

func engage(now: int) -> void:
	stance.engage(now)

func begin(now: int, impact: int, last: int, end: int, style: String) -> void:
	engage(now)
	animation.begin(now,impact,last,end,style)

func pose(now: int, facing: Vector2, distance: float, walking: bool, frozen := 0, hit_flash := 0.0) -> void:
	if _keys.is_empty():
		return
	animation.sample(now,frozen)
	var acting := animation.phase!=SkillCastAnimator.Phase.REST
	var walk := walking and not acting
	stance.update(now,walk,acting)
	var step := distance*7.0*float(_keys[4])
	var frame := 1+posmod(floori(step),6) if walk else 0
	var direction := PantheonArt.direction(facing)
	if Vector2i(direction,frame)!=_body_slot:
		_body_slot=Vector2i(direction,frame)
		_body.texture=body_texture(role_id,direction,frame)
	var side := -1.0 if facing.x<-0.15 else 1.0
	var rear := facing.y<-0.36
	var stride := sin(step*TAU/6.0) if walk else 0.0
	var bob := absf(stride)*1.05 if walk else sin(now*0.005)*0.65 if not acting else 0.0
	var lean := side*(float(_keys[5])*(0.75+absf(stride)*0.5) if walk else animation.brace*float(_keys[5]))
	var body_shift := Vector2(facing.x*animation.thrust*0.16,-bob+animation.lift)
	var body_basis := Transform2D(0.0,Vector2(1.0,1.0-animation.brace*0.035),lean,Vector2.ZERO)
	body_basis.origin=body_shift+body_basis.basis_xform(PantheonArt.hero_anchor(role_id))
	_body.transform=body_basis
	_body.modulate=_costume
	if hit_flash!=_render_flash:
		_render_flash=hit_flash
		if detailed:
			_body.material=_flash_material if hit_flash>0.0 else null
			_flash_material.set_shader_parameter("flash",hit_flash)
		else:
			_body.modulate=_costume.lightened(hit_flash*0.40)
	var use_hand := stance.grip>=0.56 or (acting and animation.phase!=SkillCastAnimator.Phase.ANTICIPATION)
	var back := str(_keys[2])=="back"
	var grip := 1.0 if acting and animation.phase!=SkillCastAnimator.Phase.ANTICIPATION else stance.grip
	if acting and animation.phase==SkillCastAnimator.Phase.ANTICIPATION:
		grip=maxf(grip,animation.brace)
	var weight := float(_keys[3])
	for i in range(2):
		var key := str(_keys[i])
		if key.is_empty() and not (i==1 and role_id in ["archer","greatsword","mage"] and use_hand):
			_arms[i].hide()
			continue
		var arm := _arms[i]
		var weapon := _weapons[i]
		var handedness := 1.0 if i==0 else -1.0
		var shoulder := Vector2(handedness*10.0*side+facing.x*3.2,-58.0)+body_shift
		var carried := Vector2(side*((-10.0 if back else -13.0)+i*15.0),-55.0 if back else -32.0)+body_shift
		var reach := (14.0+animation.thrust+absf(stride)*0.85)*weight
		var near := (i==0 and animation.style!="shield") or (i==1 and animation.style in ["cross","shield","seal","cleave","spin"])
		var sway := stride*(3.3 if use_hand else 2.0)*handedness
		var angle := animation.angle if near else -0.72-animation.brace*0.20
		if not acting:
			angle=-0.83+sway*0.032
		if i==1 and animation.style in ["cross","spin"]:
			angle=-1.72-angle
		if key=="tower":
			angle=0.14 if animation.style!="shield" else -0.09
		elif key=="bow":
			angle+=PI/2.0
		var lift := sin(angle if key!="tower" else -0.45)*(8.0 if acting else 5.0)
		var aim_x := side*(reach*(1.0 if near else 0.46)+handedness*6.0)
		var holding := Vector2(aim_x,-40.0+lift+sway)+body_shift
		if i==1 and role_id in ["archer","greatsword"]:
			holding=Vector2(side*(reach*(0.24 if role_id=="archer" else 0.72)),-39.0+lift+sway)+body_shift
		var resting := Vector2(side*handedness*13.0+sway,-36.0)+body_shift
		var mounting := carried.lerp(holding,grip)
		var hand := resting.lerp(holding,grip)
		if use_hand and grip<1.0 and not key.is_empty():
			hand=mounting
		if key!="":
			var joint := _grips[i] if use_hand else _seats[i]
			if weapon.get_parent()!=joint:
				weapon.reparent(joint,false)
			joint.position=mounting if not use_hand else hand
			var carry_angle := -2.16 if back else 0.32 if i==0 else 0.66
			if key in ["bow","tower","book","flask","wheel","bowl","talisman","card"]:
				carry_angle=-0.28 if back else 0.17
			var weapon_angle := lerp_angle(carry_angle+sway*0.055,angle,grip)
			joint.rotation=weapon_angle if side>0.0 else PI-weapon_angle
			weapon.flip_v=side<0.0 and key not in ["bow","tower","flask","bowl","book","wheel"]
			weapon.modulate=Color.WHITE.lerp(_root_color.lightened(0.65),animation.flash*0.44)
			weapon.scale=Vector2.ONE*(0.92 if not use_hand and key in ["flask","card","bowl","talisman"] else 1.0)
			_scabbards[i].visible=not use_hand and key in ["katana","wakizashi","sword","peach"]
		arm.visible=use_hand and detailed
		if arm.visible:
			arm.shoulder=shoulder
			arm.elbow=shoulder.lerp(hand,0.54)+Vector2(side*handedness*3.1,6.2-animation.brace*7.0)
			arm.endpoint=hand
			arm.queue_redraw()
	# Rear facings put hands behind the body and the back mount in front of the cloak.
	if rear and hand_socket.get_index()!=0:
		move_child(hand_socket,0)
		move_child(sheathed_socket,2)
	elif not rear and hand_socket.get_index()!=2:
		move_child(sheathed_socket,0)
		move_child(hand_socket,2)
	if detailed:
		_update_trails(now)

func _clear_trails() -> void:
	_trail.clear_points()
	_second_trail.clear_points()

func _update_trails(now: int) -> void:
	if _started!=animation.started:
		_started=animation.started
		_clear_trails()
	if animation.trail and now-_last_trail_point>=14:
		_last_trail_point=now
		_extend_arc(_trail,0,_root_color if role_id!="samurai" else Color("#ff456c"))
		if not str(_keys[1]).is_empty() and str(_keys[1]) in LENGTH and animation.style in ["cross","spin","cleave","reverse","dash","shield"]:
			_extend_arc(_second_trail,1,Color("#a376ff") if role_id=="samurai" else Color("#97cdff"))
	elif animation.phase==SkillCastAnimator.Phase.RECOVERY:
		for item in [_trail,_second_trail]:
			item.modulate.a=animation.brace*0.56
	elif animation.phase==SkillCastAnimator.Phase.REST and _trail.get_point_count()>0:
		_clear_trails()

func _extend_arc(line: Line2D, index: int, tint: Color) -> void:
	var joint := _grips[index]
	var key := str(_keys[index])
	var length: float = LENGTH.get(key,18.0)
	line.default_color=Color(tint.lightened(0.25),0.78)
	line.modulate.a=1.0
	if line.get_point_count()>0:
		var steps := clampi(ceili(absf(joint.rotation-_trail_angles[index])/0.17),1,9)
		for substep in range(1,steps):
			var t := float(substep)/steps
			var angle := lerpf(_trail_angles[index],joint.rotation,t)
			line.add_point(_trail_centers[index].lerp(joint.position,t)+Vector2.from_angle(angle)*length)
	line.add_point(joint.position+Vector2.from_angle(joint.rotation)*length)
	_trail_angles[index]=joint.rotation
	_trail_centers[index]=joint.position
	while line.get_point_count()>18:
		line.remove_point(0)

func weapon_glint() -> Vector2:
	if _keys.is_empty() or _weapons.is_empty():
		return global_position
	var joint := _weapons[0].get_parent() as Node2D
	var reach: float=LENGTH.get(str(_keys[0]),22.0)
	return joint.to_global(Vector2(reach*0.67,0.0))
