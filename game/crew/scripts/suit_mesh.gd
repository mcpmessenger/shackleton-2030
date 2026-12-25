extends RefCounted
## Procedural suit geometry. Every vertex is rigidly bound to one bone, so the
## whole figure is one skinned mesh (5 surfaces) plus one harness mesh.
## The one exception to rigid binding is the safety tether, which blends from the
## hips to the left thigh so its hooks stay on the thigh in every pose.

const SUIT := 0
const VISOR := 1
const ACCENT := 2
const FABRIC := 3          # soft goods
const RUBBER := 4          # soles, seals, grips on the new parts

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
const C_SOFT := Color(0.76, 0.76, 0.73)
const C_SOFT_DIM := Color(0.60, 0.60, 0.58)
const C_SEAM := Color(0.36, 0.37, 0.39)
const C_RUBBER := Color(0.12, 0.12, 0.13)
const C_GLASS := Color(0.025, 0.035, 0.05)

const PACK_Z := 0.231      # backpack core centre (chest space)

const VIS_AZ := 1.22       # visor half-width, radians
const VIS_MID := 0.04
const VIS_HALF := 0.64

static var _cache: Dictionary = {}

var _data: Array = []
var _rest: Array[Vector3] = []
var _parts: Dictionary = {}   # name -> [[surface, first_vertex, end_vertex], ...], for checks
var _marks: Array[int] = []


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


## Shared by all instances: {"body": ArrayMesh, "harness": ArrayMesh, "skin": Skin, "parts": Dictionary}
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

	_reset(5)
	_torso()
	_chest_unit()
	_backpack()
	_waist()
	_tether()
	_helmet()
	for s in [-1.0, 1.0]:
		_arm(s)
		_leg(s)
	var body := _commit()

	_reset(1)
	_harness()
	var harness := _commit()
	return {"body": body, "harness": harness, "skin": skin, "parts": _parts}


# ---------------------------------------------------------------- parts

func _torso() -> void:
	var c := Bone.CHEST
	# pelvis
	_loft(Bone.HIPS, FABRIC, C_SOFT, [[-0.10, 0.11, 0.085], [-0.05, 0.185, 0.125], [0.07, 0.19, 0.13], [0.14, 0.175, 0.125]], 20, 2.6)
	# soft waist (covers the seated compression)
	_loft(c, FABRIC, C_SOFT, [[-0.02, 0.165, 0.115], [0.06, 0.18, 0.125], [0.14, 0.185, 0.13]], 20, 2.6)
	_hard_torso()
	# neck ring
	_loft(c, SUIT, C_METAL, [[0.425, 0.138, 0.138], [0.437, 0.146, 0.146], [0.456, 0.146, 0.146], [0.466, 0.138, 0.138]], 40, 2.0)
	_loft(c, SUIT, C_DARK, [[0.464, 0.132, 0.132], [0.478, 0.130, 0.130]], 40, 2.0)
	for k in 6:
		var ang := TAU * (k + 0.5) / 6.0
		var out := Vector3(sin(ang), 0, cos(ang))
		_box(c, SUIT, C_JOINT, out * 0.147 + Vector3(0, 0.447, 0), Vector3(0.028, 0.024, 0.012), Basis(Vector3.UP, ang))


