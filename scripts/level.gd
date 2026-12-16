class_name Level
extends Node3D
## Строит окоп: пол, стены с коллизией, обшивку досками, мешки с песком, ящики, бочки, мусор, штаб с маяком, свет и небо.

var maze: Maze
var rng := RandomNumberGenerator.new()
var prop_circles: Array = []        # {x, z, r} — круглые препятствия (для ИИ зомби на следующих этапах)
var hq_center := Vector3.ZERO
var start_pos := Vector3.ZERO
var stats := {}
var astar := AStarGrid2D.new()

var _mat_wall: StandardMaterial3D
var _mat_floor: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_bag: StandardMaterial3D
var _mat_olive: StandardMaterial3D
var _mat_rock: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _hq_light: OmniLight3D
var _hq_lamp: MeshInstance3D
var _t := 0.0

func build(seed_value: int) -> void:
	maze = Maze.new(seed_value)
	rng.seed = seed_value
	_make_materials()
	_build_floor()
	_build_walls()
	_build_interior()
	_build_props()
	_build_hq()
	_build_moon()
	_build_astar()
	start_pos = maze.cell_pos(2, 14) + Vector3(0, 0.1, 0)
	stats["seed"] = seed_value

# ---------- материалы (процедурные текстуры; позже заменяются настоящими) ----------
func _noise_tex(freq: float, c0: Color, c1: Color, size: int, sd: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 4
	n.seed = sd
	var g := Gradient.new()
	g.colors = PackedColorArray([c0, c1])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	t.color_ramp = g
	return t

func _normal_tex(freq: float, size: int, sd: int, strength: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 4
	n.seed = sd
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = strength
	return t

func _std(albedo: Texture2D, normal: Texture2D, rough: float, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = albedo
	if normal != null:
		m.normal_enabled = true
		m.normal_texture = normal
		m.normal_scale = 1.0
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m

func _make_materials() -> void:
	_mat_wall = _std(_noise_tex(0.012, Color("3a2f24"), Color("7a6650"), 512, 11), _normal_tex(0.03, 512, 11, 6.0), 0.95, 0.5)
	_mat_floor = _std(_noise_tex(0.02, Color("2a241d"), Color("5a4c3b"), 512, 21), _normal_tex(0.05, 512, 21, 5.0), 0.9, 0.4)
	_mat_wood = _std(_noise_tex(0.02, Color("4a3520"), Color("8a6a42"), 256, 31), _normal_tex(0.08, 256, 31, 4.0), 0.85, 1.2)
	_mat_bag = StandardMaterial3D.new()
	_mat_bag.vertex_color_use_as_albedo = true
	_mat_bag.albedo_texture = _noise_tex(0.08, Color("9a9a8a"), Color("ffffff"), 128, 41)
	_mat_bag.roughness = 1.0
	_mat_bag.uv1_triplanar = true
	_mat_bag.uv1_scale = Vector3(2, 2, 2)
	_mat_olive = StandardMaterial3D.new()
	_mat_olive.albedo_color = Color("4b5535")
	_mat_olive.roughness = 0.88
	_mat_rock = StandardMaterial3D.new()
	_mat_rock.albedo_color = Color("4a4036")
	_mat_rock.roughness = 1.0
	_mat_metal = StandardMaterial3D.new()
	_mat_metal.albedo_color = Color("3a3d3a")
	_mat_metal.metallic = 0.6
	_mat_metal.roughness = 0.55

# ---------- пол и стены ----------
func _build_floor() -> void:
	var size := Maze.N * Maze.CS
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size, size)
	mesh.material = _mat_floor
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Floor"
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "FloorBody"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size + 20.0, 1.0, size + 20.0)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	body.add_child(cs)
	add_child(body)

func _multimesh(mesh: Mesh, xforms: Array, colors: Array = [], chunk: float = 0.0) -> void:
	## chunk > 0: разбиваем на области (чтобы Godot отсекал невидимые части и не рисовал всё сразу)
	var groups := {}
	for i in xforms.size():
		var key := Vector2i(0, 0)
		if chunk > 0.0:
			var o: Vector3 = xforms[i].origin
			key = Vector2i(int(floor(o.x / chunk)), int(floor(o.z / chunk)))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups:
		var ids: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = colors.size() > 0 and colors.size() == xforms.size()
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, xforms[ids[j]])
			if mm.use_colors:
				mm.set_instance_color(j, colors[ids[j]])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if chunk > 0.0:
			mi.visibility_range_end = 75.0
		add_child(mi)

