class_name PantheonTerrain
extends Node2D

const HALF_TILE := Vector2(32,16)
const DIAMOND := [Vector2(-32,0),Vector2(0,-16),Vector2(32,0),Vector2(0,16)]
const SHORE_EDGES := [[1,2],[2,3],[3,0],[0,1]]
const CARDINAL := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const GROUND_EXPOSURE := 1.18
const DRAW_BUFFER := Vector2(130,96)
const WATER_SHADER := preload("res://assets/pantheon-native/WorldWaterRipple.gdshader")
const DETAIL_ATLAS := preload("res://assets/pantheon-native/world-ground-detail.webp")
const BIOMES := {"coast":0,"forest":1,"frost":2,"desert":3,"mountain":4,"swamp":5,"volcanic":6,"ruins":7,
	"autumn":8,"jungle":9,"steppe":10,"marsh":11}
const PALETTES := {
	"harbor":["#1c1c25","#282530","#17242d"], "bamboo":["#172220","#202529","#16252f"],
	"crypt":["#241e2c","#272230","#151c2d"], "lava":["#26191e","#2c2129","#261420"],
	"abyss":["#221d30","#28223a","#16182a"],
}

class GroundDetails:
	var origin := Vector2.ZERO
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()

	func vertex(point: Vector2, color: Color) -> void:
		vertices.append(origin+point)
		colors.append(color)

	func triangle_fan(shape: PackedVector2Array, color: Color) -> void:
		var first := vertices.size()
		for point in shape:
			vertex(point,color)
		for i in range(1,shape.size()-1):
			indices.append(first)
			indices.append(first+i)
			indices.append(first+i+1)

	func line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
		var tangent := from.direction_to(to).orthogonal()
		var inner := tangent*maxf(0.12,(width-0.8)*0.5)
		var outer := tangent*(width*0.5+0.4)
		var first := vertices.size()
		var clear := Color(color,0.0)
		vertex(from-outer,clear)
		vertex(to-outer,clear)
		vertex(from-inner,color)
		vertex(to-inner,color)
		vertex(from+inner,color)
		vertex(to+inner,color)
		vertex(from+outer,clear)
		vertex(to+outer,clear)
		for strip in range(0,6,2):
			indices.append(first+strip)
			indices.append(first+strip+1)
			indices.append(first+strip+2)
			indices.append(first+strip+1)
			indices.append(first+strip+3)
			indices.append(first+strip+2)

	func fleck(at: Vector2, radius: float, color: Color) -> void:
		var first := vertices.size()
		vertex(at+Vector2(-radius,0),color)
		vertex(at+Vector2(0,-radius),color)
		vertex(at+Vector2(radius,0),color)
		vertex(at+Vector2(0,radius),color)
		indices.append(first)
		indices.append(first+1)
		indices.append(first+2)
		indices.append(first)
		indices.append(first+2)
		indices.append(first+3)

var _details: GroundDetails
var region: Dictionary = {}
var flags := PackedByteArray()
var navigator := AStarGrid2D.new()
var world_width := 0
var world_height := 0
var _center := Vector2i(-999,-999)
var _draw_extent := Vector2.ZERO
var _colors: Array[Color] = []
var _neighbors: Array[Dictionary] = []
var _ground_canvas := RID()
var _batch_canvas := RID()
var _bake_views: Array[SubViewport] = []
var _bake_canvases: Array[RID] = []
var _baked_floor: Sprite2D
var _presented_bake := -1
var _baking := false
var _region_revision := 0
var _camera_zoom := 1.0
var _water_canvas := RID()
var _water_material := ShaderMaterial.new()
var _fog: Array[Sprite2D]=[]
var _fog_at:=0
var _light := Color.WHITE

