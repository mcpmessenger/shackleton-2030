@tool
extends Node3D
## Demo only: draws the floor grid and seats a 1.8 m reference figure in each
## chair, placed from that chair's SitAnchor.

## Hip joint height above the SitAnchor (the cushion contact point).
const HIP_RISE := 0.09
const THIGH := 0.43
const SHANK := 0.43

# Per chair: ankle target in chair space (height, forward offset).
const FEET := {
	"StarshipChair": Vector2(0.225, -0.310),
	"RoverChair": Vector2(0.090, -0.405),
}

var _skin: StandardMaterial3D


func _ready() -> void:
	_skin = StandardMaterial3D.new()
	_skin.albedo_color = Color(0.30, 0.52, 0.68)
	_skin.roughness = 0.8
	_floor_grid()
	for chair in [$StarshipChair, $RoverChair]:
		_seat_figure(chair)
	$Camera3D.look_at_from_position(global_transform * Vector3(-1.5, 1.6, -2.6),
			global_transform * Vector3(0, 0.68, 0))


func _floor_grid() -> void:
	var mesh := ImmediateMesh.new()
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = Color(0.25, 0.27, 0.30)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, line)
	for i in range(-8, 9):
		var t := i * 0.25
		for p in [Vector3(t, 0.001, -2), Vector3(t, 0.001, 2), Vector3(-2, 0.001, t), Vector3(2, 0.001, t)]:
			mesh.surface_add_vertex(p)
	mesh.surface_end()
	var grid := MeshInstance3D.new()
	grid.mesh = mesh
	add_child(grid)


func _seat_figure(chair: Node3D) -> void:
	var anchor: Marker3D = chair.get_node("SitAnchor")
	var figure := Node3D.new()
	figure.transform = chair.transform * anchor.transform
	add_child(figure)

	# Everything below is relative to the SitAnchor; the figure faces -Z.
	var hip := Vector3(0, HIP_RISE, 0)
	var chest := hip + Vector3(0, 0.50, 0.065)
	_capsule(figure, hip, chest, 0.11)
	_ball(figure, chest + Vector3(0, 0.27, -0.01), 0.11)
	var feet: Vector2 = FEET[String(chair.name)]
	for sx in [-1.0, 1.0]:
		var h := hip + Vector3(sx * 0.095, 0, 0)
		var ankle := Vector3(sx * 0.11, feet.x - anchor.position.y, feet.y - anchor.position.z)
		# Two-bone IK in the leg plane: knee bends up and forward.
		var d := minf(h.distance_to(ankle), THIGH + SHANK - 0.001)
		var along := (ankle - h).normalized()
		var up := Vector3(0, -along.z, along.y)
		var a := (THIGH * THIGH - SHANK * SHANK + d * d) / (2.0 * d)
		var knee := h + along * a + up * sqrt(maxf(THIGH * THIGH - a * a, 0.0))
		_capsule(figure, h, knee, 0.072)
		_capsule(figure, knee, ankle, 0.055)
		_capsule(figure, ankle + Vector3(0, -0.035, 0.04), ankle + Vector3(0, -0.035, -0.12), 0.040)
		var shoulder := chest + Vector3(sx * 0.19, -0.04, 0)
		var elbow := Vector3(sx * 0.27, 0.27, 0.0)
		_capsule(figure, shoulder, elbow, 0.048)
		_capsule(figure, elbow, Vector3(sx * 0.23, 0.22, -0.25), 0.040)


func _capsule(parent: Node3D, a: Vector3, b: Vector3, radius: float) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = a.distance_to(b) + radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _skin
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	parent.add_child(mi)


func _ball(parent: Node3D, at: Vector3, radius: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _skin
	mi.position = at
	parent.add_child(mi)