func _build_walls() -> void:
	var xf: Array = []
	var body := StaticBody3D.new()
	body.name = "Walls"
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(Maze.CS, Maze.WH, Maze.CS)
	box_mesh.material = _mat_wall
	for cz in Maze.N:
		for cx in Maze.N:
			if not maze.solid(cx, cz):
				continue
			var near := false
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					if (dx != 0 or dz != 0) and not maze.solid(cx + dx, cz + dz):
						near = true
			if not near:
				continue
			var p := maze.cell_pos(cx, cz)
			xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0, Maze.WH * 0.5, 0)))
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(Maze.CS, Maze.WH + 4.0, Maze.CS)
			cs.shape = sh
			cs.position = p + Vector3(0, (Maze.WH + 4.0) * 0.5, 0)
			body.add_child(cs)
	add_child(body)
	_multimesh(box_mesh, xf)
	stats["walls"] = xf.size()

# ---------- интерьер: обшивка, мешки, мусор ----------
func _rot_y(a: float) -> Basis:
	return Basis(Vector3.UP, a)

func _build_interior() -> void:
	var faces: Array = maze.faces()
	var half := Maze.CS * 0.5
	# а) горизонтальная обшивка досками (нижняя часть стен)
	var log_mesh := BoxMesh.new()
	log_mesh.size = Vector3(Maze.CS * 0.94, 0.2, 0.09)
	log_mesh.material = _mat_wood
	var logs: Array = []
	var bag_x: Array = []
	var bag_c: Array = []
	for f in faces:
		var wx: Vector3 = maze.cell_pos(f[0], f[1])
		var dir := Vector3(f[2], 0, f[3])
		var tan_v := Vector3(-f[3], 0, f[2])
		var ang := atan2(float(f[2]), float(f[3]))
		if maze.is_room(f[0] + f[2], f[1] + f[3]):
			pass
		elif rng.randf() < 0.75:
			for r in 4:
				var b := _rot_y(ang) * Basis(Vector3.RIGHT, rng.randf_range(-0.015, 0.015))
				b = b.scaled(Vector3(1.0, rng.randf_range(0.9, 1.1), 1.0))
				logs.append(Transform3D(b, wx + dir * (half + 0.03) + Vector3(0, 0.16 + r * 0.3, 0)))
		# мешки по верху стены (бруствер)
		var bag_ang := atan2(-tan_v.z, tan_v.x)
		for row in 2:
			for k in range(-2, 3):
				var p := wx + dir * (half - 0.2 - row * 0.3) + tan_v * (k * 0.58 + rng.randf_range(-0.04, 0.04)) + Vector3(0, Maze.WH + 0.17, 0)
				var b2 := _rot_y(bag_ang + rng.randf_range(-0.08, 0.08)) * Basis(Vector3.BACK, PI * 0.5 + rng.randf_range(-0.06, 0.06))
				bag_x.append(Transform3D(b2, p))
				bag_c.append(_bag_color())
		var upper_row := rng.randf() < 0.5
		for k in range(-1, 3):
			if not upper_row:
				break
			var p2 := wx + dir * (half - 0.35) + tan_v * (k * 0.58 - 0.29) + Vector3(0, Maze.WH + 0.45, 0)
			var b3 := _rot_y(bag_ang + rng.randf_range(-0.08, 0.08)) * Basis(Vector3.BACK, PI * 0.5)
			bag_x.append(Transform3D(b3, p2))
			bag_c.append(_bag_color())
		# кучи мешков у основания стен (около 30% граней, не в комнатах)
		if not maze.is_room(f[0] + f[2], f[1] + f[3]) and rng.randf() < 0.3:
			var off := rng.randf_range(-0.45, 0.45)
			for row2 in 2:
				var n := 2 if row2 == 1 else 3
				for k2 in n:
					var along := off + (k2 - (n - 1) / 2.0) * 0.88
					var pp := wx + dir * (half + 0.15 + row2 * 0.02) + tan_v * along + Vector3(0, 0.17 + row2 * 0.3, 0)
					var bb := _rot_y(bag_ang + rng.randf_range(-0.1, 0.1)) * Basis(Vector3.BACK, PI * 0.5 + rng.randf_range(-0.07, 0.07))
					var sc := rng.randf_range(0.92, 1.08)
					bag_x.append(Transform3D(bb.scaled(Vector3(sc, sc, sc)), pp))
					bag_c.append(_bag_color())
	_multimesh(log_mesh, logs, [], 12.0)
	var bag := CapsuleMesh.new()
	bag.radius = 0.17
	bag.height = 0.84
	bag.radial_segments = 6
	bag.rings = 2
	bag.material = _mat_bag
	_multimesh(bag, bag_x, bag_c, 12.0)
	stats["boards"] = logs.size()
	stats["bags"] = bag_x.size()
	# мелкий мусор и камни на земле
	var rock := SphereMesh.new()
	rock.radial_segments = 6
	rock.rings = 3
	rock.radius = 0.5
	rock.height = 1.0
	rock.material = _mat_rock
	var floors: Array[Vector2i] = maze.floor_cells()
	var rocks: Array = []
	for i in 70:
		var c: Vector2i = floors[rng.randi() % floors.size()]
		var sc2 := rng.randf_range(0.05, 0.13)
		var bs := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3(sc2, sc2 * rng.randf_range(0.5, 1.0), sc2))
		rocks.append(Transform3D(bs, maze.cell_pos(c.x, c.y) + Vector3(rng.randf_range(-1.3, 1.3), sc2 * 0.3, rng.randf_range(-1.3, 1.3))))
	_multimesh(rock, rocks, [], 12.0)
	stats["rocks"] = rocks.size()

