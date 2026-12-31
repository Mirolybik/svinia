extends SceneTree
## Бот-проходчик маршрута: проверяет, что все прыжки и финальный перелёт реально проходятся.
## Запуск: godot --headless --path . -s tests/route.gd

var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await create_timer(0.3).timeout
	var player: CharacterBody3D = main.player
	main._start_msec = Time.get_ticks_msec()
	if main.hud._toast_tween:
		main.hud._toast_tween.kill()
	main.hud._toast.modulate.a = 0.0

	print("=== ROUTE TEST ===")

	# (from_xz, from_top, from_radius, to_xz, to_top, to_radius, lead, back, name)
	var jumps := [
		[Vector2(0, 8), 0.0, 5.04, Vector2(-1.8, 1.0), 1.25, 1.94, 2.6, 3.4, "старт -> камень A"],
		[Vector2(-1.8, 1.0), 1.25, 1.94, Vector2(-0.5, -4.5), 2.432, 2.072, 0.0, 1.3, "камень A -> гриб 1"],
		[Vector2(-0.5, -4.5), 2.432, 2.072, Vector2(-5.0, -10.3), 3.738, 1.998, 0.0, 1.5, "гриб 1 -> гриб 2"],
		[Vector2(-5.0, -10.3), 3.738, 1.998, Vector2(-1.5, -21.0), 5.2, 6.79, 0.0, 1.5, "гриб 2 -> остров с домиком"],
		[Vector2(-1.5, -21.0), 5.2, 6.79, Vector2(6.5, -13.6), 6.4, 1.552, 0.2, 1.5, "остров -> камень B"],
		[Vector2(6.5, -13.6), 6.4, 1.552, Vector2(8.0, -18.5), 7.6, 1.94, 0.0, 1.2, "камень B -> камень C"],
		[Vector2(8.0, -18.5), 7.6, 1.94, Vector2(6.5, -24.5), 8.732, 2.072, 0.0, 1.2, "камень C -> гриб 3"],
	]
	for j in jumps:
		var ok: bool = await _try_jump(player, j[0], j[1], j[2], j[3], j[4], j[5], j[6], j[7])
		if not ok:
			failures += 1
		print("  %s  %s" % ["OK  " if ok else "FAIL", j[8]])

	# Финальный перелёт: гриб 3 -> остров цели (только полётом)
	var ok_fly: bool = await _try_fly(player, Vector2(6.5, -24.5), 8.732, 2.072, Vector2(2.0, -38.0), 12.0, 4.85, 1.15)
	if not ok_fly:
		failures += 1
	print("  %s  %s" % ["OK  " if ok_fly else "FAIL", "гриб 3 -> остров цели (полёт)"])

	print("=== ИТОГ МАРШРУТА: %s (%d ошибок) ===" % ["ПРОХОДИМ" if failures == 0 else "ЕСТЬ ПРОБЛЕМЫ", failures])
	quit(0 if failures == 0 else 1)


func _place(player: CharacterBody3D, xz: Vector2, y: float, dir: Vector2) -> void:
	player.flying = false
	player._trail.emitting = false
	player.velocity = Vector3.ZERO
	player.stamina = player.stamina_max()
	player.global_position = Vector3(xz.x, y, xz.y)
	var yaw := atan2(-dir.x, -dir.y)
	player._yaw = yaw
	player._pitch = -0.35
	player._apply_camera_rotation()
	player._facing = atan2(dir.x, dir.y)


func _try_jump(player: CharacterBody3D, from_xz: Vector2, from_top: float, from_radius: float,
		to_xz: Vector2, to_top: float, to_radius: float, lead: float, back: float) -> bool:
	var dir := (to_xz - from_xz).normalized()
	var edge := from_xz + dir * from_radius
	var start := edge - dir * back
	_place(player, start, from_top + 0.15, dir)
	await create_timer(0.35).timeout
	if not player.is_on_floor():
		print("    (не встал на пол в точке старта %s)" % str(start))
		return false
	Input.action_press("move_forward")
	var jumped := false
	var left_floor := false
	var t := 0.0
	var jump_s := back - lead
	while t < 4.0:
		await physics_frame
		t += 1.0 / 60.0
		var pos: Vector3 = player.global_position
		var s := Vector2(pos.x - start.x, pos.z - start.y).dot(dir)
		if not jumped and s >= jump_s:
			Input.action_press("jump")
			jumped = true
		if jumped and not player.is_on_floor():
			left_floor = true
		if left_floor and player.is_on_floor():
			break
	Input.action_release("jump")
	Input.action_release("move_forward")
	await create_timer(0.3).timeout
	var end_pos: Vector3 = player.global_position
	var d := Vector2(end_pos.x - to_xz.x, end_pos.z - to_xz.y).length()
	var ok: bool = player.is_on_floor() and d <= to_radius + 0.3 and absf(end_pos.y - to_top) <= 0.35
	print("    приземление: dist=%.2f (r=%.2f) y=%.2f (top=%.2f) floor=%s" % [d, to_radius, end_pos.y, to_top, str(player.is_on_floor())])
	return ok


func _try_fly(player: CharacterBody3D, from_xz: Vector2, from_top: float, from_radius: float,
		to_xz: Vector2, to_top: float, to_radius: float, hold_time: float) -> bool:
	var dir := (to_xz - from_xz).normalized()
	var edge := from_xz + dir * from_radius
	var start := edge - dir * 1.6
	_place(player, start, from_top + 0.15, dir)
	await create_timer(0.35).timeout
	if not player.is_on_floor():
		return false
	Input.action_press("move_forward")
	var started := false
	var t := 0.0
	while t < 1.2:
		await physics_frame
		t += 1.0 / 60.0
		var pos: Vector3 = player.global_position
		var s := Vector2(pos.x - start.x, pos.z - start.y).dot(dir)
		if not started and s >= 1.55:
			Input.action_press("fly")
			Input.action_press("jump")
			started = true
			break
	if not started:
		Input.action_release("move_forward")
		return false
	await create_timer(hold_time).timeout
	Input.action_release("fly")
	Input.action_release("jump")
	# ждём приземления (вперёд продолжаем держать)
	t = 0.0
	while t < 4.0 and not player.is_on_floor():
		await physics_frame
		t += 1.0 / 60.0
	Input.action_release("move_forward")
	await create_timer(0.35).timeout
	var end_pos: Vector3 = player.global_position
	var d := Vector2(end_pos.x - to_xz.x, end_pos.z - to_xz.y).length()
	var ok: bool = player.is_on_floor() and d <= to_radius - 0.2 and absf(end_pos.y - to_top) <= 0.35
	print("    приземление: dist=%.2f (r=%.2f) y=%.2f (top=%.2f) floor=%s stamina=%.2f" % [d, to_radius, end_pos.y, to_top, str(player.is_on_floor()), player.stamina])
	return ok
