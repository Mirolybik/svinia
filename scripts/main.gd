extends Node3D
## «Единорог-свинья: Конфетный лес» — демо-уровень.
## Строит волшебный лес по мотивам видео: парящие острова, грибы-платформы,
## домик на дереве, закатное небо и туман, и управляет правилами игры.

const PlayerScript = preload("res://scripts/player.gd")
const CandyScript = preload("res://scripts/candy.gd")
const HudScript = preload("res://scripts/hud.gd")

const SPAWN_POS := Vector3(0.0, 0.15, 9.0)
const RIVER_Y := -8.4
const RIVER_HALF_W := 18.0
const RIVER_Z_NEAR := 34.0
const RIVER_Z_FAR := -108.0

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
var _river_foam: Array = []
var _predator_jaws: Array = []
var _anim_t := 0.0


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
	_build_river()
	_build_forest_walls()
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
	var sun_dir := Vector3(0.34, 0.24, -1.0).normalized()

	# --- направленный свет (низкое тёмное закатное солнце) ---
	var light := DirectionalLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.42)
	light.light_energy = 1.15
	light.shadow_enabled = true
	light.shadow_opacity = 0.72
	light.directional_shadow_max_distance = 95.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(light)
	light.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)

	# --- небо: глубокий фиолетовый верх, тёмный раскалённый горизонт ---
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.05, 0.22)
	sky_mat.sky_horizon_color = Color(0.76, 0.33, 0.27)
	sky_mat.sky_curve = 0.14
	sky_mat.sky_energy_multiplier = 0.85
	sky_mat.ground_bottom_color = Color(0.08, 0.04, 0.12)
	sky_mat.ground_horizon_color = Color(0.50, 0.23, 0.25)
	sky_mat.ground_curve = 0.10
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.06
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.40, 0.20, 0.30)
	env.fog_light_energy = 0.60
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.22
	env.fog_aerial_perspective = 0.30
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# --- большое солнце в небе ---
	var sun_pos := sun_dir * 180.0 + Vector3(0, 0, -15)
	var sun := MeshInstance3D.new()
	sun.mesh = _sphere(10.0, 32)
	sun.material_override = _unshaded(Color(1.0, 0.76, 0.46))
	sun.position = sun_pos
	add_child(sun)
	var halo := MeshInstance3D.new()
	halo.mesh = _sphere(15.0, 32)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.albedo_color = Color(0.85, 0.42, 0.22, 0.25)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.material_override = halo_mat
	halo.position = sun_pos
	add_child(halo)


# ============================================================
#  БУРНАЯ РЕКА ВМЕСТО БЕЗДНЫ
# ============================================================

func _foam_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.64, 0.72, 0.76, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_receive_shadows = true
	return m


