extends CharacterBody3D
## Свинья-единорог: платформер + ограниченный по выносливости полёт.

signal jumped
signal landed
signal flight_started
signal respawned

const SPEED := 7.0
const ACCEL := 40.0
const AIR_ACCEL := 18.0
const JUMP_VELOCITY := 9.0
const GRAVITY := 22.0
const MAX_FALL_SPEED := 26.0
const FLY_SPEED := 7.5
const FLY_ASCEND := 4.6
const FLY_DESCEND := 3.6
const FLY_HOVER_SINK := 0.45
const STAMINA_MAX := 4.0
const STAMINA_DRAIN := 1.0          # секунд полёта
const STAMINA_REGEN := 1.35
const REGEN_DELAY := 0.4
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const MOUSE_SENS := 0.0028
const PITCH_MIN := -1.10
const PITCH_MAX := 0.32
const FALL_LIMIT := -7.8
const MODEL_PATH := "res://assets/models/pig_unicorn.glb"

var stamina := STAMINA_MAX
var flying := false
var respawn_point := Vector3.ZERO
var controls_enabled := true

var _yaw := 0.0
var _pitch := -0.32
var _coyote := 0.0
var _jump_buffer := 0.0
var _regen_delay := 0.0
var _was_on_floor := true
var _respawn_timer := 0.0
var _flap_phase := 0.0
var _facing := 0.0
var _tilt := 0.0

var model: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _trail: CPUParticles3D
var _pivot: Node3D
var _arm: SpringArm3D
var _camera: Camera3D
var camera_pivot: Node3D

var _sfx_jump: AudioStreamPlayer
var _sfx_land: AudioStreamPlayer
var _sfx_flap: AudioStreamPlayer


func _ready() -> void:
	# --- физическое тело ---
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48
	cap.height = 1.55
	col.shape = cap
	col.position = Vector3(0, 0.78, 0)
	add_child(col)

	_build_model()
	_build_hero_light()
	_build_camera()
	_build_trail()
	_build_sfx()
	_apply_camera_rotation()


func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)

	# Готовая модель из Blender (единорог-свинья): материалы и вершинные цвета
	# запечены в GLB, крылья — два узла WingL/WingR для взмахов.
	var scn: PackedScene = load(MODEL_PATH)
	if scn == null:
		push_error("Не удалось загрузить модель " + MODEL_PATH)
		_wing_l = Node3D.new()
		_wing_r = Node3D.new()
		model.add_child(_wing_l)
		model.add_child(_wing_r)
		return
	var inst: Node3D = scn.instantiate()
	inst.name = "PigUnicornModel"
	model.add_child(inst)
	_tune_model_materials(inst)
	_wing_l = inst.find_child("WingL", true, false) as Node3D
	_wing_r = inst.find_child("WingR", true, false) as Node3D
	if _wing_l == null:
		_wing_l = Node3D.new()
		model.add_child(_wing_l)
	if _wing_r == null:
		_wing_r = Node3D.new()
		model.add_child(_wing_r)


func _build_hero_light() -> void:
	# Мягкий тёплый свет вокруг героини (без бликов): она остаётся светлым пятном
	# в тёмном лесу и не блестит при вращении камеры.
	var fill := OmniLight3D.new()
	fill.name = "HeroFill"
	fill.position = Vector3(0.0, 1.9, 0.9)
	fill.light_color = Color(1.0, 0.88, 0.80)
	fill.light_energy = 0.75
	fill.omni_range = 6.0
	fill.omni_attenuation = 1.2
	fill.light_specular = 0.0
	fill.shadow_enabled = false
	add_child(fill)


