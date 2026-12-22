extends SceneTree
## Turns the raw models written by tools/models/build.py into Godot meshes.
## (SRC) and the land shaped by tools/look/maps.py (MAPS) likewise.
## Run: SRC=dir MAPS=dir godot --headless --path . -s res://tests/bake_models.gd

const FLOATS := 26


func _initialize() -> void:
	if OS.get_environment("MAPS") != "":
		_bake_maps(OS.get_environment("MAPS"))
	var src := OS.get_environment("SRC")
	if src == "":
		quit()
		return
	var only := OS.get_environment("ONLY")
	DirAccess.make_dir_recursive_absolute("res://assets/models")
	var marks := {}
	for f in DirAccess.get_files_at(src):
		if not f.ends_with(".mdl"):
			continue
		var name := f.get_basename()
		var j = JSON.parse_string(FileAccess.get_file_as_string(src + "/" + f + ".json"))
		if not j.is_empty():
			marks[name] = j
		if only == "" or name.begins_with(only):
			ResourceSaver.save(_mesh(src + "/" + f), "res://assets/models/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	var out := FileAccess.open("res://assets/models/marks.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(marks, "\t", true))
	print("baked")
	quit()


func _mesh(path: String) -> ArrayMesh:
	var file := FileAccess.open(path, FileAccess.READ)
	var nv := file.get_32()
	var ni := file.get_32()
	var d := file.get_buffer(nv * FLOATS * 4).to_float32_array()
	var raw := file.get_buffer(ni * 4).to_int32_array()
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom := [PackedByteArray(), PackedByteArray(), PackedByteArray()]
	for c in custom:
		c.resize(nv * 8)
	for i in nv:
		var o := i * FLOATS
		pos.append(Vector3(d[o], d[o + 1], d[o + 2]))
		nrm.append(Vector3(d[o + 3], d[o + 4], d[o + 5]))
		col.append(Color(d[o + 6], d[o + 7], d[o + 8], d[o + 9]))  # Albedo, baked shade.
		uv.append(Vector2(d[o + 10], d[o + 11]))                   # Roughness, metal.
		uv2.append(Vector2(d[o + 12], d[o + 13]))                  # Glow, team paint.
		for c in 3:
			for k in 4:
				custom[c].encode_half(i * 8 + k * 2, d[o + 14 + c * 4 + k])
	# Godot's front faces wind clockwise.
	var idx := PackedInt32Array()
	for i in range(0, ni, 3):
		idx.append_array([raw[i], raw[i + 2], raw[i + 1]])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_CUSTOM0] = custom[0]
	a[Mesh.ARRAY_CUSTOM1] = custom[1]
	a[Mesh.ARRAY_CUSTOM2] = custom[2]
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	var half := Mesh.ARRAY_CUSTOM_RGBA_HALF
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
		(half << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (half << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		| (half << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
	return m


func _bake_maps(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".land"):
			continue
		var file := FileAccess.open(dir + "/" + f, FileAccess.READ)
		var w := file.get_32()
		var h := file.get_32()
		var d := file.get_buffer(w * h * 24).to_float32_array()
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var idx := PackedInt32Array()
		for i in w * h:
			pos.append(Vector3(d[i * 6], d[i * 6 + 1], d[i * 6 + 2]))
			nrm.append(Vector3(d[i * 6 + 3], d[i * 6 + 4], d[i * 6 + 5]))
		for y in h - 1:
			for x in w - 1:
				var a := y * w + x
				idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		ResourceSaver.save(m, "res://assets/maps/%s.res" % f.get_basename(), ResourceSaver.FLAG_COMPRESS)
