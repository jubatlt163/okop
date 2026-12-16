class_name TouchControls
extends Control
## Сенсорное управление: левый стик (движение), правая зона (обзор), кнопки действий.
## Расположение кнопок — доли экрана (позже делается настраиваемым, как в версии на JS).

signal move_changed(v: Vector2)
signal look_delta(d: Vector2)
signal button_pressed(id: String)
signal button_released(id: String)

var buttons := {
	"fire":     {"pos": Vector2(0.86, 0.70), "r": 78.0, "label": "ОГОНЬ\nДЕРЖАТЬ", "hold": true},
	"fire_l":   {"pos": Vector2(0.14, 0.42), "r": 60.0, "label": "ОГОНЬ\nЛЕВАЯ", "hold": true},
	"reload":   {"pos": Vector2(0.70, 0.82), "r": 46.0, "label": "R\nПЕРЕЗАР.", "hold": false},
	"melee":    {"pos": Vector2(0.94, 0.42), "r": 46.0, "label": "ПРИКЛАД", "hold": false},
	"medkit":   {"pos": Vector2(0.84, 0.20), "r": 44.0, "label": "АПТЕЧКА", "hold": false},
	"flash":    {"pos": Vector2(0.94, 0.20), "r": 40.0, "label": "ФОНАРЬ", "hold": false},
}
var _held := {}        # id -> touch index
var _roles := {}       # touch index -> "stick" | "look" | button id
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _stick_touch := -1
const STICK_R := 110.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	queue_redraw()

func _btn_at(p: Vector2) -> String:
	for id in buttons:
		var b = buttons[id]
		if p.distance_to(size * b["pos"]) <= b["r"] * 1.15:
			return id
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			var p: Vector2 = event.position
			var id := _btn_at(p)
			if id != "":
				_roles[idx] = id
				_held[id] = idx
				button_pressed.emit(id)
			elif p.x < size.x * 0.42 and p.y > size.y * 0.30 and _stick_touch == -1:
				_roles[idx] = "stick"
				_stick_touch = idx
				_stick_origin = p
				_stick_pos = p
				move_changed.emit(Vector2.ZERO)
			else:
				_roles[idx] = "look"
			queue_redraw()
		else:
			_release(idx)
	elif event is InputEventScreenDrag:
		var idx2: int = event.index
		var role: String = _roles.get(idx2, "")
		if role == "stick":
			_stick_pos = event.position
			var d: Vector2 = (_stick_pos - _stick_origin)
			if d.length() > STICK_R:
				_stick_origin = _stick_pos - d.normalized() * STICK_R   # стик «плавает» за пальцем
				d = d.normalized() * STICK_R
			move_changed.emit(d / STICK_R)
			queue_redraw()
		elif role == "look":
			look_delta.emit(event.relative)

func _release(idx: int) -> void:
	var role: String = _roles.get(idx, "")
	_roles.erase(idx)
	if role == "stick":
		_stick_touch = -1
		move_changed.emit(Vector2.ZERO)
	elif role != "" and role != "look":
		_held.erase(role)
		button_released.emit(role)
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for id in buttons:
		var b = buttons[id]
		var c: Vector2 = size * b["pos"]
		var held := _held.has(id)
		var col := Color(0.9, 0.3, 0.25) if b["hold"] else Color(0.55, 0.75, 0.6)
		draw_circle(c, b["r"], Color(col.r, col.g, col.b, 0.28 if held else 0.1))
		draw_arc(c, b["r"], 0, TAU, 40, Color(col.r, col.g, col.b, 0.6), 2.0)
		var lines: PackedStringArray = String(b["label"]).split("\n")
		var y := c.y - (lines.size() - 1) * 9.0 + 5.0
		for ln in lines:
			var ts := font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
			draw_string(font, Vector2(c.x - ts.x * 0.5, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.75))
			y += 18.0
	if _stick_touch != -1:
		draw_circle(_stick_origin, STICK_R, Color(1, 1, 1, 0.06))
		draw_arc(_stick_origin, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
		draw_circle(_stick_pos, 38.0, Color(1, 1, 1, 0.3))
