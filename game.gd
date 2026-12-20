extends Node3D
# اللعبة: بيت مبني بالكود، مفاتيح، أبواب، وحش، لاعبون (أونلاين أو أوفلاين)

const U = preload("res://util.gd")
const PlayerS = preload("res://player.gd")
const MonsterS = preload("res://monster.gd")
const HudS = preload("res://hud.gd")

const H := 3.0
const T := 0.3
const KEYS_NEEDED := 3

const WAYPOINTS = [
	Vector3(4, 0, 3), Vector3(13.5, 0, 4.5), Vector3(20, 0, 3),
	Vector3(4, 0, 12.5), Vector3(10.5, 0, 11.5), Vector3(18.5, 0, 12.5),
	Vector3(4, 0, 8), Vector3(12, 0, 8), Vector3(20, 0, 8),
]
const SPAWNS = [
	Vector3(18.5, 0.1, 11.8), Vector3(19.8, 0.1, 11.8),
	Vector3(18.5, 0.1, 13.0), Vector3(19.8, 0.1, 13.0),
]
const KEY_SPOTS = [
	Vector3(1.5, 0.72, 1.7), Vector3(12.6, 0.88, 3.2), Vector3(2.4, 0.88, 13.5),
	Vector3(12.4, 0.88, 13.4), Vector3(8.0, 1.05, 6.5),
]
# [الموضع، الحجم، النوع]  (hide = خزانة للاختباء)
const FURN = [
	[Vector3(1.5, 0.3, 1.7), Vector3(2.0, 0.6, 3.2), "box"],
	[Vector3(7.35, 1.0, 0.55), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(12, 0.4, 3), Vector3(2.4, 0.8, 1.2), "box"],
	[Vector3(9.2, 1.0, 0.55), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(23.5, 1.0, 3), Vector3(0.6, 2.0, 3.0), "box"],
	[Vector3(17.0, 1.0, 0.55), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(2.2, 0.4, 13.5), Vector3(3.0, 0.8, 1.2), "box"],
	[Vector3(7.4, 1.0, 15.45), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(12, 0.4, 13), Vector3(2.0, 0.8, 2.0), "box"],
	[Vector3(9.2, 1.0, 15.45), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(22.0, 0.3, 14.2), Vector3(3.0, 0.6, 2.0), "box"],
	[Vector3(17.0, 1.0, 15.45), Vector3(1.0, 2.0, 0.7), "hide"],
	[Vector3(8.0, 0.5, 6.5), Vector3(2.0, 1.0, 0.6), "box"],
	[Vector3(16.0, 0.25, 9.5), Vector3(2.4, 0.5, 0.6), "box"],
	[Vector3(0.95, 1.0, 6.55), Vector3(1.0, 2.0, 0.7), "hide"],
]

var region: NavigationRegion3D
var doors_root: Node3D
var players_root: Node3D
var hud
var monster
var players := {}
var names := {}
var idxs := {}
var doors := {}
var keys := {}
var collected := 0
var days_left := 5
var over := false
var spawn_counter := 0
var wall_mat: StandardMaterial3D
var flickers: Array = []
var t := 0.0

func _ready() -> void:
	randomize()
	_build_env()
	region = NavigationRegion3D.new()
	region.name = "Region"
	add_child(region)
	doors_root = Node3D.new()
	doors_root.name = "Doors"
	add_child(doors_root)
	_build_house()
	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	hud = HudS.new()
	hud.name = "Hud"
	add_child(hud)
	monster = MonsterS.new()
	monster.name = "Monster"
	monster.game = self
	add_child(monster)
	_bake_nav()
	Sfx.start()
	Net.player_left.connect(_on_player_left)
	if multiplayer.is_server():
		monster.ai = true
		monster.stun = 8.0
		var idx: Array = range(KEY_SPOTS.size())
		idx.shuffle()
		_spawn_keys(idx.slice(0, KEYS_NEEDED))
		names[1] = Net.player_name
		idxs[1] = spawn_counter
		spawn_player(1, Net.player_name, spawn_counter)
		spawn_counter += 1
	else:
		hud.show_msg("جاري الاتصال بالجلسة...", 4.0)
		_client_ready.rpc_id(1, Net.player_name)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		leave_game()

func leave_game() -> void:
	Net.leave()
	Sfx.stop()
	get_tree().change_scene_to_file("res://main.tscn")

# ------------------------------------------------------------------ البيئة
func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.30, 0.40)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.03, 0.05)
	env.fog_density = 0.035
	we.environment = env
	add_child(we)

