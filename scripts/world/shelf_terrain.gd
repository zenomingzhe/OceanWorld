extends RefCounted
## Each mainland grid ends halfway to its neighbour. At the shared row the
## elevation depends only on world coordinates, including the two outer corners.
const HALF_SPAN := 215.0
const BORDER := 32


static func mainland(heights: PackedFloat32Array, side: int, offset: float,
		center_z: float, tile_scale: float, floor_y: float) -> ArrayMesh:
	var n := side + 2 * BORDER
	var step := 2.0 * HALF_SPAN / (n - 1)
	# Fade local relief before the padded rows so the last sample never
	# extrudes into parallel grooves along the steepest part of the slope.
	var mean := 0.0
	for value in heights:
		mean += value
	mean = mean / heights.size() + offset
	var vertices := PackedVector3Array()
	vertices.resize(n * n)
	for row in n:
		var z := row * step - HALF_SPAN
		var wz := z + center_z
		var source := clampi(row - BORDER, 0, side - 1) * side
		var width := 88.0 + 9.0 * sin(wz * 0.055) + 4.0 * sin(wz * 0.137)
		for col in n:
			var x := col * step - HALF_SPAN
			var h := heights[source + clampi(col - BORDER, 0, side - 1)] + offset
			if absf(x) > HALF_SPAN - width or absf(z) > 108.0:
				var rim := smoothstep(147.0, 179.0, maxf(absf(x), absf(z)))
				h = _slope(x, z, wz, lerpf(h, mean, rim), width, floor_y)
			vertices[row * n + col] = Vector3(x / tile_scale, h, z / tile_scale)
	return grid(vertices, n)


static func _slope(x: float, z: float, wz: float, h: float, width: float, floor_y: float) -> float:
	var floor_edge := floor_y - 0.08
	var swell := sin(x * 0.065 + sin(wz * 0.051))
	var mouth := 92.0 + 10.0 * sin(x * 0.06) + 4.0 * swell
	var along := 1.0 - smoothstep(2.0, mouth, HALF_SPAN - absf(z))
	var across := 1.0 - smoothstep(0.0, width, HALF_SPAN - absf(x))
	var saddle := -31.0 + 3.5 * swell + 1.8 * sin(wz * 0.087 + x * 0.135)
	if absf(wz) > 430.0:
		saddle = floor_edge
	elif wz > 0.0:
		var trench := 1.0 - smoothstep(82.0, 162.0, absf(x))
		saddle = lerpf(saddle, -68.4 + 0.56 * sin(x * 0.25 + wz * 0.29), trench)
	var y := lerpf(lerpf(h, saddle, along), floor_edge, across)
	# Diagonal ribs and benches taper out at both ends of the drop.
	var ribs := sin(x * 0.17 + wz * 0.103 + 1.1 * swell)
	var ledge := 2.1 * ribs + 1.6 * sin(y * 0.31 + swell) + 0.9 * sin(x * 0.33 - wz * 0.21)
	var descent := lerpf(along, 1.0, across)
	return y + ledge * 4.0 * descent * (1.0 - descent)


static func grid(vertices: PackedVector3Array, n: int) -> ArrayMesh:
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	normals.resize(n * n)
	indices.resize(6 * (n - 1) * (n - 1))
	var k := 0
	for row in n:
		for col in n:
			var i := row * n + col
			var dx := vertices[i + int(col < n - 1)] - vertices[i - int(col > 0)]
			var dz := vertices[i + n * int(row < n - 1)] - vertices[i - n * int(row > 0)]
			normals[i] = dz.cross(dx).normalized()
			if row == n - 1 or col == n - 1:
				continue
			indices[k] = i
			indices[k + 1] = i + 1
			indices[k + 2] = i + n
			indices[k + 3] = i + 1
			indices[k + 4] = i + n + 1
			indices[k + 5] = i + n
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
