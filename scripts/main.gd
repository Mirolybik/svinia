extends Node3D
## «Единорог-свинья: Конфетный лес» — демо-уровень.
## Строит волшебный лес по мотивам видео: парящие острова, грибы-платформы,
## домик на дереве, закатное небо и туман, и управляет правилами игры.

const PlayerScript = preload("res://scripts/player.gd")
const CandyScript = preload("res://scripts/candy.gd")
const HudScript = preload("res://scripts/hud.gd")

const SPAWN_POS := Vector3(0.0, 0.15, 9.0)

# Точки конфеток (центр леденца в мировых координатах)
var CANDY_POSITIONS: Array[Vector3] = [
	Vector3(2.5, 1.3, 9.0),
	Vector3(-2.5, 1.3, 7.0),
	Vector3(0.0, 1.3, 3.6),
	Vector3(-1.8, 2.55, 1.0),
	Vector3(-0.5, 3.9, -4.5),
	Vector3(-2.8, 5.0, -7.0),
	Vector3(-5.0, 5.2, -10.3),
	Vector3(-4.0, 6.5, -16.5),
	Vector3(-5.8, 6.5, -20.5),
	Vector3(3.5, 6.5, -20.0),
	Vector3(0.8, 6.5, -17.5),
	Vector3(-1.5, 12.0, -23.5),
	Vector3(6.5, 7.7, -13.6),
	Vector3(8.0, 8.9, -18.5),
	Vector3(6.5, 10.2, -24.5),
	Vector3(5.5, 11.0, -28.0),
	Vector3(4.7, 12.1, -31.0),
	Vector3(3.7, 13.0, -34.0),
	Vector3(2.0, 13.4, -38.0),
	Vector3(4.5, 13.3, -39.0),
]

var CANDY_STYLES := [
	[Color(1.0, 0.35, 0.65), Color(1.0, 0.95, 0.88)],
	[Color(1.0, 0.80, 0.25), Color(1.0, 0.97, 0.88)],
	[Color(0.30, 0.78, 1.0), Color(1.0, 0.97, 0.95)],
	[Color(0.66, 0.40, 1.0), Color(1.0, 0.95, 0.88)],
	[Color(0.42, 0.88, 0.45), Color(1.0, 0.97, 0.88)],
	[Color(1.0, 0.52, 0.24), Color(1.0, 0.96, 0.85)],
]

var player: CharacterBody3D
var hud: CanvasLayer
var _total := 0
var _collected := 0
var _won := false
var _start_msec := 0
var _prev_flying := false
var _depleted_toast_shown := false
var _sfx_collect: AudioStreamPlayer
var _sfx_win: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _enter_tree() -> void:
	_register_actions()


func _register_actions() -> void:
	var bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"fly": [KEY_SHIFT],
		"descend": [KEY_CTRL],
		"restart": [KEY_R],
	}
	for action in bindings.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.3)
		elif InputMap.action_get_events(action).size() > 0:
			continue
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_environment()
	_build_ground_mist()
	_build_route()
	_build_background()
	_spawn_player()
	_spawn_candies()
	_build_hud()
	_build_sfx()
	_start_msec = Time.get_ticks_msec()


# ============================================================
#  МАТЕРИАЛЫ И ПРИМИТИВЫ
# ============================================================

func _mat(color: Color, roughness := 0.85, emission := Color(0, 0, 0), emission_energy := 0.0, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m


func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m


func _sphere(r: float, segments := 20) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segments
	m.rings = int(max(6, segments / 2))
	return m


func _cyl(top_r: float, bot_r: float, h: float, segments := 18) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segments
	m.rings = 1
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _cyls(body: StaticBody3D, radius: float, height: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


func _boxs(body: StaticBody3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)


func _static_body(pos: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	return b


# ============================================================
#  ОКРУЖЕНИЕ: НЕБО, СВЕТ, ТУМАН
# ============================================================

func _build_environment() -> void:
	var sun_dir := Vector3(0.34, 0.30, -1.0).normalized()

	# --- направленный свет (закатное солнце) ---
	var light := DirectionalLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.58)
	light.light_energy = 1.35
	light.shadow_enabled = true
	light.shadow_opacity = 0.62
	light.directional_shadow_max_distance = 95.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(light)
	light.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)

	# --- небо ---
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.27, 0.16, 0.54)
	sky_mat.sky_horizon_color = Color(1.0, 0.56, 0.46)
	sky_mat.sky_curve = 0.10
	sky_mat.sky_energy_multiplier = 1.0
	sky_mat.ground_bottom_color = Color(0.30, 0.15, 0.38)
	sky_mat.ground_horizon_color = Color(0.96, 0.52, 0.48)
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.07
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.42, 0.62)
	env.fog_light_energy = 0.75
	env.fog_density = 0.0026
	env.fog_sky_affect = 0.10
	env.fog_aerial_perspective = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# --- большое солнце в небе ---
	var sun_pos := sun_dir * 180.0 + Vector3(0, 0, -15)
	var sun := MeshInstance3D.new()
	sun.mesh = _sphere(10.0, 32)
	sun.material_override = _unshaded(Color(1.0, 0.80, 0.42))
	sun.position = sun_pos
	add_child(sun)
	var halo := MeshInstance3D.new()
	halo.mesh = _sphere(15.0, 32)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.albedo_color = Color(1.0, 0.62, 0.32, 0.28)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.material_override = halo_mat
	halo.position = sun_pos
	add_child(halo)


