extends Control
# القائمة الرئيسية: لعب فردي، استضافة أونلاين، أو انضمام عبر IP

var name_edit: LineEdit
var ip_edit: LineEdit
var status: Label

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop()
	var th := Theme.new()
	th.default_font_size = 30
	if ResourceLoader.exists("res://ui.ttf"):
		th.default_font = load("res://ui.ttf")
	theme = th
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.02, 0.02)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var cc := CenterContainer.new()
	add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(560, 0)
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)

	var title := Label.new()
	title.text = "بيت الرعب"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
	vb.add_child(title)

	name_edit = LineEdit.new()
	name_edit.placeholder_text = "اسمك"
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(name_edit)

	vb.add_child(_btn("لعب فردي (أوفلاين)", func() -> void: _start(false)))
	vb.add_child(_btn("استضافة لعبة أونلاين", func() -> void: _start(true)))

	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "عنوان IP للمضيف"
	ip_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(ip_edit)
	vb.add_child(_btn("انضمام", _join))

	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(status)

func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 72)
	b.pressed.connect(cb)
	return b

func _nm() -> String:
	var n := name_edit.text.strip_edges()
	return n if n != "" else "لاعب"

func _start(online_mode: bool) -> void:
	Net.player_name = _nm()
	if Net.host(online_mode):
		get_tree().change_scene_to_file("res://game.tscn")
	else:
		status.text = "تعذّر إنشاء الجلسة"

func _join() -> void:
	Net.player_name = _nm()
	status.text = "جاري الاتصال..."
	if not Net.join(ip_edit.text):
		status.text = "عنوان غير صالح"
		return
	Net.connected.connect(_on_connected, CONNECT_ONE_SHOT)
	Net.failed.connect(_on_failed, CONNECT_ONE_SHOT)

func _on_connected() -> void:
	get_tree().change_scene_to_file("res://game.tscn")

func _on_failed() -> void:
	status.text = "فشل الاتصال بالمضيف"