## Hard upper torso with real grooves: two horizontal seams (round the waist
## bearing and across the chest) and vertical seams front, side and shoulder.
func _hard_torso() -> void:
	var profile := [[0.12, 0.185, 0.135], [0.17, 0.212, 0.152], [0.37, 0.222, 0.155], [0.43, 0.19, 0.14], [0.46, 0.12, 0.11]]
	# [y, inset]; inset rings are the floor of a horizontal seam
	var levels := [[0.12, 0.0], [0.146, 0.0], [0.149, 0.005], [0.155, 0.005], [0.158, 0.0], [0.17, 0.0],
		[0.388, 0.0], [0.391, 0.005], [0.397, 0.005], [0.400, 0.0], [0.43, 0.0], [0.46, 0.0]]
	var seams: Array[float] = []
	for deg in [0.0, 37.0, 143.0, 180.0, 232.0, 308.0]:  # 270 degrees is the front
		seams.append(deg_to_rad(deg))
	var cols: Array = []   # [angle, inset]
	for k in 32:
		var a := TAU * k / 32.0
		var near := false
		for m in seams:
			if absf(angle_difference(a, m)) < 0.07:
				near = true
		if not near:
			cols.append([a, 0.0])
	for m in seams:
		cols.append_array([[m - 0.017, 0.0], [m - 0.011, 0.005], [m + 0.011, 0.005], [m + 0.017, 0.0]])
	for col in cols:
		col[0] = fposmod(col[0], TAU)
	cols.sort_custom(func(x, y): return x[0] < y[0])
	cols.append([cols[0][0] + TAU, cols[0][1]])
	for i in levels.size() - 1:
		for k in cols.size() - 1:
			var quad: Array[int] = []
			var floor_face: bool = (levels[i][1] > 0.0 and levels[i + 1][1] > 0.0) or (cols[k][1] > 0.0 and cols[k + 1][1] > 0.0)
			var colour := C_SEAM if floor_face else C_SHELL
			for corner in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var lv: Array = levels[corner[0]]
				var cv: Array = cols[corner[1]]
				var ring := _ring_at(profile, lv[0])
				var inset: float = maxf(lv[1], cv[1])
				var p := _super(cv[0], ring.x - inset, ring.y - inset, 4.0)
				var n := Vector3(signf(p.x) * pow(absf(p.x / ring.x), 3.0) / ring.x, 0.0,
					signf(p.z) * pow(absf(p.z / ring.y), 3.0) / ring.y).normalized()
				var lo := _ring_at(profile, maxf(lv[0] - 0.012, 0.12))
				var hi := _ring_at(profile, minf(lv[0] + 0.012, 0.46))
				n.y = (lo.x - hi.x) / 0.024 * 0.8
				quad.append(_vert(Bone.CHEST, SUIT, colour, Vector3(p.x, lv[0], p.z), n))
			_tri(SUIT, quad[0], quad[1], quad[2])
			_tri(SUIT, quad[0], quad[2], quad[3])
	for end in [[0.12, -1.0], [0.46, 1.0]]:
		var ring := _ring_at(profile, end[0])
		var n := Vector3(0, end[1], 0)
		var centre := _vert(Bone.CHEST, SUIT, C_SHELL, Vector3(0, end[0], 0), n)
		var rim: Array[int] = []
		for k in cols.size():
			var p := _super(cols[k][0], ring.x - cols[k][1], ring.y - cols[k][1], 4.0)
			rim.append(_vert(Bone.CHEST, SUIT, C_SHELL, Vector3(p.x, end[0], p.z), n))
		for k in cols.size() - 1:
			_tri(SUIT, centre, rim[k], rim[k + 1])


