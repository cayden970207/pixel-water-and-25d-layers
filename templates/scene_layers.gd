extends Node2D
class_name SceneLayers25D

## V2.0 640x360 Walk SDF / Elevation, Depth Occlusion, Water SDF & scene_meta.json Loader
## Supports:
##   - V2.0 walkMap.R continuous Signed Distance Field (R>=128 walkable, 0.5px precision, exact wall normals!)
##   - Automatic Godot 4 NavigationRegion2D baking from unified scene_meta.json nav_polygons
##   - L-key 4-state layer inspector

@export var walk_texture: Texture2D
@export var depth_texture: Texture2D
@export var water_texture: Texture2D
@export var scene_meta_path: String = "res://scene_meta.json"
@export var scene_size := Vector2i(640, 360)
@export var sdf_foot_clearance: float = 1.6

var _walk_img: Image
var _walk_is_sdf: bool = false
var _debug_mode: int = 0 # 0=Off, 1=Walk+SDF, 2=Depth+XRay, 3=Water SDF
var scene_meta: Dictionary = {}

@onready var _debug_overlay: Sprite2D = get_node_or_null("DebugOverlay")
@onready var _debug_label: Label = get_node_or_null("DebugHUD/InfoLabel")


func _ready() -> void:
	if walk_texture:
		_walk_img = walk_texture.get_image()
		if _walk_img.is_compressed():
			_walk_img.decompress()
		_detect_walk_sdf()
	_load_scene_meta()
	if _debug_overlay:
		_debug_overlay.visible = false
	_update_debug_ui()


func _detect_walk_sdf() -> void:
	if _walk_img == null:
		return
	for y in range(0, scene_size.y, 6):
		for x in range(0, scene_size.x, 6):
			var rv := int(round(_walk_img.get_pixel(x, y).r * 255.0))
			if (rv >= 4 and rv <= 124) or (rv >= 132 and rv <= 251):
				_walk_is_sdf = true
				return


func _load_scene_meta() -> void:
	if scene_meta_path.is_empty() or not FileAccess.file_exists(scene_meta_path):
		return
	var txt := FileAccess.get_file_as_string(scene_meta_path)
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		scene_meta = parsed
		_build_nav_region_from_meta()


func _build_nav_region_from_meta() -> void:
	if not scene_meta.has("nav_polygons") or get_node_or_null("AutoNavRegion") != null:
		return
	var polys = scene_meta["nav_polygons"]
	if not (polys is Array) or polys.is_empty():
		return
	var nav_poly := NavigationPolygon.new()
	for loop in polys:
		if not (loop is Array) or loop.size() < 3:
			continue
		var pts := PackedVector2Array()
		for p in loop:
			pts.append(Vector2(float(p[0]), float(p[1])))
		nav_poly.add_outline(pts)
	nav_poly.make_polygons_from_outlines()
	var region := NavigationRegion2D.new()
	region.name = "AutoNavRegion"
	region.navigation_polygon = nav_poly
	add_child(region)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L:
		_debug_mode = (_debug_mode + 1) % (4 if water_texture else 3)
		_update_debug_ui()


func _update_debug_ui() -> void:
	if _debug_overlay:
		if _debug_mode == 0:
			_debug_overlay.visible = false
		elif _debug_mode == 1:
			_debug_overlay.texture = walk_texture
			_debug_overlay.modulate = Color(1.0, 1.0, 1.0, 0.45)
			_debug_overlay.visible = true
		elif _debug_mode == 2:
			_debug_overlay.texture = depth_texture
			_debug_overlay.modulate = Color(1.0, 0.45, 0.95, 0.65)
			_debug_overlay.visible = true
		else:
			_debug_overlay.texture = water_texture
			_debug_overlay.modulate = Color(0.25, 0.95, 1.0, 0.55)
			_debug_overlay.visible = true
	if _debug_label:
		match _debug_mode:
			0: _debug_label.text = "WASD: Move | Shift: Sprint | Click: Walk | L: Toggle V2.0 Layer Inspector"
			1: _debug_label.text = "[L] V2.0 Walk SDF + Elevation (R=SDF@128, G=elev_z*4, B=Surface)"
			2: _debug_label.text = "[L] V2.0 2.5D Depth Map (R=D/2, G=Canopy X-Ray Tag, B=1px Parity)"
			3: _debug_label.text = "[L] Pixel Water SDF Map (R=Archetype, G=Shore SDF, B=Obstacle/Plunge Dist)"


func is_walk_sdf() -> bool:
	return _walk_is_sdf


func sample_walk_sdf(pos: Vector2) -> float:
	if _walk_img == null:
		return 10.0
	if pos.x < 2.0 or pos.x >= float(scene_size.x - 2) or pos.y < 4.0 or pos.y >= float(scene_size.y - 2):
		return -8.0
	var x0 := int(floor(pos.x))
	var y0 := int(floor(pos.y))
	var fx := pos.x - float(x0)
	var fy := pos.y - float(y0)
	var x1 := mini(scene_size.x - 1, x0 + 1)
	var y1 := mini(scene_size.y - 1, y0 + 1)
	var s00 := (_walk_img.get_pixel(x0, y0).r * 255.0 - 128.0) * 0.5
	var s10 := (_walk_img.get_pixel(x1, y0).r * 255.0 - 128.0) * 0.5
	var s01 := (_walk_img.get_pixel(x0, y1).r * 255.0 - 128.0) * 0.5
	var s11 := (_walk_img.get_pixel(x1, y1).r * 255.0 - 128.0) * 0.5
	return lerpf(lerpf(s00, s10, fx), lerpf(s01, s11, fx), fy)


func sample_walk_normal(pos: Vector2) -> Vector2:
	var gx := sample_walk_sdf(pos + Vector2(2.0, 0.0)) - sample_walk_sdf(pos - Vector2(2.0, 0.0))
	var gy := sample_walk_sdf(pos + Vector2(0.0, 2.0)) - sample_walk_sdf(pos - Vector2(0.0, 2.0))
	var v := Vector2(gx, gy)
	return v.normalized() if v.length() > 0.0001 else Vector2.ZERO


func _is_walk_pixel(x: int, y: int) -> bool:
	if _walk_img == null:
		return true
	if x < 2 or x >= scene_size.x - 2 or y < 4 or y >= scene_size.y - 2:
		return false
	return _walk_img.get_pixel(x, y).r >= 0.498


func is_walkable(pos: Vector2) -> bool:
	if _walk_img != null and _walk_is_sdf:
		return sample_walk_sdf(pos) >= sdf_foot_clearance
	var ix := int(round(pos.x))
	var iy := int(round(pos.y))
	return (
		_is_walk_pixel(ix, iy)
		and _is_walk_pixel(ix - 4, iy)
		and _is_walk_pixel(ix + 4, iy)
		and _is_walk_pixel(ix, iy - 2)
		and _is_walk_pixel(ix, iy + 2)
	)


func get_elevation(pos: Vector2) -> float:
	if _walk_img == null:
		return 0.0
	var ix := clampi(int(round(pos.x)), 0, scene_size.x - 1)
	var iy := clampi(int(round(pos.y)), 0, scene_size.y - 1)
	var c := _walk_img.get_pixel(ix, iy)
	if c.r < 0.498:
		return 0.0
	return (c.g * 255.0) * 0.25


func get_surface_id(pos: Vector2) -> int:
	if _walk_img == null:
		return 0
	var ix := clampi(int(round(pos.x)), 0, scene_size.x - 1)
	var iy := clampi(int(round(pos.y)), 0, scene_size.y - 1)
	return int(round(_walk_img.get_pixel(ix, iy).b * 255.0))
