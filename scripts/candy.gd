extends Area3D
## Конфетка-леденец: вращается, покачивается, собирается игроком.

signal collected(candy)

static var _tex_cache: Dictionary = {}

var color_a := Color(1.0, 0.35, 0.65)
var color_b := Color(1.0, 0.95, 0.88)
var _visual: Node3D
var _t := 0.0
var _phase := 0.0
var _taken := false


static func make_swirl(a: Color, b: Color) -> ImageTexture:
	var key := "%s|%s" % [a.to_html(), b.to_html()]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / size * 2.0 - 1.0
			var v := (float(y) + 0.5) / size * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var t := fposmod(ang / TAU + r * 2.7, 1.0)
			var col := a if t < 0.5 else b
			if r > 0.9:
				col = col.darkened(0.18)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2
	monitoring = true
	_phase = randf() * TAU

	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.9
	shape.shape = sph
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)

	var swirl := StandardMaterial3D.new()
	swirl.albedo_texture = make_swirl(color_a, color_b)
	swirl.roughness = 0.25
	swirl.metallic = 0.1
	swirl.emission_enabled = true
	swirl.emission_texture = swirl.albedo_texture
	swirl.emission_energy_multiplier = 0.55

	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.14
	disc.radial_segments = 28
	disc.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	mi.material_override = swirl
	mi.rotation.x = PI * 0.5
	_visual.add_child(mi)

	var stick_mat := StandardMaterial3D.new()
	stick_mat.albedo_color = Color(0.98, 0.93, 0.82)
	stick_mat.roughness = 0.7
	var stick := CylinderMesh.new()
	stick.top_radius = 0.05
	stick.bottom_radius = 0.055
	stick.height = 0.85
	stick.radial_segments = 10
	var smi := MeshInstance3D.new()
	smi.mesh = stick
	smi.material_override = stick_mat
	smi.position = Vector3(0, -0.62, 0)
	_visual.add_child(smi)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(1.0, 0.97, 0.9)
	rim_mat.roughness = 0.5
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(1.0, 0.9, 0.8)
	rim_mat.emission_energy_multiplier = 0.25
	var rim := TorusMesh.new()
	rim.inner_radius = 0.40
	rim.outer_radius = 0.47
	rim.rings = 28
	rim.ring_segments = 8
	var rmi := MeshInstance3D.new()
	rmi.mesh = rim
	rmi.material_override = rim_mat
	rmi.rotation.x = PI * 0.5
	_visual.add_child(rmi)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _taken:
		return
	_t += delta
	_visual.rotation.y += delta * 2.4
	_visual.position.y = sin(_t * 2.2 + _phase) * 0.16
	_visual.rotation.z = sin(_t * 1.5 + _phase) * 0.12


func _on_body_entered(body: Node3D) -> void:
	if _taken or not (body is CharacterBody3D):
		return
	_taken = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	collected.emit(self)
	# Анимация исчезновения
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_visual, "scale", Vector3(1.9, 1.9, 1.9), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_visual, "position:y", 0.9, 0.22)
	tw.chain().tween_callback(queue_free)
