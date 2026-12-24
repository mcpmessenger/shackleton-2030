extends RefCounted
## Procedural suit geometry. Every vertex is rigidly bound to one bone, so the
## whole figure is one skinned mesh (3 surfaces) plus one harness mesh.

const SUIT := 0
const VISOR := 1
const ACCENT := 2

enum Bone { HIPS, CHEST, HEAD, UPARM_L, FOREARM_L, HAND_L, UPARM_R, FOREARM_R, HAND_R,
	THIGH_L, SHIN_L, BOOT_L, THIGH_R, SHIN_R, BOOT_R }
const BONE_NAMES := ["hips", "chest", "head", "uparm_l", "forearm_l", "hand_l", "uparm_r",
	"forearm_r", "hand_r", "thigh_l", "shin_l", "boot_l", "thigh_r", "shin_r", "boot_r"]
const PARENTS := [-1, 0, 1, 1, 3, 4, 1, 6, 7, 0, 9, 10, 0, 12, 13]

const HIP_Y := 0.99
const WAIST := 0.12        # hips -> chest pivot
const HEAD_Y := 0.56       # chest pivot -> helmet centre
const SHOULDER := Vector3(0.252, 0.34, 0.0)  # chest space, +x side
const UPARM := 0.30
const FOREARM := 0.27
const HIP_X := 0.112
const THIGH := 0.46
const SHIN := 0.43
const ANKLE := 0.10        # sole -> ankle joint
const VISOR_R := 0.173

const C_FABRIC := Color(0.84, 0.84, 0.82)
const C_SHELL := Color(0.93, 0.93, 0.92)
const C_JOINT := Color(0.55, 0.56, 0.58)
const C_DARK := Color(0.17, 0.18, 0.20)
const C_STRAP := Color(0.10, 0.11, 0.13)
const C_METAL := Color(0.62, 0.63, 0.66)
const C_LENS := Color(0.80, 0.90, 1.0)

const VIS_AZ := 1.22       # visor half-width, radians
const VIS_MID := 0.04
const VIS_HALF := 0.64

static var _cache: Dictionary = {}

var _data: Array = []
var _rest: Array[Vector3] = []


## Bone rest offsets relative to the parent bone (all rest rotations are identity).
static func rest_local(i: int) -> Vector3:
	match i:
		Bone.HIPS: return Vector3(0, HIP_Y, 0)
		Bone.CHEST: return Vector3(0, WAIST, 0)
		Bone.HEAD: return Vector3(0, HEAD_Y, 0)
		Bone.UPARM_L: return Vector3(-SHOULDER.x, SHOULDER.y, 0)
		Bone.UPARM_R: return Vector3(SHOULDER.x, SHOULDER.y, 0)
		Bone.FOREARM_L, Bone.FOREARM_R: return Vector3(0, -UPARM, 0)
		Bone.HAND_L, Bone.HAND_R: return Vector3(0, -FOREARM, 0)
		Bone.THIGH_L: return Vector3(-HIP_X, 0, 0)
		Bone.THIGH_R: return Vector3(HIP_X, 0, 0)
		Bone.SHIN_L, Bone.SHIN_R: return Vector3(0, -THIGH, 0)
		_: return Vector3(0, -SHIN, 0)


## Shared by all instances: {"body": ArrayMesh, "harness": ArrayMesh, "skin": Skin}
static func get_shared() -> Dictionary:
	if _cache.is_empty():
		var b = new()
		_cache = b._build()
	return _cache


func _build() -> Dictionary:
	var skin := Skin.new()
	for i in BONE_NAMES.size():
		var p := rest_local(i)
		if PARENTS[i] >= 0:
			p += _rest[PARENTS[i]]
		_rest.append(p)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -p))

	_reset(3)
	_torso()
	_helmet()
	for s in [-1.0, 1.0]:
		_arm(s)
		_leg(s)
	var body := _commit()

	_reset(1)
	_harness()
	var harness := _commit()
	return {"body": body, "harness": harness, "skin": skin}


# ---------------------------------------------------------------- parts

