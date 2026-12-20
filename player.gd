extends CharacterBody3D
# اللاعب: محلي (كاميرا وتحكم) أو بعيد (صديق يظهر كمجسم)

const U = preload("res://util.gd")

var game
var pid := 1
var pname := ""
var is_local := false
var hidden := false
var dead := false
var crouch := false
var speed_mode := 0   # 0 ساكن، 1 انحناء، 2 مشي، 3 ركض
var spawn_pos := Vector3.ZERO
var head: Node3D
var cam: Camera3D
var ray: RayCast3D
var flash: SpotLight3D
var step3d: AudioStreamPlayer3D
var pitch := 0.0
var step_t := 0.0
var send_t := 0.0
var hide_exit := Vector3.ZERO
var t_pos := Vector3.ZERO
var t_ry := 0.0
var moving := false

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	step3d = AudioStreamPlayer3D.new()
	step3d.unit_size = 4.0
	step3d.max_distance = 24.0
	add_child(step3d)
	t_pos = position
	if is_local:
		_build_local()
	else:
		_build_remote()

func _build_local() -> void:
	head = Node3D.new()
	head.position.y = 1.6
	add_child(head)
	cam = Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.05
	cam.far = 60.0
	head.add_child(cam)
	cam.current = true
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.6)
	ray.collision_mask = 9
	head.add_child(ray)
	flash = SpotLight3D.new()
	flash.spot_range = 16.0
	flash.spot_angle = 32.0
	flash.light_energy = 2.5
	flash.shadow_enabled = true
	head.add_child(flash)
	game.hud.interact_pressed.connect(try_interact)
	game.hud.flash_pressed.connect(func() -> void: flash.visible = not flash.visible)
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_remote() -> void:
	var m := U.load_model("res://player.glb")
	if m != null:
		add_child(m)
	else:
		var col := Color.from_hsv(fmod(pid * 0.37, 1.0), 0.5, 0.9)
		U.prim(self, U.capsule(0.3, 1.3), Vector3(0, 0.75, 0), col)
		U.prim(self, U.sphere(0.2), Vector3(0, 1.58, 0), Color(0.85, 0.7, 0.6))
	var l := Label3D.new()
	l.text = pname
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 2.05
	l.font_size = 48
	l.pixel_size = 0.005
	l.no_depth_test = true
	l.modulate = Color(1, 1, 1, 0.85)
	add_child(l)

func _unhandled_input(e: InputEvent) -> void:
	if not is_local:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(e.relative * 0.0025)
	elif e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif e.button_index == MOUSE_BUTTON_LEFT:
			try_interact()
	elif e.is_action_pressed("interact"):
		try_interact()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F:
			flash.visible = not flash.visible
		elif e.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif e.keycode == KEY_F10:
			game.leave_game()

func _look(d: Vector2) -> void:
	rotate_y(-d.x)
	pitch = clampf(pitch - d.y, -1.4, 1.4)
	head.rotation.x = pitch

func _physics_process(dt: float) -> void:
	if not is_local:
		return
	var ld: Vector2 = game.hud.look_delta
	if ld != Vector2.ZERO:
		_look(ld * 0.0055)
		game.hud.look_delta = Vector2.ZERO
	if hidden or dead or game.over:
		velocity = Vector3.ZERO
		speed_mode = 0
	else:
		var kb := Input.get_vector("left", "right", "fwd", "back")
		var mv: Vector2 = (kb + game.hud.move_vec).limit_length(1.0)
		var run: bool = Input.is_action_pressed("run") or game.hud.run_held
		crouch = Input.is_action_pressed("crouch") or game.hud.crouch_on
		var spd := 3.0
		if crouch:
			spd = 1.6
		elif run:
			spd = 5.0
		if mv.length() < 0.1:
			speed_mode = 0
		elif crouch:
			speed_mode = 1
		elif run:
			speed_mode = 3
		else:
			speed_mode = 2
		var dir := transform.basis * Vector3(mv.x, 0.0, mv.y)
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		if is_on_floor():
			velocity.y = -1.0
		else:
			velocity.y -= 20.0 * dt
		move_and_slide()
		head.position.y = lerpf(head.position.y, 1.0 if crouch else 1.6, dt * 8.0)
		_footsteps(dt, mv.length() > 0.1)
	send_t -= dt
	if send_t <= 0.0:
		send_t = 1.0 / 15.0
		game.player_state.rpc(pid, global_position, rotation.y, pitch, speed_mode, hidden)

