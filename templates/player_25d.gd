extends Node2D

## 2.5D Pixel-Perfect Isometric Character Controller for Godot 4
## Supports:
##   - 8-direction WASD + Shift sprint + left-click move
##   - Smooth 2:1 isometric multi-tangent wall sliding along diagonal railings, bridges & stairs
##   - Slope speed scaling (uphill heavier, downhill lighter)
##   - Per-pixel Depth Map Occlusion uniform (`actor_depth = position.y + elevation_z`)
##   - True 2.5D actor-vs-actor sorting via `z_index`

@export var layers_path: NodePath = NodePath("../..")
@export var walk_speed: float = 48.0
@export var run_speed: float = 84.0
@export var idle_sheet: Texture2D
@export var walk_sheet: Texture2D
@export var cell_size := Vector2i(64, 64)

# Sprite sheet row index mapping: 0=N, 1=NE, 2=E, 3=SE, 4=S, 5=NW, 6=W, 7=SW
const SHEET_DIR_VECS: Array[Vector2] = [
	Vector2(0.0, -0.78),      # 0: N
	Vector2(0.8944, -0.4472), # 1: NE (2:1 iso)
	Vector2(1.0, 0.0),        # 2: E
	Vector2(0.8944, 0.4472),  # 3: SE (2:1 iso)
	Vector2(0.0, 0.78),       # 4: S
	Vector2(-0.8944, -0.4472),# 5: NW (2:1 iso)
	Vector2(-1.0, 0.0),       # 6: W
	Vector2(-0.8944, 0.4472), # 7: SW (2:1 iso)
]

var _layers: SceneLayers25D
var _dir_idx: int = 3 # SE
var _anim_frame: int = 0
var _anim_timer: float = 0.0
var _moving: bool = false
var _has_target: bool = false
var _target_pos: Vector2 = Vector2.ZERO

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	_layers = get_node_or_null(layers_path) as SceneLayers25D
	_sprite.region_enabled = true
	_update_sprite_frame()
	_sync_depth()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var click_pos := get_global_mouse_position()
		if _layers == null or _layers.is_walkable(click_pos):
			_target_pos = click_pos
			_has_target = true


