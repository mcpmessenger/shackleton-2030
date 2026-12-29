class_name ReactorYard
extends Node3D
## Lunar fission reactor yard. All geometry is generated here; no assets.
## Units are metres, origin at yard centre, ground is y = 0, front is +Z.

const WHITE := Color(0.86, 0.87, 0.88)
const GREY := Color(0.55, 0.57, 0.60)
const DARK_GREY := Color(0.24, 0.25, 0.28)
const RADIATOR := Color(0.88, 0.89, 0.91)
const RADIATOR_ALT := Color(0.72, 0.74, 0.78)
const GOLD := Color(0.86, 0.60, 0.16)
const ORANGE := Color(0.95, 0.42, 0.06)
const CABLE := Color(0.90, 0.91, 0.92)
const INK := Color(0.07, 0.07, 0.08)
const GREEN := Color(0.15, 0.95, 0.35)
const AMBER := Color(1.0, 0.62, 0.05)
const LAMP_OFF := Color(0.35, 0.36, 0.38)
const LAMP_ON := Color(0.86, 0.92, 1.0)

const READOUT_MAX_KW := 999.9
const CABLE_RADIUS := 0.07
const FENCE_HALF := 9.9
const JUNCTION_POS := Vector3(5.5, 0.0, 8.6)

# Stroke font on a 4 x 6 grid: each group of four numbers is one segment x1 y1 x2 y2.
const GLYPHS := {
	"0": [0,0,4,0, 4,0,4,6, 4,6,0,6, 0,6,0,0],
	"1": [2,0,2,6, 2,6,0.8,4.8, 0.8,0,3.2,0],
	"2": [0,6,4,6, 4,6,4,3, 4,3,0,3, 0,3,0,0, 0,0,4,0],
	"3": [0,6,4,6, 4,6,4,0, 4,0,0,0, 0.8,3,4,3],
	"4": [0,6,0,2.5, 0,2.5,4,2.5, 3,6,3,0],
	"5": [4,6,0,6, 0,6,0,3, 0,3,4,3, 4,3,4,0, 4,0,0,0],
	"6": [4,6,0,6, 0,6,0,0, 0,0,4,0, 4,0,4,3, 4,3,0,3],
	"7": [0,6,4,6, 4,6,1.5,0],
	"8": [0,0,4,0, 4,0,4,6, 4,6,0,6, 0,6,0,0, 0,3,4,3],
	"9": [4,3,0,3, 0,3,0,6, 0,6,4,6, 4,6,4,0, 4,0,0,0],
	"A": [0,0,2,6, 2,6,4,0, 0.8,2.2,3.2,2.2],
	"C": [4,6,0,6, 0,6,0,0, 0,0,4,0],
	"E": [4,6,0,6, 0,6,0,0, 0,0,4,0, 0,3,3,3],
	"K": [0,0,0,6, 0,2.6,4,6, 1.4,3.7,4,0],
	"L": [0,6,0,0, 0,0,4,0],
	"N": [0,0,0,6, 0,6,4,0, 4,0,4,6],
	"O": [0,0,4,0, 4,0,4,6, 4,6,0,6, 0,6,0,0],
	"P": [0,0,0,6, 0,6,4,6, 4,6,4,3, 4,3,0,3],
	"R": [0,0,0,6, 0,6,4,6, 4,6,4,3, 4,3,0,3, 1.6,3,4,0],
	"T": [0,6,4,6, 2,6,2,0],
	"U": [0,6,0,0, 0,0,4,0, 4,0,4,6],
	"W": [0,6,1,0, 1,0,2,4, 2,4,3,0, 3,0,4,6],
	"-": [0.5,3,3.5,3],
	".": [1.7,0.2,2.3,0.2],
}

var _built := false
var _power_kw := 0.0
var _night := false
var _materials := {}
var _readout: MeshInstance3D
var _readout_text := ""
var _status_material: StandardMaterial3D
var _lamp_materials: Array[StandardMaterial3D] = []
var _lights: Array[Light3D] = []


func _ready() -> void:
	_ensure_built()