func _torso() -> void:
	var c := Bone.CHEST
	# pelvis / waist bearing
	_loft(Bone.HIPS, SUIT, C_FABRIC, [[-0.10, 0.11, 0.085], [-0.05, 0.185, 0.125], [0.07, 0.19, 0.13], [0.14, 0.175, 0.125]], 20, 2.6)
	_loft(Bone.HIPS, SUIT, C_JOINT, [[0.085, 0.196, 0.136], [0.115, 0.196, 0.136]], 20, 2.6)
	# soft waist (covers the seated compression)
	_loft(c, SUIT, C_FABRIC, [[-0.02, 0.165, 0.115], [0.06, 0.18, 0.125], [0.14, 0.185, 0.13]], 20, 2.6)
	# hard upper torso
	_loft(c, SUIT, C_SHELL, [[0.12, 0.185, 0.135], [0.17, 0.212, 0.152], [0.37, 0.222, 0.155], [0.43, 0.19, 0.14], [0.46, 0.12, 0.11]], 24, 4.0)
	# neck ring
	_loft(c, SUIT, C_METAL, [[0.425, 0.138, 0.138], [0.437, 0.146, 0.146], [0.456, 0.146, 0.146], [0.466, 0.138, 0.138]], 40, 2.0)
	_loft(c, SUIT, C_DARK, [[0.464, 0.132, 0.132], [0.478, 0.130, 0.130]], 40, 2.0)
	for k in 6:
		var ang := TAU * (k + 0.5) / 6.0
		var out := Vector3(sin(ang), 0, cos(ang))
		_box(c, SUIT, C_JOINT, out * 0.147 + Vector3(0, 0.447, 0), Vector3(0.028, 0.024, 0.012), Basis(Vector3.UP, ang))
	# chest control unit
	_box(c, SUIT, C_SHELL, Vector3(0, 0.305, -0.182), Vector3(0.20, 0.11, 0.065))
	_box(c, SUIT, C_DARK, Vector3(0, 0.325, -0.217), Vector3(0.11, 0.035, 0.008))
	var cols := [Color(0.75, 0.16, 0.12), Color(0.95, 0.72, 0.12), Color(0.16, 0.55, 0.28), Color(0.15, 0.35, 0.75)]
	for i in 4:
		_disc(c, SUIT, cols[i], Vector3(-0.06 + 0.04 * i, 0.275, -0.215), 0.012, 0.014)
	for x in [-0.078, 0.078]:
		_disc(c, SUIT, C_DARK, Vector3(x, 0.325, -0.215), 0.015, 0.02)
	# PLSS backpack
	_loft(c, SUIT, C_SHELL, [[0.01, 0.16, 0.070], [0.04, 0.19, 0.085], [0.48, 0.19, 0.085], [0.52, 0.16, 0.070]], 24, 6.0, Vector3(0, 0, 0.235))
	_box(c, SUIT, C_JOINT, Vector3(0, 0.07, 0.322), Vector3(0.28, 0.07, 0.012))
	_box(c, ACCENT, Color.WHITE, Vector3(0, 0.30, 0.322), Vector3(0.075, 0.36, 0.012))
	for x in [-0.193, 0.193]:
		_box(c, ACCENT, Color.WHITE, Vector3(x, 0.30, 0.235), Vector3(0.008, 0.36, 0.045))