func _tune_model_materials(root: Node) -> void:
	# Полностью матовые «плюшевые» материалы: убираем блики и любую зависимость
	# яркости от ракурса камеры, чтобы героиня не блестела при поворотах камеры.
	var done := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		if String(m.name) == "Fur" or String(m.name).ends_with("_Fur"):
			# Тонкие ворсинки шерсти в игре мерцают «бисером» на поворотах камеры —
			# скрываем их: гладкая матовая шёрстка, как в видео.
			m.visible = false
			continue
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if not (mat is StandardMaterial3D):
				continue
			var b: StandardMaterial3D = mat
			var key := b.resource_name
			if done.has(key):
				continue
			done[key] = true
			b.metallic = 0.0
			b.metallic_specular = 0.0
			b.roughness = 1.0
			b.rim_enabled = false
			b.clearcoat_enabled = false
			# Карты нормалей «ворс»/«пупырышки» на солнце дают белую «бисерную»
			# рябь, которая переливается при повороте камеры — отключаем их.
			b.normal_enabled = false
			if key == "Hair":
				b.albedo_color = Color(0.88, 0.82, 0.95)
			elif key == "Eye":
				b.albedo_color = Color(0.006, 0.006, 0.008)


func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	_pivot.position = Vector3(0, 1.15, 0)
	add_child(_pivot)
	camera_pivot = _pivot

	_arm = SpringArm3D.new()
	_arm.spring_length = 6.2
	_arm.margin = 0.25
	_arm.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 0.28
	_arm.shape = shape
	_pivot.add_child(_arm)

	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.near = 0.08
	_camera.far = 500.0
	_camera.current = true
	_arm.add_child(_camera)


func _build_trail() -> void:
	_trail = CPUParticles3D.new()
	_trail.name = "RainbowTrail"
	_trail.amount = 48
	_trail.lifetime = 0.75
	_trail.local_coords = false
	_trail.emitting = false
	_trail.position = Vector3(0, 0.9, -0.35)
	_trail.direction = Vector3(0, 0.25, -1)
	_trail.spread = 38.0
	_trail.gravity = Vector3(0, 1.2, 0)
	_trail.initial_velocity_min = 0.3
	_trail.initial_velocity_max = 1.3
	_trail.damping_min = 1.0
	_trail.damping_max = 2.0
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 0.3
	_trail.scale_amount_min = 0.10
	_trail.scale_amount_max = 0.22
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mesh.material = pm
	_trail.mesh = mesh
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.25, 0.65, 0.95), Color(1.0, 0.82, 0.20, 0.92),
		Color(0.30, 0.95, 0.50, 0.85), Color(0.30, 0.65, 1.0, 0.60),
		Color(0.70, 0.35, 1.0, 0.0)
	])
	_trail.color_ramp = grad
	add_child(_trail)


func _build_sfx() -> void:
	_sfx_jump = _make_sfx("res://assets/audio/jump.wav", -6.0)
	_sfx_land = _make_sfx("res://assets/audio/land.wav", -10.0)
	_sfx_flap = _make_sfx("res://assets/audio/flap.wav", -4.0)


func _make_sfx(path: String, volume_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = volume_db
	p.max_polyphony = 3
	add_child(p)
	return p


func _apply_camera_rotation() -> void:
	_pivot.rotation.y = _yaw
	_arm.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, PITCH_MIN, PITCH_MAX)
		_apply_camera_rotation()


