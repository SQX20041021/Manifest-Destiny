extends RefCounted
## Exact planar triangulation for one outer ring and zero or more lake holes.
## Godot 4.5's clip_polygons(A, B) is a boolean difference.  Its result carries
## opposite-wound hole contours, which are joined to their shell with Mapbox Earcut
## hole bridging and ear clipping (including cure-intersections and diagonal split).

const MIN_EPSILON := 1.0e-7


class _Node extends RefCounted:
	var x: float
	var y: float
	var prev: _Node = null
	var next: _Node = null
	var steiner: bool = false

	func _init(px: float, py: float) -> void:
		x = px
		y = py


static func append_triangulated(outer: PackedVector2Array, holes: Array, destination: PackedVector2Array) -> void:
	destination.append_array(triangulate(outer, holes))


static func triangulate(outer: PackedVector2Array, holes: Array) -> PackedVector2Array:
	var shell := _orient(_clean_ring(outer), true)
	if shell.size() < 3:
		return PackedVector2Array()

	var outer_bounds := _bounds(shell)
	var epsilon := _geometry_epsilon(outer_bounds)
	var area_epsilon := _area_epsilon(outer_bounds)
	var hole_rings := _union_holes(holes, outer_bounds, epsilon, area_epsilon)
	var shells: Array[PackedVector2Array] = [shell]
	var subtracted_holes: Array[PackedVector2Array] = []

	# Keep hole contours separate.  The hole union is disjoint, so subtracting
	# each member only from positive shells cannot duplicate overlapping holes.
	for hole: PackedVector2Array in hole_rings:
		var next_shells: Array[PackedVector2Array] = []
		for piece: PackedVector2Array in shells:
			if not _bounds_overlap(_bounds(piece), _bounds(hole), epsilon):
				next_shells.append(piece)
				continue
			var clipped: Array = Geometry2D.clip_polygons(piece, hole)
			for raw_ring: PackedVector2Array in clipped:
				var ring := _clean_ring(raw_ring)
				var signed := _signed_area(ring)
				if signed > area_epsilon:
					next_shells.append(_orient(ring, true))
				elif signed < -area_epsilon:
					subtracted_holes.append(_orient(ring, false))
		shells = next_shells
		if shells.is_empty():
			break

	if shells.is_empty():
		return PackedVector2Array()

	var shell_bounds: Array[Rect2] = []
	var groups: Array = []
	for piece: PackedVector2Array in shells:
		shell_bounds.append(_bounds(piece))
		groups.append([])

	for hole: PackedVector2Array in subtracted_holes:
		var owner := _containing_shell(hole, shells, shell_bounds, epsilon)
		if owner < 0:
			push_error("Polygon triangulation: clipped hole has no containing outer ring")
			return PackedVector2Array()
		groups[owner].append(hole)

	var expected_area := 0.0
	var result := PackedVector2Array()
	for i in range(shells.size()):
		var piece: PackedVector2Array = shells[i]
		expected_area += _signed_area(piece)
		for hole: PackedVector2Array in groups[i]:
			expected_area += _signed_area(hole)
		var group_tris := _triangulate_group(piece, groups[i])
		if group_tris.is_empty() and (not groups[i].is_empty() or _signed_area(piece) > area_epsilon):
			return PackedVector2Array()
		result.append_array(group_tris)

	if expected_area <= area_epsilon:
		return result
	var actual_area := _triangles_area(result)
	var tolerance := maxf(0.01, expected_area * 0.0000001)
	if absf(actual_area - expected_area) > tolerance:
		push_error("Polygon triangulation area mismatch: got %.8f, expected %.8f" % [actual_area, expected_area])
		return PackedVector2Array()
	return result


