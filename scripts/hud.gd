extends CanvasLayer
## Интерфейс: счётчик конфет, шкала полёта, подсказки, экран победы.

var _candy_count: Label
var _stamina_bar: ProgressBar
var _stamina_fill: StyleBoxFlat
var _stamina_caption: Label
var _toast: Label
var _toast_tween: Tween
var _win_root: Control
var _win_time: Label


func _label(text: String, size: int, color := Color(1, 1, 1), outline := 7) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.16, 0.07, 0.24, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	return l


func _ready() -> void:
	layer = 10

	# --- счётчик конфет (слева сверху) ---
	var candy_box := VBoxContainer.new()
	candy_box.position = Vector2(26, 18)
	candy_box.add_theme_constant_override("separation", -2)
	add_child(candy_box)
	var cap := _label("КОНФЕТКИ", 17, Color(1.0, 0.85, 0.95), 5)
	candy_box.add_child(cap)
	_candy_count = _label("0 / 0", 40, Color(1.0, 0.97, 0.98))
	candy_box.add_child(_candy_count)

	# --- шкала полёта (справа сверху) ---
	var fly_box := Control.new()
	fly_box.anchor_left = 1.0
	fly_box.anchor_right = 1.0
	fly_box.offset_left = -330.0
	fly_box.offset_right = -26.0
	fly_box.offset_top = 18.0
	fly_box.offset_bottom = 100.0
	add_child(fly_box)

	var fly_title := _label("ПОЛЁТ  ·  Shift", 17, Color(0.8, 0.95, 1.0), 5)
	fly_title.position = Vector2(0, 0)
	fly_title.size = Vector2(304, 24)
	fly_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fly_box.add_child(fly_title)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.position = Vector2(0, 30)
	_stamina_bar.size = Vector2(304, 26)
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 1.0
	_stamina_bar.step = 0.001
	_stamina_bar.value = 1.0
	_stamina_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.07, 0.24, 0.72)
	bg.set_corner_radius_all(13)
	bg.set_border_width_all(2)
	bg.border_color = Color(1, 1, 1, 0.45)
	_stamina_fill = StyleBoxFlat.new()
	_stamina_fill.bg_color = Color(1.0, 0.45, 0.80)
	_stamina_fill.set_corner_radius_all(11)
	_stamina_bar.add_theme_stylebox_override("background", bg)
	_stamina_bar.add_theme_stylebox_override("fill", _stamina_fill)
	fly_box.add_child(_stamina_bar)

	_stamina_caption = _label("", 15, Color(1.0, 0.95, 0.8), 4)
	_stamina_caption.position = Vector2(0, 58)
	_stamina_caption.size = Vector2(304, 22)
	_stamina_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fly_box.add_child(_stamina_caption)

	# --- подсказка по управлению (снизу) ---
	var hint := _label("WASD — движение   ·   Пробел — прыжок / вверх в полёте   ·   Shift — полёт   ·   Ctrl — вниз в полёте   ·   R — заново   ·   Esc — курсор",
		15, Color(0.96, 0.93, 1.0, 0.92), 5)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 10.0
	hint.offset_right = -10.0
	hint.offset_top = -36.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)

	# --- всплывающие сообщения ---
	_toast = _label("", 28, Color(1, 1, 1), 8)
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.offset_top = 96.0
	_toast.offset_bottom = 140.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	add_child(_toast)

	# --- экран победы ---
	_win_root = Control.new()
	_win_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_win_root.visible = false
	add_child(_win_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.10, 0.04, 0.18, 0.62)
	_win_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_win_root.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.93, 0.98, 0.97)
	sb.set_corner_radius_all(26)
	sb.set_border_width_all(4)
	sb.border_color = Color(1.0, 0.55, 0.80)
	sb.set_content_margin_all(34)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := _label("ПОБЕДА!", 64, Color(1.0, 0.38, 0.70), 0)
	title.add_theme_color_override("font_outline_color", Color(0.55, 0.15, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var sub := _label("Все конфетки в Конфетном лесу собраны!", 24, Color(0.45, 0.22, 0.55), 0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	_win_time = _label("", 22, Color(0.62, 0.35, 0.62), 0)
	_win_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_win_time)

	var again := _label("Нажми R, чтобы сыграть ещё раз", 20, Color(0.35, 0.15, 0.45), 0)
	again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(again)


func set_candies(count: int, total: int) -> void:
	_candy_count.text = "%d / %d" % [count, total]


func set_stamina(ratio: float, flying: bool, on_floor: bool) -> void:
	_stamina_bar.value = ratio
	if ratio < 0.25:
		_stamina_fill.bg_color = Color(1.0, 0.32, 0.32)
	elif ratio < 0.5:
		_stamina_fill.bg_color = Color(1.0, 0.68, 0.30)
	else:
		_stamina_fill.bg_color = Color(1.0, 0.45, 0.80)
	if flying:
		_stamina_caption.text = "Летим!"
		_stamina_caption.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	elif ratio < 0.25:
		_stamina_caption.text = "Полёт почти иссяк — приземлись"
		_stamina_caption.add_theme_color_override("font_color", Color(1.0, 0.6, 0.6))
	elif ratio < 0.999 and (on_floor or not on_floor):
		if not on_floor:
			_stamina_caption.text = "Восстанавливается на земле"
			_stamina_caption.add_theme_color_override("font_color", Color(1.0, 0.85, 0.65))
		else:
			_stamina_caption.text = "Восстанавливается..."
			_stamina_caption.add_theme_color_override("font_color", Color(0.9, 0.85, 1.0))
	else:
		_stamina_caption.text = "Готово"


func show_toast(text: String, color := Color(1, 1, 1), duration := 2.2) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


func show_win(time_sec: float) -> void:
	var m := int(time_sec) / 60
	var s := int(time_sec) % 60
	_win_time.text = "Время: %d:%02d" % [m, s]
	_win_root.visible = true
	_win_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_win_root, "modulate:a", 1.0, 0.4)