func _helmet() -> void:
	var h := Bone.HEAD
	# pressure bubble
	_sphere(h, SUIT, C_SHELL, Vector3.ZERO, Vector3.ONE * 0.165, 0.0, TAU, -PI / 2, PI / 2, 40, 22)
	# rounded visor: dark seal, gold face, raised frame
	_visor_patch(SUIT, C_DARK, 0.1695, 1.02)
	_visor_patch(VISOR, Color.WHITE, VISOR_R, 0.96)
	_tube(h, SUIT, C_SHELL, _visor_outline(0.176, 1.03), 0.0095, 8, true)
	_tube(h, SUIT, C_DARK, _visor_outline(0.175, 0.965), 0.0035, 6, true)
	# sunshade lip over the brow
	var brow: Array = []
	for k in 25:
		var u := lerpf(-0.92, 0.92, k / 24.0)
		brow.append(_on_sphere(u * VIS_AZ, _visor_el(u, 1.0) + 0.09, 0.182))
	_tube(h, SUIT, C_SHELL, brow, 0.014, 8)
	# outer protective shell over crown and back, with a seam
	_sphere(h, SUIT, C_SHELL, Vector3.ZERO, Vector3.ONE * 0.174, 1.55, TAU - 1.55, -0.28, 0.95, 28, 10)
	_sphere(h, SUIT, C_SHELL, Vector3.ZERO, Vector3.ONE * 0.1745, 0.0, TAU, 0.95, PI / 2, 32, 5)
	var seam: Array = []
	for k in 21:
		var el := lerpf(0.75, PI - 0.1, k / 20.0)
		seam.append(Vector3(0, sin(el), -cos(el)) * 0.176)
	_tube(h, SUIT, C_JOINT, seam, 0.004, 6)
	for x in [-1.0, 1.0]:
		# visor pivot
		_tube(h, SUIT, C_JOINT, [Vector3(x * 0.160, 0.005, 0.01), Vector3(x * 0.188, 0.005, 0.01)], 0.030, 16)
		_tube(h, SUIT, C_METAL, [Vector3(x * 0.186, 0.005, 0.01), Vector3(x * 0.194, 0.005, 0.01)], 0.013, 12)
		# lamp pod with lens
		_tube(h, SUIT, C_SHELL, [Vector3(x * 0.172, 0.086, 0.035), Vector3(x * 0.178, 0.088, -0.075)], 0.027, 14)
		_tube(h, SUIT, C_DARK, [Vector3(x * 0.178, 0.088, -0.070), Vector3(x * 0.1782, 0.088, -0.088)], 0.023, 14)
		_tube(h, SUIT, C_LENS, [Vector3(x * 0.178, 0.088, -0.096), Vector3(x * 0.178, 0.088, -0.101)], 0.015, 14)
	# camera on the wearer's right
	_box(h, SUIT, C_JOINT, Vector3(0.120, 0.132, -0.025), Vector3(0.050, 0.038, 0.070))
	_box(h, SUIT, C_JOINT, Vector3(0.148, 0.108, -0.010), Vector3(0.022, 0.040, 0.034))
	_tube(h, SUIT, C_DARK, [Vector3(0.120, 0.132, -0.055), Vector3(0.120, 0.132, -0.078)], 0.015, 12)


func _on_sphere(az: float, el: float, r: float) -> Vector3:
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)) * r


## Elevation of the visor's top (top = 1) or bottom (top = -1) edge at u in [-1, 1].
func _visor_el(u: float, top: float) -> float:
	var half := pow(maxf(1.0 - pow(absf(u), 3.2), 0.0), 0.42)
	return VIS_MID + top * VIS_HALF * half


func _visor_outline(r: float, grow: float) -> Array:
	var pts: Array = []
	for top in [1.0, -1.0]:
		for k in 28:
			var u: float = cos(PI * k / 28.0) * top
			var el := VIS_MID + (_visor_el(u, top) - VIS_MID) * grow
			pts.append(_on_sphere(u * VIS_AZ * grow, el, r))
	return pts


func _visor_patch(surf: int, col: Color, r: float, grow: float) -> void:
	var ids: Array = []
	for j in 15:
		var v := lerpf(-1.0, 1.0, j / 14.0)
		var row: Array[int] = []
		for k in 33:
			var u := -cos(PI * k / 32.0)  # denser at the rounded ends
			var el := VIS_MID + (_visor_el(u, 1.0) - VIS_MID) * v * grow
			var p := _on_sphere(u * VIS_AZ * grow, el, r)
			row.append(_vert(Bone.HEAD, surf, col, p, p))
		ids.append(row)
	_grid(surf, ids)