func _build_river() -> void:
	var z_mid := (RIVER_Z_NEAR + RIVER_Z_FAR) * 0.5
	var z_len := RIVER_Z_NEAR - RIVER_Z_FAR + 16.0

	# --- вода: шейдер с бегущими пенистыми струями (поток вдоль +Z) ---
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(RIVER_HALF_W * 2.0 + 2.0, z_len)
	water.mesh = pm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = vec2(wpos.x, wpos.z);
	float t = TIME * 1.7;
	float bend = fbm(vec2(p.x * 0.22, p.y * 0.12 + TIME * 0.35));
	float flow = fbm(vec2(p.x * 0.85 + bend * 2.2, p.y * 0.28 - t));
	float flow2 = fbm(vec2(p.x * 1.9 - bend * 1.5, p.y * 0.62 - t * 1.35 + 4.0));
	float ridge = 1.0 - abs(flow2 * 2.0 - 1.0);
	float foam = smoothstep(0.56, 0.80, flow * 0.6 + ridge * 0.55);
	float streaks = smoothstep(0.62, 0.88, fbm(vec2(p.x * 2.6 + flow * 1.2, p.y * 0.22 - t * 1.6 + 11.0)));
	foam = clamp(foam * 0.85 + streaks * 0.55, 0.0, 1.0);
	vec3 deep = vec3(0.018, 0.050, 0.078);
	vec3 mid = vec3(0.050, 0.145, 0.195);
	vec3 crest = vec3(0.110, 0.250, 0.300);
	vec3 foam_col = vec3(0.560, 0.650, 0.690);
	vec3 col = mix(deep, mid, smoothstep(0.25, 0.75, flow));
	col = mix(col, crest, smoothstep(0.55, 0.95, ridge) * 0.55);
	col = mix(col, foam_col, foam);
	ALBEDO = col;
}"""
	var shm := ShaderMaterial.new()
	shm.shader = sh
	water.material_override = shm
	water.position = Vector3(0.0, RIVER_Y, z_mid)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# --- валуны в реке с пенными воротниками ---
	var rock_mat := _mat(Color(0.10, 0.09, 0.11), 0.95)
	var ring_mat := _foam_mat(0.78)
	var boulders := [
		[Vector3(-6.8, 0, 1.5), 1.7], [Vector3(4.6, 0, -11.0), 1.25],
		[Vector3(-11.0, 0, -16.0), 2.1], [Vector3(9.8, 0, -22.0), 1.9],
		[Vector3(-3.6, 0, -30.0), 1.5], [Vector3(8.2, 0, -37.0), 2.2],
		[Vector3(-9.2, 0, 9.0), 1.45], [Vector3(1.8, 0, 17.0), 1.6],
		[Vector3(-14.0, 0, -3.0), 2.0], [Vector3(13.6, 0, 4.0), 1.8],
	]
	for b in boulders:
		var bp: Vector3 = b[0]
		var br: float = b[1]
		_mi(self, _sphere(br, 12), Vector3(bp.x, RIVER_Y + br * 0.28, bp.z), rock_mat,
			Vector3(0.2, bp.x + bp.z, 0.15), Vector3(1.15, 0.72, 0.95))
		var ring := TorusMesh.new()
		ring.inner_radius = br * 0.85
		ring.outer_radius = br * 1.45
		ring.rings = 22
		ring.ring_segments = 6
		var rmi := _mi(self, ring, Vector3(bp.x, RIVER_Y + 0.08, bp.z), ring_mat, Vector3.ZERO, Vector3(1.0, 0.22, 1.0))
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- плывущие клочья пены ---
	var foam_a := _foam_mat(0.70)
	var foam_b := _foam_mat(0.45)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260101
	for i in 46:
		var w := rng.randf_range(0.45, 1.25)
		var l := rng.randf_range(1.1, 2.8)
		var fx := rng.randf_range(-RIVER_HALF_W + 1.0, RIVER_HALF_W - 1.0)
		var fz := rng.randf_range(RIVER_Z_FAR, RIVER_Z_NEAR)
		var fmi := _mi(self, _sphere(1.0, 8), Vector3(fx, RIVER_Y + 0.10, fz),
			foam_a if i % 2 == 0 else foam_b, Vector3(0, rng.randf() * TAU, 0), Vector3(w, 0.045, l))
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_river_foam.append({
			"node": fmi, "x": fx, "speed": rng.randf_range(2.0, 4.6),
			"phase": rng.randf() * TAU,
		})


# ============================================================
#  НЕПРОХОДИМЫЙ ЛЕС ПО БОКАМ АРЕНЫ
# ============================================================

func _build_forest_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var z_min := -98.0
	var z_max := 46.0
	var zc := (z_min + z_max) * 0.5
	var zl := z_max - z_min + 14.0
	var bank_top := -4.2
	var leaf_sets := [
		[Color(0.07, 0.26, 0.06), Color(0.12, 0.38, 0.10)],
		[Color(0.09, 0.29, 0.08), Color(0.15, 0.42, 0.13)],
		[Color(0.22, 0.10, 0.36), Color(0.33, 0.16, 0.52)],
		[Color(0.06, 0.22, 0.09), Color(0.10, 0.32, 0.12)],
	]
	var bank_mat := _mat(Color(0.070, 0.100, 0.055), 0.98)
	var slope_mat := _mat(Color(0.085, 0.072, 0.066), 0.98)
	var bush_purple := _mat(Color(0.15, 0.085, 0.26), 0.95)
	var bush_green := _mat(Color(0.085, 0.18, 0.075), 0.95)

	for sx in [-1.0, 1.0]:
		# земляная терраса вдоль реки
		_mi(self, _box(Vector3(21.0, 4.6, zl)), Vector3((RIVER_HALF_W + 11.0) * sx, bank_top - 2.3, zc), bank_mat)
		# откос к воде
		_mi(self, _box(Vector3(3.6, 2.8, zl)), Vector3((RIVER_HALF_W + 0.2) * sx, RIVER_Y + 0.9, zc), slope_mat,
			Vector3(0, 0, 0.32 * sx))
		# тёмные кусты у кромки
		for i in 20:
			var z := lerpf(z_min, z_max, (float(i) + rng.randf()) / 20.0)
			var bx: float = (RIVER_HALF_W + rng.randf_range(1.3, 3.4)) * sx
			var r := rng.randf_range(1.0, 1.9)
			_mi(self, _sphere(r, 12), Vector3(bx, bank_top + r * 0.32, z),
				bush_purple if i % 3 != 0 else bush_green, Vector3.ZERO, Vector3(1.25, 0.62, 1.1))
		# частокол из кряжистых деревьев в 3 ряда — непроходимая стена
		for row in 3:
			var row_x: float = (RIVER_HALF_W + 3.5 + row * 5.2) * sx
			var step := 6.0 + row * 1.0
			var count := int((z_max - z_min) / step) + 1
			for i in count:
				var z := z_min + (float(i) + 0.5 * (row % 2) + rng.randf_range(-0.2, 0.2)) * step
				if z > z_max:
					continue
				var sc := rng.randf_range(2.3, 3.0) + row * 0.85
				var x: float = row_x + rng.randf_range(-0.7, 0.7)
				var pal: Array = leaf_sets[rng.randi() % leaf_sets.size()]
				_tree(self, Vector3(x, bank_top + rng.randf_range(-0.3, 0.2), z), sc, pal[0], pal[1], false,
					5000 + row * 1000 + i + int(sx * 7.0))
		# физическая стена: за пределы арены не вылететь
		var wall := _static_body(Vector3((RIVER_HALF_W + 0.4) * sx, 14.0, zc))
		_boxs(wall, Vector3(2.0, 46.0, zl), Vector3.ZERO)


# ============================================================
#  ПЛАТФОРМЫ
# ============================================================

func _island(x: float, top_y: float, z: float, radius: float, kind := "grass", seed_val := 1) -> StaticBody3D:
	var body := _static_body(Vector3(x, top_y, z))
	_cyls(body, radius * 0.97, 1.4, Vector3(0, -0.7, 0))
	if kind == "grass":
		_cylinder_mesh(body, radius, radius * 0.99, 0.5, Vector3(0, -0.25, 0), _mat(Color(0.13, 0.24, 0.09), 0.95))
		_cylinder_mesh(body, radius * 0.93, radius * 0.93, 0.12, Vector3(0, 0.0, 0), _mat(Color(0.20, 0.34, 0.12), 0.95))
		_cylinder_mesh(body, radius * 0.99, radius * 0.52, 5.2, Vector3(0, -3.1, 0), _mat(Color(0.16, 0.10, 0.13), 0.95))
		_cylinder_mesh(body, radius * 0.62, radius * 0.30, 3.4, Vector3(0, -6.6, 0), _mat(Color(0.12, 0.08, 0.11), 0.95))
		_tufts(body, radius, seed_val)
	else:
		_cylinder_mesh(body, radius, radius * 0.96, 0.42, Vector3(0, -0.21, 0), _mat(Color(0.30, 0.25, 0.36), 0.9))
		_cylinder_mesh(body, radius * 0.97, radius * 0.40, 3.0, Vector3(0, -1.85, 0), _mat(Color(0.20, 0.16, 0.28), 0.95))
		_tuft_ring(body, radius, seed_val)
	return body


func _cylinder_mesh(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return _mi(parent, _cyl(top_r, bot_r, h), pos, mat)


func _tufts(parent: Node3D, radius: float, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 7919 + 13
	var mat := _mat(Color(0.26, 0.42, 0.16), 0.9)
	var mat2 := _mat(Color(0.20, 0.35, 0.13), 0.9)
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
	var mat := _mat(Color(0.24, 0.36, 0.20), 0.9)
	for i in 5:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(radius * 0.35, radius * 0.8)
		var h := rng.randf_range(0.2, 0.36)
		_mi(parent, _cyl(0.0, 0.09, h, 6), Vector3(cos(ang) * d, h * 0.5, sin(ang) * d), mat)


func _mushroom(x: float, top_y: float, z: float, radius: float, cap_color: Color, spot_color := Color(0.72, 0.66, 0.54)) -> StaticBody3D:
	var body := _static_body(Vector3(x, top_y, z))
	var a := 0.42 * radius  # вертикальная полуось шляпки
	# невидимая «плоская» площадка на макушке (чуть ниже видимой вершины)
	var stand_top := -0.06 * radius
	_cyls(body, radius * 0.74, 0.6, Vector3(0, stand_top - 0.3, 0))
	# шляпка-купол
	_mi(body, _sphere(radius, 28), Vector3(0, -a, 0), _mat(cap_color, 0.72), Vector3.ZERO, Vector3(1.0, 0.42, 1.0))
	# пластинки под шляпкой
	_cylinder_mesh(body, radius * 0.86, radius * 0.62, 0.24, Vector3(0, -2.0 * a + 0.2, 0), _mat(cap_color.darkened(0.45), 0.92))
	# ножка от дна реки до шляпки (гигантский гриб растёт из воды)
	var stem_r := maxf(0.34, radius * 0.25)
	var stem_top_world := top_y - 2.0 * a + 0.3
	if stem_top_world > 0.1:
		var bottom_world := RIVER_Y - 0.8
		var stem_h := stem_top_world - bottom_world
		var center_world := (stem_top_world + bottom_world) * 0.5
		var center_local_y := center_world - top_y
		_cylinder_mesh(body, stem_r * 0.86, stem_r * 1.18, stem_h, Vector3(0, center_local_y, 0),
			_mat(Color(0.56, 0.52, 0.46), 0.95))
		_cyls(body, stem_r, stem_h, Vector3(0, center_local_y, 0))
		# юбочка под шляпкой
		_cylinder_mesh(body, stem_r * 2.0, stem_r * 1.5, 0.22, Vector3(0, -2.0 * a + 0.55, 0),
			_mat(Color(0.62, 0.56, 0.50), 0.92))
		# пенный бурун у основания ножки
		var ring := TorusMesh.new()
		ring.inner_radius = stem_r * 1.1
		ring.outer_radius = stem_r * 2.4
		ring.rings = 22
		ring.ring_segments = 6
		var rmi := _mi(body, ring, Vector3(0, (RIVER_Y + 0.10) - top_y, 0), _foam_mat(0.72),
			Vector3.ZERO, Vector3(1.0, 0.24, 1.0))
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# пятнышки на шляпке
	var rng := RandomNumberGenerator.new()
	rng.seed = int(x * 131.0 + z * 71.0 + radius * 17.0) + 99
	var spot_mat := _mat(spot_color, 0.8)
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
	var mat := _mat(Color(0.38, 0.20, 0.14), 0.95, Color(0.45, 0.20, 0.12), 0.10)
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
	var trunk := _mat(Color(0.21, 0.13, 0.10), 0.95)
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


func _rock(parent: Node3D, pos: Vector3, size: float, color := Color(0.28, 0.22, 0.34)) -> void:
	var mat := _mat(color, 0.95)
	_mi(parent, _sphere(size, 12), pos + Vector3(0, size * 0.35, 0), mat, Vector3(0.3, 0.7, 0.2), Vector3(1.0, 0.72, 0.9))
	_mi(parent, _sphere(size * 0.62, 10), pos + Vector3(size * 0.75, size * 0.22, size * 0.3), mat, Vector3(0, 1.9, 0.4), Vector3(1.0, 0.7, 0.9))


func _mini_mushroom(parent: Node3D, pos: Vector3, scale_f: float, cap_color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3.ONE * scale_f
	parent.add_child(root)
	_mi(root, _cyl(0.16, 0.22, 0.7, 10), Vector3(0, 0.35, 0), _mat(Color(0.58, 0.52, 0.46), 0.92))
	_mi(root, _sphere(0.55, 16), Vector3(0, 0.82, 0), _mat(cap_color, 0.75), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pos.x * 53.0 + pos.z * 17.0) + 5
	var spot := _mat(Color(0.72, 0.66, 0.56), 0.8)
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

	var wall_mat := _mat(Color(0.50, 0.42, 0.34), 0.92)
	var beam_mat := _mat(Color(0.15, 0.09, 0.07), 0.92)
	var roof_mat := _mat(Color(0.10, 0.14, 0.28), 0.85)
	var roof_trim := _mat(Color(0.16, 0.21, 0.40), 0.85)
	var stone_mat := _mat(Color(0.28, 0.25, 0.33), 0.95)
	var warm := _mat(Color(1.0, 0.74, 0.40), 0.7, Color(1.0, 0.62, 0.28), 1.5)
	var door_mat := _mat(Color(0.19, 0.11, 0.07), 0.9)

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
	_mi(body, _sphere(0.07, 10), Vector3(0.32, 1.22, 2.02), _mat(Color(0.80, 0.62, 0.24), 0.6, Color(0.8, 0.55, 0.2), 0.35))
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
	var trunk_mat := _mat(Color(0.17, 0.10, 0.11), 0.95)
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
#  ХИЩНЫЕ РАСТЕНИЯ (как в середине видео)
# ============================================================

func _predator_plant(pos: Vector3, scale_f: float, yaw: float, open_angle := 0.55) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	root.scale = Vector3.ONE * scale_f
	add_child(root)

	var stem_mat := _mat(Color(0.11, 0.23, 0.07), 0.95)
	var leaf_mat := _mat(Color(0.15, 0.33, 0.09), 0.94)
	var leaf_dark := _mat(Color(0.085, 0.20, 0.06), 0.95)
	var spot_mat := _mat(Color(0.36, 0.64, 0.16), 0.9, Color(0.26, 0.66, 0.12), 0.65)
	var vein_mat := _mat(Color(0.34, 0.72, 0.18), 0.85, Color(0.28, 0.85, 0.14), 1.15)
	var outer_mat := _mat(Color(0.30, 0.06, 0.09), 0.93)
	var lip_mat := _mat(Color(0.50, 0.09, 0.12), 0.92, Color(0.36, 0.03, 0.06), 0.25)
	var inner_mat := _mat(Color(0.64, 0.05, 0.10), 0.9, Color(0.62, 0.035, 0.09), 0.85)
	var throat_mat := _mat(Color(0.16, 0.015, 0.035), 0.96)
	var tooth_mat := _mat(Color(0.86, 0.80, 0.64), 0.82, Color(0.45, 0.40, 0.28), 0.16)
	var tendril_mat := _mat(Color(0.48, 0.06, 0.32), 0.92, Color(0.40, 0.03, 0.26), 0.40)

	# стебель (дугообразный, как у гигантского цветка)
	_mi(root, _cyl(0.34, 0.46, 1.6, 10), Vector3(0.0, 0.70, 0.0), stem_mat, Vector3(0.04, 0, -0.05))
	_mi(root, _cyl(0.26, 0.35, 1.5, 10), Vector3(0.10, 1.95, 0.08), stem_mat, Vector3(0.07, 0, -0.15))
	_mi(root, _cyl(0.20, 0.27, 1.3, 10), Vector3(0.30, 3.05, 0.28), stem_mat, Vector3(0.16, 0, -0.22))

	# широкие тёмно-зелёные листья-чашечка у основания, в светлых пятнах
	for i in 6:
		var ang := float(i) / 6.0 * TAU + 0.35
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_mi(root, _sphere(0.70, 12), dir * 0.78 + Vector3(0, 0.36, 0),
			leaf_mat if i % 2 == 0 else leaf_dark, Vector3(0.0, -ang, 0.16), Vector3(1.55, 0.13, 0.78))
		for k in 3:
			var t := -0.55 + k * 0.55
			var sp := dir * (0.78 + t * 0.62) + Vector3(0, 0.50 - absf(t) * 0.10, 0)
			_mi(root, _sphere(0.075, 8), sp, spot_mat, Vector3.ZERO, Vector3(1.1, 0.3, 1.0))

	# пара листьев на стебле
	for i in 2:
		var ang2 := 2.4 + i * 2.8
		var dir2 := Vector3(cos(ang2), 0.0, sin(ang2))
		_mi(root, _sphere(0.52, 12), Vector3(0.16, 2.15 + i * 0.5, 0.14) + dir2 * 0.55, leaf_mat,
			Vector3(0.0, -ang2, 0.35), Vector3(1.45, 0.13, 0.72))

	# светящиеся зелёные прожилки на стебле (как в видео)
	for i in 5:
		var vy := 0.45 + i * 0.62
		var vx := 0.04 + i * 0.05
		var vz := 0.02 + i * 0.06
		for side in [-1.0, 1.0]:
			_mi(root, _sphere(0.065, 8), Vector3(vx + 0.24 * side, vy, vz + 0.20),
				vein_mat, Vector3.ZERO, Vector3(0.9, 2.2, 0.8))

	# голова: задняя чашечка, нижняя челюсть с алой пастью
	var head := Node3D.new()
	head.position = Vector3(0.46, 3.62, 0.42)
	head.rotation = Vector3(0.20, 0.0, 0.0)
	root.add_child(head)

	_mi(head, _sphere(0.95, 16), Vector3(0.0, 0.02, -0.42), outer_mat, Vector3.ZERO, Vector3(1.0, 0.92, 0.78))
	# светящиеся зелёные пятна-прожилки на затылке чашечки
	for sp in [Vector3(-0.52, 0.42, -0.52), Vector3(0.46, 0.50, -0.50), Vector3(0.0, 0.62, -0.62), Vector3(-0.30, 0.10, -0.72), Vector3(0.34, 0.06, -0.70)]:
		_mi(head, _sphere(0.10, 8), sp, vein_mat, Vector3.ZERO, Vector3(1.5, 0.55, 0.55))
	_mi(head, _sphere(0.95, 16), Vector3(0.0, -0.34, 0.16), outer_mat, Vector3.ZERO, Vector3(1.06, 0.42, 1.16))
	_mi(head, _sphere(0.80, 16), Vector3(0.0, -0.14, 0.22), lip_mat, Vector3.ZERO, Vector3(0.98, 0.20, 1.06))
	_mi(head, _sphere(0.58, 14), Vector3(0.0, -0.07, 0.10), inner_mat, Vector3.ZERO, Vector3(0.92, 0.20, 1.02))
	_mi(head, _sphere(0.34, 12), Vector3(0.0, -0.01, -0.02), throat_mat, Vector3.ZERO, Vector3(0.85, 0.18, 0.95))

	# верхняя челюсть на шарнире (пасть «дышит»)
	var jaw := Node3D.new()
	jaw.position = Vector3(0.0, 0.16, -0.58)
	jaw.rotation.x = -open_angle
	head.add_child(jaw)
	_mi(jaw, _sphere(0.95, 16), Vector3(0.0, 0.16, 0.74), outer_mat, Vector3.ZERO, Vector3(1.06, 0.42, 1.16))
	_mi(jaw, _sphere(0.80, 16), Vector3(0.0, -0.04, 0.78), lip_mat, Vector3.ZERO, Vector3(0.98, 0.20, 1.06))
	_mi(jaw, _sphere(0.58, 14), Vector3(0.0, -0.10, 0.74), inner_mat, Vector3.ZERO, Vector3(0.92, 0.20, 1.02))

	# зубы по краям пасти (верхние вниз, нижние вверх)
	for i in 7:
		var a := lerpf(-1.10, 1.10, float(i) / 6.0)
		_mi(jaw, _cyl(0.085, 0.0, 0.40, 6), Vector3(sin(a) * 0.84, -0.06, 0.74 + cos(a) * 0.76), tooth_mat,
			Vector3(0.10 * cos(a), 0, -0.10 * sin(a)))
		_mi(head, _cyl(0.0, 0.085, 0.38, 6), Vector3(sin(a) * 0.88, -0.06, 0.20 + cos(a) * 0.82), tooth_mat,
			Vector3(-0.10 * cos(a), 0, -0.10 * sin(a)))

	# малиновые шипы-щупальца у основания
	var tendril_data := [
		[0.55, 1.55, 0.85], [1.45, 1.25, 1.05], [2.35, 1.85, 0.78], [3.25, 1.35, 1.0],
		[4.15, 1.65, 0.72], [5.05, 1.20, 1.12], [5.85, 1.70, 0.80],
	]
	for td in tendril_data:
		var ta: float = td[0]
		var tl: float = td[1]
		var tilt: float = td[2]
		var dir3 := Vector3(cos(ta), 0.0, sin(ta))
		var r_off := 0.95 + tl * 0.30
		_mi(root, _cyl(0.0, 0.095, tl, 6), Vector3(dir3.x * r_off, 0.22 + tl * 0.34, dir3.z * r_off), tendril_mat,
			Vector3(0.0, -ta, -tilt))

	_predator_jaws.append({
		"node": jaw, "base": -open_angle, "amp": 0.14,
		"phase": pos.x * 0.7 + pos.z * 0.45,
	})
	return root


# ============================================================
#  СБОРКА УРОВНЯ
# ============================================================

func _build_route() -> void:
	# --- Стартовый остров ---
	var start_isl := _island(0.0, 0.0, 8.0, 5.2, "grass", 1)
	_tree(start_isl, Vector3(-4.0, 0.0, 9.2), 1.15, Color(0.08, 0.27, 0.07), Color(0.13, 0.40, 0.11), true, 11)
	_tree(start_isl, Vector3(4.3, 0.0, 9.8), 0.8, Color(0.24, 0.12, 0.40), Color(0.34, 0.18, 0.52), true, 12)
	_rock(start_isl, Vector3(4.0, 0.0, 4.9), 0.75, Color(0.24, 0.19, 0.30))
	_rock(start_isl, Vector3(-3.2, 0.0, 4.2), 0.55, Color(0.26, 0.20, 0.28))
	_mini_mushroom(start_isl, Vector3(-4.6, 0.0, 6.4), 0.9, Color(0.58, 0.18, 0.30))
	_mini_mushroom(start_isl, Vector3(3.0, 0.0, 11.3), 0.7, Color(0.34, 0.18, 0.58))
	_path_stones(Vector3(0, 0, 9.6), Vector3(0.0, 0, 3.0), 0.0)
	# маленькое хищное растение на краю стартового острова
	_predator_plant(Vector3(-4.4, 0.0, 5.5), 0.62, deg_to_rad(40.0), 0.45)

	# --- Ступень-камень A ---
	_island(-1.8, 1.25, 1.0, 2.0, "stone", 2)

	# --- Гриб 1 (фиолетовый) ---
	_mushroom(-0.5, 2.6, -4.5, 2.8, Color(0.36, 0.16, 0.60))

	# --- Гриб 2 (розово-красный) ---
	_mushroom(-5.0, 3.9, -10.3, 2.7, Color(0.56, 0.16, 0.26))

	# --- Остров с домиком на дереве ---
	var isl2 := _island(-1.5, 5.2, -21.0, 7.0, "grass", 3)
	_path_stones(Vector3(-3.4, 0, -15.3), Vector3(-1.5, 0, -21.0), 5.2)
	_treehouse(Vector3(-1.5, 5.2, -23.5))
	_tree(isl2, Vector3(4.2, 0.0, -19.0), 1.0, Color(0.22, 0.11, 0.38), Color(0.32, 0.17, 0.50), true, 21)
	_tree(isl2, Vector3(-5.8, 0.0, -23.8), 0.9, Color(0.08, 0.27, 0.07), Color(0.13, 0.40, 0.11), true, 22)
	_rock(isl2, Vector3(4.6, 0.0, -24.6), 0.7, Color(0.24, 0.19, 0.30))
	_mini_mushroom(isl2, Vector3(5.2, 0.0, -16.6), 1.0, Color(0.58, 0.18, 0.30))
	_mini_mushroom(isl2, Vector3(-5.2, 0.0, -16.8), 0.8, Color(0.34, 0.18, 0.58))
	# тыква у крыльца
	_mi(self, _sphere(0.28, 14), Vector3(0.9, 5.2 + 0.24, -20.7), _mat(Color(0.72, 0.38, 0.12), 0.8), Vector3.ZERO, Vector3(1, 0.85, 1))
	# маленькое хищное растение на левом краю острова
	_predator_plant(Vector3(-6.6, 5.2, -17.8), 0.82, deg_to_rad(30.0), 0.50)

	# --- Камни-ступени вверх ---
	_island(6.5, 6.4, -13.6, 1.6, "stone", 4)
	_island(8.0, 7.6, -18.5, 2.0, "stone", 5)

	# --- Гриб 3 (большой сине-фиолетовый) ---
	_mushroom(6.5, 8.9, -24.5, 2.8, Color(0.27, 0.17, 0.56))

	# --- Остров цели (высокий, добираться полётом) ---
	var goal := _island(2.0, 12.0, -38.0, 5.0, "grass", 6)
	_path_stones(Vector3(2.0, 0, -34.2), Vector3(2.0, 0, -40.0), 12.0)
	_tree(goal, Vector3(-2.8, 0.0, -40.6), 1.05, Color(0.27, 0.13, 0.44), Color(0.38, 0.20, 0.56), true, 31)
	_tree(goal, Vector3(5.6, 0.0, -36.0), 0.9, Color(0.08, 0.28, 0.07), Color(0.14, 0.41, 0.11), true, 32)
	_rock(goal, Vector3(-3.6, 0.0, -35.0), 0.65, Color(0.26, 0.20, 0.32))
	_mini_mushroom(goal, Vector3(5.2, 0.0, -41.2), 0.9, Color(0.34, 0.18, 0.58))
	_giant_lollipop(goal, Vector3(2.0, 0.0, -41.0))

	# --- Гигантские хищные растения в реке по сторонам арены ---
	_predator_plant(Vector3(-10.0, RIVER_Y - 0.2, -0.5), 2.9, deg_to_rad(62.0), 0.58)
	_predator_plant(Vector3(10.8, RIVER_Y - 0.2, -8.8), 3.1, deg_to_rad(-68.0), 0.52)
	_predator_plant(Vector3(-11.6, RIVER_Y - 0.2, -18.5), 3.3, deg_to_rad(70.0), 0.60)
	_predator_plant(Vector3(11.5, RIVER_Y - 0.2, -33.5), 4.0, deg_to_rad(-62.0), 0.50)


func _giant_lollipop(parent: Node3D, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var stick_mat := _mat(Color(0.62, 0.58, 0.52), 0.8)
	_mi(root, _cyl(0.16, 0.2, 4.2, 12), Vector3(0, 2.1, 0), stick_mat)
	var swirl := StandardMaterial3D.new()
	swirl.albedo_texture = CandyScript.make_swirl(Color(1.0, 0.28, 0.58), Color(1.0, 0.88, 0.76))
	swirl.roughness = 0.7
	swirl.emission_enabled = true
	swirl.emission_texture = swirl.albedo_texture
	swirl.emission_energy_multiplier = 0.45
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
	_mi(root, _box(Vector3(1.4, 0.5, 1.4)), Vector3(0, 0.25, 0), _mat(Color(0.30, 0.15, 0.50), 0.85))


func _build_background() -> void:
	# Гигантские деревья вдали (тёмные кроны над лесом)
	var palettes := [
		[Color(0.08, 0.28, 0.07), Color(0.14, 0.41, 0.11)],
		[Color(0.26, 0.13, 0.42), Color(0.36, 0.19, 0.54)],
		[Color(0.36, 0.15, 0.24), Color(0.48, 0.22, 0.32)],
		[Color(0.28, 0.22, 0.07), Color(0.40, 0.31, 0.10)],
	]
	var defs := [
		[8.0, 34.0, 15.0], [48.0, 38.0, 18.0], [95.0, 36.0, 14.0],
		[140.0, 40.0, 17.0], [185.0, 34.0, 15.0], [225.0, 38.0, 19.0],
		[268.0, 37.0, 14.5], [312.0, 41.0, 17.5], [345.0, 34.0, 14.0],
		[70.0, 56.0, 22.0], [200.0, 59.0, 23.0], [300.0, 54.0, 21.0],
	]
	for i in defs.size():
		var d: Array = defs[i]
		var pal: Array = palettes[i % palettes.size()]
		_giant_tree(d[0], d[1], d[2], pal[0], pal[1], 100 + i)

	# Тёмные горы-силуэты в розово-бордовой дымке (как в видео)
	var mountains := [
		[Vector3(0, -22, -152), 46.0, Vector3(1.55, 1.15, 0.8), Color(0.20, 0.095, 0.15)],
		[Vector3(-62, -22, -132), 42.0, Vector3(1.3, 0.95, 0.8), Color(0.17, 0.085, 0.15)],
		[Vector3(58, -22, -136), 44.0, Vector3(1.35, 1.05, 0.8), Color(0.18, 0.085, 0.14)],
		[Vector3(26, -22, -144), 36.0, Vector3(1.2, 1.3, 0.8), Color(0.23, 0.10, 0.15)],
		[Vector3(-28, -22, -148), 38.0, Vector3(1.25, 1.4, 0.8), Color(0.21, 0.095, 0.15)],
		[Vector3(-104, -22, -88), 40.0, Vector3(1.2, 1.0, 0.9), Color(0.15, 0.08, 0.14)],
		[Vector3(104, -22, -90), 42.0, Vector3(1.2, 1.05, 0.9), Color(0.15, 0.08, 0.14)],
	]
	for mn in mountains:
		var mmat := _mat(mn[3], 1.0)
		var mmi := _mi(self, _sphere(mn[1], 18), mn[0], mmat, Vector3.ZERO, mn[2])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Облака
	var cloud_defs := [
		[Vector3(-22, 24, -42), 1.5, 1], [Vector3(24, 28, -48), 1.8, 2],
		[Vector3(-38, 30, -8), 1.7, 3], [Vector3(36, 25, -8), 1.4, 4],
		[Vector3(4, 34, -70), 2.1, 5], [Vector3(-30, 22, -65), 1.6, 6],
		[Vector3(38, 34, -50), 1.6, 7], [Vector3(0, 27, 26), 1.8, 8],
	]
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
		hud.show_toast("Ой! Упала в реку — возвращаемся на остров", Color(1.0, 0.82, 0.72), 1.6)


func _on_player_jumped() -> void:
	pass


func _process(delta: float) -> void:
	# --- анимация реки и хищных растений ---
	_anim_t += delta
	for f in _river_foam:
		var fn: Node3D = f["node"]
		var fz: float = fn.position.z + f["speed"] * delta
		if fz > RIVER_Z_NEAR:
			fz = RIVER_Z_FAR
		fn.position = Vector3(f["x"] + sin(_anim_t * 0.6 + f["phase"]) * 0.5,
			RIVER_Y + 0.10 + sin(_anim_t * 1.7 + f["phase"] * 2.0) * 0.05, fz)
	for j in _predator_jaws:
		var jaw: Node3D = j["node"]
		jaw.rotation.x = j["base"] + sin(_anim_t * 1.15 + j["phase"]) * j["amp"]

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
