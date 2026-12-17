extends Node2D

const PALETTES := {
	"ember": [Color("#e84424"), Color("#ffb34f"), Color("#fff0bd")],
	"storm": [Color("#3386ed"), Color("#83e4ff"), Color("#e4faff")],
	"shadow": [Color("#9449ec"), Color("#e183ff"), Color("#ffe9ff")],
}

var element := "ember"
var _elapsed := 0.0
var _charge := 0.34
var _radius := 135.0
var _power := 1.0
var _seeds := PackedVector3Array()
var active := false
var activated_at := 0
var _particle_count := 0
var _paint_elapsed := 0.0
var _custom_tint := Color.TRANSPARENT
var _seal := 0

func _ready() -> void:
	var random := RandomNumberGenerator.new()
	random.randomize()
	_seeds.resize(74)
	for i in range(_seeds.size()):
		_seeds[i]=Vector3(random.randf_range(0.0,TAU),random.randf_range(0.15,1.0),random.randf())
	release()

func begin(family: String, magnitude: float, charge_seconds: float, strength: float, tint := Color.TRANSPARENT, seal := 0) -> void:
	element = family if PALETTES.has(family) else "ember"
	_custom_tint=tint
	_seal=seal
	_radius = magnitude
	_charge = clampf(charge_seconds, 0.0, 1.35)
	_power = strength
	_particle_count = (36 if strength>=1.1 else 26) if OS.has_feature("web") else (74 if strength>=1.1 else 54)
	_elapsed=0.0
	_paint_elapsed=0.0
	activated_at=Time.get_ticks_usec()
	active=true
	show()
	set_process(true)
	queue_redraw()

func release() -> void:
	active=false
	hide()
	set_process(false)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _charge + 1.12:
		release()
		return
	var on_screen := get_viewport_rect().grow(maxf(610.0,_radius*1.85)).has_point(get_global_transform_with_canvas().origin)
	visible=on_screen
	if on_screen and _elapsed>=_paint_elapsed:
		_paint_elapsed=_elapsed+(0.033 if OS.has_feature("web") else 0.0)
		queue_redraw()

func _light(base: Color, energy: float, alpha: float) -> Color:
	return Color(base.r * energy, base.g * energy, base.b * energy, clampf(alpha, 0.0, 1.0))

func _draw() -> void:
	if not active:
		return
	var colors: Array = PALETTES[element]
	var base: Color = colors[0]
	var trim: Color = colors[1]
	var white: Color = colors[2]
	if _custom_tint.a>0.0:
		base=base.lerp(_custom_tint,0.63)
		trim=trim.lerp(_custom_tint.lightened(0.15),0.72)
		white=white.lerp(_custom_tint.lightened(0.62),0.49)
	var impact := _elapsed - _charge
	var charge_progress := clampf(_elapsed / maxf(0.09, _charge), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.15, 1.12, impact)
	var flare := exp(-maxf(0.0, impact) * 6.3) if impact >= 0 else 0.0
	var presence := (0.26 + charge_progress * 0.40 + flare * 0.20) * fade
	var scale_at := 0.68 + charge_progress * 0.32 + flare * 0.08
	if OS.has_feature("web"):
		_draw_baked(impact, scale_at, presence, base, trim, white)
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale_at, scale_at * 0.51))
	var bloom := _radius*1.19
	draw_texture_rect(PantheonArt.halo(),Rect2(-bloom,-bloom,bloom*2.0,bloom*2.0),false,_light(base,1.25,presence*0.24))
	for index in range(3):
		draw_arc(Vector2.ZERO, _radius * (0.89 + index * 0.067), 0.0, TAU, 94, _light(base, 1.6, presence * (0.27 + flare * 0.5)), 8.0 - index * 2.0, true)
		draw_arc(Vector2.ZERO, _radius * (0.89 + index * 0.067), 0.0, TAU, 94, _light(trim, 2.05, presence * 0.72), 1.4, true)
	_draw_sigils(_radius,_elapsed*(0.59+_seal*0.018),12 if _seal==0 else _seal,trim,white,presence,0.72)
	_draw_sigils(_radius*0.64,-_elapsed*(0.92+_seal*0.034)+PI/8.0,8,base,trim,presence,0.66)
	if impact >= 0.0:
		for index in range(2):
			var wave := impact - index * 0.13
			if wave >= 0.0 and wave < 0.77:
				var spread := 0.27 + 1.43 * (1.0 - pow(1.0 - wave / 0.77, 2.0))
				var alpha := (1.0 - wave / 0.77) * (0.56 if index == 0 else 0.33)
				draw_arc(Vector2.ZERO, _radius * spread, 0.0, TAU, 96, _light(base, 2.0, alpha * 0.48), 12.0, true)
				draw_arc(Vector2.ZERO, _radius * spread, 0.0, TAU, 96, _light(trim, 2.35, alpha), 2.6, true)
	draw_set_transform(Vector2.ZERO)
	if impact >= 0.0:
		_draw_column(impact, base, trim, white)
	_draw_particles(impact, trim, white)

