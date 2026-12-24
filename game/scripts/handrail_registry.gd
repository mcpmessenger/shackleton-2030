# Registry of grabbable handrails and analytical cabin surface bounds.
# Shared by CabinBuilder (registration) and ZeroGRig (hover highlights + grab-push queries).
class_name HandrailRegistry
extends Node

const DEFAULT_CABIN_RADIUS := 3.90
const DEFAULT_CABIN_HEIGHT := 4.20

var cabin_radius: float = DEFAULT_CABIN_RADIUS
var cabin_height: float = DEFAULT_CABIN_HEIGHT
var hatch_z_surface: float = 3.55

var _rails: Array[Dictionary] = []
var _hovered_ids: Dictionary = {}


func register_rail(
	id: String,
	label: String,
	a: Vector3,
	b: Vector3,
	mesh: MeshInstance3D,
	base_mat: StandardMaterial3D,
	hover_mat: StandardMaterial3D
) -> void:
	_rails.append({
		"id": id,
		"label": label,
		"a": a,
		"b": b,
		"mesh": mesh,
		"base_mat": base_mat,
		"hover_mat": hover_mat,
	})


func get_rail_count() -> int:
	return _rails.size()


func get_rail_ids() -> Array[String]:
	var ids: Array[String] = []
	for r in _rails:
		ids.append(r["id"])
	return ids


func get_rail_midpoint(id: String) -> Vector3:
	for r in _rails:
		if r["id"] == id:
			return (r["a"] + r["b"]) * 0.5
	return Vector3.ZERO


func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return a
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


func query_nearest_grab(
	world_pos: Vector3,
	rail_reach: float = 0.34,
	surface_reach: float = 0.24
) -> Dictionary:
	var best_rail := {}
	var best_dist := rail_reach
	for r in _rails:
		var pt := _closest_point_on_segment(world_pos, r["a"], r["b"])
		var d := world_pos.distance_to(pt)
		if d <= best_dist:
			best_dist = d
			best_rail = {
				"hit": true,
				"kind": "rail",
				"id": r["id"],
				"label": r["label"],
				"point": pt,
				"normal": (world_pos - pt).normalized() if d > 0.001 else Vector3.UP,
				"dist": d,
			}
	if not best_rail.is_empty():
		return best_rail

	# Fallback: cabin surfaces (wall, floor, ceiling, aft hatch bulkhead).
	var horiz := Vector2(world_pos.x, world_pos.z)
	var r_dist := horiz.length()
	var wall_gap := absf(cabin_radius - r_dist)
	var floor_gap := absf(world_pos.y)
	var ceil_gap := absf(cabin_height - world_pos.y)
	var hatch_gap := absf(hatch_z_surface - world_pos.z) if absf(world_pos.x) < 1.05 and world_pos.y > 0.9 and world_pos.y < 3.0 else 99.0

	var best_surf_dist := surface_reach
	var best_surf := {"hit": false}

	if wall_gap <= best_surf_dist and r_dist > 0.01:
		best_surf_dist = wall_gap
		var dir := Vector3(world_pos.x / r_dist, 0.0, world_pos.z / r_dist)
		best_surf = {
			"hit": true,
			"kind": "surface",
			"id": "surface_wall",
			"label": "Cabin Wall",
			"point": Vector3(dir.x * cabin_radius, world_pos.y, dir.z * cabin_radius),
			"normal": -dir,
			"dist": wall_gap,
		}
	if floor_gap <= best_surf_dist:
		best_surf_dist = floor_gap
		best_surf = {
			"hit": true,
			"kind": "surface",
			"id": "surface_floor",
			"label": "Cabin Deck",
			"point": Vector3(world_pos.x, 0.0, world_pos.z),
			"normal": Vector3.UP,
			"dist": floor_gap,
		}
	if ceil_gap <= best_surf_dist:
		best_surf_dist = ceil_gap
		best_surf = {
			"hit": true,
			"kind": "surface",
			"id": "surface_ceiling",
			"label": "Cabin Overhead",
			"point": Vector3(world_pos.x, cabin_height, world_pos.z),
			"normal": Vector3.DOWN,
			"dist": ceil_gap,
		}
	if hatch_gap <= best_surf_dist:
		best_surf = {
			"hit": true,
			"kind": "surface",
			"id": "surface_hatch",
			"label": "Docking Hatch Bulkhead",
			"point": Vector3(world_pos.x, world_pos.y, hatch_z_surface),
			"normal": Vector3.FORWARD,
			"dist": hatch_gap,
		}
	return best_surf