func _ready() -> void:
	_ground_canvas=RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_ground_canvas,get_canvas_item())
	RenderingServer.canvas_item_set_draw_behind_parent(_ground_canvas,true)
	_water_canvas=RenderingServer.canvas_item_create()
	_water_material.shader=WATER_SHADER
	RenderingServer.canvas_item_set_parent(_water_canvas,get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(_water_canvas,1)
	RenderingServer.canvas_item_set_material(_water_canvas,_water_material.get_rid())
	if OS.has_feature("web"):
		_baked_floor=Sprite2D.new()
		_baked_floor.centered=false
		_baked_floor.hide()
		add_child(_baked_floor)
		for index in range(2):
			var view := SubViewport.new()
			view.disable_3d=true
			view.transparent_bg=true
			view.world_2d=World2D.new()
			view.render_target_update_mode=SubViewport.UPDATE_DISABLED
			add_child(view)
			var layer := RenderingServer.canvas_item_create()
			RenderingServer.canvas_item_set_parent(layer,view.world_2d.canvas)
			_bake_views.append(view)
			_bake_canvases.append(layer)
	for i in range(7):
		var wisp:=Sprite2D.new()
		wisp.texture=PantheonArt.halo()
		wisp.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		wisp.scale=Vector2(3.2+float(i%3)*0.6,0.44+float(i%4)*0.13)
		wisp.hide()
		add_child(wisp)
		_fog.append(wisp)

func _exit_tree() -> void:
	if _ground_canvas.is_valid():
		RenderingServer.free_rid(_ground_canvas)
		_ground_canvas=RID()
	if _water_canvas.is_valid():
		RenderingServer.free_rid(_water_canvas)
		_water_canvas=RID()
	for layer in _bake_canvases:
		RenderingServer.free_rid(layer)
	_bake_canvases.clear()

static func project(tile: Vector2) -> Vector2:
	return Vector2((tile.x-tile.y)*HALF_TILE.x,(tile.x+tile.y)*HALF_TILE.y)

static func unproject(screen_point: Vector2) -> Vector2:
	return Vector2((screen_point.x/HALF_TILE.x+screen_point.y/HALF_TILE.y)*0.5,
		(screen_point.y/HALF_TILE.y-screen_point.x/HALF_TILE.x)*0.5)

func load_region(record: Dictionary) -> void:
	region = record
	_region_revision+=1
	if _baked_floor!=null:
		_baked_floor.hide()
	world_width = int(region.width)
	world_height = int(region.height)
	flags = GameDatabase.decode_flags(region)
	_colors = _palette(record)
	_light=Color("#cbcce4") if record.get("zone")=="SAFE_ZONE" else Color("#d1dfd2") if record.get("theme") in ["coast","forest","swamp","marsh","jungle"] else Color("#ddd1db")
	_neighbors.clear()
	for gate: Dictionary in region.get("portals",[]):
		if gate.get("mode")!="boundary":
			continue
		var other: Dictionary = GameDatabase.map_index.get(gate.to,{})
		if other.is_empty():
			continue
		var shift := Vector2(float(gate.x)-float(gate.toX),float(gate.y)-float(gate.toY))
		var along: Vector2 = {"east":Vector2.RIGHT,"west":Vector2.LEFT,"north":Vector2.UP,"south":Vector2.DOWN}.get(gate.direction,Vector2.ZERO)
		_neighbors.append({"map":other,"shift":shift+along,"flags":GameDatabase.decode_flags(other),"colors":_palette(other)})
	navigator.region = Rect2i(0,0,world_width,world_height)
	navigator.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	navigator.update()
	for y in range(world_height):
		for x in range(world_width):
			if not walkable(Vector2(x,y)):
				navigator.set_point_solid(Vector2i(x,y))
	_center = Vector2i(GameDatabase.point(region.spawn))
	_draw_extent=Vector2.ZERO
	queue_redraw()

func light_tone() -> Color:
	return _light

func set_close_camera(value: float) -> void:
	if not is_equal_approx(value,_camera_zoom):
		_camera_zoom=value
		_draw_extent=Vector2.ZERO
		queue_redraw()

func _palette(record: Dictionary) -> Array[Color]:
	var values: Array[Color] = []
	for hex: String in PALETTES.get(record.get("core",{}).get("dress"),PALETTES.bamboo):
		values.append(Color(hex))
	return values

func flag(tile: Vector2) -> int:
	var coord := Vector2i(tile.round())
	if coord.x < 0 or coord.y < 0 or coord.x >= world_width or coord.y >= world_height:
		return GameDatabase.BLOCKED
	return flags[coord.y*world_width+coord.x]

func walkable(tile: Vector2) -> bool:
	return (flag(tile) & GameDatabase.WALKABLE) != 0

func safe(tile: Vector2) -> bool:
	return (flag(tile) & GameDatabase.SAFE) != 0

func harbor_water(tile: Vector2) -> bool:
	return region.get("theme")=="coast" and not walkable(tile) and _water_cluster(flags,Vector2i(tile.round()),Vector2i(world_width,world_height))

func path_between(start: Vector2, finish: Vector2) -> Array[Vector2i]:
	var begin := Vector2i(nearest_walkable(start))
	var end := Vector2i(nearest_walkable(finish))
	if not navigator.is_in_boundsv(begin) or not navigator.is_in_boundsv(end):
		return []
	return navigator.get_id_path(begin,end,true)

func nearest_walkable(at: Vector2) -> Vector2:
	var center := Vector2(at.round())
	if walkable(center):
		return center
	for radius in range(1,9):
		for dy in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var candidate := center+Vector2(dx,dy)
				if walkable(candidate):
					return candidate
	return GameDatabase.point(region.get("spawn",{}),center)

func step(at: Vector2, direction: Vector2, amount: float) -> Vector2:
	var movement := direction*amount
	var desired := at+movement
	if walkable(desired):
		return desired
	var horizontal := at+Vector2(movement.x,0)
	if walkable(horizontal):
		return horizontal
	var vertical := at+Vector2(0,movement.y)
	return vertical if walkable(vertical) else at

func _process(_delta: float) -> void:
	if region.is_empty():
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var focus := camera.get_screen_center_position()
	var extent := get_viewport_rect().size/_camera_zoom
	_update_mist(focus,extent)
	var difference := (focus-project(Vector2(_center))).abs()
	if difference.x>DRAW_BUFFER.x or difference.y>DRAW_BUFFER.y or extent!=_draw_extent:
		var now := Vector2i(unproject(focus).round())
		_center = now
		_draw_extent=extent
		queue_redraw()

func _update_mist(focus: Vector2, extent: Vector2) -> void:
	var now:=Time.get_ticks_msec()
	if now<_fog_at:
		return
	_fog_at=now+68
	var time:=now*0.001
	var tone:=Color("#86a4ad") if region.get("theme") in ["coast","forest","frost","swamp","marsh"] else Color("#a6949e")
	for i in range(_fog.size()):
		var sprite:=_fog[i]
		var drift:=fposmod(time*(0.034+float(i%3)*0.008)+i*0.618,1.0)
		sprite.position=focus+Vector2((drift-0.5)*(extent.x+360.0),sin(time*0.23+i*2.38)*29.0+(float(i%5)*0.21-0.41)*extent.y)
		sprite.modulate=Color(tone,sin(drift*PI)*(0.038+float(i%3)*0.015))
		sprite.show()

func _draw() -> void:
	if region.is_empty() or _colors.size() != 3:
		return
	if _baking:
		return
	_batch_canvas=_ground_canvas
	var detail_layer := get_canvas_item()
	var bake_index := -1
	var bake_density := 1.0
	var bake_origin := Vector2.ZERO
	var box := get_viewport_rect().size/_camera_zoom+DRAW_BUFFER*2.0
	if _baked_floor!=null:
		bake_index=1 if _presented_bake==0 else 0
		var bake_bounds := Rect2(project(Vector2(_center))-box*0.5,box).grow(36.0)
		bake_origin=bake_bounds.position.floor()
		bake_density=minf(_camera_zoom,sqrt(2048000.0/(bake_bounds.size.x*bake_bounds.size.y)))
		_bake_views[bake_index].size=Vector2i((bake_bounds.size*bake_density).ceil())
		_batch_canvas=_bake_canvases[bake_index]
		detail_layer=_batch_canvas
		RenderingServer.canvas_item_set_transform(_batch_canvas,Transform2D(0,Vector2.ONE*bake_density,0,-bake_origin*bake_density))
	RenderingServer.canvas_item_clear(_batch_canvas)
	RenderingServer.canvas_item_clear(_water_canvas)
	_details=GroundDetails.new()
	var radius := maxi(12,ceili((box.x/64.0+box.y/32.0)*0.65))
	if region.get("theme")=="coast":
		var water_backdrop := Rect2(project(Vector2(_center))-box*0.5,box).grow(150.0)
		RenderingServer.canvas_item_add_rect(_batch_canvas,water_backdrop,Color("#102329"))
	_draw_chunk(region,flags,_colors,Vector2.ZERO,radius)
	for item in _neighbors:
		_draw_chunk(item.map,item.flags,item.colors,item.shift,radius)
	if not _details.vertices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(detail_layer,_details.indices,_details.vertices,_details.colors)
	_details=null
	if bake_index>=0:
		_baking=true
		_bake_views[bake_index].render_target_update_mode=SubViewport.UPDATE_ONCE
		_present_bake(bake_index,bake_origin,bake_density,_region_revision,_center)

func _present_bake(index: int, at: Vector2, density: float, revision: int, center: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	_baking=false
	if revision==_region_revision:
		_presented_bake=index
		_baked_floor.texture=_bake_views[index].get_texture()
		_baked_floor.position=at
		_baked_floor.scale=Vector2.ONE/density
		_baked_floor.show()
	if revision!=_region_revision or center!=_center or _draw_extent==Vector2.ZERO:
		queue_redraw()

func _draw_chunk(record: Dictionary, masks: PackedByteArray, colors: Array[Color], shift: Vector2, radius: int) -> void:
	var width := int(record.width)
	var height := int(record.height)
	var center := _center-Vector2i(shift)
	var start_x := maxi(0,center.x-radius)
	var stop_x := mini(width,center.x+radius+1)
	var start_y := maxi(0,center.y-radius)
	var stop_y := mini(height,center.y+radius+1)
	var scene_texture := PantheonArt.texture("world-ground.webp")
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	var base_colors := PackedColorArray()
	var atlas_colors := PackedColorArray()
	var atlas_uvs := PackedVector2Array()
	var detail_colors := PackedColorArray()
	var detail_uvs := PackedVector2Array()
	var water_vertices := PackedVector2Array()
	var water_indices := PackedInt32Array()
	var water_colors := PackedColorArray()
	var screen_center := project(Vector2(_center))
	var box := get_viewport_rect().size/_camera_zoom+DRAW_BUFFER*2.0
	var bounds := Rect2(screen_center-box*0.5,box).grow(76.0)
	var biome := int(BIOMES.get(record.get("theme","forest"),1))
	var safe_zone: bool = record.get("zone","")=="SAFE_ZONE"
	var dungeon: bool = record.get("kind","")=="dungeon"
	var spawn := GameDatabase.point(record.spawn)
	var layout: Dictionary = record.get("layout",{})
	var lowland := not dungeon and biome in [0,1,5,11]
	var is_bamboo: bool = record.get("core",{}).get("dress")=="bamboo"
	var waypoints: Array = layout.get("waypoints",[])
	var trail_end := spawn+Vector2(12,0)
	if not waypoints.is_empty() and GameDatabase.point(waypoints[0])!=spawn:
		trail_end=GameDatabase.point(waypoints[0])
	var dock_sites: Array[Vector2] = []
	for facility: Dictionary in layout.get("facilities",[]):
		if facility.kind in ["ship","smuggler"]:
			dock_sites.append(GameDatabase.point(facility.approach))
	var carpet_starts: Array[Vector2] = [spawn]
	for marker: Dictionary in layout.get("bossAnchors",[]):
		carpet_starts.append(GameDatabase.point(marker))
	for y in range(start_y,stop_y):
		for x in range(start_x,stop_x):
			var tile := Vector2(x,y)
			var at := project(tile+shift)
			if not bounds.has_point(at):
				continue
			var mask := masks[y*width+x]
			var roll := posmod(x*167+y*233+x*y*31+int(record.seed),131)
			var open := (mask & GameDatabase.WALKABLE)!=0
			var near_pond := is_bamboo and tile.distance_squared_to(trail_end+Vector2(0,8))<125.0
			var dock := false
			var dock_shore := false
			var dock_side := 0
			for site in dock_sites:
				if absf(tile.x-site.x)<=5.0 and tile.y>=site.y and tile.y<=site.y+9.0:
					dock_shore=true
				if absf(tile.x-site.x)<=1.0 and absf(tile.y-site.y)<=3.0:
					dock=true
					dock_side=signi(roundi(tile.x-site.x))
			var water := not open and lowland and (biome in [0,5,11] or near_pond or dock_shore)
			if water:
				water=_water_cluster(masks,Vector2i(tile),Vector2i(width,height))
			var urban_center := safe_zone and tile.distance_squared_to(spawn)<1024.0
			var track := is_bamboo and not safe_zone and tile.distance_squared_to(Geometry2D.get_closest_point_to_segment(tile,spawn,trail_end))<2.9+roll*0.012
			var paved := not water and not dock and (urban_center or (open and (track or ((mask & GameDatabase.SAFE)!=0 and not safe_zone and biome!=2))))
			var base := colors[1] if (mask & GameDatabase.SAFE) else colors[0]
			if not open:
				base = colors[2] if not (mask & GameDatabase.SAFE) else colors[1].darkened(0.30)
			base = base.lightened((roll-65)*0.00050)
			var exposure := GROUND_EXPOSURE if not dungeon else 1.0
			if water:
				base=Color("#14272b").lerp(Color("#213941"),float(roll)/205.0)
			elif lowland and not paved:
				base=base.lerp(Color("#29362b"),0.25+float(roll)/430.0)
			var vertex := vertices.size()
			var floor_color := Color(base*exposure,1.0)
			for corner: Vector2 in DIAMOND:
				vertices.append(at+corner)
				base_colors.append(floor_color)
			indices.append(vertex)
			indices.append(vertex+1)
			indices.append(vertex+2)
			indices.append(vertex)
			indices.append(vertex+2)
			indices.append(vertex+3)
			if scene_texture!=null:
				var surface := 15 if dungeon else (7 if paved else (6 if biome in [3,4,6,10] else biome))
				if water:
					surface=13
				elif not open and not dungeon and not paved:
					surface=14 if biome==6 else 4
				var sample := Vector2(float(surface%4),floorf(float(surface)/4.0))*0.25+Vector2(0.002,0.002)
				sample+=Vector2(posmod(x,4),posmod(y,4))*0.0615
				atlas_uvs.append(sample+Vector2(0,0.0615))
				atlas_uvs.append(sample)
				atlas_uvs.append(sample+Vector2(0.0615,0))
				atlas_uvs.append(sample+Vector2(0.0615,0.0615))
				var tint := Color(0.51,0.48,0.58,0.88) if paved else Color(0.54,0.47,0.55,0.83)
				if lowland and not paved:
					tint=Color(0.47,0.53,0.45,0.81)
				if surface==13:
					tint=Color(0.35,0.49,0.54,0.71)
				var overlay := Color(tint*exposure,tint.a)
				for corner in range(4):
					atlas_colors.append(overlay)
			var natural := lowland and not water and not dock
			var material_color := Color(0.78,0.80,0.87,0.90) if paved else Color(0.70,0.79,0.74,0.80)
			if not natural and not paved:
				material_color.a=0.0
			var edge_moss := natural and not paved and not open
			if edge_moss:
				material_color.a=0.63
			var phase_x := x+int(shift.x)*3
			var phase_y := y+int(shift.y)*3
			var u := Vector2(_material_uv(phase_x,8),_material_uv(phase_x+1,8))
			var v := Vector2(_material_uv(phase_y,8),_material_uv(phase_y+1,8))
			var half := 0.0 if paved else 0.5
			u=u*0.494+Vector2.ONE*(half+0.003)
			v=v*0.992+Vector2.ONE*0.004
			var surface_uv := [Vector2(u.x,v.y),Vector2(u.x,v.x),Vector2(u.y,v.x),Vector2(u.y,v.y)]
			for i in range(4):
				var vertex_tone := material_color
				var broad := sin((at.x+DIAMOND[i].x)*0.007+cos((at.y+DIAMOND[i].y)*0.018))*0.085
				vertex_tone=Color(vertex_tone.r+broad,vertex_tone.g+broad,vertex_tone.b+broad,vertex_tone.a)
				detail_colors.append(vertex_tone)
				detail_uvs.append(surface_uv[i])
			if water:
				var start := water_vertices.size()
				for corner: Vector2 in DIAMOND:
					water_vertices.append(at+corner)
					water_colors.append(Color(1,1,1,0.30))
				water_indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
			if dock and open:
				_details.origin=at
				_draw_boardwalk(roll,dock_side)
			elif water:
				_details.origin=at
				_draw_shallows(masks,Vector2i(tile),Vector2i(width,height),roll)
			elif paved and roll<33:
				_details.origin=at
				_draw_moss(roll,near_pond or biome==0)
			elif open and roll<30:
				_details.origin=at
				if lowland:
					_draw_moss(roll,near_pond)
				else:
					_draw_fracture(roll)
			if open:
				for center_at: Vector2 in carpet_starts:
					var offset := Vector2(x,y)-center_at
					var axis_width := absf(offset.x)
					if axis_width<=1.0 and absf(offset.y)<= (7.0 if safe_zone else 4.0):
						_details.origin=at
						_draw_carpet(axis_width,roundi(offset.y),safe_zone)
						break
	if not vertices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_batch_canvas,indices,vertices,base_colors)
		if scene_texture!=null:
			RenderingServer.canvas_item_add_triangle_array(_batch_canvas,indices,vertices,atlas_colors,atlas_uvs,PackedInt32Array(),PackedFloat32Array(),scene_texture.get_rid())
		RenderingServer.canvas_item_add_triangle_array(_batch_canvas,indices,vertices,detail_colors,detail_uvs,PackedInt32Array(),PackedFloat32Array(),DETAIL_ATLAS.get_rid())
	if not water_vertices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_water_canvas,water_indices,water_vertices,water_colors,water_vertices)