## Chest control module. Geometry only; labels are plain bars and ticks.
## The housing face sits where the v2 box face was, so ChestPoint still touches it.
func _chest_unit() -> void:
	var c := Bone.CHEST
	var face := -0.2145
	_mark()
	_box(c, SUIT, C_SHELL, Vector3(0, 0.3045, -0.182), Vector3(0.210, 0.139, 0.065))
	_box(c, RUBBER, C_RUBBER, Vector3(0, 0.3045, -0.165), Vector3(0.218, 0.147, 0.012))
	# dark display in a raised bezel (top centre)
	_box(c, SUIT, C_GLASS, Vector3(0, 0.349, face - 0.0015), Vector3(0.070, 0.026, 0.003))
	for y in [0.364, 0.334]:
		_box(c, SUIT, C_JOINT, Vector3(0, y, face - 0.004), Vector3(0.080, 0.005, 0.008))
	for x in [-0.0375, 0.0375]:
		_box(c, SUIT, C_JOINT, Vector3(x, 0.349, face - 0.004), Vector3(0.005, 0.025, 0.008))
	# rotary dials with pointer notch and tick marks
	for d in [[-0.069, 35.0], [0.069, -55.0]]:
		var at := Vector3(d[0], 0.342, face)
		var turn := Basis(Vector3.BACK, deg_to_rad(d[1]))
		_disc(c, SUIT, C_METAL, at + Vector3(0, 0, -0.002), 0.022, 0.005)
		_disc(c, RUBBER, C_RUBBER, at + Vector3(0, 0, -0.010), 0.0165, 0.016)
		_box(c, SUIT, C_SHELL, at + turn * Vector3(0, 0.0095, -0.0188), Vector3(0.004, 0.013, 0.003), turn)
		for t in [-60.0, 0.0, 60.0]:
			var tb := Basis(Vector3.BACK, deg_to_rad(t))
			_box(c, SUIT, C_DARK, at + tb * Vector3(0, 0.0265, -0.001), Vector3(0.0025, 0.006, 0.002), tb)
	# button cluster on a raised pad: three large, four small
	_box(c, SUIT, C_JOINT, Vector3(-0.040, 0.291, face - 0.003), Vector3(0.096, 0.050, 0.006))
	var caps := [Color(0.75, 0.16, 0.12), Color(0.95, 0.72, 0.12), Color(0.16, 0.55, 0.28)]
	for i in 3:
		_disc(c, SUIT, caps[i], Vector3(-0.068 + 0.028 * i, 0.301, face - 0.0105), 0.0095, 0.009)
	for i in 4:
		_disc(c, SUIT, Color(0.15, 0.35, 0.75) if i == 0 else C_DARK, Vector3(-0.073 + 0.022 * i, 0.278, face - 0.0095), 0.0058, 0.007)
	# two guarded toggles
	for i in 2:
		var x := 0.038 + 0.040 * i
		_box(c, SUIT, C_DARK, Vector3(x, 0.290, face - 0.002), Vector3(0.018, 0.030, 0.004))
		_tube(c, SUIT, C_METAL, [Vector3(x, 0.290, face - 0.002), Vector3(x, 0.297 - 0.014 * i, face - 0.017)], 0.0038, 8)
		for g in [-0.013, 0.013]:
			_box(c, SUIT, C_SHELL, Vector3(x + g, 0.290, face - 0.011), Vector3(0.0045, 0.040, 0.022))
	# label bars
	for b in [[-0.040, 0.3215, 0.050], [0.038, 0.3185, 0.022], [0.078, 0.3185, 0.022]]:
		_box(c, SUIT, C_DARK, Vector3(b[0], b[1], face - 0.001), Vector3(b[2], 0.004, 0.002))
	# umbilical port rings on the lower edge
	for x in [-0.050, 0.050]:
		var at := Vector3(x, 0.249, face - 0.007)
		_ring(c, SUIT, C_METAL, at, Vector3.FORWARD, 0.0155, 0.0048, 14, 6)
		_disc(c, RUBBER, C_RUBBER, Vector3(x, 0.249, face - 0.003), 0.0135, 0.008)
	_end_mark("chest_unit")


