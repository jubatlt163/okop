class_name Maze
extends RefCounted
## Генерация карты окопа (точный порт genMaze из версии на Three.js).
## Клетка (cx, cz): 0 = проход, 1 = стена. Размер карты N x N, клетка CS метров.

const N := 17
const CS := 3.0
const WH := 2.4      # высота стены окопа, м
const OFF := 8

var grid := PackedByteArray()
var _s := 0

func _init(seed_value: int = 1) -> void:
	grid.resize(N * N)
	generate(seed_value)

func _rnd() -> float:
	_s = (_s * 1664525 + 1013904223) & 0xFFFFFFFF
	return float(_s) / 4294967296.0

func idx(cx: int, cz: int) -> int:
	return cz * N + cx

func solid(cx: int, cz: int) -> bool:
	if cx < 0 or cz < 0 or cx >= N or cz >= N:
		return true
	return grid[cz * N + cx] == 1

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CS) + OFF, roundi(p.z / CS) + OFF)

func cell_pos(cx: int, cz: int) -> Vector3:
	return Vector3((cx - OFF) * CS, 0.0, (cz - OFF) * CS)

func in_hq(cx: int, cz: int) -> bool:
	return cx >= 12 and cx <= 14 and cz >= 1 and cz <= 3

func in_start_room(cx: int, cz: int) -> bool:
	return cx >= 1 and cx <= 3 and cz >= 13 and cz <= 15

func is_room(cx: int, cz: int) -> bool:
	return in_hq(cx, cz) or in_start_room(cx, cz)

func generate(seed_value: int) -> void:
	grid.fill(1)
	_s = seed_value & 0xFFFFFFFF
	var stack: Array[Vector2i] = [Vector2i(1, 1)]
	grid[idx(1, 1)] = 0
	var dirs: Array[Vector2i] = [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]
	while stack.size() > 0:
		var top: Vector2i = stack[stack.size() - 1]
		var opts: Array[Vector2i] = []
		for d in dirs:
			var nx := top.x + d.x
			var ny := top.y + d.y
			if nx > 0 and nx < N - 1 and ny > 0 and ny < N - 1 and grid[idx(nx, ny)] == 1:
				opts.append(d)
		if opts.is_empty():
			stack.pop_back()
			continue
		var o: Vector2i = opts[int(_rnd() * opts.size())]
		grid[idx(top.x + o.x / 2, top.y + o.y / 2)] = 0
		grid[idx(top.x + o.x, top.y + o.y)] = 0
		stack.append(Vector2i(top.x + o.x, top.y + o.y))
	# дополнительные проходы (петли)
	for k in 12:
		var x := 1 + int(_rnd() * (N - 2))
		var y := 1 + int(_rnd() * (N - 2))
		if grid[idx(x, y)] == 1:
			var h := grid[idx(x - 1, y)] == 0 and grid[idx(x + 1, y)] == 0 and grid[idx(x, y - 1)] == 1 and grid[idx(x, y + 1)] == 1
			var v := grid[idx(x, y - 1)] == 0 and grid[idx(x, y + 1)] == 0 and grid[idx(x - 1, y)] == 1 and grid[idx(x + 1, y)] == 1
			if h or v:
				grid[idx(x, y)] = 0
	# штаб (справа сверху) и стартовая комната (слева снизу)
	for y in range(1, 4):
		for x in range(12, 15):
			grid[idx(x, y)] = 0
	grid[idx(11, 2)] = 0
	grid[idx(13, 4)] = 0
	for y in range(13, 16):
		for x in range(1, 4):
			grid[idx(x, y)] = 0
	grid[idx(3, 12)] = 0
	grid[idx(4, 13)] = 0

func floor_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cz in N:
		for cx in N:
			if grid[idx(cx, cz)] == 0:
				out.append(Vector2i(cx, cz))
	return out

## Грани стен, обращённые в проход: [cx стены, cz стены, dx, dz] (dx,dz — направление из стены в проход).
func faces() -> Array:
	var out := []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cz in N:
		for cx in N:
			if not solid(cx, cz):
				continue
			for d in dirs:
				if not solid(cx + d.x, cz + d.y):
					out.append([cx, cz, d.x, d.y])
	return out

## Все ли проходные клетки достижимы из start (проверка связности).
func reachable_count(start: Vector2i) -> int:
	if solid(start.x, start.y):
		return 0
	var seen := {}
	var q: Array[Vector2i] = [start]
	seen[start] = true
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not solid(n.x, n.y) and not seen.has(n):
				seen[n] = true
				q.append(n)
	return seen.size()