static func _union_holes(raw_holes: Array, outer_bounds: Rect2, epsilon: float, area_epsilon: float) -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	for raw_hole: PackedVector2Array in raw_holes:
		var hole := _orient(_clean_ring(raw_hole), true)
		if hole.size() < 3 or not _bounds_overlap(_bounds(hole), outer_bounds, epsilon):
			continue
		if absf(_signed_area(hole)) <= area_epsilon:
			continue
		rings.append(hole)

	# Merge only bbox-overlapping pairs.  This makes touching/overlapping lakes
	# one exact hole while leaving the common disjoint-lake case inexpensive.
	var i := 0
	while i < rings.size():
		var j := i + 1
		var merged_any := false
		while j < rings.size():
			if _bounds_overlap(_bounds(rings[i]), _bounds(rings[j]), epsilon):
				var merged: Array = Geometry2D.merge_polygons(rings[i], rings[j])
				if merged.size() == 1:
					var ring := _orient(_clean_ring(merged[0]), true)
					var union_area := _signed_area(ring)
					var area_a := _signed_area(rings[i])
					var area_b := _signed_area(rings[j])
					if union_area >= maxf(area_a, area_b) - area_epsilon and union_area <= area_a + area_b + area_epsilon:
						rings[i] = ring
						rings.remove_at(j)
						merged_any = true
						continue
			j += 1
		i = 0 if merged_any else i + 1

	rings.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool:
		return absf(_signed_area(a)) > absf(_signed_area(b))
	)
	return rings


static func _containing_shell(hole: PackedVector2Array, shells: Array[PackedVector2Array], shell_bounds: Array[Rect2], epsilon: float) -> int:
	var hole_bounds := _bounds(hole)
	var probes := PackedVector2Array([hole[0], hole[hole.size() / 2], hole_bounds.get_center()])
	var best := -1
	var best_area := 1.0e30
	for i in range(shells.size()):
		if not _bounds_contain(shell_bounds[i], hole_bounds, epsilon):
			continue
		var contains := false
		for probe: Vector2 in probes:
			if Geometry2D.is_point_in_polygon(probe, shells[i]):
				contains = true
				break
		if not contains:
			for hv: Vector2 in hole:
				if Geometry2D.is_point_in_polygon(hv, shells[i]):
					contains = true
					break
		if not contains:
			for hi in range(hole.size()):
				var mid := (hole[hi] + hole[(hi + 1) % hole.size()]) * 0.5
				if Geometry2D.is_point_in_polygon(mid, shells[i]):
					contains = true
					break
		if contains:
			var area := absf(_signed_area(shells[i]))
			if area < best_area:
				best = i
				best_area = area
	return best


static func _triangulate_group(shell: PackedVector2Array, holes: Array) -> PackedVector2Array:
	var expected_area := _signed_area(shell)
	for hole: PackedVector2Array in holes:
		expected_area += _signed_area(hole)
	var tolerance := maxf(0.01, expected_area * 0.0000001)
	var epsilon := _geometry_epsilon(_bounds(shell))

	if holes.is_empty():
		var native_tris := _triangulate_native(shell)
		if _area_matches(native_tris, expected_area, tolerance):
			return native_tris

	var result := _earcut(shell, holes, epsilon)
	if not _area_matches(result, expected_area, tolerance):
		push_error("Polygon triangulation group area mismatch: got %.8f, expected %.8f" % [_triangles_area(result), expected_area])
		return PackedVector2Array()
	return result


static func _triangulate_native(contour: PackedVector2Array) -> PackedVector2Array:
	var indices := Geometry2D.triangulate_polygon(contour)
	if indices.is_empty() or indices.size() % 3 != 0:
		return PackedVector2Array()
	var result := PackedVector2Array()
	var area_epsilon := _area_epsilon(_bounds(contour))
	for i in range(0, indices.size(), 3):
		var a: Vector2 = contour[indices[i]]
		var b: Vector2 = contour[indices[i + 1]]
		var c: Vector2 = contour[indices[i + 2]]
		_append_oriented_triangle(result, a, b, c, area_epsilon)
	return result