## PLSS. Nothing reaches behind v2's rearmost plane (chest z = 0.328): the core
## was pulled in by 8 mm and the panels stand on it, so the gaps read as seams.
func _backpack() -> void:
	var c := Bone.CHEST
	_mark()
	_loft(c, SUIT, C_SEAM, [[0.01, 0.152, 0.066], [0.04, 0.182, 0.081], [0.48, 0.182, 0.081], [0.52, 0.152, 0.066]], 24, 6.0, Vector3(0, 0, PACK_Z))
	# rear panels, outer face at z = 0.320
	for x in [-0.099, 0.099]:
		_box(c, SUIT, C_SHELL, Vector3(x, 0.386, 0.314), Vector3(0.110, 0.150, 0.012))
		_box(c, SUIT, C_SHELL, Vector3(x, 0.202, 0.314), Vector3(0.110, 0.200, 0.012))
	_box(c, SUIT, C_JOINT, Vector3(0, 0.07, 0.317), Vector3(0.300, 0.050, 0.018))
	_box(c, ACCENT, Color.WHITE, Vector3(0, 0.30, 0.320), Vector3(0.070, 0.36, 0.016))
	# side panels, outer face at x = +/-0.190; the low left one makes way for the vent
	for s in [-1.0, 1.0]:
		_box(c, SUIT, C_SHELL, Vector3(s * 0.184, 0.392, PACK_Z), Vector3(0.012, 0.150, 0.124))
		if s > 0.0:
			_box(c, SUIT, C_SHELL, Vector3(s * 0.184, 0.180, PACK_Z), Vector3(0.012, 0.250, 0.124))
		else:
			_box(c, SUIT, C_SHELL, Vector3(s * 0.184, 0.233, PACK_Z), Vector3(0.012, 0.144, 0.124))
		_box(c, ACCENT, Color.WHITE, Vector3(s * 0.1925, 0.392, PACK_Z), Vector3(0.009, 0.130, 0.045))
	# top panel
	_box(c, SUIT, C_SHELL, Vector3(0, 0.521, PACK_Z), Vector3(0.270, 0.008, 0.110))
	# vent grille, low on the left face: dark well with thin slots between bars
	_box(c, RUBBER, C_RUBBER, Vector3(-0.183, 0.094, PACK_Z), Vector3(0.006, 0.096, 0.116))
	for k in 6:
		_box(c, SUIT, C_JOINT, Vector3(-0.187, 0.056 + 0.0152 * k, PACK_Z), Vector3(0.008, 0.008, 0.104))
	for z in [-0.056, 0.056]:
		_box(c, SUIT, C_JOINT, Vector3(-0.187, 0.094, PACK_Z + z), Vector3(0.008, 0.092, 0.008))
	# two tank bands round the sides and back (rear face at z = 0.3278)
	for y in [0.150, 0.455]:
		_loft(c, SUIT, C_METAL, [[y - 0.011, 0.1945, 0.0968], [y + 0.011, 0.1945, 0.0968]], 24, 6.0, Vector3(0, 0, PACK_Z), false)
		_box(c, SUIT, C_DARK, Vector3(0.115, y, 0.3245), Vector3(0.026, 0.028, 0.0065))  # band buckle
	# whip antenna from the top left corner, upright and forward of the rear face
	var base := Vector3(-0.150, 0.522, 0.240)
	_tube(c, RUBBER, C_RUBBER, [base, base + Vector3(0, 0.028, 0)], 0.013, 10)
	_tube(c, SUIT, C_DARK, [base + Vector3(0, 0.025, 0), base + Vector3(-0.006, 0.105, -0.004), base + Vector3(-0.016, 0.178, -0.012)], 0.0036, 6)
	_sphere(c, SUIT, C_METAL, base + Vector3(-0.016, 0.180, -0.012), Vector3.ONE * 0.0068, 0.0, TAU, -PI / 2, PI / 2, 8, 5)
	_end_mark("backpack")


## Waist bearing ring with segment lines, and two umbilical ports on the left.
func _waist() -> void:
	var h := Bone.HIPS
	_loft(h, SUIT, C_METAL, [[0.076, 0.194, 0.134], [0.084, 0.202, 0.142], [0.118, 0.202, 0.142], [0.126, 0.194, 0.134]], 28, 2.6, Vector3.ZERO, false)
	for k in 12:
		var a := TAU * (k + 0.5) / 12.0
		var p := _super(a, 0.202, 0.142, 2.6)
		var out := Vector3(signf(p.x) * pow(absf(p.x / 0.202), 1.6) / 0.202, 0, signf(p.z) * pow(absf(p.z / 0.142), 1.6) / 0.142).normalized()
		_box(h, SUIT, C_SEAM, p + Vector3(0, 0.101, 0), Vector3(0.006, 0.036, 0.004), Basis(Vector3.UP, atan2(out.x, out.z)))
	_mark()
	for z in [-0.052, 0.040]:
		var at := Vector3(-0.190, 0.045, z)
		_tube(h, SUIT, C_METAL, [at, at + Vector3(-0.022, 0, 0)], 0.026, 14)
		_ring(h, RUBBER, C_RUBBER, at + Vector3(-0.026, 0, 0), Vector3.LEFT, 0.016, 0.005, 14, 6)
		_tube(h, SUIT, C_DARK, [at + Vector3(-0.022, 0, 0), at + Vector3(-0.027, 0, 0)], 0.009, 10)
	_end_mark("waist_ports")