func _arm(s: float) -> void:
	var up: int = Bone.UPARM_L if s < 0 else Bone.UPARM_R
	var fo := up + 1
	var ha := up + 2
	_sphere(up, SUIT, C_JOINT, Vector3.ZERO, Vector3.ONE * 0.079, 0.0, TAU, -PI / 2, PI / 2, 16, 10)
	_loft(up, SUIT, C_FABRIC, [[-UPARM, 0.066, 0.066], [-0.22, 0.072, 0.072], [-0.10, 0.076, 0.076], [-0.02, 0.072, 0.072]], 18, 2.0)
	_loft(up, ACCENT, Color.WHITE, [[-0.19, 0.078, 0.078], [-0.12, 0.080, 0.080]], 18, 2.0, Vector3.ZERO, false)
	_sphere(fo, SUIT, C_JOINT, Vector3.ZERO, Vector3.ONE * 0.072, 0.0, TAU, -PI / 2, PI / 2, 16, 10)
	_loft(fo, SUIT, C_FABRIC, [[-FOREARM + 0.02, 0.052, 0.052], [-0.15, 0.064, 0.064], [-0.02, 0.066, 0.066]], 18, 2.0)
	_loft(fo, SUIT, C_METAL, [[-FOREARM - 0.005, 0.056, 0.056], [-FOREARM + 0.03, 0.056, 0.056]], 18, 2.0)
	_glove(ha, s)


## Pressurised EVA glove. Fingers point -Y, the palm faces the body (-s on X),
## the thumb sits on the -Z side.
func _glove(ha: int, s: float) -> void:
	var into := Vector3(-s, 0, 0)
	# wrist disconnect bearing and gauntlet
	_loft(ha, SUIT, C_METAL, [[-0.012, 0.058, 0.058], [0.004, 0.061, 0.061], [0.018, 0.058, 0.058]], 24, 2.0)
	_loft(ha, SUIT, C_DARK, [[-0.020, 0.052, 0.054], [-0.012, 0.055, 0.057]], 24, 2.0)
	_loft(ha, SUIT, C_FABRIC, [[-0.050, 0.034, 0.047], [-0.020, 0.046, 0.053]], 20, 2.4)
	# palm, rubber grip pad, strap and knuckle guard
	_loft(ha, SUIT, C_JOINT, [[-0.108, 0.022, 0.050], [-0.092, 0.029, 0.054], [-0.055, 0.032, 0.050], [-0.040, 0.030, 0.042]], 22, 3.0)
	_box(ha, SUIT, C_DARK, Vector3(-s * 0.029, -0.078, 0.0), Vector3(0.010, 0.055, 0.080))
	_loft(ha, SUIT, C_DARK, [[-0.066, 0.034, 0.053], [-0.052, 0.034, 0.052]], 22, 3.0, Vector3.ZERO, false)
	_tube(ha, SUIT, C_SHELL, [Vector3(s * 0.027, -0.093, -0.038), Vector3(s * 0.033, -0.093, 0.0), Vector3(s * 0.027, -0.093, 0.038)], 0.0095, 8)
	# four curled fingers, index first
	var lengths := [0.074, 0.082, 0.078, 0.064]
	for f in 4:
		var z := -0.037 + 0.0247 * f
		var l: float = lengths[f] / 0.08
		var base := Vector3(0, -0.102, z)
		var mid := base + Vector3(-s * 0.007, -0.033 * l, 0)
		var far := mid + Vector3(-s * 0.019 * l, -0.023 * l, 0)
		var tip := far + Vector3(-s * 0.019 * l, -0.008 * l, 0)
		_tube(ha, SUIT, C_JOINT, [base, mid], 0.0122, 10)
		_tube(ha, SUIT, C_FABRIC, [mid, far], 0.0116, 10)
		_tube(ha, SUIT, C_DARK, [far, tip], 0.0110, 10)
		_tube(ha, SUIT, C_DARK, [mid + Vector3(0, 0.003, 0), mid - Vector3(0, 0.003, 0)], 0.0128, 10)
	# thumb, opposed toward the fingers
	var t0 := Vector3(-s * 0.012, -0.050, -0.040)
	var t1 := t0 + Vector3(-s * 0.012, -0.030, -0.022)
	var t2 := t1 + into * 0.012 + Vector3(0, -0.030, -0.004)
	var t3 := t2 + into * 0.008 + Vector3(0, -0.018, 0.004)
	_tube(ha, SUIT, C_JOINT, [t0, t1], 0.0180, 12)
	_tube(ha, SUIT, C_FABRIC, [t1, t2], 0.0150, 10)
	_tube(ha, SUIT, C_DARK, [t2, t3], 0.0135, 10)


