class_name PantheonDamagePopups
extends Control

const CAPACITY := 160
const LIFETIME := 0.94
const LANES := [0,-1,1,-2,2,-3,3]

class NumberSprite extends Node2D:
	var anchor := Vector2.ZERO
	var lane := Vector2.ZERO
	var started := 0.0
	var text := ""
	var width := 0.0
	var critical := false

	func paint(value: String, is_critical: bool) -> void:
		if text!=value or critical!=is_critical:
			text=value
			critical=is_critical
			width=ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,38 if critical else 25).x
			queue_redraw()
		modulate.a=1.0
		scale=Vector2.ONE*0.5
		show()

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var pixels := 38 if critical else 25
		var baseline := Vector2(-width*0.5,0)
		if critical:
			draw_string_outline(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,11,Color(0.94,0.42,0.12,0.77))
		draw_string_outline(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,7 if critical else 5,Color("#060203"))
		draw_string(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,Color("#fffaf0"))

var _pool: Array[NumberSprite] = []
var _head := 0
var _count := 0
var _targets: Dictionary = {}

func _ready() -> void:
	for i in range(CAPACITY):
		var popup := NumberSprite.new()
		popup.hide()
		add_child(popup)
		_pool.append(popup)
	set_process(false)

func active_count() -> int:
	return _count

func push(actor: PantheonActor, damage: float, critical: bool) -> void:
	var view := get_viewport().get_canvas_transform()
	if not get_viewport_rect().grow(100.0).has_point(view*actor.global_position):
		return
	var now := Time.get_ticks_msec()*0.001
	var id := actor.get_instance_id()
	if not _targets.has(id):
		_targets[id]=Vector2.ZERO
	var bucket: Vector2 = _targets[id]
	var index := int(bucket.y) if now-bucket.x<=0.28 else 0
	_targets[id]=Vector2(now,index+1)
	if _count==CAPACITY:
		_expire_first()
	var popup := _pool[(_head+_count)%CAPACITY]
	var label := str(roundi(damage))+("!" if critical else "")
	popup.anchor=actor.global_position-Vector2(0,85)
	popup.started=now
	popup.paint(label,critical)
	popup.lane=_free_offset(popup.anchor,index,popup.width,now)
	popup.position=view*popup.anchor+popup.lane
	_count+=1
	set_process(true)

func _free_offset(anchor: Vector2, index: int, width: float, now: float) -> Vector2:
	var best := Vector2.ZERO
	var best_score := 1000
	for attempt in range(10):
		var candidate := index+attempt
		var lane := int(LANES[candidate%LANES.size()])
		var row := posmod(candidate/LANES.size(),4)
		var offset := Vector2(lane*31.0,-row*25.0-absf(lane)*5.0)
		var score := 0
		for slot in range(_count-1,maxi(-1,_count-17),-1):
			var entry := _pool[(_head+slot)%CAPACITY]
			if now-entry.started>0.21:
				break
			var gap := anchor+offset-entry.anchor-entry.lane
			if absf(gap.y)<27.0 and absf(gap.x)<(width+entry.width)*0.5+6.0:
				score+=1
		if score<best_score:
			best=offset
			best_score=score
		if score==0:
			break
	return best

func _expire_first() -> void:
	_pool[_head].hide()
	_head=(_head+1)%CAPACITY
	_count-=1

func clear() -> void:
	while _count>0:
		_expire_first()
	_targets.clear()
	set_process(false)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()*0.001
	while _count>0 and now-_pool[_head].started>=LIFETIME:
		_expire_first()
	if _count==0:
		clear()
		return
	var view := get_viewport().get_canvas_transform()
	var bounds := get_viewport_rect().grow(80.0)
	for slot in range(_count):
		var item := _pool[(_head+slot)%CAPACITY]
		var anchor := view*item.anchor+item.lane
		item.visible=bounds.has_point(anchor)
		if not item.visible:
			continue
		var age := now-item.started
		var t := age/LIFETIME
		var pop := lerpf(0.50,1.43 if item.critical else 1.25,smoothstep(0.0,0.095,age))
		item.scale=Vector2.ONE*lerpf(pop,1.0,smoothstep(0.096,0.28,age))
		item.modulate.a=1.0-smoothstep(0.45,1.0,t)
		anchor.x+=item.lane.x*t*0.28
		anchor.y-=(1.0-pow(1.0-t,2.4))*(91.0 if item.critical else 71.0)+sin(t*PI*1.75)*(10.0 if item.critical else 6.0)
		item.position=anchor
	if Engine.get_process_frames()%30==0:
		for id: int in _targets.keys():
			if now-_targets[id].x>LIFETIME:
				_targets.erase(id)