## Sets the readout on the junction box. Values <= 0, NaN or infinite mean offline.
## The readout shows at most 999.9.
func set_power_output_kw(value: float) -> void:
	_power_kw = value if is_finite(value) and value > 0.0 else 0.0
	_ensure_built()
	_apply_power()


func set_night_mode(on: bool) -> void:
	_night = on
	_ensure_built()
	_apply_night()


## True while the last power value set is above zero.
func is_online() -> bool:
	return _power_kw > 0.0


# ---------------------------------------------------------------- state

func _apply_power() -> void:
	var color := GREEN if is_online() else AMBER
	_status_material.albedo_color = color
	_status_material.emission = color
	var text := "%.1f KW" % minf(_power_kw, READOUT_MAX_KW)
	if text == _readout_text:
		return
	_readout_text = text
	var b := {}
	_text(b, GREEN, text, Vector3.ZERO, 0.13, 0.018)
	_readout.mesh = _commit(b, true)


func _apply_night() -> void:
	for light in _lights:
		light.visible = _night
	for m in _lamp_materials:
		m.albedo_color = LAMP_ON if _night else LAMP_OFF
		m.emission_enabled = _night


# ---------------------------------------------------------------- build

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var main := _group(self, "MainReactor", Vector3(-2.0, 0.0, -1.5))
	_build_base(main)
	_build_base_lights(main)
	_build_core(main)
	_build_converter(main)
	_build_tower(main, "RadiatorTowerWest", -2.35)
	_build_tower(main, "RadiatorTowerEast", 2.35)
	_build_secondary()
	_build_cables()
	_build_junction()
	_build_fence()
	_build_placard()
	_build_work_light("WorkLightWest", Vector3(-8.2, 0.0, 6.0))
	_build_work_light("WorkLightEast", Vector3(8.2, 0.0, -6.0))
	_apply_power()
	_apply_night()


func _build_base(parent: Node3D) -> void:
	var b := {}
	_box(b, GREY, Vector3(0, 0.25, 0), Vector3(6.0, 0.2, 4.2), false)
	for x in [-2.7, 2.7]:
		for z in [-1.8, 1.8]:
			_box(b, DARK_GREY, Vector3(x, 0.075, z), Vector3(0.7, 0.15, 0.7))
	for side in [-1.0, 1.0]:
		var face := Vector3(0, 0, side)
		for start in [-2.95, 2.15]:
			for i in 4:
				var p := Vector3(start + i * 0.2, 0.17, side * 2.103)
				var color := ORANGE if i % 2 == 0 else INK
				var w := Vector3(0.2, 0, 0)
				var lean := Vector3(0.1, 0.16, 0)
				_tri(b, color, p, p + w, p + w + lean, face)
				_tri(b, color, p, p + w + lean, p + lean, face)
	_part(parent, "BasePlatform", b)


## Low lamps on the platform edge that pool light on the ground at night.
func _build_base_lights(parent: Node3D) -> void:
	var root := _group(parent, "BaseLights", Vector3.ZERO)
	var lens := {}
	var m: StandardMaterial3D = _material(LAMP_OFF, false).duplicate()
	m.emission = LAMP_ON
	m.emission_energy_multiplier = 2.0
	_lamp_materials.append(m)
	for side in [1.0, -1.0]:
		var x: float = -1.5 * side
		_quad(lens, LAMP_OFF, Vector3(x, 0.25, side * 2.106), Vector3(0.6, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0, side))
		var light := OmniLight3D.new()
		light.name = "GlowFront" if side > 0.0 else "GlowBack"
		light.position = Vector3(x, 0.45, side * 2.6)
		light.light_color = LAMP_ON
		light.light_energy = 1.6
		light.omni_range = 4.0
		light.shadow_enabled = false
		root.add_child(light)
		_lights.append(light)
	_part(root, "Lenses", lens).material_override = m