func _build_ground_mist() -> void:
	# Розово-сиреневая дымка внизу (вместо бездны)
	var mist := MeshInstance3D.new()
	mist.mesh = _cyl(230.0, 230.0, 0.4, 48)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.58, 0.35, 0.58)
	m.roughness = 1.0
	m.disable_receive_shadows = true
	m.emission_enabled = true
	m.emission = Color(0.55, 0.32, 0.58)
	m.emission_energy_multiplier = 0.22
	mist.material_override = m
	mist.position = Vector3(0, -9.0, -15)
	add_child(mist)


# ============================================================
#  ПЛАТФОРМЫ
# ============================================================

func _island(x: float, top_y: float, z: float, radius: float, kind := "grass", seed_val := 1) -> StaticBody3D:
	var body := _static_body(Vector3(x, top_y, z))
	_cyls(body, radius * 0.97, 1.4, Vector3(0, -0.7, 0))
	if kind == "grass":
		_cylinder_mesh(body, radius, radius * 0.99, 0.5, Vector3(0, -0.25, 0), _mat(Color(0.33, 0.60, 0.22), 0.95))
		_cylinder_mesh(body, radius * 0.93, radius * 0.93, 0.12, Vector3(0, 0.0, 0), _mat(Color(0.42, 0.68, 0.26), 0.95))
		_cylinder_mesh(body, radius * 0.99, radius * 0.52, 5.2, Vector3(0, -3.1, 0), _mat(Color(0.40, 0.26, 0.32), 0.95))
		_cylinder_mesh(body, radius * 0.62, radius * 0.30, 3.4, Vector3(0, -6.6, 0), _mat(Color(0.34, 0.22, 0.30), 0.95))
		_tufts(body, radius, seed_val)
	else:
		_cylinder_mesh(body, radius, radius * 0.96, 0.42, Vector3(0, -0.21, 0), _mat(Color(0.56, 0.46, 0.62), 0.9))
		_cylinder_mesh(body, radius * 0.97, radius * 0.40, 3.0, Vector3(0, -1.85, 0), _mat(Color(0.41, 0.31, 0.50), 0.95))
		_tuft_ring(body, radius, seed_val)
	return body


func _cylinder_mesh(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return _mi(parent, _cyl(top_r, bot_r, h), pos, mat)


func _tufts(parent: Node3D, radius: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 7919 + 13
	var mat := _mat(Color(0.56, 0.80, 0.36), 0.9)
	var mat2 := _mat(Color(0.47, 0.72, 0.31), 0.9)
	var n := int(clampf(radius * 3.0, 6.0, 26.0))
	for i in n:
		var ang := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius * 0.86
		var h := rng.randf_range(0.28, 0.52)
		_mi(parent, _cyl(0.0, 0.11, h, 6), Vector3(cos(ang) * d, h * 0.5, sin(ang) * d),
			mat if i % 2 == 0 else mat2, Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)))


