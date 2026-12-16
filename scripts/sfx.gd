class_name Sfx
extends Node
## Простой проигрыватель звуков: пул AudioStreamPlayer, ленивая загрузка файлов из assets/sounds.
## Если файла нет — звук просто не играет (имена файлов см. assets/sounds/README.md).

const FILES := {
	"shot": "shot.mp3",
	"empty": "empty magazine.mp3",
	"reload": "reload.mp3",
	"melee": "a swing of the rifle butt.mp3",
	"hit": "hit.mp3",
	"medkit": "medkit use.mp3",
	"medkit_empty": "medkit empty.mp3",
	"zombie_death": "death zombie.mp3",
	"zombie_groan": "zombie groan.mp3",
	"fast_idle": "fast idle.mp3", "fast_attack": "fast attack.mp3", "fast_hit": "fast hit.mp3", "fast_death": "fast death.mp3",
	"heavy_idle": "heavy idle.mp3", "heavy_attack": "heavy attack.mp3", "heavy_hit": "heavy hit.mp3", "heavy_death": "heavy death.mp3",
}
const POOL := 10

var _players: Array[AudioStreamPlayer] = []
var _cache := {}
var _next := 0

func _ready() -> void:
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func has_sound(id: String) -> bool:
	return _stream(id) != null

## Поток для AudioStreamPlayer3D (позиционный звук); null, если файла нет
func stream(id: String) -> AudioStream:
	return _stream(id)

func _stream(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var st: AudioStream = null
	if FILES.has(id):
		var base: String = FILES[id]
		for cand: String in [base, base.replace(" ", "_")]:
			var path: String = "res://assets/sounds/" + cand
			if ResourceLoader.exists(path):
				st = load(path)
				break
	_cache[id] = st
	return st

func play(id: String, vol_db: float = 0.0, pitch: float = 1.0) -> bool:
	var st := _stream(id)
	if st == null:
		return false
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = st
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()
	return true