func _build_core(parent: Node3D) -> void:
	var b := {}
	_prism(b, WHITE, Vector3(0, 0.35, 0), Vector3(0, 1.75, 0), 1.3, 1.3, 12)
	_prism(b, GOLD, Vector3(0, 0.5, 0), Vector3(0, 1.0, 0), 1.33, 1.33, 12, false)
	_prism(b, DARK_GREY, Vector3(0, 1.38, 0), Vector3(0, 1.55, 0), 1.37, 1.37, 12, false)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var turn := Basis(Vector3.UP, -a)
		_box(b, GREY, turn * Vector3(1.36, 1.05, 0), Vector3(0.09, 1.4, 0.14), false, turn)
	# Radiation shield cap, the Kilopower-style truncated cone.
	_prism(b, GREY, Vector3(0, 1.75, 0), Vector3(0, 2.25, 0), 1.2, 0.75, 12)
	_part(parent, "CoreHousing", b)


## Kilopower-style stack: convertor canisters round a central column, long heat pipes.
func _build_converter(parent: Node3D) -> void:
	var b := {}
	_prism(b, DARK_GREY, Vector3(0, 2.25, 0), Vector3(0, 2.37, 0), 0.78, 0.78, 12)
	_prism(b, GREY, Vector3(0, 2.37, 0), Vector3(0, 4.45, 0), 0.13, 0.13, 8, false)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var at := Vector3(cos(a), 0.0, sin(a)) * 0.45
		_prism(b, WHITE, at + Vector3(0, 2.37, 0), at + Vector3(0, 3.45, 0), 0.19, 0.19, 8)
		for y in [2.55, 3.15]:
			_prism(b, GREY, at + Vector3(0, y, 0), at + Vector3(0, y + 0.13, 0), 0.23, 0.23, 8, true, true)
	for i in 8:
		var a := TAU * i / 8.0
		var at := Vector3(cos(a), 0.0, sin(a)) * 0.7
		_prism(b, GREY, at + Vector3(0, 2.37, 0), at + Vector3(0, 4.45, 0), 0.028, 0.028, 3, false)
	_prism(b, WHITE, Vector3(0, 4.45, 0), Vector3(0, 4.55, 0), 0.8, 0.8, 12, true, true)
	_part(parent, "ConverterStack", b)


func _build_tower(parent: Node3D, part_name: String, x: float) -> void:
	var b := {}
	var width := 1.8
	var bottom := 1.0
	var top := 6.6
	var mid := (bottom + top) * 0.5
	_folded_panel(b, Vector3(x, mid, 0), Vector2(width, top - bottom), 10)
	# White side rails, header and footer, two legs and a coolant pipe.
	for dx in [-0.94, 0.94]:
		_box(b, WHITE, Vector3(x + dx, mid, 0), Vector3(0.08, top - bottom, 0.16), false)
	for y in [bottom - 0.05, top + 0.05]:
		_box(b, WHITE, Vector3(x, y, 0), Vector3(width + 0.16, 0.1, 0.18))
	for dx in [-0.7, 0.7]:
		_box(b, GREY, Vector3(x + dx, 0.625, 0), Vector3(0.14, 0.55, 0.14), false)
	for side in [-1.0, 1.0]:
		_prism(b, GREY, Vector3(x - 0.7 * side, 0.35, 0.09), Vector3(x + 0.7 * side, 0.9, 0.09), 0.035, 0.035, 3, false)
	_prism(b, GREY, Vector3(x * 0.45, 1.2, 0), Vector3(x - signf(x) * 0.9, 1.2, 0), 0.1, 0.1, 6, false)
	_part(parent, part_name, b)


func _build_secondary() -> void:
	var b := {}
	var o := Vector3(5.6, 0.0, -4.0)
	for dx in [-0.75, 0.75]:
		for dz in [-0.45, 0.45]:
			_box(b, GREY, o + Vector3(dx, 0.3, dz), Vector3(0.08, 0.6, 0.08), false)
	_box(b, GOLD, o + Vector3(0, 0.85, 0), Vector3(1.4, 0.7, 0.9))
	_box(b, DARK_GREY, o + Vector3(0, 1.23, 0), Vector3(1.46, 0.07, 0.96))
	_box(b, WHITE, o + Vector3(0, 0.83, 0.55), Vector3(1.3, 0.55, 0.05), true, Basis(Vector3.RIGHT, -0.3))
	var centre := o + Vector3(0, 2.75, -0.15)
	_folded_panel(b, centre, Vector2(1.2, 2.9), 4)
	_box(b, WHITE, centre + Vector3(0, 1.49, 0), Vector3(1.3, 0.08, 0.14))
	for dx in [-0.63, 0.63]:
		_box(b, WHITE, centre + Vector3(dx, 0, 0), Vector3(0.06, 2.9, 0.12), false)
	_part(self, "SecondaryRadiator", b)


