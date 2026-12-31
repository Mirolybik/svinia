extends SceneTree
## Снимает скриншоты игры для визуальной проверки:
## godot --path . -s tests/shot.gd -- /tmp/opencode/shots

var _out := "/tmp/opencode/shots"


func _initialize() -> void:
	_run()


func _shot(name: String, settle := 0.25) -> void:
	await create_timer(settle).timeout
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := _out + "/" + name
	img.save_png(path)
	print("saved ", path)


func _teleport(main: Node3D, pos: Vector3, yaw: float) -> void:
	var p: CharacterBody3D = main.player
	p.flying = false
	p.velocity = Vector3.ZERO
	p.global_position = pos
	p._yaw = yaw
	p._pitch = -0.32
	p._apply_camera_rotation()
	p._facing = yaw + PI
	p.respawn_point = pos


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await create_timer(0.1).timeout
	var p: CharacterBody3D = main.player

	# 1. Старт: свинка на острове, вид на лес
	await _shot("01_start.png", 1.2)

	# 2. Крупный план персонажа
	p._arm.spring_length = 3.0
	p._yaw = 0.7
	p._apply_camera_rotation()
	await _shot("02_hero_closeup.png", 0.4)
	# 2b. Крупный план спереди: мордочка, глазки-бусины, ушки и рог
	p._arm.spring_length = 2.4
	p._yaw = 0.15
	p._pitch = -0.05
	p._apply_camera_rotation()
	await _shot("02b_hero_chin.png", 0.4)
	p._arm.spring_length = 6.2
	p._yaw = 0.0
	p._pitch = -0.32
	p._apply_camera_rotation()

	# 3. Полёт над стартовым островом (с радужным следом)
	_teleport(main, Vector3(0.0, 4.0, 5.0), 0.0)
	Input.action_press("fly")
	Input.action_press("jump")
	Input.action_press("move_forward")
	await create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out + "/03_flying.png")
	print("saved flying")
	Input.action_release("fly")
	Input.action_release("jump")
	Input.action_release("move_forward")

	# 4. Грибы-платформы и остров с домиком
	p.flying = false
	p.velocity = Vector3.ZERO
	_teleport(main, Vector3(-5.0, 4.05, -10.0), 0.15)
	p._pitch = -0.22
	p._apply_camera_rotation()
	await _shot("04_mushroom_view.png", 0.6)

	# 5. Домик на дереве
	_teleport(main, Vector3(-1.5, 5.45, -16.2), 0.0)
	p._pitch = -0.18
	p._apply_camera_rotation()
	await _shot("05_treehouse.png", 0.6)

	# 6. Вид на высокий остров цели
	_teleport(main, Vector3(6.5, 9.1, -24.5), 0.35)
	p._pitch = -0.15
	p._apply_camera_rotation()
	await _shot("06_goal_island.png", 0.6)

	# 7. На острове цели
	_teleport(main, Vector3(2.0, 12.25, -34.4), 0.0)
	p._pitch = -0.25
	p._apply_camera_rotation()
	await _shot("07_goal_top.png", 0.6)

	print("done")
	quit(0)