func _footsteps(dt: float, moving_now: bool) -> void:
	if not moving_now or speed_mode == 0:
		step_t = 0.0
		return
	step_t -= dt
	if step_t <= 0.0:
		step_t = 0.35 if speed_mode == 3 else 0.55
		var vol := -30.0
		match speed_mode:
			3: vol = 0.0
			2: vol = -5.0
			1: vol = -22.0
		step3d.stream = Sfx.s("step")
		step3d.volume_db = vol - (6.0 if is_local else 0.0)
		step3d.pitch_scale = randf_range(0.85, 1.15)
		step3d.play()

func _process(dt: float) -> void:
	if is_local:
		_update_prompt()
	else:
		var old := global_position
		var k := clampf(dt * 14.0, 0.0, 1.0)
		global_position = global_position.lerp(t_pos, k)
		rotation.y = lerp_angle(rotation.y, t_ry, k)
		moving = old.distance_to(global_position) / maxf(dt, 0.0001) > 0.5
		visible = not hidden
		_footsteps(dt, moving and not hidden)

func _update_prompt() -> void:
	var t := ""
	if hidden:
		t = "اضغط تفاعل للخروج"
	elif not dead:
		ray.force_raycast_update()
		if ray.is_colliding():
			var c = ray.get_collider()
			if c != null and c.has_meta("kind"):
				var id: String = c.get_meta("id")
				match c.get_meta("kind"):
					"key": t = "التقاط المفتاح"
					"hide": t = "اختبئ"
					"door":
						if id == "front":
							t = "اخرج من البيت" if game.collected >= game.KEYS_NEEDED else "الباب مقفل — تحتاج المفاتيح"
						else:
							var d = game.doors.get(id)
							t = "أغلق الباب" if (d != null and d.get_meta("open")) else "افتح الباب"
	game.hud.set_prompt(t)

func try_interact() -> void:
	if not is_local or dead or game.over:
		return
	if hidden:
		leave_hide()
		return
	ray.force_raycast_update()
	if not ray.is_colliding():
		return
	var c = ray.get_collider()
	if c == null or not c.has_meta("kind"):
		return
	var kind: String = c.get_meta("kind")
	if kind == "hide":
		enter_hide(c)
	else:
		game.request_interact.rpc_id(1, kind, c.get_meta("id"))

func enter_hide(c) -> void:
	hidden = true
	collision_layer = 0
	collision_mask = 0
	hide_exit = c.get_meta("exit")
	global_position = Vector3(c.global_position.x, 0.0, c.global_position.z)
	head.position.y = 1.5
	game.hud.hide_overlay(true)
	Sfx.play("door_close", -8.0)

func leave_hide() -> void:
	hidden = false
	global_position += hide_exit
	collision_layer = 2
	collision_mask = 1
	game.hud.hide_overlay(false)

func noise_radius() -> float:
	if hidden or dead:
		return 0.0
	match speed_mode:
		3: return 13.0
		2: return 6.5
		1: return 2.5
	return 0.0

func net_update(pos: Vector3, ry: float, _p: float, mode: int, hid: bool) -> void:
	t_pos = pos
	t_ry = ry
	speed_mode = mode
	hidden = hid

func on_caught() -> void:
	dead = true
	if hidden and is_local:
		leave_hide()
	hidden = false
	if is_local:
		game.hud.fade_to(1.0, 0.08)
		Sfx.play("jumpscare", 3.0)
	await get_tree().create_timer(3.0).timeout
	if is_local:
		global_position = spawn_pos
		velocity = Vector3.ZERO
		game.hud.fade_to(0.0, 1.2)
	dead = false