func _physics_process(delta: float) -> void:
	var ix := int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var iy := int(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - int(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	var is_running := Input.is_key_pressed(KEY_SHIFT)
	var spd := run_speed if is_running else walk_speed
	var vel := Vector2.ZERO
	var want_move := false

	if ix != 0 or iy != 0:
		_has_target = false
		want_move = true
		if ix == 0 and iy == -1: _dir_idx = 0
		elif ix == 1 and iy == -1: _dir_idx = 1
		elif ix == 1 and iy == 0: _dir_idx = 2
		elif ix == 1 and iy == 1: _dir_idx = 3
		elif ix == 0 and iy == 1: _dir_idx = 4
		elif ix == -1 and iy == -1: _dir_idx = 5
		elif ix == -1 and iy == 0: _dir_idx = 6
		elif ix == -1 and iy == 1: _dir_idx = 7
		vel = SHEET_DIR_VECS[_dir_idx] * spd
	elif _has_target:
		var diff := _target_pos - position
		var dist := diff.length()
		if dist < 2.5:
			_has_target = false
		else:
			want_move = true
			var ang := atan2(diff.y * 1.35, diff.x)
			var sector := int(round(((PI * 0.5 - ang) / (PI * 0.25)) + 8.0)) % 8
			var sector_to_row := [0, 1, 2, 3, 4, 7, 6, 5]
			_dir_idx = sector_to_row[sector]
			vel = diff.normalized() * min(spd, dist / max(delta, 0.0001))

	var moved := false
	if want_move:
		var surf_id := _layers.get_surface_id(position) if _layers else 0
		var surf_scale := 0.88 if surf_id == 240 else 1.0
		var cur_z := _layers.get_elevation(position) if _layers else 0.0
		var probe_z := _layers.get_elevation(position + vel * delta) if _layers else 0.0
		var dz := probe_z - cur_z
		var slope_scale := (0.84 if dz > 0.15 else (0.94 if dz < -0.15 else 1.0)) * surf_scale
		var step := vel * delta * slope_scale
		var next_pos := position + step

		if _layers == null or _layers.is_walkable(next_pos):
			position = next_pos
			moved = true
		elif _layers.is_walk_sdf():
			# V2.0 SDF Gradient-Normal Wall Sliding + Doorway Corner Assist + Auto Depenetration
			var mag := step.length()
			var n := _layers.sample_walk_normal(next_pos)
			if n == Vector2.ZERO:
				n = _layers.sample_walk_normal(position)
			if n != Vector2.ZERO:
				var vn := step.dot(n)
				var slide := step - (n * vn if vn < 0.0 else Vector2.ZERO)
				if slide.length() > mag * 0.18 and _layers.is_walkable(position + slide):
					position += slide
					moved = true
				elif mag > 0.01:
					var u := step / mag
					var perp := Vector2(-u.y, u.x)
					var l_sdf := _layers.sample_walk_sdf(next_pos + perp * 6.0)
					var r_sdf := _layers.sample_walk_sdf(next_pos - perp * 6.0)
					if l_sdf >= 2.2 or r_sdf >= 2.2:
						var sgn := 1.0 if l_sdf >= r_sdf else -1.0
						var cand := position + (u * 0.45 + perp * sgn * 0.85) * mag
						if _layers.is_walkable(cand):
							position = cand
							moved = true
				if not moved:
					var cur_sdf := _layers.sample_walk_sdf(position)
					if cur_sdf < 1.8:
						var pushed := position + n * 1.2
						if _layers.sample_walk_sdf(pushed) > cur_sdf:
							position = pushed
			if not moved:
				_has_target = false
		else:
			var mag := step.length()
			var cands: Array[Vector2] = [
				Vector2(next_pos.x, position.y),
				Vector2(position.x, next_pos.y),
				position + Vector2(step.x * 0.85, step.x * 0.425),
				position + Vector2(step.x * 0.85, -step.x * 0.425),
				position + Vector2(step.y * 1.4, step.y * 0.7),
				position + Vector2(-step.y * 1.4, step.y * 0.7),
				position + Vector2(mag * 0.65, mag * 0.325),
				position + Vector2(-mag * 0.65, -mag * 0.325),
				position + Vector2(mag * 0.65, -mag * 0.325),
				position + Vector2(-mag * 0.65, mag * 0.325),
			]
			var best_pos := position
			var best_dot := 0.08 * mag * mag
			for c in cands:
				var d := (c - position).dot(step)
				if d > best_dot and _layers.is_walkable(c):
					best_dot = d
					best_pos = c
					moved = true
			if moved:
				position = best_pos
			else:
				_has_target = false

	if not _moving and moved:
		_anim_frame = 0
		_anim_timer = 0.0
	_moving = moved

	var frame_dur := (0.08 if is_running else 0.12) if moved else 0.15
	_anim_timer += delta
	if _anim_timer >= frame_dur:
		_anim_timer -= frame_dur
		_anim_frame = (_anim_frame + 1) % 8

	_update_sprite_frame()
	_sync_depth()


func _update_sprite_frame() -> void:
	_sprite.texture = walk_sheet if (_moving and walk_sheet) else idle_sheet
	_sprite.region_rect = Rect2(_anim_frame * cell_size.x, _dir_idx * cell_size.y, cell_size.x, cell_size.y)


func _sync_depth() -> void:
	var elev := _layers.get_elevation(position) if _layers else 0.0
	var sort_d := position.y + elev
	z_index = int(round(sort_d))
	var mat := _sprite.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("actor_depth", sort_d)
		mat.set_shader_parameter("is_player", true)
		mat.set_shader_parameter("depth_v2", true)
