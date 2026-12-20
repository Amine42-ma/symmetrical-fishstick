extends Node
# الصوت: أجواء مستمرة، نبض قلب يزداد قرب الوحش، ومؤثرات ثلاثية الأبعاد

var cache := {}
var amb: AudioStreamPlayer
var heart: AudioStreamPlayer

func _ready() -> void:
	amb = AudioStreamPlayer.new()
	heart = AudioStreamPlayer.new()
	add_child(amb)
	add_child(heart)
	amb.stream = _loop("ambient")
	amb.volume_db = -6.0
	heart.stream = _loop("heartbeat")
	heart.volume_db = -60.0

func s(n: String) -> AudioStream:
	if not cache.has(n):
		cache[n] = load("res://%s.wav" % n)
	return cache[n]

func _loop(n: String) -> AudioStream:
	var st: AudioStreamWAV = s(n).duplicate()
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.data.size() / 2.0)
	return st

func start() -> void:
	if not amb.playing:
		amb.play()
	if not heart.playing:
		heart.play()

func stop() -> void:
	amb.stop()
	heart.stop()

func set_danger(d: float) -> void:
	d = clampf(d, 0.0, 1.0)
	heart.volume_db = lerpf(-60.0, -3.0, d)
	heart.pitch_scale = lerpf(0.8, 1.6, d)

func play(n: String, db: float = 0.0, pitch: float = 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = s(n)
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at(n: String, pos: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	var sc := get_tree().current_scene
	if sc == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s(n)
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 5.0
	p.max_distance = 35.0
	sc.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