func _draw_baked(impact: float, scale_at: float, presence: float, base: Color, trim: Color, core: Color) -> void:
	var ground := Transform2D(0.0,Vector2(scale_at,scale_at*0.51),0.0,Vector2.ZERO)
	draw_set_transform_matrix(ground)
	var bloom := _radius*1.19
	draw_texture_rect(PantheonArt.halo(),Rect2(-bloom,-bloom,bloom*2.0,bloom*2.0),false,_light(base,1.25,presence*0.37))
	draw_set_transform_matrix(ground*Transform2D(_elapsed*(0.59+_seal*0.018),Vector2.ZERO))
	_baked_mark(4+_seal%2,Vector2.ZERO,Vector2.ONE*_radius*1.08,_light(trim,1.85,presence))
	if _seal>0:
		for index in range(_seal):
			var at := Vector2.from_angle(float(index)*TAU/_seal)*_radius
			_baked_mark(6,at,Vector2.ONE*5.0,_light(core,1.66,presence))
	draw_set_transform_matrix(ground*Transform2D(-_elapsed*(0.92+_seal*0.034)+PI/8.0,Vector2.ZERO))
	_baked_mark(5-_seal%2,Vector2.ZERO,Vector2.ONE*_radius*0.72,_light(core,1.58,presence))
	draw_set_transform_matrix(ground)
	if impact>=0.0:
		for index in range(2):
			var wave := impact-index*0.13
			if wave>=0.0 and wave<0.77:
				var spread := 0.27+1.43*(1.0-pow(1.0-wave/0.77,2.0))
				var alpha := (1.0-wave/0.77)*(0.56 if index==0 else 0.33)
				_baked_mark(0,Vector2.ZERO,Vector2.ONE*_radius*spread*1.27,_light(trim,1.88,alpha))
	draw_set_transform(Vector2.ZERO)
	if impact>=0.0 and impact<0.73:
		var arrival := smoothstep(0.0,0.13,impact)
		var opacity := (1.0-smoothstep(0.11,0.73,impact))*_power
		var height := clampf(_radius*2.65,300.0,590.0)
		var spoke := _radius*0.32*(0.76+arrival*0.29)
		if arrival>0.0:
			draw_texture_rect(PantheonArt.combat_mark(3),Rect2(-spoke,-height,spoke*2.0,height*arrival),false,_light(trim,1.95,opacity))
			_baked_mark(0,Vector2(0,-height*(1.0-arrival)),Vector2(spoke*1.40,spoke*0.68),_light(core,1.90,opacity*0.8))
	for index in range(_particle_count):
		var seed := _seeds[index]
		if impact<0.0:
			if index%3==0:
				var orbit := Vector2.from_angle(seed.x+_elapsed*2.3)*Vector2(1,0.5)
				var mark := orbit*(_radius*(0.48+seed.y*0.51))+Vector2(0,-16.0*seed.z)
				_baked_mark(6,mark,Vector2.ONE*(2.0+seed.z*2.4),_light(trim,1.65,0.4+seed.z*0.2))
			continue
		var t := (impact-seed.z*0.17)/(0.50+seed.y*0.49)
		if t<0.0 or t>=1.0:
			continue
		var direction := Vector2.from_angle(seed.x)*Vector2(1.0,0.48)
		var drift := 1.0-pow(1.0-t,2.0)
		var at := direction*(_radius*(0.17+drift*(0.27+seed.y)))-Vector2(0,sin(PI*t)*(41.0+seed.y*151.0))
		var size := (3.0+seed.y*6.2)*(1.0-0.44*t)
		_baked_mark(6 if element=="ember" else 7,at,Vector2(size,size*1.45),_light(trim if index%2 else core,1.65,(1.0-t)*_power*0.79))

func _baked_mark(index: int, at: Vector2, half_size: Vector2, tint: Color) -> void:
	draw_texture_rect(PantheonArt.combat_mark(index),Rect2(at-half_size,half_size*2.0),false,tint)

func _draw_sigils(radius: float, rotation: float, count: int, outer: Color, inner: Color, opacity: float, inset: float) -> void:
	var points := PackedVector2Array()
	for index in range(count + 1):
		var angle := rotation + TAU * index / count
		var tip := Vector2.from_angle(angle) * radius
		points.append(tip)
		if index == count:
			continue
		var sideways := tip.normalized().orthogonal()
		var glyph := tip * 0.939
		draw_line(glyph - sideways * 5.0, glyph * 0.945, _light(inner, 2.05, opacity * 0.83), 2.1, true)
		draw_line(glyph + sideways * 5.0, glyph * 1.014, _light(inner, 1.9, opacity * 0.68), 1.6, true)
		draw_line(glyph * 0.95, glyph * 1.03, _light(inner, 1.9, opacity * 0.63), 1.1, true)
		if index % 2 == 0:
			var remote := Vector2.from_angle(angle + TAU * 4.0 / count) * radius * inset
			draw_line(tip * inset, remote, _light(outer, 2.0, opacity * 0.56), 1.8, true)
	draw_polyline(points, _light(outer, 2.1, opacity * 0.87), 2.1, true)