static func _area_matches(triangles: PackedVector2Array, expected_area: float, tolerance: float) -> bool:
	return not triangles.is_empty() and absf(_triangles_area(triangles) - expected_area) <= tolerance


## Mapbox Earcut v2.2+ planar triangulation with holes.
## Uses a local origin for numerical precision on large map coordinates, and
## breaks all doubly-linked _Node cycles in `pool` before returning.
static func _earcut(shell: PackedVector2Array, holes: Array, epsilon: float) -> PackedVector2Array:
	if shell.size() < 3:
		return PackedVector2Array()

	var origin := shell[0]
	var pool: Array[_Node] = []
	var area_epsilon := _area_epsilon(_bounds(shell))
	var outer_node := _linked_list(shell, true, origin, pool)
	var triangles := PackedVector2Array()

	if outer_node != null and outer_node.next != outer_node.prev:
		if not holes.is_empty():
			outer_node = _eliminate_holes(holes, outer_node, origin, pool, epsilon)
		_earcut_linked(outer_node, triangles, area_epsilon, origin, pool, 0)

	# Break cyclic RefCounted references immediately so nodes are freed cleanly.
	for node: _Node in pool:
		node.prev = null
		node.next = null
	pool.clear()
	return triangles


static func _linked_list(points: PackedVector2Array, clockwise: bool, origin: Vector2, pool: Array[_Node]) -> _Node:
	var last: _Node = null
	var sum := 0.0
	var count := points.size()
	for i in range(count):
		var a := points[i] - origin
		var b := points[(i + 1) % count] - origin
		sum += (a.x - b.x) * (b.y + a.y)
	var same_dir := (clockwise == (sum > 0.0))
	if same_dir:
		for i in range(count):
			var pt := points[i] - origin
			last = _insert_node(pt.x, pt.y, last, pool)
	else:
		for i in range(count - 1, -1, -1):
			var pt := points[i] - origin
			last = _insert_node(pt.x, pt.y, last, pool)
	if last != null and _equals(last, last.next):
		_remove_node(last)
		last = last.next
	return last


static func _insert_node(x: float, y: float, last: _Node, pool: Array[_Node]) -> _Node:
	var p := _Node.new(x, y)
	pool.append(p)
	if last == null:
		p.prev = p
		p.next = p
	else:
		p.next = last.next
		p.prev = last
		last.next.prev = p
		last.next = p
	return p


static func _remove_node(p: _Node) -> void:
	p.next.prev = p.prev
	p.prev.next = p.next


static func _filter_points(start: _Node, end_node: _Node = null) -> _Node:
	if start == null:
		return null
	var end := start if end_node == null else end_node
	var p := start
	var again := true
	while again or p != end:
		again = false
		if not p.steiner and (_equals(p, p.next) or is_zero_approx(_ec_area(p.prev, p, p.next))):
			_remove_node(p)
			p = p.prev
			end = p.prev
			if p == p.next:
				break
			again = true
		else:
			p = p.next
	return end


static func _eliminate_holes(holes: Array, outer_node: _Node, origin: Vector2, pool: Array[_Node], epsilon: float) -> _Node:
	var queue: Array[_Node] = []
	for raw_hole: PackedVector2Array in holes:
		var list := _linked_list(raw_hole, false, origin, pool)
		if list == null:
			continue
		if list == list.next:
			list.steiner = true
		queue.append(_get_leftmost(list))

	queue.sort_custom(func(a: _Node, b: _Node) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)

	var out := outer_node
	for hole_node: _Node in queue:
		out = _eliminate_hole(hole_node, out, pool, epsilon)
	return out


static func _get_leftmost(start: _Node) -> _Node:
	var p := start
	var leftmost := start
	while true:
		if p.x < leftmost.x or (p.x == leftmost.x and p.y < leftmost.y):
			leftmost = p
		p = p.next
		if p == start:
			break
	return leftmost