## Safety tether: hangs outside the left hip and ends in two hooks on the thigh.
## Points are relative to the hips; weights go from hips (0) to left thigh (1).
func _tether() -> void:
	var ctrl := [Vector3(-0.196, 0.086, 0.044), Vector3(-0.232, 0.062, 0.056), Vector3(-0.240, -0.004, 0.064),
		Vector3(-0.240, -0.082, 0.060), Vector3(-0.232, -0.130, 0.030), Vector3(-0.228, -0.148, 0.000)]
	var path: Array = []
	var along: Array[float] = []
	var steps := 5
	for i in ctrl.size() - 1:
		for j in steps:
			var t := float(j) / steps
			var p0: Vector3 = ctrl[maxi(i - 1, 0)]
			var p1: Vector3 = ctrl[i]
			var p2: Vector3 = ctrl[i + 1]
			var p3: Vector3 = ctrl[mini(i + 2, ctrl.size() - 1)]
			path.append(p1.cubic_interpolate(p2, p0, p3, t))
			along.append((i + t) / (ctrl.size() - 1))
	path.append(ctrl[-1])
	along.append(1.0)
	_mark()
	var start := _counts()
	_tube(Bone.HIPS, RUBBER, Color(0.20, 0.21, 0.23), path, 0.0065, 7)
	_blend(start, path, along)
	# two hook clips lying flat against the outside of the thigh
	var clip_start := _counts()
	var end: Vector3 = path[-1]
	for k in 2:
		var top := end + Vector3(0.002, 0, 0) + Vector3(0, -0.006, -0.018 + 0.036 * k)
		var hook: Array = []
		for q in [Vector2(0, 0), Vector2(-0.011, -0.010), Vector2(-0.012, -0.036), Vector2(-0.003, -0.049),
				Vector2(0.009, -0.045), Vector2(0.012, -0.030)]:  # (z, y): an open J
			hook.append(top + Vector3(0, q.y, q.x * (1.0 if k == 0 else -1.0)))
		_tube(Bone.HIPS, SUIT, C_METAL, hook, 0.0045, 6)
		_tube(Bone.HIPS, RUBBER, C_RUBBER, [end, top], 0.0055, 6)
	_blend(clip_start, [end], [1.0])
	_end_mark("tether")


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
	var upper := [[-UPARM, 0.066, 0.066], [-0.22, 0.072, 0.072], [-0.10, 0.076, 0.076], [-0.02, 0.072, 0.072]]
	var lower := [[-FOREARM + 0.02, 0.052, 0.052], [-0.15, 0.064, 0.064], [-0.02, 0.066, 0.066]]
	_sphere(up, FABRIC, C_SOFT_DIM, Vector3.ZERO, Vector3.ONE * 0.076, 0.0, TAU, -PI / 2, PI / 2, 16, 8)
	_loft(up, FABRIC, C_SOFT, upper, 18, 2.0)
	_bellows(up, upper, -0.090, -0.012, 3, 0.0065, 2.0)               # shoulder
	_bellows(up, upper, -UPARM + 0.004, -0.228, 3, 0.0065, 2.0)       # elbow, upper half
	_loft(up, ACCENT, Color.WHITE, [[-0.19, 0.078, 0.078], [-0.12, 0.080, 0.080]], 18, 2.0, Vector3.ZERO, false)
	_sphere(fo, FABRIC, C_SOFT_DIM, Vector3.ZERO, Vector3.ONE * 0.069, 0.0, TAU, -PI / 2, PI / 2, 12, 8)
	_loft(fo, FABRIC, C_SOFT, lower, 18, 2.0)
	_bellows(fo, lower, -0.082, -0.010, 3, 0.0065, 2.0)               # elbow, lower half
	_loft(fo, SUIT, C_METAL, [[-FOREARM - 0.005, 0.056, 0.056], [-FOREARM + 0.03, 0.056, 0.056]], 18, 2.0)
	# fabric panel split down the outside and front of the arm
	var outer := 0.0 if s > 0 else PI
	for a in [outer, PI * 1.5]:
		_split(up, upper, -0.220, -0.192, a, 2.0)
		_split(up, upper, -0.118, -0.092, a, 2.0)
		_split(fo, lower, -FOREARM + 0.032, -0.084, a, 2.0)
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
	var upper := [[-THIGH, 0.080, 0.082], [-0.30, 0.090, 0.092], [-0.08, 0.102, 0.104], [0.0, 0.098, 0.098]]
	var lower := [[-SHIN + 0.05, 0.068, 0.072], [-0.26, 0.077, 0.082], [-0.10, 0.080, 0.083], [-0.01, 0.079, 0.081]]
	_sphere(th, FABRIC, C_SOFT, Vector3.ZERO, Vector3.ONE * 0.098, 0.0, TAU, -PI / 2, PI / 2, 14, 8)
	_loft(th, FABRIC, C_SOFT, upper, 20, 2.2)
	_bellows(th, upper, -0.100, -0.012, 3, 0.0065, 2.2)               # hip
	_bellows(th, upper, -THIGH + 0.008, -0.360, 3, 0.0085, 2.2)       # knee, upper half
	for y in [-0.33, -0.25]:
		var r: float = 0.093 if y < -0.3 else 0.097
		_loft(th, ACCENT, Color.WHITE, [[y, r, r + 0.003], [y + 0.04, r + 0.001, r + 0.004]], 20, 2.2, Vector3.ZERO, false)
	_sphere(sh, FABRIC, C_SOFT_DIM, Vector3.ZERO, Vector3.ONE * 0.083, 0.0, TAU, -PI / 2, PI / 2, 12, 8)
	_loft(sh, FABRIC, C_SOFT, lower, 20, 2.2)
	_bellows(sh, lower, -0.096, -0.010, 3, 0.0085, 2.2)               # knee, lower half
	_loft(sh, SUIT, C_METAL, [[-SHIN + 0.035, 0.0775, 0.0815], [-SHIN + 0.07, 0.0775, 0.0815]], 20, 2.2)
	# hard shin panel with a raised centre rib
	_front_plate(sh, lower, -0.335, -0.115, 0.82, 2.2)
	_box(sh, SUIT, C_JOINT, Vector3(0, -0.225, -0.0905), Vector3(0.022, 0.160, 0.008), Basis(Vector3.RIGHT, deg_to_rad(1.2)))
	# fabric panel split down the outside and back of the leg
	var outer := 0.0 if s > 0 else PI
	for a in [outer, PI * 0.5]:
		_split(th, upper, -0.248, -0.104, a, 2.2)
		_split(th, upper, -0.362, -0.332, a, 2.2)
		_split(sh, lower, -SHIN + 0.072, -0.100, a, 2.2)
	_boot(bt)


