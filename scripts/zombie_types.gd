class_name ZombieTypes
extends RefCounted
## Параметры типов зомби (взяты из версии на JS; можно править).
## w — ходячий, r — бегун, h — тяжёлый.

const DATA := {
	"w": {"model": "res://assets/models/zombie model 1.glb", "hp": 100.0, "speed": 2.4, "dmg": 10.0, "reach": 1.45, "hit_reach": 1.7,
		"windup": 0.45, "cooldown": 1.1, "scale": 1.0, "attack": "Attack", "voice": "w"},
	"r": {"model": "res://assets/models/zombie model 2.glb", "hp": 60.0, "speed": 4.2, "dmg": 8.0, "reach": 1.45, "hit_reach": 1.7,
		"windup": 0.3, "cooldown": 0.7, "scale": 1.0, "attack": "Attack", "voice": "fast"},
	"h": {"model": "res://assets/models/zombie model 3.glb", "hp": 280.0, "speed": 1.6, "dmg": 22.0, "reach": 1.7, "hit_reach": 2.0,
		"windup": 0.6, "cooldown": 1.5, "scale": 1.1, "attack": "Attack", "voice": "heavy"},
}

## Множители урона по зонам попадания (как в JS: голова 2.6, конечности 0.8).
const ZONE_MULT := {"head": 2.6, "body": 1.0, "armL": 0.8, "armR": 0.8, "legL": 0.8, "legR": 0.8}