func _bag_color() -> Color:
	return Color.from_hsv(0.1 + rng.randf_range(-0.02, 0.02), rng.randf_range(0.16, 0.3), rng.randf_range(0.3, 0.46))

# ---------- ящики и бочки ----------
func _build_props() -> void:
	var cells: Array = []
	for c in maze.floor_cells():
		if not maze.is_room(c.x, c.y):
			cells.append(c)
	for i in range(cells.size() - 1, 0, -1):      # перемешивание (Fisher–Yates) на нашем rng
		var j := rng.randi() % (i + 1)
		var tmp = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	var ammo_mesh := BoxMesh.new()
	ammo_mesh.size = Vector3(0.62, 0.34, 0.36)
	ammo_mesh.material = _mat_olive
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.8, 0.8, 0.8)
	crate_mesh.material = _mat_wood
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.33
	barrel_mesh.bottom_radius = 0.33
	barrel_mesh.height = 0.95
	barrel_mesh.radial_segments = 12
	barrel_mesh.material = _mat_metal
	var n_stacks := 0
	for i in mini(18, cells.size()):
		var c: Vector2i = cells[i]
		var px := maze.cell_pos(c.x, c.y).x + (-0.9 if rng.randf() < 0.5 else 0.9)
		var pz := maze.cell_pos(c.x, c.y).z + (-0.9 if rng.randf() < 0.5 else 0.9)
		var body := StaticBody3D.new()
		body.position = Vector3(px, 0, pz)
		var height := 0.0
		if i < 12:
			var ammo := rng.randf() < 0.55
			var h := 0.34 if ammo else 0.8
			var n := 1 + rng.randi_range(0, 2 if ammo else 1)
			var rot := rng.randf() * TAU
			for k in n:
				var mi := MeshInstance3D.new()
				mi.mesh = ammo_mesh if ammo else crate_mesh
				mi.position = Vector3(rng.randf_range(-0.03, 0.03), h * 0.5 + k * h, rng.randf_range(-0.03, 0.03))
				mi.rotation.y = rot + rng.randf_range(-0.1, 0.1)
				body.add_child(mi)
			height = n * h
		else:
			var mi2 := MeshInstance3D.new()
			mi2.mesh = barrel_mesh
			mi2.position = Vector3(0, 0.475, 0)
			body.add_child(mi2)
			height = 0.95
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.5
		sh.height = height
		cs.shape = sh
		cs.position = Vector3(0, height * 0.5, 0)
		body.add_child(cs)
		add_child(body)
		prop_circles.append({"x": px, "z": pz, "r": 0.5})
		n_stacks += 1
	stats["props"] = n_stacks