## Boot: origin at the ankle, lug bottoms at -ANKLE (v2's sole height).
func _boot(bt: int) -> void:
	var z0 := -0.045
	_loft(bt, FABRIC, C_SOFT, [[-0.03, 0.072, 0.082], [0.06, 0.071, 0.076]], 18, 2.4)
	_loft(bt, SUIT, C_SHELL, [[-ANKLE + 0.03, 0.078, 0.140], [-0.03, 0.076, 0.132], [0.005, 0.070, 0.095]], 20, 3.5, Vector3(0, 0, z0))
	# midsole, then a row of block lugs slightly proud of it at the sides
	_loft(bt, RUBBER, Color(0.20, 0.20, 0.21), [[-ANKLE + 0.014, 0.079, 0.144], [-ANKLE + 0.034, 0.081, 0.146]], 20, 3.5, Vector3(0, 0, z0))
	for k in 6:
		var dz := -0.120 + 0.048 * k
		var half := 0.084 * pow(1.0 - pow(absf(dz) / 0.150, 3.5), 1.0 / 3.5)
		_box(bt, RUBBER, C_RUBBER, Vector3(0, -ANKLE + 0.0075, z0 + dz), Vector3(half * 2.0, 0.015, 0.030))
	# toe cap: a curved plate standing just proud of the boot shell
	_front_plate(bt, [[-ANKLE + 0.03, 0.078, 0.140], [-0.03, 0.076, 0.132], [0.005, 0.070, 0.095]],
		-ANKLE + 0.033, -0.022, 1.15, 3.5, RUBBER, Color(0.24, 0.25, 0.27), Vector3(0, 0, z0 + 0.003))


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

func _super(a: float, w: float, d: float, power: float) -> Vector3:
	var e := 2.0 / power
	return Vector3(w * signf(cos(a)) * pow(absf(cos(a)), e), 0.0, d * signf(sin(a)) * pow(absf(sin(a)), e))


## Half width and half depth of a loft profile at height y.
func _ring_at(profile: Array, y: float) -> Vector2:
	for i in profile.size() - 1:
		if y <= profile[i + 1][0] or i == profile.size() - 2:
			var t := clampf((y - profile[i][0]) / (profile[i + 1][0] - profile[i][0]), 0.0, 1.0)
			return Vector2(lerpf(profile[i][1], profile[i + 1][1], t), lerpf(profile[i][2], profile[i + 1][2], t))
	return Vector2.ZERO