## Accordion-folded radiator: segments lean alternately so each catches light
## differently, with paired hinge tabs on every fold.
func _folded_panel(batch: Dictionary, centre: Vector3, size: Vector2, segments: int) -> void:
	var half := size.x * 0.5
	var step := size.y / segments
	for side in [-1.0, 1.0]:
		var face := Vector3(0, 0, side)
		for i in segments:
			var z0 := 0.035 if i % 2 == 0 else -0.035
			var p := centre + Vector3(0, -size.y * 0.5 + step * i, z0 + side * 0.012)
			var q := centre + Vector3(0, -size.y * 0.5 + step * (i + 1), -z0 + side * 0.012)
			var color := RADIATOR if i % 2 == 0 else RADIATOR_ALT
			var w := Vector3(half, 0, 0)
			_tri(batch, color, p - w, p + w, q + w, face)
			_tri(batch, color, p - w, q + w, q - w, face)
			if i > 0:
				for dx in [-0.25, 0.25]:
					_quad(batch, GREY, p + Vector3(dx * size.x, 0, side * 0.006), Vector3(0.11, 0, 0), Vector3(0, 0.08, 0), face)


func _build_cables() -> void:
	var b := {}
	var j := JUNCTION_POS
	# Each run: supports in order. Ends sit on equipment, the others on low stands.
	var runs := [
		[Vector3(-1.0, 0.3, 0.6), Vector3(0.2, 0.3, 3.2), Vector3(1.8, 0.3, 5.6), Vector3(3.4, 0.3, 7.7), j + Vector3(-0.6, 0.45, 0.0)],
		[Vector3(0.0, 0.3, 0.6), Vector3(1.5, 0.3, 2.8), Vector3(3.2, 0.3, 5.0), Vector3(4.6, 0.3, 6.9), j + Vector3(-0.25, 0.45, -0.3)],
		[Vector3(5.6, 0.65, -3.56), Vector3(6.4, 0.3, 0.2), Vector3(6.6, 0.3, 3.8), Vector3(6.0, 0.3, 6.6), j + Vector3(0.25, 0.45, -0.3)],
	]
	for run in runs:
		var points: Array[Vector3] = [run[0]]
		for s in run.size() - 1:
			var span := _catenary(run[s], run[s + 1], 0.22, 6)
			for i in range(1, span.size()):
				points.append(span[i])
		_tube(b, CABLE, points, CABLE_RADIUS)
		for end: int in [0, points.size() - 1]:
			var next := 1 if end == 0 else end - 1
			var along := (points[next] - points[end]).normalized()
			_prism(b, DARK_GREY, points[end] - along * 0.04, points[end] + along * 0.2, 0.12, 0.12, 6, false)
		for s in range(1, run.size() - 1):
			var p: Vector3 = run[s]
			var h := p.y - CABLE_RADIUS * 0.7
			_box(b, DARK_GREY, Vector3(p.x, h * 0.5, p.z), Vector3(0.22, h, 0.22), false)
	_part(self, "CableRuns", b)