static func _eliminate_hole(hole: _Node, outer_node: _Node, pool: Array[_Node], epsilon: float) -> _Node:
	var bridge := _find_hole_bridge(hole, outer_node, epsilon)
	if bridge == null:
		return outer_node
	var bridge_reverse := _split_polygon(bridge, hole, pool)
	_filter_points(bridge_reverse, bridge_reverse.next)
	return _filter_points(bridge, bridge.next)


static func _find_hole_bridge(hole: _Node, outer_node: _Node, epsilon: float) -> _Node:
	var p := outer_node
	var hx := hole.x
	var hy := hole.y
	var qx := -1.0e30
	var m: _Node = null

	# 1. Exact shared vertex check: if the hole's leftmost vertex coincides with an
	#    outer vertex (which may occur more than once after prior bridges), pick the
	#    copy whose local interior sector contains the hole's sector.
	var p_exact := outer_node
	var best_exact: _Node = null
	while true:
		if absf(p_exact.x - hx) <= epsilon and absf(p_exact.y - hy) <= epsilon:
			if _sector_contains_sector_or_inside(p_exact, hole):
				return p_exact
			if best_exact == null:
				best_exact = p_exact
		p_exact = p_exact.next
		if p_exact == outer_node:
			break

	# 2. Standard Earcut horizontal ray (-X) from hole's leftmost point.
	while true:
		if hy <= p.y and hy >= p.next.y and p.next.y != p.y:
			var x := p.x + (hy - p.y) * (p.next.x - p.x) / (p.next.y - p.y)
			if x <= hx + epsilon and x > qx:
				qx = x
				m = p if p.x < p.next.x else p.next
				if absf(x - hx) <= epsilon:
					# Touches outer edge/vertex on the -X ray; ensure valid sector.
					if absf(hy - p.y) <= epsilon and _sector_contains_sector_or_inside(p, hole):
						return p
					if absf(hy - p.next.y) <= epsilon and _sector_contains_sector_or_inside(p.next, hole):
						return p.next
					return m
		p = p.next
		if p == outer_node:
			break

	if m == null:
		return best_exact

	# 3. Look for outer vertices inside the triangle (hole, (qx, hy), m) to find a
	#    strictly unobstructed bridge minimizing |hy - p.y| / (hx - p.x).
	var stop := m
	var mx := m.x
	var my := m.y
	var tan_min := 1.0e30
	p = m
	while true:
		if hx >= p.x and p.x >= mx and hx != p.x and _point_in_ec_triangle(
			hx if hy < my else qx, hy, mx, my, qx if hy < my else hx, hy, p.x, p.y
		):
			var tan_val := absf(hy - p.y) / (hx - p.x)
			if _locally_inside(p, hole) and (
				tan_val < tan_min
				or (is_equal_approx(tan_val, tan_min) and (p.x > m.x or (p.x == m.x and _sector_contains_sector(m, p))))
			):
				m = p
				tan_min = tan_val
		p = p.next
		if p == stop:
			break
	return m


static func _sector_contains_sector_or_inside(outer_v: _Node, hole_v: _Node) -> bool:
	if _sector_contains_sector(outer_v, hole_v):
		return true
	var h_mid := _Node.new((hole_v.next.x + hole_v.prev.x) * 0.5, (hole_v.next.y + hole_v.prev.y) * 0.5)
	return _locally_inside(outer_v, hole_v.next) and _locally_inside(outer_v, hole_v.prev) and _locally_inside(outer_v, h_mid)


static func _sector_contains_sector(m: _Node, p: _Node) -> bool:
	return _ec_area(m.prev, m, p.prev) < 0.0 and _ec_area(p.next, m, m.next) < 0.0


