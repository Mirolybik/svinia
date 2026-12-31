extends SceneTree
## Смоук-тест механик: запуск через `godot --headless --path . -s tests/smoke.gd`

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  OK   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await create_timer(0.6).timeout

	var player: CharacterBody3D = main.player
	print("=== SMOKE TEST ===")
	check(player != null, "игрок создан")
	check(main._total == 20, "конфеток 20 (получено %d)" % main._total)
	check(player.is_on_floor(), "игрок стоит на стартовом острове")
	check(is_equal_approx(player.stamina, player.stamina_max()), "выносливость полёта полная на старте")

	# --- движение ---
	var z0: float = player.global_position.z
	Input.action_press("move_forward")
	await create_timer(0.8).timeout
	Input.action_release("move_forward")
	check(player.global_position.z < z0 - 1.5, "движение вперёд работает (z %.2f -> %.2f)" % [z0, player.global_position.z])

	# --- прыжок ---
	await create_timer(0.4).timeout
	var y_floor: float = player.global_position.y
	Input.action_press("jump")
	await create_timer(0.28).timeout
	Input.action_release("jump")
	var y_peak: float = player.global_position.y
	check(y_peak > y_floor + 0.8, "прыжок работает (y %.2f -> %.2f)" % [y_floor, y_peak])
	await create_timer(0.8).timeout

	# --- полёт ---
	player.global_position = main.SPAWN_POS
	player.velocity = Vector3.ZERO
	player.stamina = player.stamina_max()
	await create_timer(0.3).timeout
	var y_before: float = player.global_position.y
	Input.action_press("fly")
	Input.action_press("jump")
	await create_timer(1.0).timeout
	var y_after: float = player.global_position.y
	check(player.flying, "полёт включается по Shift")
	check(y_after > y_before + 2.0, "полёт поднимает вверх (y %.2f -> %.2f)" % [y_before, y_after])
	check(player.stamina < player.stamina_max() - 0.5, "полёт тратит выносливость (%.2f из %.2f)" % [player.stamina, player.stamina_max()])

	# --- полёт не бесконечный ---
	await create_timer(3.6).timeout
	Input.action_release("fly")
	Input.action_release("jump")
	check(not player.flying, "полёт прекращается, когда шкала опустела")
	check(player.stamina <= 0.01, "выносливость обнулилась (%.3f)" % player.stamina)
	check(not player.is_on_floor(), "в воздухе без полёта игрок падает")

	# --- восстановление на земле ---
	player.stamina = 0.0
	player.global_position = main.SPAWN_POS
	player.velocity = Vector3.ZERO
	await create_timer(0.3).timeout
	check(player.is_on_floor(), "игрок снова на земле")
	await create_timer(1.6).timeout
	check(player.stamina > 0.8, "выносливость восстанавливается на земле (%.2f)" % player.stamina)

	# --- сбор конфетки касанием ---
	var before: int = main._collected
	var candies: Array = []
	for ch in main.get_children():
		if ch.get_script() == load("res://scripts/candy.gd"):
			candies.append(ch)
	for c in candies:
		if is_instance_valid(c) and not c._taken:
			player.global_position = c.global_position - Vector3(0, 0.5, 0)
			player.velocity = Vector3.ZERO
			break
	await create_timer(0.3).timeout
	check(main._collected == before + 1, "конфетка собирается при касании (%d -> %d)" % [before, main._collected])

	# --- падение вниз возвращает на землю ---
	player.global_position = Vector3(0, -8.0, 0)
	await create_timer(0.3).timeout
	check(player.global_position.y > -1.0, "после падения игрок возрождается на платформе (y %.2f)" % player.global_position.y)

	# --- победа при сборе всех конфеток ---
	for c in candies:
		if is_instance_valid(c) and not c._taken:
			player.global_position = c.global_position - Vector3(0, 0.5, 0)
			player.velocity = Vector3.ZERO
			await create_timer(0.15).timeout
	check(main._collected == main._total, "собраны все конфетки (%d / %d)" % [main._collected, main._total])
	check(main._won, "экран победы срабатывает")
	check(main.hud._win_root.visible, "оверлей победы виден")

	print("=== ИТОГ: %s (%d ошибок) ===" % ["УСПЕХ" if failures == 0 else "ПРОВАЛ", failures])
	quit(0 if failures == 0 else 1)
