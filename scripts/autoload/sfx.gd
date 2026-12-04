extends Node
## Sound effects (pooled players) and the looping background music.

const NAMES := [
	"pop", "plop", "coin", "cash", "unlock", "levelup", "click", "whoosh", "error",
	"happy", "angry", "sparkle", "ding", "trash", "build",
]
const POOL_SIZE := 14

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last_played := {}  # name -> msec, to avoid stacking identical sounds in one frame
var _music: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var path := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	var music_path := "res://assets/music/theme.wav"
	if ResourceLoader.exists(music_path):
		var s: AudioStreamWAV = load(music_path)
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		_music.stream = s


func play(name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if not _streams.has(name):
		return
	var t := Time.get_ticks_msec()
	if t - int(_last_played.get(name, -1000)) < 25:
		return
	_last_played[name] = t
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[name]
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.volume_db = volume_db
	p.play()


## Plays a sound with a small random pitch variation so repeated effects do not sound robotic.
func play_varied(name: String, base_pitch: float = 1.0, spread: float = 0.06, volume_db: float = 0.0) -> void:
	play(name, base_pitch * randf_range(1.0 - spread, 1.0 + spread), volume_db)


func start_music() -> void:
	if _music.stream and not _music.playing:
		_music.play()