static func _split_polygon(a: _Node, b: _Node, pool: Array[_Node]) -> _Node:
	var a2 := _Node.new(a.x, a.y)
	var b2 := _Node.new(b.x, b.y)
	pool.append(a2)
	pool.append(b2)
	var an := a.next
	var bp := b.prev

	a.next = b
	b.prev = a

	a2.next = an
	an.prev = a2

	b2.next = a2
	a2.prev = b2

	bp.next = b2
	b2.prev = bp

	return b2


static func _earcut_linked(ear: _Node, triangles: PackedVector2Array, area_epsilon: float, origin: Vector2, pool: Array[_Node], pass_idx: int) -> void:
	if ear == null:
		return
	var stop := ear
	while ear.prev != ear.next:
		var prev := ear.prev
		var next := ear.next
		if _is_ear(ear):
			_append_oriented_triangle(
				triangles,
				Vector2(prev.x, prev.y) + origin,
				Vector2(ear.x, ear.y) + origin,
				Vector2(next.x, next.y) + origin,
				area_epsilon
			)
			_remove_node(ear)
			ear = next.next
			stop = next.next
			continue
		ear = next
		if ear == stop:
			if pass_idx == 0:
				_earcut_linked(_filter_points(ear), triangles, area_epsilon, origin, pool, 1)
			elif pass_idx == 1:
				ear = _cure_local_intersections(_filter_points(ear), triangles, area_epsilon, origin)
				_earcut_linked(ear, triangles, area_epsilon, origin, pool, 2)
			elif pass_idx == 2:
				_split_earcut(ear, triangles, area_epsilon, origin, pool)
			break


static func _is_ear(ear: _Node) -> bool:
	var a := ear.prev
	var b := ear
	var c := ear.next
	if _ec_area(a, b, c) >= 0.0:
		return false
	var ax := a.x; var ay := a.y
	var bx := b.x; var by := b.y
	var cx := c.x; var cy := c.y
	var x0 := minf(ax, minf(bx, cx))
	var y0 := minf(ay, minf(by, cy))
	var x1 := maxf(ax, maxf(bx, cx))
	var y1 := maxf(ay, maxf(by, cy))

	var p := c.next
	while p != a:
		if p.x >= x0 and p.x <= x1 and p.y >= y0 and p.y <= y1:
			if _point_in_ec_triangle(ax, ay, bx, by, cx, cy, p.x, p.y) and _ec_area(p.prev, p, p.next) >= 0.0:
				return false
		p = p.next
	return true


static func _cure_local_intersections(start: _Node, triangles: PackedVector2Array, area_epsilon: float, origin: Vector2) -> _Node:
	if start == null:
		return null
	var p := start
	while true:
		var a := p.prev
		var b := p.next.next
		if not _equals(a, b) and _intersects(a, p, p.next, b) and _locally_inside(a, b) and _locally_inside(b, a):
			_append_oriented_triangle(
				triangles,
				Vector2(a.x, a.y) + origin,
				Vector2(p.x, p.y) + origin,
				Vector2(b.x, b.y) + origin,
				area_epsilon
			)
			_remove_node(p)
			_remove_node(p.next)
			p = b
			start = b
		p = p.next
		if p == start:
			break
	return _filter_points(p)


static func _split_earcut(start: _Node, triangles: PackedVector2Array, area_epsilon: float, origin: Vector2, pool: Array[_Node]) -> void:
	if start == null:
		return
	var a := start
	while true:
		var b := a.next.next
		while b != a.prev:
			if a.next != b and a.prev != b and _is_valid_diagonal(a, b):
				var c := _split_polygon(a, b, pool)
				a = _filter_points(a, a.next)
				c = _filter_points(c, c.next)
				_earcut_linked(a, triangles, area_epsilon, origin, pool, 0)
				_earcut_linked(c, triangles, area_epsilon, origin, pool, 0)
				return
			b = b.next
		a = a.next
		if a == start:
			break