func _material_uv(coord: int, period: int) -> float:
	return 1.0-absf(1.0-float(posmod(coord,period*2))/float(period))

func _water_cluster(masks: PackedByteArray, tile: Vector2i, extent: Vector2i) -> bool:
	var blocked := 0
	for direction: Vector2i in CARDINAL:
		var near := tile+direction
		if near.x<0 or near.x>=extent.x or near.y<0 or near.y>=extent.y or (masks[near.y*extent.x+near.x] & GameDatabase.WALKABLE)==0:
			blocked+=1
	return blocked>=2

func _draw_boardwalk(seed: int, side: int) -> void:
	_details.triangle_fan(PackedVector2Array(DIAMOND),Color("#30282adf"))
	for plank in range(5):
		var left: Vector2 = DIAMOND[0].lerp(DIAMOND[1],plank/5.0)
		var right: Vector2 = DIAMOND[3].lerp(DIAMOND[2],plank/5.0)
		var grain := Color("#483b34").lerp(Color("#625248"),posmod(seed+plank*7,26)/26.0)
		_details.line(left+Vector2(3,-1.5),right+Vector2(3,-1.5),grain,3.2)
		_details.line(left,right,Color("#171922b8"),1.0)
	if side!=0:
		var edge := 0 if side<0 else 2
		var start: Vector2 = DIAMOND[edge]
		var end: Vector2 = DIAMOND[edge+1]
		_details.line(start,end,Color("#96826a"),2.0)
		_details.fleck(start.lerp(end,0.28),1.65,Color("#c1a379"))

