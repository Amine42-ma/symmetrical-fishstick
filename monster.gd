extends CharacterBody3D
# الوحش: يتجول، يسمع الضجيج، يرى اللاعبين، يطاردهم، ويفتح الأبواب (الذكاء على الخادم فقط)

const U = preload("res://util.gd")

enum S { PATROL, INVESTIGATE, CHASE }

var game
var ai := false
var nav_ready := false
var state := S.PATROL
var cur_state := 0
var agent: NavigationAgent3D
var tgt := Vector3.ZERO
var lose_t := 0.0
var stun := 0.0
var wait_t := 0.0
var path_t := 0.0
var door_t := 0.0
var send_t := 0.0
var net_pos := Vector3.ZERO
var net_ry := 0.0
var step_t := 0.0
var growl_t := 10.0
var step3d: AudioStreamPlayer3D
var voice3d: AudioStreamPlayer3D
var last_pos := Vector3.ZERO
var cur_speed := 0.0

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 1.0
	agent.radius = 0.4
	agent.height = 1.8
	add_child(agent)
	step3d = AudioStreamPlayer3D.new()
	step3d.unit_size = 5.0
	step3d.max_distance = 30.0
	add_child(step3d)
	voice3d = AudioStreamPlayer3D.new()
	voice3d.unit_size = 6.0
	voice3d.max_distance = 40.0
	add_child(voice3d)
	position = Vector3(4, 0.1, 3)
	net_pos = position
	last_pos = position
	_build_visual()

func _build_visual() -> void:
	var m := U.load_model("res://monster.glb")
	if m != null:
		add_child(m)
	else:
		var skin := Color(0.78, 0.72, 0.62)
		U.prim(self, U.cyl(0.22, 0.55, 1.25), Vector3(0, 0.62, 0), Color(0.25, 0.12, 0.2))
		U.prim(self, U.sphere(0.22), Vector3(0, 1.5, 0.05), skin)
		U.prim(self, U.sphere(0.25), Vector3(0, 1.56, 0.12), Color(0.55, 0.55, 0.55))
		U.prim(self, U.sphere(0.035), Vector3(-0.08, 1.52, -0.19), Color(1, 0.1, 0.1), Vector3.ZERO, true)
		U.prim(self, U.sphere(0.035), Vector3(0.08, 1.52, -0.19), Color(1, 0.1, 0.1), Vector3.ZERO, true)
		U.prim(self, U.cyl(0.05, 0.05, 0.7), Vector3(-0.26, 1.2, -0.3), skin, Vector3(-1.9, 0, 0))
		U.prim(self, U.cyl(0.05, 0.05, 0.7), Vector3(0.26, 1.2, -0.3), skin, Vector3(-1.9, 0, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.3, 0.25)
	l.light_energy = 0.5
	l.omni_range = 4.0
	l.position.y = 1.5
	add_child(l)

# ---- يستقبله العملاء من الخادم ----
func on_net(pos: Vector3, ry: float, st: int) -> void:
	net_pos = pos
	net_ry = ry
	if st == 2 and cur_state != 2:
		roar()
	cur_state = st

func roar() -> void:
	voice3d.stream = Sfx.s("growl")
	voice3d.volume_db = 6.0
	voice3d.play()

func hear(pos: Vector3) -> void:
	if state == S.CHASE:
		return
	state = S.INVESTIGATE
	tgt = pos
	path_t = 0.0

func hear_noise(pos: Vector3, radius: float) -> void:
	if global_position.distance_to(pos) < radius:
		hear(pos)

func _physics_process(dt: float) -> void:
	cur_speed = global_position.distance_to(last_pos) / maxf(dt, 0.0001)
	last_pos = global_position
	_audio(dt)
	if game.over:
		return
	if not ai:
		var k := clampf(dt * 10.0, 0.0, 1.0)
		global_position = global_position.lerp(net_pos, k)
		rotation.y = lerp_angle(rotation.y, net_ry, k)
		return
	if not nav_ready:
		return
	if stun > 0.0:
		stun -= dt
		velocity = Vector3.ZERO
		_broadcast(dt)
		return
	_sense(dt)
	_navigate(dt)
	_try_catch()
	_assist_doors(dt)
	_broadcast(dt)

func _broadcast(dt: float) -> void:
	cur_state = int(state)
	send_t -= dt
	if send_t <= 0.0:
		send_t = 1.0 / 15.0
		game.monster_state.rpc(global_position, rotation.y, cur_state)

func _sense(dt: float) -> void:
	var seen = _find_visible()
	if seen != null:
		if state != S.CHASE:
			roar()
		state = S.CHASE
		tgt = seen.global_position
		lose_t = 4.0
	elif state == S.CHASE:
		lose_t -= dt
		if lose_t <= 0.0:
			state = S.INVESTIGATE
			path_t = 0.0
	if state != S.CHASE:
		for p in game.players.values():
			var r: float = p.noise_radius()
			if r > 0.0 and global_position.distance_to(p.global_position) < r:
				hear(p.global_position)

func _find_visible():
	var eye := global_position + Vector3(0, 1.5, 0)
	var fwd := -global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var best = null
	var best_d := 999.0
	for p in game.players.values():
		if p.hidden or p.dead:
			continue
		var tp: Vector3 = p.global_position + Vector3(0, 1.2, 0)
		var to := tp - eye
		var d := to.length()
		if d > 15.0:
			continue
		if d > 2.5 and fwd.dot(to.normalized()) < 0.35:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, tp, 1)
		if space.intersect_ray(q).is_empty() and d < best_d:
			best = p
			best_d = d
	return best

