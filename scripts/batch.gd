class_name Batch
extends MultiMeshInstance3D
## One mesh drawn many times in a single draw call. Refill it every frame:
## begin(), put() for each copy, then flush().

const STRIDE := 20  ## 12 transform floats, 4 color, 4 custom.

var n := 0
var _buf := PackedFloat32Array()
var _cap := 0


func _init(mesh: Mesh, mat: Material, shadows := true, cap := 8) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	material_override = mat
	cast_shadow = SHADOW_CASTING_SETTING_ON if shadows else SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-140, -10, -100), Vector3(280, 60, 200))
	_grow(cap)


func _grow(cap: int) -> void:
	_cap = cap
	_buf.resize(cap * STRIDE)
	multimesh.instance_count = cap


func begin() -> void:
	n = 0


func put(b: Basis, o: Vector3, col: Color, cust: Color) -> void:
	if n >= _cap:
		_grow(_cap * 2)
	var i := n * STRIDE
	var x := b.x
	var y := b.y
	var z := b.z
	_buf[i] = x.x; _buf[i + 1] = y.x; _buf[i + 2] = z.x; _buf[i + 3] = o.x
	_buf[i + 4] = x.y; _buf[i + 5] = y.y; _buf[i + 6] = z.y; _buf[i + 7] = o.y
	_buf[i + 8] = x.z; _buf[i + 9] = y.z; _buf[i + 10] = z.z; _buf[i + 11] = o.z
	_buf[i + 12] = col.r; _buf[i + 13] = col.g; _buf[i + 14] = col.b; _buf[i + 15] = col.a
	_buf[i + 16] = cust.r; _buf[i + 17] = cust.g; _buf[i + 18] = cust.b; _buf[i + 19] = cust.a
	n += 1


func flush() -> void:
	visible = n > 0
	if n > 0:
		multimesh.buffer = _buf
		multimesh.visible_instance_count = n