func _draw_shallows(masks: PackedByteArray, tile: Vector2i, extent: Vector2i, seed: int) -> void:
	for i in range(CARDINAL.size()):
		var near: Vector2i = tile+CARDINAL[i]
		if near.x<0 or near.x>=extent.x or near.y<0 or near.y>=extent.y:
			continue
		if (masks[near.y*extent.x+near.x] & GameDatabase.WALKABLE)==0:
			continue
		var edge: Array = SHORE_EDGES[i]
		var a: Vector2 = DIAMOND[edge[0]]
		var b: Vector2 = DIAMOND[edge[1]]
		_details.line(a*0.91,b*0.91,Color("#7d9c8e40"),2.6)
		_details.line(a.lerp(b,0.12)*0.79,a.lerp(b,0.65)*0.79,Color("#b6d4c43f"),0.8)
	if seed%3==0:
		var start := Vector2(-12+seed%11,-3+seed%8)
		_details.line(start,start+Vector2(12+seed%7,0),Color("#bde0db38"),0.9)
		_details.line(start+Vector2(5,3),start+Vector2(13,3),Color("#6da6a53b"),0.8)

func _draw_moss(seed: int, wet: bool) -> void:
	var center := Vector2(seed%17-8,seed%7-3)
	var patch := PackedVector2Array([Vector2(-16,0),Vector2(-7,-4),Vector2(2,-5),Vector2(15,-1),Vector2(10,4),Vector2(-3,6)])
	for i in range(patch.size()):
		patch[i]+=center
	_details.triangle_fan(patch,Color("#4e6a3d59"))
	for i in range(3):
		var fleck := center+Vector2(i*7-7,(i+seed)%4-2)
		_details.fleck(fleck,1.3,Color("#9ba25f5e"))
	if wet:
		_details.line(center+Vector2(-10,3),center+Vector2(8,3),Color("#9ec9bd61"),1.4)