## Accordion rings between y0 and y1 over a limb profile. Each slope is its own
## loft so the folds stay crisp; the valleys are shaded darker.
func _bellows(bone: int, profile: Array, y0: float, y1: float, folds: int, height: float, power: float) -> void:
	var step := (y1 - y0) / (folds * 2)
	for i in folds * 2:
		var pair: Array = []
		for j in [i, i + 1]:
			var y: float = y0 + step * j
			var r := _ring_at(profile, y) + Vector2.ONE * (0.0012 + (height if j % 2 == 1 else 0.0))
			pair.append([y, r.x, r.y])
		_loft(bone, FABRIC, C_SOFT if i % 2 == 0 else C_SOFT_DIM, pair, 14, power, Vector3.ZERO, false)


## Narrow inlaid strip following a limb profile at angle a.
func _split(bone: int, profile: Array, y0: float, y1: float, a: float, power: float) -> void:
	var ids: Array = []
	for j in 4:
		var y := lerpf(y0, y1, j / 3.0)
		var r := _ring_at(profile, y) + Vector2.ONE * 0.0016
		var row: Array[int] = []
		for side in [-1.0, 1.0]:
			var p := _super(a + side * 0.045, r.x, r.y, power)
			row.append(_vert(bone, FABRIC, C_SEAM, Vector3(p.x, y, p.z), p))
		ids.append(row)
	_grid(FABRIC, ids)


## Curved hard plate on the front (-Z) of a limb, with closed edges.
func _front_plate(bone: int, profile: Array, y0: float, y1: float, half: float, power: float,
		surf := SUIT, colour := C_SHELL, off := Vector3.ZERO) -> void:
	var cols: Array = [[-half, 0.0]]
	for k in 9:
		cols.append([lerpf(-half, half, k / 8.0), 0.008])
	cols.append([half, 0.0])
	var ids: Array = []
	for row_def in [[y0, 0.0], [y0, 0.008], [(y0 + y1) * 0.5, 0.008], [y1, 0.008], [y1, 0.0]]:
		var row: Array[int] = []
		for col in cols:
			var lift: float = minf(row_def[1], col[1]) + 0.001
			var r := _ring_at(profile, row_def[0]) + Vector2.ONE * lift
			var p := _super(PI * 1.5 + col[0], r.x, r.y, power)
			row.append(_vert(bone, surf, colour, off + Vector3(p.x, row_def[0], p.z), p))
		ids.append(row)
	_grid(surf, ids)


## Torus around an axis.
func _ring(bone: int, surf: int, col: Color, centre: Vector3, axis: Vector3, radius: float, tube: float, segs: int, sides: int) -> void:
	var u := axis.cross(Vector3.UP).normalized()
	var v := axis.cross(u).normalized()
	var pts: Array = []
	for k in segs:
		var a := TAU * k / segs
		pts.append(centre + (u * cos(a) + v * sin(a)) * radius)
	_tube(bone, surf, col, pts, tube, sides, true)


func _counts() -> Array[int]:
	var out: Array[int] = []
	for d in _data:
		out.append(d.v.size())
	return out


func _mark() -> void:
	_marks = _counts()


func _end_mark(part: String) -> void:
	var ranges: Array = []
	for surf in _data.size():
		if _data[surf].v.size() > _marks[surf]:
			ranges.append([surf, _marks[surf], _data[surf].v.size()])
	_parts[part] = ranges


## Re-weights vertices added since `start` from hips to left thigh, by the
## position along `path` of the nearest path point.
func _blend(start: Array[int], path: Array, along: Array) -> void:
	for surf in _data.size():
		var d: Dictionary = _data[surf]
		for i in range(start[surf], d.v.size()):
			var p: Vector3 = d.v[i] - _rest[Bone.HIPS]
			var best := 0
			for k in path.size():
				if p.distance_squared_to(path[k]) < p.distance_squared_to(path[best]):
					best = k
			var w := smoothstep(0.0, 1.0, along[best])
			d.b[i * 4] = Bone.HIPS
			d.b[i * 4 + 1] = Bone.THIGH_L
			d.w[i * 4] = 1.0 - w
			d.w[i * 4 + 1] = w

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