static func _is_valid_diagonal(a: _Node, b: _Node) -> bool:
	return (
		(not _equals(a.next, b) and not _equals(a.prev, b) and not _intersects_polygon(a, b))
		and (
			(_locally_inside(a, b) and _locally_inside(b, a) and _middle_inside(a, b) and (_ec_area(a.prev, a, b.prev) != 0.0 or _ec_area(a, b.prev, b) != 0.0))
			or (_equals(a, b) and _ec_area(a.prev, a, a.next) > 0.0 and _ec_area(b.prev, b, b.next) > 0.0)
		)
	)


static func _ec_area(p: _Node, q: _Node, r: _Node) -> float:
	return (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)


static func _equals(p1: _Node, p2: _Node) -> bool:
	return p1.x == p2.x and p1.y == p2.y


static func _point_in_ec_triangle(ax: float, ay: float, bx: float, by: float, cx: float, cy: float, px: float, py: float) -> bool:
	return (
		(cx - px) * (ay - py) >= (ax - px) * (cy - py)
		and (ax - px) * (by - py) >= (bx - px) * (ay - py)
		and (bx - px) * (cy - py) >= (cx - px) * (by - py)
	)


static func _sign(num: float) -> int:
	return 1 if num > 0.0 else (-1 if num < 0.0 else 0)


static func _on_segment(p: _Node, q: _Node, r: _Node) -> bool:
	return q.x <= maxf(p.x, r.x) and q.x >= minf(p.x, r.x) and q.y <= maxf(p.y, r.y) and q.y >= minf(p.y, r.y)


static func _intersects(p1: _Node, q1: _Node, p2: _Node, q2: _Node) -> bool:
	var o1 := _sign(_ec_area(p1, q1, p2))
	var o2 := _sign(_ec_area(p1, q1, q2))
	var o3 := _sign(_ec_area(p2, q2, p1))
	var o4 := _sign(_ec_area(p2, q2, q1))
	if o1 != o2 and o3 != o4:
		return true
	if o1 == 0 and _on_segment(p1, p2, q1):
		return true
	if o2 == 0 and _on_segment(p1, q2, q1):
		return true
	if o3 == 0 and _on_segment(p2, p1, q2):
		return true
	if o4 == 0 and _on_segment(p2, q1, q2):
		return true
	return false


static func _intersects_polygon(a: _Node, b: _Node) -> bool:
	var p := a
	while true:
		if not _equals(p, a) and not _equals(p.next, a) and not _equals(p, b) and not _equals(p.next, b) and _intersects(p, p.next, a, b):
			return true
		p = p.next
		if p == a:
			break
	return false


static func _locally_inside(a: _Node, b: _Node) -> bool:
	if _ec_area(a.prev, a, a.next) < 0.0:
		return _ec_area(a, b, a.next) >= 0.0 and _ec_area(a, a.prev, b) >= 0.0
	return _ec_area(a, b, a.prev) < 0.0 or _ec_area(a, a.next, b) < 0.0


static func _middle_inside(a: _Node, b: _Node) -> bool:
	var p := a
	var inside := false
	var px := (a.x + b.x) * 0.5
	var py := (a.y + b.y) * 0.5
	while true:
		if ((p.y > py) != (p.next.y > py)) and p.next.y != p.y and (px < (p.next.x - p.x) * (py - p.y) / (p.next.y - p.y) + p.x):
			inside = not inside
		p = p.next
		if p == a:
			break
	return inside


static func _append_oriented_triangle(destination: PackedVector2Array, a: Vector2, b: Vector2, c: Vector2, area_epsilon: float) -> void:
	var cross := (b - a).cross(c - a)
	if absf(cross) * 0.5 <= area_epsilon:
		return
	if cross < 0.0:
		var swap := b
		b = c
		c = swap
	destination.append(a)
	destination.append(b)
	destination.append(c)


