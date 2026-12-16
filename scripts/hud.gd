class_name Hud
extends Control
## Прицел, FPS и боезапас.

var fps_label: Label
var ammo_big: Label
var ammo_small: Label
var weapon_name: Label
var status: Label
var health_label: Label
var wave_label: Label
var med_label: Label
var over_label: Label
var dmg_rect: ColorRect
var _health := 100.0
var _dmg_a := 0.0
var _acc := 0.0

func _mk_label(size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	add_child(l)
	return l

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label = _mk_label(18, Color(0.7, 1.0, 0.75, 0.85))
	ammo_big = _mk_label(64, Color(0.85, 1.0, 0.88))
	ammo_small = _mk_label(30, Color(0.6, 0.75, 0.65))
	weapon_name = _mk_label(16, Color(0.6, 0.75, 0.65))
	weapon_name.text = "АК-12 · 5.45×39 · АВТ"
	status = _mk_label(22, Color(1.0, 0.8, 0.4))
	health_label = _mk_label(56, Color(0.5, 1.0, 0.6))
	wave_label = _mk_label(24, Color(1.0, 0.8, 0.4))
	med_label = _mk_label(22, Color(0.7, 0.95, 0.75))
	over_label = _mk_label(46, Color(1.0, 0.4, 0.35))
	over_label.visible = false
	dmg_rect = ColorRect.new()
	dmg_rect.color = Color(0.8, 0.0, 0.0, 0.0)
	dmg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dmg_rect)
	move_child(dmg_rect, 0)
	set_ammo(30, 120, false)
	set_health(100.0, 100.0)
	set_medkits(2)
	_fit()
	get_viewport().size_changed.connect(_fit)

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	fps_label.position = Vector2(24, 12)
	ammo_big.position = Vector2(size.x - 330, size.y - 150)
	ammo_small.position = Vector2(size.x - 170, size.y - 115)
	weapon_name.position = Vector2(size.x - 330, size.y - 70)
	status.position = Vector2(size.x * 0.5 - 90, size.y * 0.62)
	health_label.position = Vector2(30, size.y - 150)
	med_label.position = Vector2(30, size.y - 62)
	wave_label.position = Vector2(size.x * 0.5 - 130, 14)
	over_label.position = Vector2(size.x * 0.5 - 300, size.y * 0.35)
	dmg_rect.size = size
	queue_redraw()

func set_ammo(mag: int, reserve: int, reloading: bool) -> void:
	ammo_big.text = "%d" % mag
	ammo_big.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if mag <= 5 else Color(0.85, 1.0, 0.88))
	ammo_small.text = "/ %d" % reserve
	status.text = "ПЕРЕЗАРЯДКА" if reloading else ("НЕТ ПАТРОНОВ" if mag == 0 and reserve == 0 else "")

func set_health(hp: float, max_hp: float) -> void:
	_health = hp
	health_label.text = "%d" % ceili(hp)
	health_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if hp <= 30.0 else Color(0.5, 1.0, 0.6))

func set_wave(w: int, remaining: int) -> void:
	wave_label.text = "ВОЛНА %d · ОСТАЛОСЬ %d" % [w, remaining]

func set_medkits(n: int) -> void:
	med_label.text = "✚ АПТЕЧКИ: %d" % n

func damage_flash() -> void:
	_dmg_a = 0.45

func show_game_over(wave: int, kills: int) -> void:
	over_label.text = "ВЫ ПОГИБЛИ\nВолна %d · Убито %d\nКоснитесь экрана" % [wave, kills]
	over_label.visible = true

func _process(delta: float) -> void:
	if _dmg_a > 0.0:
		_dmg_a = maxf(0.0, _dmg_a - delta * 1.2)
		dmg_rect.color.a = _dmg_a + (0.18 if _health <= 30.0 and _health > 0.0 else 0.0)
	elif _health <= 30.0 and _health > 0.0:
		dmg_rect.color.a = 0.18
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()

func _draw() -> void:
	var c := size * 0.5
	var col := Color(0.55, 1.0, 0.65, 0.85)
	draw_line(c + Vector2(-14, 0), c + Vector2(-5, 0), col, 2.0)
	draw_line(c + Vector2(5, 0), c + Vector2(14, 0), col, 2.0)
	draw_line(c + Vector2(0, -14), c + Vector2(0, -5), col, 2.0)
	draw_line(c + Vector2(0, 5), c + Vector2(0, 14), col, 2.0)