func _leg(s: float) -> void:
	var th: int = Bone.THIGH_L if s < 0 else Bone.THIGH_R
	var sh := th + 1
	var bt := th + 2
	_sphere(th, SUIT, C_FABRIC, Vector3.ZERO, Vector3.ONE * 0.098, 0.0, TAU, -PI / 2, PI / 2, 16, 10)
	_loft(th, SUIT, C_FABRIC, [[-THIGH, 0.080, 0.082], [-0.30, 0.090, 0.092], [-0.08, 0.102, 0.104], [0.0, 0.098, 0.098]], 20, 2.2)
	for y in [-0.33, -0.25]:
		var r: float = 0.093 if y < -0.3 else 0.097
		_loft(th, ACCENT, Color.WHITE, [[y, r, r + 0.003], [y + 0.04, r + 0.001, r + 0.004]], 20, 2.2, Vector3.ZERO, false)
	_sphere(sh, SUIT, C_JOINT, Vector3.ZERO, Vector3.ONE * 0.087, 0.0, TAU, -PI / 2, PI / 2, 16, 10)
	_loft(sh, SUIT, C_FABRIC, [[-SHIN + 0.05, 0.068, 0.072], [-0.26, 0.077, 0.082], [-0.10, 0.080, 0.083], [-0.01, 0.079, 0.081]], 20, 2.2)
	_loft(sh, SUIT, C_METAL, [[-SHIN + 0.035, 0.074, 0.078], [-SHIN + 0.07, 0.074, 0.078]], 20, 2.2)
	# boot: origin at the ankle, sole bottom at -ANKLE
	_loft(bt, SUIT, C_FABRIC, [[-0.03, 0.072, 0.082], [0.06, 0.071, 0.076]], 18, 2.4)
	_loft(bt, SUIT, C_SHELL, [[-ANKLE + 0.03, 0.078, 0.140], [-0.03, 0.076, 0.132], [0.005, 0.070, 0.095]], 20, 3.5, Vector3(0, 0, -0.045))
	_loft(bt, SUIT, C_DARK, [[-ANKLE, 0.080, 0.145], [-ANKLE + 0.032, 0.081, 0.146]], 20, 3.5, Vector3(0, 0, -0.045))


func _harness() -> void:
	var c := Bone.CHEST
	var buckle := Vector3(0, 0.175, -0.176)
	for s in [-1.0, 1.0]:
		var pts := [Vector3(s * 0.135, 0.445, 0.02), Vector3(s * 0.140, 0.452, -0.075),
			Vector3(s * 0.146, 0.385, -0.170), Vector3(s * 0.130, 0.255, -0.172), buckle + Vector3(s * 0.03, 0.01, 0)]
		for i in pts.size() - 1:
			_strap(c, pts[i], pts[i + 1], 0.042)
		# lap belt, wrapping to the hips
		_strap(c, buckle + Vector3(s * 0.03, 0, 0), Vector3(s * 0.155, 0.155, -0.165), 0.050)
		_strap(c, Vector3(s * 0.155, 0.155, -0.165), Vector3(s * 0.212, 0.135, -0.09), 0.050)
		_strap(c, Vector3(s * 0.212, 0.135, -0.09), Vector3(s * 0.205, 0.12, 0.08), 0.050)
	_strap(c, buckle, Vector3(0, 0.06, -0.165), 0.046)
	_strap(c, Vector3(0, 0.06, -0.165), Vector3(0, -0.02, -0.14), 0.046)
	_disc(c, 0, C_METAL, buckle + Vector3(0, 0, -0.008), 0.038, 0.024)
	_disc(c, 0, C_STRAP, buckle + Vector3(0, 0, -0.022), 0.017, 0.008)


# ---------------------------------------------------------------- primitives