func _navigate(dt: float) -> void:
	path_t -= dt
	var speed := 1.8
	match state:
		S.PATROL:
			speed = 1.8
			if agent.is_navigation_finished():
				wait_t -= dt
				if wait_t <= 0.0:
					wait_t = randf_range(1.0, 3.0)
					agent.target_position = game.WAYPOINTS.pick_random()
				_stop(dt)
				return
		S.INVESTIGATE:
			speed = 2.7
			if path_t <= 0.0:
				path_t = 0.3
				agent.target_position = tgt
			if agent.is_navigation_finished():
				state = S.PATROL
				wait_t = 1.5
				_stop(dt)
				return
		S.CHASE:
			speed = 4.1
			if path_t <= 0.0:
				path_t = 0.2
				agent.target_position = tgt
	var next := agent.get_next_path_position()
	var dir := next - global_position
	dir.y = 0.0
	if dir.length() > 0.15:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(dt * 8.0, 0.0, 1.0))
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	_gravity(dt)
	move_and_slide()

func _stop(dt: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_gravity(dt)
	move_and_slide()

func _gravity(dt: float) -> void:
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= 20.0 * dt

func _try_catch() -> void:
	for p in game.players.values():
		if p.hidden or p.dead:
			continue
		var d := Vector2(global_position.x - p.global_position.x, global_position.z - p.global_position.z).length()
		if d < 1.1 and absf(global_position.y - p.global_position.y) < 1.5:
			game.catch_player(p.pid)
			stun = 3.5
			state = S.PATROL
			var far: Vector3 = game.WAYPOINTS[0]
			for w in game.WAYPOINTS:
				if w.distance_to(p.global_position) > far.distance_to(p.global_position):
					far = w
			global_position = far + Vector3(0, 0.1, 0)
			agent.target_position = global_position
			break

func _assist_doors(dt: float) -> void:
	door_t -= dt
	if door_t > 0.0:
		return
	door_t = 0.25
	for id in game.doors:
		var d: Node3D = game.doors[id]
		if d.get_meta("open") or d.get_meta("locked"):
			continue
		var c: Vector3 = d.global_position + d.get_meta("along") * (float(d.get_meta("w")) * 0.5)
		if Vector2(c.x - global_position.x, c.z - global_position.z).length() < 2.1:
			game.door_set.rpc(id, true)

func _audio(dt: float) -> void:
	if cur_speed > 0.4:
		step_t -= dt
		if step_t <= 0.0:
			step_t = 0.75 if cur_speed < 3.0 else 0.42
			step3d.stream = Sfx.s("step2")
			step3d.pitch_scale = randf_range(0.8, 1.0)
			step3d.volume_db = 4.0
			step3d.play()
	growl_t -= dt
	if growl_t <= 0.0:
		growl_t = randf_range(9.0, 18.0)
		voice3d.stream = Sfx.s("growl")
		voice3d.volume_db = 0.0
		voice3d.pitch_scale = randf_range(0.85, 1.1)
		voice3d.play()