# ---------- штаб ----------
func _build_hq() -> void:
	hq_center = maze.cell_pos(13, 2)
	_hq_light = OmniLight3D.new()
	_hq_light.light_color = Color("46ff88")
	_hq_light.omni_range = 13.0
	_hq_light.light_energy = 4.0
	_hq_light.position = hq_center + Vector3(0, 2.7, 0)
	add_child(_hq_light)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.08
	cm.height = 2.6
	cm.material = _mat_metal
	pole.mesh = cm
	pole.position = hq_center + Vector3(0, 1.3, 0)
	add_child(pole)
	_hq_lamp = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	var em := StandardMaterial3D.new()
	em.albedo_color = Color("46ff88")
	em.emission_enabled = true
	em.emission = Color("46ff88")
	em.emission_energy_multiplier = 3.0
	sm.material = em
	_hq_lamp.mesh = sm
	_hq_lamp.position = hq_center + Vector3(0, 2.7, 0)
	add_child(_hq_lamp)

func _build_moon() -> void:
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("9db4ff")
	moon.light_energy = 0.18
	moon.rotation_degrees = Vector3(-55, 35, 0)
	moon.shadow_enabled = false
	add_child(moon)

func _process(delta: float) -> void:
	_t += delta
	if _hq_light:
		var s := 0.5 + 0.5 * sin(_t * 2.5 * 2.0)
		_hq_light.light_energy = 3.0 + s * 4.0

# ---------- окружение: ночь, туман, небо ----------
func make_environment() -> Environment:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/night_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.1, 0.12, 0.17)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.09)
	env.fog_density = 0.035
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	return env

# ---------- поиск пути для зомби (по клеткам карты) ----------
func _build_astar() -> void:
	astar.region = Rect2i(0, 0, Maze.N, Maze.N)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	for cz in Maze.N:
		for cx in Maze.N:
			if maze.solid(cx, cz):
				astar.set_point_solid(Vector2i(cx, cz), true)

## Путь от точки from до точки to: список центров клеток (без стартовой). Пустой, если пути нет.
func find_path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var a := maze.cell_of(from)
	var b := maze.cell_of(to)
	var out: Array[Vector3] = []
	if maze.solid(a.x, a.y) or maze.solid(b.x, b.y):
		return out
	var ids: Array[Vector2i] = astar.get_id_path(a, b)
	for i in range(1, ids.size()):
		out.append(maze.cell_pos(ids[i].x, ids[i].y))
	return out

## Случайная точка появления зомби: на расстоянии dmin..dmax от точки from, вне комнат. Vector3.INF, если не нашлось.
func random_spawn_pos(from: Vector3, dmin: float, dmax: float) -> Vector3:
	var cells := maze.floor_cells()
	for t in 40:
		var c: Vector2i = cells[rng.randi() % cells.size()]
		if maze.is_room(c.x, c.y):
			continue
		var p := maze.cell_pos(c.x, c.y)
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d >= dmin and d <= dmax:
			return p
	return Vector3.INF