func _reset(n: int) -> void:
	_data = []
	for i in n:
		_data.append({"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
			"b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()})


func _commit() -> ArrayMesh:
	var m := ArrayMesh.new()
	for d in _data:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = d.v
		a[Mesh.ARRAY_NORMAL] = d.n
		a[Mesh.ARRAY_COLOR] = d.c
		a[Mesh.ARRAY_BONES] = d.b
		a[Mesh.ARRAY_WEIGHTS] = d.w
		a[Mesh.ARRAY_INDEX] = d.i
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _vert(bone: int, surf: int, col: Color, p: Vector3, n: Vector3) -> int:
	var d: Dictionary = _data[surf]
	d.v.append(_rest[bone] + p)
	d.n.append(n.normalized())
	d.c.append(col)
	d.b.append_array([bone, 0, 0, 0])
	d.w.append_array([1.0, 0.0, 0.0, 0.0])
	return d.v.size() - 1


## Adds a triangle, winding it so its front face agrees with the vertex normals.
func _tri(surf: int, a: int, b: int, c: int) -> void:
	var d: Dictionary = _data[surf]
	var face: Vector3 = (d.v[b] - d.v[a]).cross(d.v[c] - d.v[a])
	if face.length_squared() < 1e-14:
		return
	if face.dot(d.n[a] + d.n[b] + d.n[c]) > 0.0:  # Godot front faces are clockwise
		var t := b
		b = c
		c = t
	d.i.append_array([a, b, c])


func _grid(surf: int, ids: Array) -> void:
	for r in ids.size() - 1:
		for k in ids[r].size() - 1:
			_tri(surf, ids[r][k], ids[r][k + 1], ids[r + 1][k + 1])
			_tri(surf, ids[r][k], ids[r + 1][k + 1], ids[r + 1][k])


## Stack of superellipse rings along Y. rings = [[y, half_width, half_depth], ...]
func _loft(bone: int, surf: int, col: Color, rings: Array, sides: int, power: float,
		off := Vector3.ZERO, caps := true) -> void:
	var e := 2.0 / power
	var pos: Array = []
	for ring in rings:
		var row: Array[Vector3] = []
		for k in sides + 1:
			var a := TAU * (k % sides) / sides
			var cx := cos(a)
			var sz := sin(a)
			row.append(off + Vector3(ring[1] * signf(cx) * pow(absf(cx), e), ring[0],
				ring[2] * signf(sz) * pow(absf(sz), e)))
		pos.append(row)
	var ids: Array = []
	for r in pos.size():
		var row_ids: Array[int] = []
		for k in sides + 1:
			var kk := k % sides
			var around: Vector3 = pos[r][(kk + 1) % sides] - pos[r][(kk - 1 + sides) % sides]
			var along: Vector3 = pos[mini(r + 1, pos.size() - 1)][kk] - pos[maxi(r - 1, 0)][kk]
			var n := along.cross(around).normalized()
			var radial: Vector3 = pos[r][kk] - off - Vector3(0, rings[r][0], 0)
			if n.dot(radial) < 0.0:
				n = -n
			row_ids.append(_vert(bone, surf, col, pos[r][k], n))
		ids.append(row_ids)
	_grid(surf, ids)
	if not caps:
		return
	for end in [0, pos.size() - 1]:
		var up := Vector3.UP if end > 0 else Vector3.DOWN
		var centre := _vert(bone, surf, col, off + Vector3(0, rings[end][0], 0), up)
		var rim: Array[int] = []
		for k in sides + 1:
			rim.append(_vert(bone, surf, col, pos[end][k], up))
		for k in sides:
			_tri(surf, centre, rim[k], rim[k + 1])


## Round tube along a path, with domed ends (or closed into a loop).
func _tube(bone: int, surf: int, col: Color, path: Array, radius: float, sides: int, closed := false) -> void:
	var pts: Array = path.duplicate()
	var radii: Array = []
	radii.resize(pts.size())
	radii.fill(radius)
	if closed:
		pts.append(pts[0])
		radii.append(radius)
	else:
		var d0: Vector3 = (pts[0] - pts[1]).normalized()
		var d1: Vector3 = (pts[-1] - pts[-2]).normalized()
		pts.push_front(pts[0] + d0 * radius * 0.45)
		radii.push_front(radius * 0.65)
		pts.append(pts[-1] + d1 * radius * 0.45)
		radii.append(radius * 0.65)
	var n := pts.size()
	var side := Vector3.ZERO
	var ids: Array = []
	var dirs: Array = []
	for i in n:
		var prev: Vector3 = pts[i - 1] if i > 0 else (pts[n - 2] if closed else pts[0])
		var next: Vector3 = pts[i + 1] if i < n - 1 else (pts[1] if closed else pts[n - 1])
		var t := (next - prev).normalized()
		if side == Vector3.ZERO:
			side = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT)
		side = (side - t * side.dot(t)).normalized()
		var up := t.cross(side)
		var row: Array[int] = []
		for k in sides + 1:
			var a := TAU * (k % sides) / sides
			var nrm := side * cos(a) + up * sin(a)
			row.append(_vert(bone, surf, col, pts[i] + nrm * radii[i], nrm))
		ids.append(row)
		dirs.append(t)
	_grid(surf, ids)
	if closed:
		return
	for end in [0, n - 1]:
		var t: Vector3 = dirs[end] * (1.0 if end > 0 else -1.0)
		var centre := _vert(bone, surf, col, pts[end] + t * radius * 0.12, t)
		for k in sides:
			var d: Dictionary = _data[surf]
			var a := _vert(bone, surf, col, d.v[ids[end][k]] - _rest[bone], t)
			var b := _vert(bone, surf, col, d.v[ids[end][k + 1]] - _rest[bone], t)
			_tri(surf, centre, a, b)


## Ellipsoid patch. Azimuth 0 faces -Z.
func _sphere(bone: int, surf: int, col: Color, centre: Vector3, r: Vector3, az0: float, az1: float,
		el0: float, el1: float, sides: int, stacks: int) -> void:
	var ids: Array = []
	for j in stacks + 1:
		var el := lerpf(el0, el1, float(j) / stacks)
		var row: Array[int] = []
		for k in sides + 1:
			var az := lerpf(az0, az1, float(k) / sides)
			var n := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
			row.append(_vert(bone, surf, col, centre + n * r, n))
		ids.append(row)
	_grid(surf, ids)


func _box(bone: int, surf: int, col: Color, centre: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for axis in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var o := n * h[axis]
			var q: Array[int] = []
			for p in [o - u - v, o + u - v, o + u + v, o - u + v]:
				q.append(_vert(bone, surf, col, centre + basis * p, basis * n))
			_tri(surf, q[0], q[1], q[2])
			_tri(surf, q[0], q[2], q[3])


## Flat puck facing -Z.
func _disc(bone: int, surf: int, col: Color, centre: Vector3, radius: float, depth: float) -> void:
	var sides := 14
	var front := _vert(bone, surf, col, centre + Vector3(0, 0, -depth * 0.5), Vector3.FORWARD)
	var rim: Array[int] = []
	var wall_a: Array[int] = []
	var wall_b: Array[int] = []
	for k in sides + 1:
		var a := TAU * k / sides
		var n := Vector3(cos(a), sin(a), 0)
		rim.append(_vert(bone, surf, col, centre + n * radius + Vector3(0, 0, -depth * 0.5), Vector3.FORWARD))
		wall_a.append(_vert(bone, surf, col, centre + n * radius + Vector3(0, 0, -depth * 0.5), n))
		wall_b.append(_vert(bone, surf, col, centre + n * radius + Vector3(0, 0, depth * 0.5), n))
	for k in sides:
		_tri(surf, front, rim[k], rim[k + 1])
	_grid(surf, [wall_a, wall_b])


func _strap(bone: int, a: Vector3, b: Vector3, width: float) -> void:
	var y := (b - a).normalized()
	var out := Vector3(a.x + b.x, 0.0, a.z + b.z)
	if absf(y.y) < 0.4 and a.y > 0.4:
		out = Vector3.UP
	elif absf(out.z) > absf(out.x):
		out = Vector3(0, 0, signf(out.z))
	else:
		out = Vector3(signf(out.x), 0, 0)
	var x := y.cross(out).normalized()
	var z := x.cross(y).normalized()
	_box(bone, 0, C_STRAP, (a + b) * 0.5, Vector3(width, a.distance_to(b) + 0.014, 0.012), Basis(x, y, z))
