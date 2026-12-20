extends CanvasLayer
# الواجهة: فينيت وحبيبات، رسائل، أزرار اللمس المتعدد (عصا حركة + نظر + أزرار)

signal interact_pressed
signal flash_pressed

const VIG := """
shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	float d = length(UV - vec2(0.5));
	float v = smoothstep(0.30, 0.85, d);
	float tt = mod(TIME, 10.0);
	float n = fract(sin(dot(floor(UV * 300.0) + vec2(tt * 7.0, tt * 3.0), vec2(12.9898, 78.233))) * 43758.5453);
	if (isnan(n) || isinf(n)) {
		n = 0.0;
	}
	float a = clamp(v * (0.75 + strength * 0.3) + n * 0.045, 0.0, 1.0);
	COLOR = vec4(clamp(strength * 0.25, 0.0, 1.0), 0.0, 0.0, a);
}
"""

var touch_mode := false
var move_vec := Vector2.ZERO
var look_delta := Vector2.ZERO
var run_held := false
var crouch_on := false
var fingers := {}
var stick_on := false
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var buttons := {}
var vig_mat: ShaderMaterial
var prompt: Label
var info: Label
var msg: Label
var big: Label
var fade: ColorRect
var hide_top: ColorRect
var hide_bot: ColorRect
var draw_layer: Control
var msg_t := 0.0
var sz := Vector2(1280, 720)

func _ready() -> void:
	layer = 10
	touch_mode = OS.has_feature("mobile")
	var vig := ColorRect.new()
	add_child(vig)
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIG
	vig_mat = ShaderMaterial.new()
	vig_mat.shader = sh
	vig.material = vig_mat

	hide_top = _bar(0.0, 0.44)
	hide_bot = _bar(0.56, 1.0)

	info = _label(26, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	info.offset_left = 20
	info.offset_top = 12
	msg = _label(30, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_TOP)
	msg.offset_top = 80
	prompt = _label(30, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_BOTTOM)
	prompt.offset_bottom = -230 if touch_mode else -140
	big = _label(64, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)

	draw_layer = Control.new()
	add_child(draw_layer)
	draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_layer.draw.connect(_draw_touch)

	fade = ColorRect.new()
	add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.color = Color(0, 0, 0, 0)

	get_viewport().size_changed.connect(_layout)
	_layout()

func _bar(a0: float, a1: float) -> ColorRect:
	var r := ColorRect.new()
	add_child(r)
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	r.anchor_top = a0
	r.anchor_bottom = a1
	r.offset_left = 0
	r.offset_right = 0
	r.offset_top = 0
	r.offset_bottom = 0
	r.color = Color(0, 0, 0, 0.96)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	return r

func _label(fs: int, ha: HorizontalAlignment, va: VerticalAlignment) -> Label:
	var l := Label.new()
	add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = ha
	l.vertical_alignment = va
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	return l

func _layout() -> void:
	sz = get_viewport().get_visible_rect().size
	if not touch_mode:
		return
	var defs := {
		"interact": [Vector2(sz.x - 130, sz.y - 150), 70.0, "تفاعل"],
		"run": [Vector2(sz.x - 290, sz.y - 95), 52.0, "ركض"],
		"crouch": [Vector2(sz.x - 275, sz.y - 215), 44.0, "انحناء"],
		"flash": [Vector2(sz.x - 70, sz.y - 300), 38.0, "ضوء"],
	}
	for n in defs:
		var d = defs[n]
		if not buttons.has(n):
			var l := Label.new()
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.add_theme_font_size_override("font_size", 22)
			draw_layer.add_child(l)
			buttons[n] = {"c": Vector2.ZERO, "r": 0.0, "l": l, "down": false}
		var b = buttons[n]
		b["c"] = d[0]
		b["r"] = d[1]
		var lab: Label = b["l"]
		lab.position = d[0] - Vector2(d[1], d[1])
		lab.size = Vector2(d[1], d[1]) * 2.0
		lab.text = d[2]

func _process(dt: float) -> void:
	if msg_t > 0.0:
		msg_t -= dt
		if msg_t <= 0.0:
			msg.text = ""
	draw_layer.queue_redraw()

func _draw_touch() -> void:
	draw_layer.draw_circle(sz / 2.0, 3.0, Color(1, 1, 1, 0.6))
	if not touch_mode:
		return
	for n in buttons:
		var b = buttons[n]
		var on: bool = b["down"] or (n == "crouch" and crouch_on)
		draw_layer.draw_circle(b["c"], b["r"], Color(1, 1, 1, 0.30 if on else 0.12))
		draw_layer.draw_arc(b["c"], b["r"], 0.0, TAU, 40, Color(1, 1, 1, 0.5), 3.0)
	if stick_on:
		draw_layer.draw_circle(stick_origin, 80.0, Color(1, 1, 1, 0.10))
		var k := stick_origin + (stick_pos - stick_origin).limit_length(80.0)
		draw_layer.draw_circle(k, 34.0, Color(1, 1, 1, 0.35))

func _hit_button(p: Vector2) -> String:
	for n in buttons:
		var b = buttons[n]
		if p.distance_to(b["c"]) <= float(b["r"]) * 1.15:
			return n
	return ""

func _btn_down(n: String) -> void:
	buttons[n]["down"] = true
	match n:
		"interact": interact_pressed.emit()
		"run": run_held = true
		"crouch": crouch_on = not crouch_on
		"flash": flash_pressed.emit()

func _btn_up(n: String) -> void:
	buttons[n]["down"] = false
	if n == "run":
		run_held = false

func _input(e: InputEvent) -> void:
	if not touch_mode:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var kind := _hit_button(e.position)
			if kind != "":
				fingers[e.index] = kind
				_btn_down(kind)
			elif e.position.x < sz.x * 0.4:
				fingers[e.index] = "stick"
				stick_on = true
				stick_origin = e.position
				stick_pos = e.position
				move_vec = Vector2.ZERO
			else:
				fingers[e.index] = "look"
		else:
			var k: String = fingers.get(e.index, "")
			if k == "stick":
				stick_on = false
				move_vec = Vector2.ZERO
			elif k != "" and k != "look":
				_btn_up(k)
			fingers.erase(e.index)
	elif e is InputEventScreenDrag:
		var k2: String = fingers.get(e.index, "")
		if k2 == "stick":
			stick_pos = e.position
			move_vec = ((stick_pos - stick_origin) / 80.0).limit_length(1.0)
		elif k2 == "look":
			look_delta += e.relative

# ---- واجهة برمجية للّعبة ----
func set_info(t: String) -> void:
	info.text = t

func set_prompt(t: String) -> void:
	prompt.text = t

func show_msg(t: String, secs: float = 3.5) -> void:
	msg.text = t
	msg_t = secs

func show_big(t: String) -> void:
	big.text = t

func set_danger(d: float) -> void:
	vig_mat.set_shader_parameter("strength", d)

func hide_overlay(on: bool) -> void:
	hide_top.visible = on
	hide_bot.visible = on

func fade_to(a: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, t)
