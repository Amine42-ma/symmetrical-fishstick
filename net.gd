extends Node
# الشبكة: لعب فردي (خادم محلي) أو أونلاين عبر ENet

signal player_joined(id)
signal player_left(id)
signal connected
signal failed

const PORT := 7777
const MAX_PLAYERS := 4

var player_name := "لاعب"
var online := false

func _ready() -> void:
	_setup_input()
	multiplayer.peer_connected.connect(func(id: int) -> void: player_joined.emit(id))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: player_left.emit(id))
	multiplayer.connected_to_server.connect(func() -> void: connected.emit())
	multiplayer.connection_failed.connect(func() -> void: failed.emit())
	multiplayer.server_disconnected.connect(_on_server_lost)

func host(online_mode: bool) -> bool:
	online = online_mode
	if online_mode:
		var peer := ENetMultiplayerPeer.new()
		var err: int = peer.create_server(PORT, MAX_PLAYERS - 1)
		if err != OK:
			return false
		multiplayer.multiplayer_peer = peer
		return true
	# فردي: خادم على الجهاز نفسه فقط
	for p in range(PORT + 1, PORT + 20):
		var peer2 := ENetMultiplayerPeer.new()
		peer2.set_bind_ip("127.0.0.1")
		var err2: int = peer2.create_server(p, 1)
		if err2 == OK:
			multiplayer.multiplayer_peer = peer2
			return true
	return false

func join(ip: String) -> bool:
	online = true
	var peer := ENetMultiplayerPeer.new()
	var err: int = peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	return true

func leave() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func local_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	return "127.0.0.1"

func _on_server_lost() -> void:
	leave()
	Sfx.stop()
	get_tree().change_scene_to_file("res://main.tscn")

func _setup_input() -> void:
	var map := {
		"fwd": [KEY_W, KEY_UP],
		"back": [KEY_S, KEY_DOWN],
		"left": [KEY_A, KEY_LEFT],
		"right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT],
		"crouch": [KEY_CTRL, KEY_C],
		"interact": [KEY_E],
	}
	for a in map:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in map[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