func _tuft_ring(parent: Node3D, radius: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 3301 + 7
	var mat := _mat(Color(0.54, 0.74, 0.42), 0.9)
	for i in 5:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(radius * 0.35, radius * 0.8)
		var h := rng.randf_range(0.2, 0.36)
		_mi(parent, _cyl(0.0, 0.09, h, 6), Vector3(cos(ang) * d, h * 0.5, sin(ang) * d), mat)


func _mushroom(x: float, top_y: float, z: float, radius: float, cap_color: Color, spot_color := Color(1.0, 0.94, 0.82)) -> StaticBody3D:
	var body := _static_body(Vector3(x, top_y, z))
	var a := 0.42 * radius  # вертикальная полуось шляпки
	# невидимая «плоская» площадка на макушке (чуть ниже визуальной вершины)
	var stand_top := -0.06 * radius
	_cyls(body, radius * 0.74, 0.6, Vector3(0, stand_top - 0.3, 0))
	# шляпка-купол
	_mi(body, _sphere(radius, 28), Vector3(0, -a, 0), _mat(cap_color, 0.62), Vector3.ZERO, Vector3(1.0, 0.42, 1.0))
	# пластинки под шляпкой
	_cylinder_mesh(body, radius * 0.86, radius * 0.62, 0.24, Vector3(0, -2.0 * a + 0.2, 0), _mat(cap_color.darkened(0.42), 0.9))
	# ножка от земли до шляпки
	var stem_r := maxf(0.34, radius * 0.25)
	var stem_top_world := top_y - 2.0 * a + 0.3
	if stem_top_world > 0.1:
		var center_local_y := (-top_y + (stem_top_world - top_y)) * 0.5
		_cylinder_mesh(body, stem_r * 0.86, stem_r * 1.12, stem_top_world, Vector3(0, center_local_y, 0),
			_mat(Color(0.95, 0.92, 0.86), 0.9))
		_cyls(body, stem_r, stem_top_world, Vector3(0, center_local_y, 0))
		# юбочка под шляпкой
		_cylinder_mesh(body, stem_r * 2.0, stem_r * 1.5, 0.22, Vector3(0, -2.0 * a + 0.55, 0),
			_mat(Color(0.98, 0.90, 0.86), 0.9))
	# пятнышки на шляпке
	var rng := RandomNumberGenerator.new()
	rng.seed = int(x * 131.0 + z * 71.0 + radius * 17.0) + 99
	var spot_mat := _mat(spot_color, 0.7)
	var spots := int(clampf(radius * 3.2, 5.0, 10.0))
	for i in spots:
		var ang := float(i) / float(spots) * TAU + rng.randf_range(-0.3, 0.3)
		var f := rng.randf_range(0.28, 0.80)
		var d := f * radius
		var sy := -a + a * sqrt(maxf(0.0, 1.0 - f * f))
		var sr := radius * rng.randf_range(0.09, 0.16)
		_mi(body, _sphere(sr, 14), Vector3(cos(ang) * d, sy - sr * 0.15, sin(ang) * d), spot_mat,
			Vector3.ZERO, Vector3(1.0, 0.32, 1.0))
	return body


func _path_stones(from: Vector3, to: Vector3, y: float) -> void:
	var dir := Vector3(to.x - from.x, 0, to.z - from.z)
	var length := dir.length()
	if length < 0.01:
		return
	dir = dir / length
	var mat := _mat(Color(0.72, 0.42, 0.95), 0.6, Color(0.62, 0.32, 0.95), 0.35)
	var count := int(length / 0.95)
	for i in count:
		var p := from + dir * (0.5 + i * 0.95)
		_mi(self, _cyl(0.46, 0.5, 0.08, 14), Vector3(p.x, y + 0.045, p.z), mat)


# ============================================================
#  ДЕКОРАЦИИ
# ============================================================

func _tree(parent: Node3D, pos: Vector3, scale_f: float, leaf_a: Color, leaf_b: Color, with_collider := false, rng_seed := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	root.scale = Vector3.ONE * scale_f
	parent.add_child(root)
	var trunk := _mat(Color(0.47, 0.31, 0.25), 0.95)
	var segs := [
		[0.36, 0.30, 1.5, Vector3(0, 0.75, 0), Vector3(0.0, 0, 0.12)],
		[0.29, 0.22, 1.4, Vector3(0.28, 1.9, 0.05), Vector3(0.05, 0, -0.30)],
		[0.21, 0.15, 1.2, Vector3(-0.05, 2.95, 0.0), Vector3(0.0, 0, 0.28)],
	]
	for s in segs:
		_mi(root, _cyl(s[0], s[1], s[2], 10), s[3], trunk, s[4])
	# ветка
	_mi(root, _cyl(0.10, 0.16, 1.1, 8), Vector3(-0.55, 2.55, 0.1), trunk, Vector3(0, 0, 0.95))
	# крона
	var ma := _mat(leaf_a, 0.9)
	var mb := _mat(leaf_b, 0.9)
	var mc := _mat(leaf_a.darkened(0.12), 0.9)
	var blobs := [
		[1.55, Vector3(0.25, 4.15, 0.0), 0],
		[1.15, Vector3(-0.95, 3.65, 0.45), 1],
		[1.10, Vector3(1.25, 3.75, -0.35), 2],
		[1.00, Vector3(0.35, 5.05, -0.25), 1],
		[0.95, Vector3(0.0, 3.85, 0.95), 2],
	]
	for b in blobs:
		_mi(root, _sphere(b[0], 16), b[1], [ma, mb, mc][b[2]], Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
	if with_collider:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.collision_layer = 1
		sb.collision_mask = 0
		parent.add_child(sb)
		_cyls(sb, 0.42 * scale_f, 3.0 * scale_f, Vector3(0, 1.5 * scale_f, 0))


func _rock(parent: Node3D, pos: Vector3, size: float, color := Color(0.55, 0.44, 0.60)) -> void:
	var mat := _mat(color, 0.95)
	_mi(parent, _sphere(size, 12), pos + Vector3(0, size * 0.35, 0), mat, Vector3(0.3, 0.7, 0.2), Vector3(1.0, 0.72, 0.9))
	_mi(parent, _sphere(size * 0.62, 10), pos + Vector3(size * 0.75, size * 0.22, size * 0.3), mat, Vector3(0, 1.9, 0.4), Vector3(1.0, 0.7, 0.9))


func _mini_mushroom(parent: Node3D, pos: Vector3, scale_f: float, cap_color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3.ONE * scale_f
	parent.add_child(root)
	_mi(root, _cyl(0.16, 0.22, 0.7, 10), Vector3(0, 0.35, 0), _mat(Color(0.95, 0.88, 0.82), 0.9))
	_mi(root, _sphere(0.55, 16), Vector3(0, 0.82, 0), _mat(cap_color, 0.65), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pos.x * 53.0 + pos.z * 17.0) + 5
	var spot := _mat(Color(1.0, 0.95, 0.85), 0.7)
	for i in 4:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, 0.32)
		_mi(root, _sphere(rng.randf_range(0.07, 0.11), 10), Vector3(cos(a) * d, 0.82 + 0.3 * (1.0 - d / 0.55), sin(a) * d),
			spot, Vector3.ZERO, Vector3(1.0, 0.35, 1.0))


func _treehouse(pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var wall_mat := _mat(Color(0.95, 0.88, 0.77), 0.9)
	var beam_mat := _mat(Color(0.36, 0.22, 0.17), 0.9)
	var roof_mat := _mat(Color(0.42, 0.25, 0.62), 0.75)
	var roof_trim := _mat(Color(0.55, 0.34, 0.78), 0.75)
	var stone_mat := _mat(Color(0.56, 0.47, 0.58), 0.95)
	var warm := _mat(Color(1.0, 0.86, 0.55), 0.4, Color(1.0, 0.78, 0.40), 1.5)
	var door_mat := _mat(Color(0.42, 0.25, 0.15), 0.85)

	# фундамент
	_mi(body, _box(Vector3(5.0, 0.35, 4.6)), Vector3(0, 0.175, 0), stone_mat)
	# стены
	_mi(body, _box(Vector3(4.2, 3.2, 3.8)), Vector3(0, 1.95, 0), wall_mat)
	# угловые балки
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_mi(body, _box(Vector3(0.24, 3.3, 0.24)), Vector3(2.1 * sx, 1.9, 1.9 * sz), beam_mat)
		# горизонтальные балки на боковых стенах
		_mi(body, _box(Vector3(0.14, 0.2, 3.8)), Vector3(2.12 * sx, 3.45, 0), beam_mat)
		_mi(body, _box(Vector3(0.14, 0.2, 3.8)), Vector3(2.12 * sx, 0.55, 0), beam_mat)
		# крестовины на боковых стенах
		_mi(body, _box(Vector3(0.12, 3.2, 0.18)), Vector3(2.12 * sx, 2.0, 0), beam_mat, Vector3(0.72, 0, 0))
		_mi(body, _box(Vector3(0.12, 3.2, 0.18)), Vector3(2.12 * sx, 2.0, 0), beam_mat, Vector3(-0.72, 0, 0))
	# балки на передней и задней стенах
	for sz in [-1.0, 1.0]:
		_mi(body, _box(Vector3(4.2, 0.2, 0.14)), Vector3(0, 3.45, 1.92 * sz), beam_mat)
		_mi(body, _box(Vector3(4.2, 0.2, 0.14)), Vector3(0, 0.55, 1.92 * sz), beam_mat)

	# крыша-домик (призма)
	var roof := PrismMesh.new()
	roof.size = Vector3(5.6, 2.3, 4.9)
	_mi(body, roof, Vector3(0, 3.55 + 1.15, 0), roof_mat)
	# конёк крыши
	_mi(body, _box(Vector3(0.22, 0.2, 4.95)), Vector3(0, 3.55 + 2.3, 0), roof_trim)
	# труба
	_mi(body, _box(Vector3(0.65, 1.5, 0.65)), Vector3(1.35, 5.05, -0.9), stone_mat)
	_mi(body, _box(Vector3(0.8, 0.16, 0.8)), Vector3(1.35, 5.85, -0.9), beam_mat)

	# дверь
	_mi(body, _box(Vector3(1.0, 1.75, 0.14)), Vector3(0, 1.25, 1.92), door_mat)
	_mi(body, _box(Vector3(1.22, 0.16, 0.2)), Vector3(0, 2.17, 1.93), beam_mat)
	_mi(body, _sphere(0.07, 10), Vector3(0.32, 1.22, 2.02), _mat(Color(1.0, 0.82, 0.3), 0.3, Color(1.0, 0.7, 0.2), 0.5, 0.5))
	# крыльцо
	_mi(body, _box(Vector3(1.7, 0.2, 0.8)), Vector3(0, 0.1, 2.35), stone_mat)

	# круглое окно над дверью
	var glass := CylinderMesh.new()
	glass.top_radius = 0.44
	glass.bottom_radius = 0.44
	glass.height = 0.1
	glass.radial_segments = 20
	_mi(body, glass, Vector3(0, 2.85, 1.93), warm, Vector3(PI * 0.5, 0, 0))
	var frame := TorusMesh.new()
	frame.inner_radius = 0.44
	frame.outer_radius = 0.59
	frame.rings = 22
	frame.ring_segments = 8
	_mi(body, frame, Vector3(0, 2.85, 1.95), beam_mat, Vector3(PI * 0.5, 0, 0))
	# перекладины окна
	_mi(body, _box(Vector3(0.07, 0.86, 0.08)), Vector3(0, 2.85, 1.99), beam_mat)
	_mi(body, _box(Vector3(0.86, 0.07, 0.08)), Vector3(0, 2.85, 1.99), beam_mat)

	# боковые окошки
	for sx in [-1.0, 1.0]:
		_mi(body, _box(Vector3(0.1, 0.72, 0.72)), Vector3(2.11 * sx, 2.25, 0.2), warm)
		_mi(body, _box(Vector3(0.08, 0.9, 0.1)), Vector3(2.14 * sx, 2.25, 0.2), beam_mat)
		_mi(body, _box(Vector3(0.08, 0.1, 0.9)), Vector3(2.14 * sx, 2.25, 0.2), beam_mat)

	# коллизия: стены + крыша
	_boxs(body, Vector3(4.5, 3.9, 4.1), Vector3(0, 1.95, 0))
	_boxs(body, Vector3(3.0, 1.5, 4.0), Vector3(0, 4.9, 0))


func _giant_tree(angle_deg: float, dist: float, tree_h: float, leaf_a: Color, leaf_b: Color, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var a := deg_to_rad(angle_deg)
	var base := Vector3(0, 0, -14) + Vector3(cos(a) * dist, 0, sin(a) * dist)
	var root := Node3D.new()
	root.position = base
	add_child(root)
	var trunk_mat := _mat(Color(0.33, 0.22, 0.24), 0.95)
	var total_h := tree_h + 9.0
	var seg_h := total_h / 4.0
	var off := Vector3.ZERO
	for i in 4:
		var t := float(i) / 3.0
		var r_bot := lerpf(1.6, 0.75, t)
		var r_top := lerpf(1.38, 0.62, t)
		var y := -9.0 + seg_h * (i + 0.45)
		var tilt := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
		_mi(root, _cyl(r_top, r_bot, seg_h * 1.14, 10), Vector3(off.x, y, off.z), trunk_mat, tilt)
		off += Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)) * (i + 1) * 0.7
	# крона
	var ma := _mat(leaf_a, 0.92)
	var mb := _mat(leaf_b, 0.92)
	var mc := _mat(leaf_a.darkened(0.2), 0.92)
	var top := Vector3(off.x, tree_h, off.z)
	var n := 7
	for i in n:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(0.0, 4.5) if i > 0 else 0.0
		var r := rng.randf_range(3.0, 4.6) if i < 4 else rng.randf_range(2.2, 3.0)
		var pos := top + Vector3(cos(ang) * d, rng.randf_range(-1.5, 2.6) if i > 0 else 0.0, sin(ang) * d)
		_mi(root, _sphere(r, 16), pos, [ma, mb, mc][i % 3], Vector3.ZERO, Vector3(1.0, rng.randf_range(0.7, 0.9), 1.0))


func _cloud(pos: Vector3, scale_f: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.99, 0.88, 0.94)
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.72, 0.82)
	mat.emission_energy_multiplier = 0.22
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	for i in 5:
		var r := rng.randf_range(2.2, 3.6) * scale_f
		var p := Vector3(rng.randf_range(-4.5, 4.5) * scale_f, rng.randf_range(-0.5, 0.9) * scale_f, rng.randf_range(-2.0, 2.0) * scale_f)
		_mi(root, _sphere(r, 14), p, mat, Vector3.ZERO, Vector3(1.0, 0.55, 0.85))


# ============================================================
#  СБОРКА УРОВНЯ
# ============================================================

func _build_route() -> void:
	# --- Стартовый остров ---
	var start_isl := _island(0.0, 0.0, 8.0, 5.2, "grass", 1)
	_tree(start_isl, Vector3(-4.0, 0.0, 9.2), 1.15, Color(0.30, 0.56, 0.24), Color(0.42, 0.68, 0.30), true, 11)
	_tree(start_isl, Vector3(4.3, 0.0, 9.8), 0.8, Color(0.62, 0.36, 0.82), Color(0.76, 0.50, 0.92), true, 12)
	_rock(start_isl, Vector3(4.0, 0.0, 4.9), 0.75, Color(0.50, 0.38, 0.62))
	_rock(start_isl, Vector3(-3.2, 0.0, 4.2), 0.55, Color(0.52, 0.40, 0.58))
	_mini_mushroom(start_isl, Vector3(-4.6, 0.0, 6.4), 0.9, Color(0.86, 0.36, 0.55))
	_mini_mushroom(start_isl, Vector3(3.0, 0.0, 11.3), 0.7, Color(0.55, 0.34, 0.86))
	_path_stones(Vector3(0, 0, 9.6), Vector3(0.0, 0, 3.0), 0.0)

	# --- Ступень-камень A ---
	_island(-1.8, 1.25, 1.0, 2.0, "stone", 2)

	# --- Гриб 1 (фиолетовый) ---
	_mushroom(-0.5, 2.6, -4.5, 2.8, Color(0.56, 0.30, 0.82))

	# --- Гриб 2 (розово-красный) ---
	_mushroom(-5.0, 3.9, -10.3, 2.7, Color(0.82, 0.30, 0.45))

	# --- Остров с домиком на дереве ---
	var isl2 := _island(-1.5, 5.2, -21.0, 7.0, "grass", 3)
	_path_stones(Vector3(-3.4, 0, -15.3), Vector3(-1.5, 0, -21.0), 5.2)
	_treehouse(Vector3(-1.5, 5.2, -23.5))
	_tree(isl2, Vector3(4.2, 0.0, -19.0), 1.0, Color(0.60, 0.34, 0.80), Color(0.74, 0.48, 0.90), true, 21)
	_tree(isl2, Vector3(-5.8, 0.0, -23.8), 0.9, Color(0.30, 0.56, 0.24), Color(0.45, 0.70, 0.32), true, 22)
	_rock(isl2, Vector3(4.6, 0.0, -24.6), 0.7, Color(0.50, 0.38, 0.62))
	_mini_mushroom(isl2, Vector3(5.2, 0.0, -16.6), 1.0, Color(0.86, 0.38, 0.52))
	_mini_mushroom(isl2, Vector3(-5.2, 0.0, -16.8), 0.8, Color(0.52, 0.36, 0.86))
	# тыквы/горшки у крыльца
	_mi(self, _sphere(0.28, 14), Vector3(0.9, 5.2 + 0.24, -20.7), _mat(Color(1.0, 0.62, 0.25), 0.7), Vector3.ZERO, Vector3(1, 0.85, 1))

	# --- Камни-ступени вверх ---
	_island(6.5, 6.4, -13.6, 1.6, "stone", 4)
	_island(8.0, 7.6, -18.5, 2.0, "stone", 5)

	# --- Гриб 3 (большой сине-фиолетовый) ---
	_mushroom(6.5, 8.9, -24.5, 2.8, Color(0.45, 0.30, 0.80))

	# --- Остров цели (высокий, добираться полётом) ---
	var goal := _island(2.0, 12.0, -38.0, 5.0, "grass", 6)
	_path_stones(Vector3(2.0, 0, -34.2), Vector3(2.0, 0, -40.0), 12.0)
	_tree(goal, Vector3(-2.8, 0.0, -40.6), 1.05, Color(0.70, 0.42, 0.86), Color(0.86, 0.58, 0.94), true, 31)
	_tree(goal, Vector3(5.6, 0.0, -36.0), 0.9, Color(0.32, 0.58, 0.26), Color(0.48, 0.72, 0.34), true, 32)
	_rock(goal, Vector3(-3.6, 0.0, -35.0), 0.65, Color(0.52, 0.40, 0.62))
	_mini_mushroom(goal, Vector3(5.2, 0.0, -41.2), 0.9, Color(0.55, 0.34, 0.86))
	_giant_lollipop(goal, Vector3(2.0, 0.0, -41.0))


func _giant_lollipop(parent: Node3D, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var stick_mat := _mat(Color(0.98, 0.95, 0.88), 0.5, Color(1.0, 0.9, 0.8), 0.25)
	_mi(root, _cyl(0.16, 0.2, 4.2, 12), Vector3(0, 2.1, 0), stick_mat)
	var swirl := StandardMaterial3D.new()
	swirl.albedo_texture = CandyScript.make_swirl(Color(1.0, 0.36, 0.66), Color(1.0, 0.96, 0.85))
	swirl.roughness = 0.3
	swirl.emission_enabled = true
	swirl.emission_texture = swirl.albedo_texture
	swirl.emission_energy_multiplier = 0.6
	var disc := CylinderMesh.new()
	disc.top_radius = 1.65
	disc.bottom_radius = 1.65
	disc.height = 0.42
	disc.radial_segments = 40
	_mi(root, disc, Vector3(0, 4.9, 0), swirl, Vector3(PI * 0.5, 0, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = 1.6
	rim.outer_radius = 1.82
	rim.rings = 36
	rim.ring_segments = 10
	_mi(root, rim, Vector3(0, 4.9, 0), stick_mat, Vector3(PI * 0.5, 0, 0))
	# подставка-подарок
	_mi(root, _box(Vector3(1.4, 0.5, 1.4)), Vector3(0, 0.25, 0), _mat(Color(0.62, 0.36, 0.92), 0.7))


func _build_background() -> void:
	# Гигантские деревья вдали (как в видео: разноцветные кроны над лесом)
	var palettes := [
		[Color(0.30, 0.55, 0.26), Color(0.45, 0.70, 0.32)],
		[Color(0.58, 0.33, 0.80), Color(0.73, 0.48, 0.90)],
		[Color(0.82, 0.42, 0.56), Color(0.92, 0.58, 0.66)],
		[Color(0.78, 0.52, 0.24), Color(0.90, 0.66, 0.36)],
	]
	var defs := [
		[8.0, 30.0, 13.0], [48.0, 34.0, 16.0], [95.0, 32.0, 12.0],
		[140.0, 36.0, 15.0], [185.0, 30.0, 13.0], [225.0, 34.0, 17.0],
		[268.0, 33.0, 12.5], [312.0, 37.0, 15.5], [345.0, 30.0, 12.0],
		[70.0, 52.0, 20.0], [200.0, 55.0, 21.0], [300.0, 50.0, 19.0],
	]
	for i in defs.size():
		var d: Array = defs[i]
		var pal: Array = palettes[i % palettes.size()]
		_giant_tree(d[0], d[1], d[2], pal[0], pal[1], 100 + i)

	# Облака
	var cloud_defs := [
		[Vector3(-22, 24, -42), 1.5, 1], [Vector3(24, 28, -48), 1.8, 2],
		[Vector3(-38, 30, -8), 1.7, 3], [Vector3(36, 25, -8), 1.4, 4],
		[Vector3(4, 34, -70), 2.1, 5], [Vector3(-30, 22, -65), 1.6, 6],
		[Vector3(38, 34, -50), 1.6, 7], [Vector3(0, 27, 26), 1.8, 8],
	]

	# Декоративные парящие островки вдалеке
	var far_isl := [
		[Vector3(-26, 3, -30), 2.6, Color(0.30, 0.56, 0.24), Color(0.44, 0.68, 0.32)],
		[Vector3(27, 5, -34), 3.0, Color(0.60, 0.34, 0.80), Color(0.74, 0.48, 0.90)],
		[Vector3(-14, 10, -58), 2.4, Color(0.70, 0.40, 0.56), Color(0.86, 0.54, 0.68)],
	]
	for i in far_isl.size():
		var fd: Array = far_isl[i]
		var root := Node3D.new()
		root.position = fd[0]
		add_child(root)
		_mi(root, _cyl(fd[1], fd[1] * 0.45, 3.6, 14), Vector3(0, -1.9, 0), _mat(Color(0.46, 0.32, 0.42), 0.95))
		_mi(root, _cyl(fd[1], fd[1], 0.5, 14), Vector3(0, -0.05, 0), _mat(Color(0.44, 0.66, 0.31), 0.95))
		var tpos := Vector3(fd[1] * 0.15, 0.2, 0.0)
		var troot := Node3D.new()
		troot.position = tpos
		troot.scale = Vector3.ONE * 0.75
		root.add_child(troot)
		_mi(troot, _cyl(0.32, 0.4, 2.2, 8), Vector3(0, 1.1, 0), _mat(Color(0.45, 0.30, 0.25), 0.95))
		_mi(troot, _sphere(1.5, 14), Vector3(0, 2.9, 0), _mat(fd[2], 0.92), Vector3.ZERO, Vector3(1, 0.85, 1))
		_mi(troot, _sphere(1.1, 14), Vector3(0.9, 2.5, 0.2), _mat(fd[3], 0.92), Vector3.ZERO, Vector3(1, 0.85, 1))
		_mi(troot, _sphere(1.0, 14), Vector3(-0.8, 2.6, -0.2), _mat(fd[2], 0.92), Vector3.ZERO, Vector3(1, 0.85, 1))

	for i in cloud_defs.size():
		var cd: Array = cloud_defs[i]
		_cloud(cd[0], cd[1], int(cd[2]))


# ============================================================
#  ИГРОК, КОНФЕТКИ, HUD
# ============================================================

func _spawn_player() -> void:
	player = PlayerScript.new()
	player.name = "Player"
	player.position = SPAWN_POS
	player.respawn_point = SPAWN_POS
	add_child(player)
	player.respawned.connect(_on_player_respawned)
	player.jumped.connect(_on_player_jumped)


func _spawn_candies() -> void:
	_total = CANDY_POSITIONS.size()
	for i in _total:
		var c := CandyScript.new()
		var style: Array = CANDY_STYLES[i % CANDY_STYLES.size()]
		c.color_a = style[0]
		c.color_b = style[1]
		c.position = CANDY_POSITIONS[i]
		c.name = "Candy_%02d" % i
		add_child(c)
		c.collected.connect(_on_candy_collected)


func _build_hud() -> void:
	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.set_candies(0, _total)
	hud.show_toast("Собери все конфетки!  В воздухе удерживай Shift — полёт ограничен шкалой", Color(1.0, 0.96, 0.85), 6.0)


func _build_sfx() -> void:
	_sfx_collect = AudioStreamPlayer.new()
	_sfx_collect.stream = load("res://assets/audio/collect.wav")
	_sfx_collect.volume_db = -4.0
	_sfx_collect.max_polyphony = 4
	add_child(_sfx_collect)

	_sfx_win = AudioStreamPlayer.new()
	_sfx_win.stream = load("res://assets/audio/win.wav")
	_sfx_win.volume_db = -2.0
	add_child(_sfx_win)


# ============================================================
#  ИГРОВЫЕ СОБЫТИЯ
# ============================================================

func _on_candy_collected(_candy: Node) -> void:
	_collected += 1
	hud.set_candies(_collected, _total)
	_sfx_collect.play()
	if _collected >= _total and not _won:
		_win()


func _win() -> void:
	_won = true
	var elapsed := float(Time.get_ticks_msec() - _start_msec) / 1000.0
	hud.show_win(elapsed)
	_sfx_win.play()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_player_respawned() -> void:
	if not _won:
		hud.show_toast("Ой! Упал — возвращаемся на землю", Color(1.0, 0.82, 0.72), 1.6)


func _on_player_jumped() -> void:
	pass


func _process(_delta: float) -> void:
	if player == null or hud == null:
		return
	hud.set_stamina(player.stamina_ratio(), player.flying, player.is_on_floor())

	# подсказка, когда полёт закончился в воздухе
	if _prev_flying and not player.flying and player.stamina <= 0.01 and not player.is_on_floor():
		if not _depleted_toast_shown:
			_depleted_toast_shown = true
			hud.show_toast("Полёт закончился! Приземлись, чтобы восстановить силы", Color(1.0, 0.75, 0.6), 2.0)
	if player.stamina >= player.stamina_max() - 0.01:
		_depleted_toast_shown = false
	_prev_flying = player.flying


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