static func _clean_ring(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return PackedVector2Array()
	var epsilon := _geometry_epsilon(_bounds(points))
	var unique := PackedVector2Array()
	var epsilon_squared := epsilon * epsilon
	for point: Vector2 in points:
		if unique.is_empty() or point.distance_squared_to(unique[unique.size() - 1]) > epsilon_squared:
			unique.append(point)
	if unique.size() > 1 and unique[0].distance_squared_to(unique[unique.size() - 1]) <= epsilon_squared:
		unique.remove_at(unique.size() - 1)
	if unique.size() < 3:
		return PackedVector2Array()

	# A stack removes consecutive duplicate/collinear vertices in one pass.
	var cleaned := PackedVector2Array()
	for point: Vector2 in unique:
		cleaned.append(point)
		while cleaned.size() >= 3 and _is_collinear(cleaned[cleaned.size() - 3], cleaned[cleaned.size() - 2], cleaned[cleaned.size() - 1], epsilon):
			cleaned.remove_at(cleaned.size() - 2)
	while cleaned.size() > 3 and _is_collinear(cleaned[cleaned.size() - 1], cleaned[0], cleaned[1], epsilon):
		cleaned.remove_at(0)
	while cleaned.size() > 3 and _is_collinear(cleaned[cleaned.size() - 2], cleaned[cleaned.size() - 1], cleaned[0], epsilon):
		cleaned.remove_at(cleaned.size() - 1)
	return cleaned if cleaned.size() >= 3 else PackedVector2Array()


static func _is_collinear(a: Vector2, b: Vector2, c: Vector2, epsilon: float) -> bool:
	var ab := b - a
	var bc := c - b
	if (c - a).dot(ab) < -epsilon * epsilon:
		return false
	return absf(ab.cross(bc)) <= epsilon * maxf(ab.length(), bc.length())


static func _orient(points: PackedVector2Array, counter_clockwise: bool) -> PackedVector2Array:
	if points.size() < 3:
		return PackedVector2Array()
	var area := _signed_area(points)
	if (counter_clockwise and area < 0.0) or (not counter_clockwise and area > 0.0):
		var reversed := PackedVector2Array()
		reversed.resize(points.size())
		for i in range(points.size()):
			reversed[i] = points[points.size() - 1 - i]
		return reversed
	return points.duplicate()


static func _signed_area(points: PackedVector2Array) -> float:
	if points.is_empty():
		return 0.0
	# Translate to a local origin before taking cross products.  Map coordinates
	# are large enough that a direct shoelace sum loses several percent of a
	# small lake polygon to float32 cancellation, even though GDScript's scalar
	# accumulator itself is 64-bit.
	var origin := points[0]
	var area := 0.0
	for i in range(points.size()):
		area += (points[i] - origin).cross(points[(i + 1) % points.size()] - origin)
	return area * 0.5


static func _triangles_area(triangles: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(0, triangles.size(), 3):
		area += absf((triangles[i + 1] - triangles[i]).cross(triangles[i + 2] - triangles[i])) * 0.5
	return area


static func _bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var bounds := Rect2(points[0], Vector2.ZERO)
	for i in range(1, points.size()):
		bounds = bounds.expand(points[i])
	return bounds


static func _geometry_epsilon(bounds: Rect2) -> float:
	return maxf(MIN_EPSILON, bounds.size.length() * 1.0e-9)


static func _area_epsilon(bounds: Rect2) -> float:
	return maxf(1.0e-8, bounds.size.length_squared() * 1.0e-12)


static func _bounds_overlap(a: Rect2, b: Rect2, epsilon: float) -> bool:
	return not (a.end.x < b.position.x - epsilon or b.end.x < a.position.x - epsilon or a.end.y < b.position.y - epsilon or b.end.y < a.position.y - epsilon)


static func _bounds_contain(outer: Rect2, inner: Rect2, epsilon: float) -> bool:
	return outer.position.x <= inner.position.x + epsilon and outer.position.y <= inner.position.y + epsilon and outer.end.x >= inner.end.x - epsilon and outer.end.y >= inner.end.y - epsilon
