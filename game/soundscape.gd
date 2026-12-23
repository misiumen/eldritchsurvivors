extends RefCounted

var night: AudioStreamPlayer
var horror: AudioStreamPlayer
var current: AudioStreamPlayer

func setup(game: Node2D, sounds: Array[AudioStreamPlayer]) -> void:
	sounds.append(_player(game, "revolver", -12, 2))
	sounds.append(_player(game, "hammer", -10, 2))
	sounds.append(_player(game, "paper", -9))
	sounds.append(_player(game, "hit", -10))
	night = _player(game, "night", -16)
	horror = _player(game, "horror", -8)
	var ambience := night.stream as AudioStreamWAV
	if ambience:
		ambience.loop_mode = AudioStreamWAV.LOOP_FORWARD
		ambience.loop_begin = 0
		ambience.loop_end = roundi(ambience.get_length() * ambience.mix_rate)

func _player(game: Node2D, clip: String, db: float, voices := 1) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var path := "res://audio/%s.wav" % clip
	if FileAccess.file_exists(path):
		player.stream = AudioStreamWAV.load_from_file(path)
	elif ResourceLoader.exists(path):
		player.stream = load(path)
	player.volume_db = db
	player.max_polyphony = voices
	game.add_child(player)
	return player

func update(active: bool, paused: bool, finale: bool) -> void:
	var next := horror if finale else night
	if not active:
		next = null
	# Keep the finished finale selected until the run ends so it plays only once.
	if current != next:
		if current:
			current.stop()
		current = next
		if current and current.stream:
			current.play()
	if current and current.stream and current.stream_paused != paused:
		current.stream_paused = paused