func _box(parent: Node, pos: Vector3, sz: Vector3, m: Material, kind: String = "", id: String = "") -> StaticBody3D:
	var b := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = U.box(sz)
	mi.material_override = m
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	b.add_child(cs)
	b.position = pos
	if kind != "":
		b.set_meta("kind", kind)
		b.set_meta("id", id)
	parent.add_child(b)
	return b

func _wall_seg(a: Vector2, b: Vector2) -> void:
	var l := a.distance_to(b)
	if l < 0.01:
		return
	var c := (a + b) / 2.0
	var sz := Vector3(l, H, T) if absf(a.y - b.y) < 0.001 else Vector3(T, H, l)
	_box(region, Vector3(c.x, H / 2.0, c.y), sz, wall_mat)

func _wall_x(z: float, x0: float, x1: float, gaps: Array) -> void:
	var cur := x0 - T / 2.0
	for g in gaps:
		_wall_seg(Vector2(cur, z), Vector2(g[0] - g[1] / 2.0, z))
		cur = g[0] + g[1] / 2.0
	_wall_seg(Vector2(cur, z), Vector2(x1 + T / 2.0, z))

func _wall_z(x: float, z0: float, z1: float, gaps: Array) -> void:
	var cur := z0 - T / 2.0
	for g in gaps:
		_wall_seg(Vector2(x, cur), Vector2(x, g[0] - g[1] / 2.0))
		cur = g[0] + g[1] / 2.0
	_wall_seg(Vector2(x, cur), Vector2(x, z1 + T / 2.0))

func _door(id: String, hinge: Vector3, along: Vector3, w: float, locked: bool = false) -> void:
	var pivot := Node3D.new()
	pivot.name = id
	pivot.position = hinge
	var m := U.mat(Color(0.45, 0.10, 0.08) if locked else Color(0.28, 0.16, 0.08))
	var sz := Vector3(w, 2.2, 0.1) if along.x != 0.0 else Vector3(0.1, 2.2, w)
	_box(pivot, along * (w / 2.0) + Vector3(0, 1.1, 0), sz, m, "door", id)
	pivot.set_meta("open", false)
	pivot.set_meta("locked", locked)
	pivot.set_meta("w", w)
	pivot.set_meta("along", along)
	doors_root.add_child(pivot)
	doors[id] = pivot

func _build_house() -> void:
	wall_mat = U.tex_mat("res://wall.png", Color(0.8, 0.76, 0.68), 0.5)
	var floor_mat := U.tex_mat("res://floor.png", Color(0.75, 0.65, 0.55), 0.5)
	var ceil_mat := U.mat(Color(0.12, 0.10, 0.09))
	var furn_mat := U.mat(Color(0.22, 0.14, 0.09))
	var closet_mat := U.mat(Color(0.16, 0.10, 0.07))
	_box(region, Vector3(12, -0.1, 8), Vector3(24.6, 0.2, 16.6), floor_mat)
	_box(region, Vector3(12, H + 0.1, 8), Vector3(24.6, 0.2, 16.6), ceil_mat)
	_wall_x(0.0, 0.0, 24.0, [])
	_wall_x(16.0, 0.0, 24.0, [])
	_wall_z(24.0, 0.0, 16.0, [])
	_wall_z(0.0, 0.0, 16.0, [[8.0, 2.0]])
	for z in [6.0, 10.0]:
		_wall_x(z, 0.0, 24.0, [[4.0, 1.4], [12.0, 1.4], [20.0, 1.4]])
	for x in [8.0, 16.0]:
		_wall_z(x, 0.0, 6.0, [[3.0, 1.4]])
		_wall_z(x, 10.0, 16.0, [[13.0, 1.4]])
	for cx in [4.0, 12.0, 20.0]:
		_door("dn%d" % int(cx), Vector3(cx - 0.68, 0, 6.0), Vector3(1, 0, 0), 1.36)
		_door("ds%d" % int(cx), Vector3(cx - 0.68, 0, 10.0), Vector3(1, 0, 0), 1.36)
	for x in [8.0, 16.0]:
		_door("vn%d" % int(x), Vector3(x, 0, 3.0 - 0.68), Vector3(0, 0, 1), 1.36)
		_door("vs%d" % int(x), Vector3(x, 0, 13.0 - 0.68), Vector3(0, 0, 1), 1.36)
	_door("front", Vector3(0, 0, 7.0), Vector3(0, 0, 1), 2.0, true)
	var ci := 0
	for f in FURN:
		if f[2] == "hide":
			var pos: Vector3 = f[0]
			var cxr := floorf(pos.x / 8.0) * 8.0 + 4.0
			var czr := 3.0
			if pos.z > 10.0:
				czr = 13.0
			elif pos.z >= 6.0:
				czr = 8.0
			var b := _box(region, pos, f[1], closet_mat, "hide", "c%d" % ci)
			var ex := Vector3(cxr - pos.x, 0.0, czr - pos.z).normalized() * 1.15
			b.set_meta("exit", ex)
			ci += 1
		else:
			_box(region, f[0], f[1], furn_mat)
	for c in [Vector2(4, 3), Vector2(12, 3), Vector2(20, 3), Vector2(4, 13), Vector2(12, 13),
			Vector2(20, 13), Vector2(4, 8), Vector2(12, 8), Vector2(20, 8)]:
		var l := OmniLight3D.new()
		l.position = Vector3(c.x, 2.5, c.y)
		l.light_color = Color(1.0, 0.78, 0.55)
		l.light_energy = 0.8
		l.omni_range = 9.0
		add_child(l)
		U.prim(self, U.sphere(0.08), l.position, Color(1, 0.9, 0.6), Vector3.ZERO, true)
		if randf() < 0.4:
			flickers.append(l)