func _draw_fracture(seed: int) -> void:
	var side := 1.0 if seed % 2 == 0 else -1.0
	var center := Vector2(seed % 9 - 4,seed % 3)
	var cut := PackedVector2Array([Vector2(-20-seed%7,3+seed%3)*Vector2(side,1),
		Vector2(-11,seed%5-2)*Vector2(side,1),center,Vector2(5+seed%4,-3),Vector2(13+seed%6,-4-seed%4)])
	for i in range(1,cut.size()):
		_details.line(cut[i-1],cut[i],Color("#120d18af"),2.65)
	_details.line(center,center+Vector2(6,7),Color("#100e17b5"),1.35)
	if seed<7:
		for i in range(1,cut.size()):
			_details.line(cut[i-1],cut[i],Color(0.82,0.22+seed*0.013,0.12,0.37),0.95)
		_details.line(center,center+Vector2(5,6),Color("#c54b365e"),0.85)

func _draw_carpet(column: float, row: int, sanctuary: bool) -> void:
	var tone := Color(1.22,0.48,0.21,0.82) if sanctuary else Color(0.74,0.35,1.48,0.83)
	_details.triangle_fan(PackedVector2Array([Vector2(-31,0),Vector2(0,-15),Vector2(31,0),Vector2(0,15)]),Color("#180e23ab"))
	if column==0.0:
		var center := PackedVector2Array([Vector2(-11,0),Vector2(0,-8),Vector2(11,0),Vector2(0,8),Vector2(-11,0)])
		for i in range(1,center.size()):
			_details.line(center[i-1],center[i],Color(tone,0.24),5.5)
		for i in range(1,center.size()):
			_details.line(center[i-1],center[i],tone,1.4)
		if row % 2 == 0:
			_details.line(Vector2(0,-4),Vector2(0,4),Color("#ffcba5"),1.35)
			_details.fleck(Vector2.ZERO,1.1,Color("#fff3dc"))
	else:
		_details.line(Vector2(-22,0),Vector2(0,12),Color(tone,0.36),1.35)
		_details.line(Vector2(0,12),Vector2(22,0),Color(tone,0.36),1.35)