func _build_junction() -> void:
	var junction := _group(self, "JunctionBox", JUNCTION_POS)
	var b := {}
	_box(b, GREY, Vector3(0, 0.375, 0), Vector3(1.2, 0.75, 0.6), false)
	_box(b, WHITE, Vector3(0, 1.3, 0), Vector3(1.2, 1.1, 0.6))
	_box(b, ORANGE, Vector3(0, 1.88, 0), Vector3(1.26, 0.07, 0.66))
	_quad(b, INK, Vector3(0, 1.55, 0.305), Vector3(1.04, 0, 0), Vector3(0, 0.34, 0), Vector3.BACK)
	for i in 3:
		_quad(b, DARK_GREY, Vector3(0, 0.98 + i * 0.09, 0.305), Vector3(0.7, 0, 0), Vector3(0, 0.035, 0), Vector3.BACK)
	_part(junction, "Cabinet", b)

	_readout = MeshInstance3D.new()
	_readout.name = "Readout"
	_readout.position = Vector3(0, 1.55, 0.312)
	junction.add_child(_readout)

	var lamp := {}
	_prism(lamp, AMBER, Vector3(0, 1.915, 0), Vector3(0, 2.1, 0), 0.11, 0.07, 8)
	var status := _part(junction, "StatusLight", lamp)
	_status_material = _material(AMBER, true).duplicate()
	status.material_override = _status_material


func _build_fence() -> void:
	var b := {}
	var h := FENCE_HALF
	var bays := 6
	for i in bays:
		var t := -h + 2.0 * h * i / bays
		for p in [Vector3(t, 0, -h), Vector3(h, 0, t), Vector3(-t, 0, h), Vector3(-h, 0, -t)]:
			_box(b, WHITE, p + Vector3(0, 0.625, 0), Vector3(0.1, 1.25, 0.1), false)
	for side in [-1.0, 1.0]:
		_box(b, GREY, Vector3(0, 1.28, side * h), Vector3(2.0 * h + 0.08, 0.07, 0.07))
		_box(b, GREY, Vector3(side * h, 1.28, 0), Vector3(0.07, 0.07, 2.0 * h - 0.08))
		_box(b, GREY, Vector3(0, 0.45, side * h), Vector3(2.0 * h + 0.05, 0.05, 0.05))
		_box(b, GREY, Vector3(side * h, 0.45, 0), Vector3(0.05, 0.05, 2.0 * h - 0.05))
		for z in [-h, h]:
			_box(b, ORANGE, Vector3(side * h, 1.36, z), Vector3(0.14, 0.12, 0.14), false)
	_part(self, "Fence", b)


func _build_placard() -> void:
	var placard := _group(self, "Placard", Vector3(-1.65, 0.82, FENCE_HALF + 0.07))
	var b := {}
	_box(b, ORANGE, Vector3.ZERO, Vector3(3.2, 0.84, 0.04))
	_quad(b, WHITE, Vector3(0, 0, 0.022), Vector3(3.06, 0, 0), Vector3(0, 0.7, 0), Vector3.BACK)
	_text(b, INK, "LUNAR REACTOR-1", Vector3(0.24, 0.14, 0.026), 0.17, 0.028)
	_text(b, INK, "KEEP OUT", Vector3(0.24, -0.17, 0.026), 0.23, 0.04)
	_trefoil(b, INK, Vector3(-1.25, 0.0, 0.026), 0.24)
	_part(placard, "PlacardMesh", b)


func _build_work_light(part_name: String, at: Vector3) -> void:
	var root := _group(self, part_name, at)
	var head := Vector3(0, 4.1, 0)
	var target := Vector3(-2.0, 1.5, -1.5) - at
	var aim := Basis.looking_at(target - head, Vector3.UP)

	var b := {}
	_box(b, DARK_GREY, Vector3(0, 0.05, 0), Vector3(0.6, 0.1, 0.6), false)
	_prism(b, GREY, Vector3(0, 0.1, 0), head, 0.07, 0.05, 6, false)
	_box(b, WHITE, head, Vector3(0.6, 0.35, 0.22), true, aim)
	for i in 3:
		var a := TAU * i / 3.0
		_prism(b, GREY, Vector3(cos(a) * 0.6, 0.03, sin(a) * 0.6), Vector3(0, 1.4, 0), 0.04, 0.04, 3, false)
	_part(root, "Pole", b)

	var lens := {}
	_quad(lens, LAMP_OFF, head + aim * Vector3(0, 0, -0.115), aim.x * 0.5, aim.y * 0.26, -aim.z)
	var lamp := _part(root, "Lamp", lens)
	var m: StandardMaterial3D = _material(LAMP_OFF, false).duplicate()
	m.emission = LAMP_ON
	m.emission_energy_multiplier = 2.0
	lamp.material_override = m
	_lamp_materials.append(m)

	var spot := SpotLight3D.new()
	spot.name = "Spot"
	spot.transform = Transform3D(aim, head + aim * Vector3(0, 0, -0.2))
	spot.light_color = LAMP_ON
	spot.light_energy = 6.0
	spot.spot_range = 18.0
	spot.spot_angle = 42.0
	spot.shadow_enabled = false
	root.add_child(spot)
	_lights.append(spot)