func _draw_column(elapsed: float, base: Color, accent: Color, core: Color) -> void:
	if elapsed > 0.73:
		return
	var arrival := smoothstep(0.0, 0.13, elapsed)
	var opacity := (1.0 - smoothstep(0.11, 0.73, elapsed)) * _power
	var height := clampf(_radius * 2.65, 300.0, 590.0)
	var bottom := -height * (1.0 - arrival)
	var spoke := _radius * 0.29 * (0.76 + arrival * 0.29)
	for band in range(7, 0, -1):
		var width := spoke * float(band) / 7.0
		var points := PackedVector2Array([Vector2(-width * 0.68,-height), Vector2(width * 0.84,-height),Vector2(width,bottom),Vector2(-width,bottom)])
		var tint := base.lerp(accent, 1.0 - band / 7.0)
		var low := _light(tint, 1.47, opacity * (0.042 + (7 - band) * 0.009))
		var high := _light(tint, 1.35, opacity * 0.009)
		draw_polygon(points, PackedColorArray([high,high,low,low]))
	draw_line(Vector2(0,-height), Vector2(0,bottom), _light(core, 2.02, opacity * 0.68), maxf(2.0,spoke * 0.10), true)
	var threads := 9
	for thread in range(threads):
		var offset := (float(thread)/(threads-1)-0.5) * spoke * 2.32
		var path := PackedVector2Array()
		for point in range(8):
			var t := float(point) / 7.0
			var flicker := sin(point * 2.4 + thread * 0.9 + elapsed * 47.0) * spoke * (0.24 if element != "ember" else 0.085)
			path.append(Vector2(offset + flicker * t, lerpf(-height,bottom,t)))
		draw_polyline(path, _light(accent, 2.15, opacity * 0.31), 1.35, true)
	draw_set_transform(Vector2(0,bottom),0.0,Vector2(1.0,0.55))
	draw_circle(Vector2.ZERO, spoke * 1.23, _light(accent, 1.75, opacity * 0.24), true, -1.0, true)
	draw_arc(Vector2.ZERO, spoke * 1.09, 0.0, TAU, 42, _light(core, 2.1, opacity * 0.73), 2.8, true)
	draw_set_transform(Vector2.ZERO)

func _draw_particles(impact: float, accent: Color, core: Color) -> void:
	for index in range(_particle_count):
		var seed := _seeds[index]
		var direction := Vector2.from_angle(seed.x) * Vector2(1.0,0.48)
		if impact < 0.0:
			if index % 3 == 0:
				var orbit := Vector2.from_angle(seed.x + _elapsed * 2.3) * Vector2(1,0.5)
				var mark := orbit * (_radius * (0.48 + seed.y * 0.51)) + Vector2(0,-16.0 * seed.z)
				draw_circle(mark, 1.25 + seed.z * 1.8, _light(accent, 1.7, 0.35 + seed.z * 0.20), true, -1.0, true)
			continue
		var t := (impact - seed.z * 0.17) / (0.50 + seed.y * 0.49)
		if t < 0.0 or t >= 1.0:
			continue
		var drift := 1.0 - pow(1.0 - t, 2.0)
		var position_on_ring := direction * (_radius * (0.17 + drift * (0.27 + seed.y)))
		var launch_height := sin(PI * t) * (41.0 + seed.y * 151.0)
		var at := position_on_ring + Vector2(0, -launch_height)
		var size := (1.15 + seed.y * 3.4) * (1.0 - 0.44 * t)
		var opacity := (1.0 - t) * _power * 0.76
		if element == "storm" or element == "shadow":
			var tip := at - direction * (8.0 + seed.y * 12.0) + Vector2(0, 4.0)
			var elbow := at.lerp(tip,0.53) + Vector2(sin(seed.x + t * 10.0) * 4.0, -size)
			draw_polyline(PackedVector2Array([tip, elbow, at]), _light(accent,1.85,opacity), 1.5, true)
		else:
			draw_line(at,at - direction * (5.0 + seed.y * 13.0) + Vector2(0,5),_light(accent,1.95,opacity * 0.78),size,true)
		if index % 2 == 0:
			draw_circle(at, size * 0.6, _light(core, 2.0, opacity), true, -1.0, true)

