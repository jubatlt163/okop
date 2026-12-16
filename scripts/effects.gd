class_name Effects
extends Node3D
## Эффекты в мире: следы от пуль (декали), искры/пыль, трассеры. Всё в пулах — без постоянного создания объектов.

const DECALS := 32
const TRACERS := 8
const SPARKS := 8
const BLOOD := 8
const SPLATS := 24

var decals_used := 0
var _decals: Array[Decal] = []
var _decal_i := 0
var _tracers: Array[MeshInstance3D] = []
var _tracer_t: Array[float] = []
var _tracer_i := 0
var _sparks: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _spark_i := 0
var _dust_i := 0
var _blood: Array[CPUParticles3D] = []
var _blood_i := 0
var _splats: Array[Decal] = []
var _splat_i := 0

func _ready() -> void:
	var tex := _hole_texture()
	for i in DECALS:
		var d := Decal.new()
		d.size = Vector3(0.2, 0.5, 0.2)
		d.texture_albedo = tex
		d.visible = false
		d.upper_fade = 0.0
		d.lower_fade = 0.0
		add_child(d)
		_decals.append(d)
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.85, 0.5, 0.9)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.no_depth_test = false
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.012, 1.0)
	box.material = tm
	for i in TRACERS:
		var m := MeshInstance3D.new()
		m.mesh = box
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_tracers.append(m)
		_tracer_t.append(0.0)
	for i in SPARKS:
		_sparks.append(_make_burst(Color(1.0, 0.7, 0.3), 10, 0.35, 1.5, 4.5, 0.03, true))
		_dust.append(_make_burst(Color(0.45, 0.4, 0.33), 8, 0.7, 0.4, 1.6, 0.11, false))
	for i in BLOOD:
		var b := _make_burst(Color(0.45, 0.02, 0.02), 16, 0.6, 1.5, 4.0, 0.035, false)
		b.gravity = Vector3(0, -12.0, 0)
		b.spread = 40.0
		_blood.append(b)
	var st := _splat_texture()
	for i in SPLATS:
		var d := Decal.new()
		d.size = Vector3(1.0, 0.6, 1.0)
		d.texture_albedo = st
		d.visible = false
		add_child(d)
		_splats.append(d)

func _make_burst(col: Color, amount: int, life: float, v0: float, v1: float, size: float, emissive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = Vector3(0, -9.0 if emissive else -1.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 4
	sm.rings = 2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if emissive:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		mat.roughness = 1.0
	sm.material = mat
	p.mesh = sm
	add_child(p)
	return p

func _hole_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = pow(a, 0.6) * (0.75 + rng.randf() * 0.25)
			var core := 1.0 if d < 0.22 else 0.0
			img.set_pixel(x, y, Color(0.04, 0.035, 0.03, clampf(a + core, 0.0, 1.0) * 0.9))
	return ImageTexture.create_from_image(img)

func _basis_from_normal(n: Vector3) -> Basis:
	var y := n.normalized()
	var ref := Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

func impact(point: Vector3, normal: Vector3, kind: String = "wall") -> void:
	var b := _basis_from_normal(normal)
	var d := _decals[_decal_i]
	_decal_i = (_decal_i + 1) % DECALS
	d.global_transform = Transform3D(b, point)
	d.visible = true
	decals_used = mini(decals_used + 1, 1000000)
	var s := _sparks[_spark_i]
	_spark_i = (_spark_i + 1) % SPARKS
	s.global_transform = Transform3D(b, point + normal * 0.02)
	s.restart()
	s.emitting = true
	var du := _dust[_dust_i]
	_dust_i = (_dust_i + 1) % SPARKS
	du.global_transform = Transform3D(b, point + normal * 0.02)
	du.restart()
	du.emitting = true

func tracer(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var m := _tracers[_tracer_i]
	_tracer_i = (_tracer_i + 1) % TRACERS
	var mid := (from + to) * 0.5
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	basis = basis.scaled(Vector3(1, 1, len))
	m.global_transform = Transform3D(basis, mid)
	m.visible = true
	_tracer_t[_tracers.find(m)] = 0.05

func _process(delta: float) -> void:
	for i in _tracers.size():
		if _tracer_t[i] > 0.0:
			_tracer_t[i] -= delta
			if _tracer_t[i] <= 0.0:
				_tracers[i].visible = false

func _splat_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in 64:
		for x in 64:
			var v := Vector2(x - 31.5, y - 31.5)
			var ang := atan2(v.y, v.x)
			var rr := 26.0 + 6.0 * sin(ang * 5.0) + 4.0 * sin(ang * 9.0 + 1.3)
			var a := clampf((rr - v.length()) / 6.0, 0.0, 1.0) * (0.8 + rng.randf() * 0.2)
			img.set_pixel(x, y, Color(0.28, 0.01, 0.01, a * 0.9))
	return ImageTexture.create_from_image(img)

## Брызги крови от попадания: летят от точки попадания против направления выстрела
func blood(point: Vector3, dir: Vector3, amount: int = 8) -> void:
	var b := _blood[_blood_i]
	_blood_i = (_blood_i + 1) % BLOOD
	var n := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	b.amount = clampi(amount * 2, 6, 28)
	b.global_transform = Transform3D(_basis_from_normal(n), point)
	b.restart()
	b.emitting = true

## Лужа/пятно на полу под зомби
func floor_splat(pos: Vector3) -> void:
	var d := _splats[_splat_i]
	_splat_i = (_splat_i + 1) % SPLATS
	var sc := randf_range(0.7, 1.3)
	d.size = Vector3(sc, 0.6, sc)
	d.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(pos.x, 0.25, pos.z))
	d.visible = true