func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	nm.agent_radius = 0.4
	nm.agent_height = 1.8
	nm.cell_size = 0.2
	nm.cell_height = 0.2
	region.navigation_mesh = nm
	region.bake_navigation_mesh(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	monster.nav_ready = true

# ------------------------------------------------------------------ المفاتيح
func _spawn_keys(spots: Array) -> void:
	for i in spots:
		var id := "k%d" % i
		if keys.has(id):
			continue
		var b := StaticBody3D.new()
		b.collision_layer = 8
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.35, 0.2, 0.35)
		cs.shape = sh
		b.add_child(cs)
		var gold := Color(1.0, 0.8, 0.2)
		U.prim(b, U.box(Vector3(0.22, 0.03, 0.05)), Vector3.ZERO, gold, Vector3.ZERO, true)
		U.prim(b, U.cyl(0.06, 0.06, 0.02), Vector3(-0.13, 0, 0), gold, Vector3(PI / 2.0, 0, 0), true)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.3)
		l.light_energy = 0.4
		l.omni_range = 2.0
		b.add_child(l)
		b.set_meta("kind", "key")
		b.set_meta("id", id)
		b.position = KEY_SPOTS[i]
		add_child(b)
		keys[id] = b

# ------------------------------------------------------------------ الشبكة
@rpc("any_peer", "reliable")
func _client_ready(pname: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	names[id] = pname
	for pid in players:
		spawn_player.rpc_id(id, pid, names.get(pid, "لاعب"), idxs.get(pid, 0))
	idxs[id] = spawn_counter
	spawn_player.rpc(id, pname, spawn_counter)
	spawn_counter += 1
	var open_doors: Array = []
	for did in doors:
		if doors[did].get_meta("open"):
			open_doors.append(did)
	var spots: Array = []
	for kid in keys:
		spots.append(int(str(kid).substr(1)))
	init_state.rpc_id(id, spots, collected, open_doors, days_left)

@rpc("authority", "reliable")
func init_state(spots: Array, got: int, open_doors: Array, days: int) -> void:
	_spawn_keys(spots)
	collected = got
	days_left = days
	for did in open_doors:
		var d = doors.get(did)
		if d != null:
			d.set_meta("open", true)
			d.rotation.y = PI * 0.46

@rpc("authority", "call_local", "reliable")
func spawn_player(id: int, pname: String, idx: int) -> void:
	if players.has(id):
		return
	var p = PlayerS.new()
	p.name = str(id)
	p.game = self
	p.pid = id
	p.pname = pname
	p.is_local = (id == multiplayer.get_unique_id())
	p.spawn_pos = SPAWNS[idx % SPAWNS.size()]
	p.position = p.spawn_pos
	players_root.add_child(p)
	players[id] = p
	if p.is_local:
		var m := "ابحث عن %d مفاتيح ثم افتح الباب الأمامي. لا تُصدر ضجيجاً!" % KEYS_NEEDED
		if multiplayer.is_server() and Net.online:
			m += "\nعنوان الجلسة: %s  (منفذ UDP %d)" % [Net.local_ip(), Net.PORT]
		hud.show_msg(m, 8.0)

func _on_player_left(id: int) -> void:
	var p = players.get(id)
	if p != null:
		p.queue_free()
		players.erase(id)

@rpc("any_peer", "unreliable")
func player_state(pid: int, pos: Vector3, ry: float, pitch: float, mode: int, hid: bool) -> void:
	var p = players.get(pid)
	if p != null and not p.is_local:
		p.net_update(pos, ry, pitch, mode, hid)

@rpc("authority", "unreliable")
func monster_state(pos: Vector3, ry: float, st: int) -> void:
	if monster != null:
		monster.on_net(pos, ry, st)

# ------------------------------------------------------------------ التفاعل
@rpc("any_peer", "call_local", "reliable")
func request_interact(kind: String, id: String) -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	var p = players.get(who)
	if p == null or p.dead or over:
		return
	match kind:
		"key":
			var k = keys.get(id)
			if k != null and p.global_position.distance_to(k.global_position) < 4.0:
				key_taken.rpc(id, who)
		"door":
			var d = doors.get(id)
			if d == null or p.global_position.distance_to(d.global_position) > 6.0:
				return
			if d.get_meta("locked"):
				if collected >= KEYS_NEEDED:
					d.set_meta("locked", false)
					door_set.rpc(id, true)
					game_over.rpc(true)
				else:
					toast.rpc_id(who, "الباب مقفل — تحتاج %d مفاتيح (لديكم %d)" % [KEYS_NEEDED, collected])
			else:
				door_set.rpc(id, not d.get_meta("open"))

@rpc("authority", "call_local", "reliable")
func key_taken(id: String, who: int) -> void:
	var k = keys.get(id)
	if k == null:
		return
	var kp: Vector3 = k.global_position
	Sfx.play_at("key", kp, 0.0)
	k.queue_free()
	keys.erase(id)
	collected += 1
	if who == multiplayer.get_unique_id():
		hud.show_msg("وجدت مفتاحاً! (%d/%d)" % [collected, KEYS_NEEDED])
	if multiplayer.is_server():
		make_noise(kp, 5.0)

@rpc("authority", "call_local", "reliable")
func door_set(id: String, open: bool) -> void:
	var d = doors.get(id)
	if d == null:
		return
	d.set_meta("open", open)
	var tw := create_tween()
	tw.tween_property(d, "rotation:y", (PI * 0.46) if open else 0.0, 0.5)
	var c: Vector3 = d.global_position + d.get_meta("along") * (float(d.get_meta("w")) * 0.5)
	Sfx.play_at("door_open" if open else "door_close", c, -2.0)
	if multiplayer.is_server():
		make_noise(c, 9.0 if open else 12.0)

@rpc("authority", "call_local", "reliable")
func toast(text: String) -> void:
	hud.show_msg(text)

func make_noise(pos: Vector3, radius: float) -> void:
	if monster != null and monster.ai:
		monster.hear_noise(pos, radius)

# ------------------------------------------------------------------ الإمساك والنهاية
func catch_player(pid: int) -> void:
	if not multiplayer.is_server() or over:
		return
	var p = players.get(pid)
	if p == null or p.dead:
		return
	days_left -= 1
	caught.rpc(pid, days_left)
	if days_left <= 0:
		await get_tree().create_timer(2.0).timeout
		game_over.rpc(false)

@rpc("authority", "call_local", "reliable")
func caught(pid: int, days: int) -> void:
	days_left = days
	var p = players.get(pid)
	if p != null:
		p.on_caught()

@rpc("authority", "call_local", "reliable")
func game_over(won: bool) -> void:
	over = true
	hud.hide_overlay(false)
	hud.fade_to(0.0, 0.5)
	hud.show_big("نجوتم من البيت!" if won else "انتهت الأيام... أمسكت بكم")
	if multiplayer.is_server():
		get_tree().create_timer(6.0).timeout.connect(func() -> void: back_to_menu.rpc())

@rpc("authority", "call_local", "reliable")
func back_to_menu() -> void:
	leave_game()

# ------------------------------------------------------------------ كل إطار
func _process(dt: float) -> void:
	t += dt
	for l in flickers:
		l.light_energy = 0.8 if fmod(t * 0.7 + l.position.x, 5.0) < 4.5 else randf_range(0.0, 0.8)
	for k in keys.values():
		k.rotate_y(dt * 1.5)
	hud.set_info("المفاتيح: %d/%d     الأيام المتبقية: %d" % [collected, KEYS_NEEDED, days_left])
	var me = players.get(multiplayer.get_unique_id())
	if me != null and monster != null and not me.dead:
		var d: float = me.global_position.distance_to(monster.global_position)
		var danger := clampf(1.0 - d / 13.0, 0.0, 1.0)
		if monster.cur_state == 2:
			danger = maxf(danger, 0.35)
		hud.set_danger(danger)
		Sfx.set_danger(danger)
	else:
		hud.set_danger(0.0)
		Sfx.set_danger(0.0)