func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()

	# --- выносливость полёта ---
	if flying:
		stamina = maxf(0.0, stamina - STAMINA_DRAIN * delta)
		if stamina <= 0.0:
			_stop_flying()
	elif on_floor:
		if _regen_delay > 0.0:
			_regen_delay -= delta
		else:
			stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * delta)
	else:
		_regen_delay = REGEN_DELAY

	# --- ввод ---
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var wish := right * input.x + fwd * (-input.y)
	if wish.length() > 1.0:
		wish = wish.normalized()

	var want_fly := controls_enabled and Input.is_action_pressed("fly")
	if want_fly and not flying and stamina > 0.05:
		_start_flying()
	elif not want_fly and flying:
		_stop_flying()
	if flying and stamina <= 0.0:
		_stop_flying()

	# --- горизонтальное движение ---
	var target_speed := FLY_SPEED if flying else SPEED
	var accel := ACCEL if on_floor else AIR_ACCEL
	if flying:
		accel = 26.0
	var target_h := wish * target_speed
	velocity.x = move_toward(velocity.x, target_h.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_h.z, accel * delta)

	# --- вертикальное движение ---
	if flying:
		var target_vy := -FLY_HOVER_SINK
		if controls_enabled and Input.is_action_pressed("jump"):
			target_vy = FLY_ASCEND
		elif controls_enabled and Input.is_action_pressed("descend"):
			target_vy = -FLY_DESCEND
		velocity.y = move_toward(velocity.y, target_vy, 22.0 * delta)
	else:
		if on_floor:
			_coyote = COYOTE_TIME
			if not _was_on_floor:
				_sfx_land.play()
				landed.emit()
		else:
			_coyote = maxf(0.0, _coyote - delta)
			velocity.y = maxf(velocity.y - GRAVITY * delta, -MAX_FALL_SPEED)

		if controls_enabled and Input.is_action_just_pressed("jump"):
			_jump_buffer = JUMP_BUFFER
		else:
			_jump_buffer = maxf(0.0, _jump_buffer - delta)

		if _jump_buffer > 0.0 and _coyote > 0.0:
			velocity.y = JUMP_VELOCITY
			_jump_buffer = 0.0
			_coyote = 0.0
			_sfx_jump.play()
			jumped.emit()

	_was_on_floor = on_floor
	move_and_slide()

	# --- точка возрождения (последняя надёжная земля) ---
	if is_on_floor() and not flying:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn_timer = 0.25
			respawn_point = global_position

	# --- упал вниз ---
	if global_position.y < FALL_LIMIT:
		do_respawn()


func _start_flying() -> void:
	flying = true
	if is_on_floor():
		velocity.y = maxf(velocity.y, 2.6)
	_trail.emitting = true
	_sfx_flap.play()
	flight_started.emit()


func _stop_flying() -> void:
	if not flying:
		return
	flying = false
	_trail.emitting = false


func do_respawn() -> void:
	_stop_flying()
	velocity = Vector3.ZERO
	global_position = respawn_point + Vector3(0, 0.2, 0)
	stamina = STAMINA_MAX
	_regen_delay = 0.0
	_was_on_floor = false
	respawned.emit()


func _process(delta: float) -> void:
	# --- поворот модели в сторону движения ---
	var hv := Vector2(velocity.x, velocity.z)
	if hv.length() > 0.6:
		_facing = lerp_angle(_facing, atan2(velocity.x, velocity.z), clampf(delta * 12.0, 0.0, 1.0))
	model.rotation.y = _facing

	# --- наклон вперёд ---
	var want_tilt := 0.0
	if flying:
		want_tilt = 0.38 + clampf(-velocity.y * 0.03, -0.15, 0.15)
	elif hv.length() > 1.0:
		want_tilt = 0.10
	_tilt = lerpf(_tilt, want_tilt, clampf(delta * 10.0, 0.0, 1.0))
	model.rotation.x = _tilt

	# --- крылья ---
	_flap_phase += delta * (24.0 if flying else 9.0)
	var flap := sin(_flap_phase) * (0.95 if flying else 0.28)
	var base_angle := 0.30 if flying else 0.05
	_wing_r.rotation.z = base_angle + flap
	_wing_l.rotation.z = -(base_angle + flap)

	# --- лёгкое покачивание в полёте ---
	var bob := sin(_flap_phase * 0.5) * 0.045 if flying else 0.0
	model.position.y = lerpf(model.position.y, bob, clampf(delta * 12.0, 0.0, 1.0))


func stamina_ratio() -> float:
	return clampf(stamina / STAMINA_MAX, 0.0, 1.0)


func stamina_max() -> float:
	return STAMINA_MAX