# ---------------------------------------------------------------- geometry
# A "batch" is {Color: PackedVector3Array of triangle corners}. One surface per colour.

func _group(parent: Node3D, node_name: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = at
	parent.add_child(n)
	return n


func _part(parent: Node3D, node_name: String, batch: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = _commit(batch, false)
	parent.add_child(mi)
	return mi


func _commit(batch: Dictionary, emissive: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for color: Color in batch:
		var verts: PackedVector3Array = batch[color]
		var normals := PackedVector3Array()
		normals.resize(verts.size())
		for i in range(0, verts.size(), 3):
			# Godot front faces are clockwise, so the outward normal is (c-a) x (b-a).
			var n := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
			for k in 3:
				normals[i + k] = n
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(color, emissive))
	return mesh


func _material(color: Color, emissive: bool) -> StandardMaterial3D:
	var key := [color, emissive]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic_specular = 0.1
		if color == RADIATOR or color == RADIATOR_ALT:
			m.roughness = 0.35
			m.metallic_specular = 0.5
		elif color == GOLD:
			m.roughness = 0.4
			m.metallic = 0.55
			m.metallic_specular = 0.6
		if emissive:
			m.emission_enabled = true
			m.emission = color
		_materials[key] = m
	return _materials[key]


## Adds a triangle, winding it so its front faces the `out` direction.
func _tri(batch: Dictionary, color: Color, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	if (b - a).cross(c - a).dot(out) > 0.0:
		var t := b
		b = c
		c = t
	var verts: PackedVector3Array = batch.get(color, PackedVector3Array())
	verts.push_back(a)
	verts.push_back(b)
	verts.push_back(c)
	batch[color] = verts


func _quad(batch: Dictionary, color: Color, centre: Vector3, u: Vector3, v: Vector3, out: Vector3) -> void:
	var a := centre - u * 0.5 - v * 0.5
	var b := centre + u * 0.5 - v * 0.5
	var c := centre + u * 0.5 + v * 0.5
	var d := centre - u * 0.5 + v * 0.5
	_tri(batch, color, a, b, c, out)
	_tri(batch, color, a, c, d, out)


## Box. With bottom = false the -Y face is left out (never seen).
func _box(batch: Dictionary, color: Color, centre: Vector3, size: Vector3, bottom := true, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x
	var y := basis.y * size.y
	var z := basis.z * size.z
	_quad(batch, color, centre + x * 0.5, y, z, basis.x)
	_quad(batch, color, centre - x * 0.5, y, z, -basis.x)
	_quad(batch, color, centre + z * 0.5, x, y, basis.z)
	_quad(batch, color, centre - z * 0.5, x, y, -basis.z)
	_quad(batch, color, centre + y * 0.5, x, z, basis.y)
	if bottom:
		_quad(batch, color, centre - y * 0.5, x, z, -basis.y)


## N-sided prism or truncated cone from p0 to p1. cap closes the p1 end, cap_start the p0 end.
func _prism(batch: Dictionary, color: Color, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int, cap := true, cap_start := false) -> void:
	var axis := (p1 - p0).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var v := axis.cross(u)
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in sides:
		var a := TAU * i / sides
		var d := u * cos(a) + v * sin(a)
		ring0.append(p0 + d * r0)
		ring1.append(p1 + d * r1)
	for i in sides:
		var j := (i + 1) % sides
		var out := (ring0[i] + ring0[j]) * 0.5 - p0
		_tri(batch, color, ring0[i], ring0[j], ring1[j], out)
		_tri(batch, color, ring0[i], ring1[j], ring1[i], out)
	for i in range(1, sides - 1):
		if cap:
			_tri(batch, color, ring1[0], ring1[i], ring1[i + 1], axis)
		if cap_start:
			_tri(batch, color, ring0[0], ring0[i], ring0[i + 1], -axis)


## Square-section cable through `points`, with shared rings so there are no gaps.
func _tube(batch: Dictionary, color: Color, points: Array[Vector3], radius: float) -> void:
	var rings := []
	for i in points.size():
		var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var up := side.cross(dir)
		rings.append([points[i] + up * radius, points[i] + side * radius,
				points[i] - up * radius, points[i] - side * radius])
	for i in points.size() - 1:
		var mid := (points[i] + points[i + 1]) * 0.5
		for k in 4:
			var n := (k + 1) % 4
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][n]
			var c: Vector3 = rings[i + 1][n]
			var d: Vector3 = rings[i + 1][k]
			var out := (a + b + c + d) * 0.25 - mid
			_tri(batch, color, a, b, c, out)
			_tri(batch, color, a, c, d, out)


## Points on a catenary y = a*cosh(x/a) hung between p0 and p1 with the given mid sag.
func _catenary(p0: Vector3, p1: Vector3, sag: float, segments: int) -> Array[Vector3]:
	var half := Vector2(p1.x - p0.x, p1.z - p0.z).length() * 0.5
	var lo := 0.01
	var hi := 1000.0
	for i in 60:
		var mid := sqrt(lo * hi)
		if mid * (cosh(half / mid) - 1.0) > sag:
			lo = mid
		else:
			hi = mid
	var result: Array[Vector3] = []
	for i in segments + 1:
		var t := float(i) / segments
		var p := p0.lerp(p1, t)
		p.y -= lo * (cosh(half / lo) - cosh((2.0 * t - 1.0) * half / lo))
		result.append(p)
	return result


## Radiation warning symbol: three 60-degree blades round a hexagonal hub.
func _trefoil(batch: Dictionary, color: Color, centre: Vector3, radius: float) -> void:
	for blade in 3:
		for i in 3:
			var a0 := PI / 3.0 + blade * TAU / 3.0 + i * PI / 9.0
			var a1 := a0 + PI / 9.0
			var d0 := Vector3(cos(a0), sin(a0), 0)
			var d1 := Vector3(cos(a1), sin(a1), 0)
			_tri(batch, color, centre + d0 * radius * 0.32, centre + d0 * radius, centre + d1 * radius, Vector3.BACK)
			_tri(batch, color, centre + d0 * radius * 0.32, centre + d1 * radius, centre + d1 * radius * 0.32, Vector3.BACK)
	var hub: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		hub.append(centre + Vector3(cos(a), sin(a), 0) * radius * 0.2)
	for i in range(1, 5):
		_tri(batch, color, hub[0], hub[i], hub[i + 1], Vector3.BACK)


## Flat stroke lettering in the XY plane facing +Z, centred on `centre`.
func _text(batch: Dictionary, color: Color, text: String, centre: Vector3, height: float, stroke: float) -> void:
	var unit := height / 6.0
	var advance := unit * 5.6
	var x := centre.x - (advance * text.length() - unit * 1.6) * 0.5
	var y := centre.y - height * 0.5
	for ch in text:
		var segs: Array = GLYPHS.get(ch, [])
		for i in range(0, segs.size(), 4):
			var a := Vector3(x + segs[i] * unit, y + segs[i + 1] * unit, centre.z)
			var b := Vector3(x + segs[i + 2] * unit, y + segs[i + 3] * unit, centre.z)
			var dir := (b - a).normalized()
			var across := Vector3(-dir.y, dir.x, 0.0) * stroke
			_quad(batch, color, (a + b) * 0.5, b - a + dir * stroke, across, Vector3.BACK)
		x += advance