func set_hovered_rails(ids: Array[String]) -> void:
	var next_set := {}
	for i in ids:
		next_set[i] = true
	if next_set == _hovered_ids:
		return
	_hovered_ids = next_set
	for r in _rails:
		var mi: MeshInstance3D = r["mesh"]
		if mi == null:
			continue
		if next_set.has(r["id"]):
			mi.material_override = r["hover_mat"]
		else:
			mi.material_override = r["base_mat"]


func query_nearest_rail(world_pos: Vector3, max_reach: float = 2.2) -> Dictionary:
	var best_rail := {"hit": false}
	var best_dist := max_reach
	for r in _rails:
		var pt := _closest_point_on_segment(world_pos, r["a"], r["b"])
		var d := world_pos.distance_to(pt)
		if d <= best_dist:
			best_dist = d
			best_rail = {
				"hit": true,
				"kind": "rail",
				"id": r["id"],
				"label": r["label"],
				"point": pt,
				"normal": (world_pos - pt).normalized() if d > 0.001 else Vector3.UP,
				"dist": d,
			}
	return best_rail


func raycast_rail(
	ray_origin: Vector3,
	ray_dir: Vector3,
	max_dist: float = 4.0,
	base_radius: float = 0.18
) -> Dictionary:
	var d_len := ray_dir.length()
	if d_len < 0.0001:
		return {"hit": false}
	var dir := ray_dir / d_len
	var best_hit := {"hit": false}
	var best_dist := max_dist

	for r in _rails:
		var a: Vector3 = r["a"]
		var b: Vector3 = r["b"]
		var seg := b - a
		var w0 := ray_origin - a
		var b_dot := dir.dot(seg)
		var c_dot := seg.dot(seg)
		var d_dot := dir.dot(w0)
		var e_dot := seg.dot(w0)
		var denom := c_dot - b_dot * b_dot

		var t := 0.0
		var u := 0.0
		if c_dot < 0.000001:
			u = 0.0
			t = maxf(-d_dot, 0.0)
		else:
			var u_raw := (e_dot - b_dot * d_dot) / denom if absf(denom) > 0.000001 else 0.0
			if u_raw < 0.0:
				u = 0.0
				t = maxf(-d_dot, 0.0)
			elif u_raw > 1.0:
				u = 1.0
				t = maxf(b_dot - d_dot, 0.0)
			else:
				u = u_raw
				t = b_dot * u - d_dot
				if t < 0.0:
					t = 0.0
					u = clampf(e_dot / c_dot, 0.0, 1.0)

		var ray_pt := ray_origin + dir * t
		var seg_pt := a + seg * u
		var perp_dist := ray_pt.distance_to(seg_pt)
		var dist := ray_origin.distance_to(seg_pt)
		var pick_r := clampf(base_radius + t * 0.02, 0.18, 0.25)

		if t > 0.02 and dist <= best_dist and perp_dist <= pick_r:
			best_dist = dist
			best_hit = {
				"hit": true,
				"kind": "rail",
				"id": r["id"],
				"label": r["label"],
				"point": seg_pt,
				"normal": (ray_pt - seg_pt).normalized() if perp_dist > 0.001 else -dir,
				"dist": dist,
				"perp_dist": perp_dist,
			}

	return best_hit
