# Shackleton 2030 — Combined Mining Loop State & Math (0.12.0)
# Session-scoped state for:
#   Part 1: Deterministic site reserves & depletion
#   Part 2: Rover cargo, elevator freight, Deck 2 hopper stockpile
#   Part 3: Deck 2 ISRU processor & ship tanks (Water / O2 / H2)
#   Part 4: Depot shipments & scoreboard (shared with Mission Select)
class_name LoopState
extends RefCounted

const CARGO_CAPACITY_KG := 200.0
const PROCESS_BATCH_MAX_KG := 100.0
const PROCESS_DURATION_SEC := 20.0
const TANK_WATER_CAP_L := 500.0
const TANK_O2_CAP_KG := 200.0
const TANK_H2_CAP_KG := 50.0
const WATER_CANISTER_L := 25.0
const PROPELLANT_CANISTER_KG := 10.0

# Session-level depot scoreboard shared with MissionSelect
static var session_depot_shipments: int = 0
static var session_depot_water_L: float = 0.0
static var session_depot_h2_kg: float = 0.0

# Part 1: Site reserves { site_id: { "initial_kg": float, "remaining_kg": float, "logged_reserve": bool } }
var site_reserves: Dictionary = {}

# Part 2: Rover cargo & Elevator freight & Deck 2 stockpile
var rover_cargo: Array[Dictionary] = []   # { "kind": "regolith"|"water"|"propellant", "kg": float, "ice_kg": float }
var freight_cargo: Array[Dictionary] = []
var stockpile_kg: float = 0.0
var stockpile_ice_kg: float = 0.0

# Part 3: Processor & Ship Tanks
var processing: bool = false
var process_timer: float = 0.0
var process_raw_kg: float = 0.0
var process_ice_kg: float = 0.0
var process_half_called: bool = false
var tank_water_L: float = 0.0
var tank_o2_kg: float = 0.0
var tank_h2_kg: float = 0.0
var residue_kg: float = 0.0

# Part 4: Depot receiving tanks (session-scoped)
var depot_shipments: int = 0
var depot_water_L: float = 0.0
var depot_h2_kg: float = 0.0


static func reset_session_depot() -> void:
	session_depot_shipments = 0
	session_depot_water_L = 0.0
	session_depot_h2_kg = 0.0


static func hash01(field_seed: int, site_id: int) -> float:
	var h: int = ((field_seed * 2654435761) ^ (site_id * 1597334677)) & 0x7FFFFFFF
	h = ((h ^ (h >> 16)) * 2246822519) & 0x7FFFFFFF
	return float(h % 10000) / 10000.0


func init_reserves(field_seed: int, site_count: int) -> void:
	site_reserves.clear()
	for i in range(1, site_count + 1):
		var r := snappedf(180.0 + hash01(field_seed, i) * 420.0, 0.1)
		site_reserves[i] = {"initial_kg": r, "remaining_kg": r, "logged_reserve": false}
		ensure_reserve_logged(i)


func ensure_reserve_logged(site_id: int) -> void:
	if not site_reserves.has(site_id):
		return
	var d: Dictionary = site_reserves[site_id]
	if not bool(d.get("logged_reserve", false)):
		d["logged_reserve"] = true
		print("[EXTRACT] RESERVE site=%d reserve=%.1f" % [site_id, float(d["initial_kg"])])


func get_site_remaining(site_id: int) -> float:
	if not site_reserves.has(site_id):
		return 0.0
	return float(site_reserves[site_id]["remaining_kg"])


func get_site_initial(site_id: int) -> float:
	if not site_reserves.has(site_id):
		return 180.0
	return float(site_reserves[site_id]["initial_kg"])


func is_site_depleted(site_id: int) -> bool:
	return get_site_remaining(site_id) <= 0.001


func extract_from_site(site_id: int, formula_yield_kg: float, ice_pct: float) -> Dictionary:
	if not site_reserves.has(site_id):
		return {"extracted_kg": 0.0, "ice_kg": 0.0, "remaining_kg": 0.0}
	var d: Dictionary = site_reserves[site_id]
	var rem := float(d["remaining_kg"])
	if rem <= 0.001:
		return {"extracted_kg": 0.0, "ice_kg": 0.0, "remaining_kg": 0.0}
	var ext := snappedf(minf(formula_yield_kg, rem), 0.1)
	var new_rem := maxf(0.0, snappedf(rem - ext, 0.1))
	d["remaining_kg"] = new_rem
	var ice_kg := snappedf(ext * (ice_pct / 100.0), 0.1)
	return {"extracted_kg": ext, "ice_kg": ice_kg, "remaining_kg": new_rem}


func get_rover_cargo_kg() -> float:
	var s := 0.0
	for it in rover_cargo:
		s += float(it["kg"])
	return snappedf(s, 0.1)


func get_rover_ice_kg() -> float:
	var s := 0.0
	for it in rover_cargo:
		if str(it["kind"]) == "regolith":
			s += float(it["ice_kg"])
	return snappedf(s, 0.1)


func get_rover_regolith_count() -> int:
	var c := 0
	for it in rover_cargo:
		if str(it["kind"]) == "regolith":
			c += 1
	return c


func get_rover_product_count() -> int:
	var c := 0
	for it in rover_cargo:
		if str(it["kind"]) != "regolith":
			c += 1
	return c


func get_rover_speed_scale() -> float:
	return clampf(1.0 - 0.30 * (get_rover_cargo_kg() / CARGO_CAPACITY_KG), 0.70, 1.0)


func get_freight_kg() -> float:
	var s := 0.0
	for it in freight_cargo:
		s += float(it["kg"])
	return snappedf(s, 0.1)


func get_freight_ice_kg() -> float:
	var s := 0.0
	for it in freight_cargo:
		s += float(it["ice_kg"])
	return snappedf(s, 0.1)


func start_process_batch() -> Dictionary:
	if processing:
		return {"ok": false, "reason": "running"}
	if stockpile_kg <= 0.05:
		return {"ok": false, "reason": "empty"}
	var ice_ratio := clampf(stockpile_ice_kg / maxf(stockpile_kg, 0.001), 0.0, 1.0)
	var batch_r := minf(PROCESS_BATCH_MAX_KG, stockpile_kg)
	var partial_tank := ""
	if ice_ratio > 0.0001:
		var w_room := maxf(0.0, TANK_WATER_CAP_L - tank_water_L)
		var o_room := maxf(0.0, TANK_O2_CAP_KG - tank_o2_kg)
		var h_room := maxf(0.0, TANK_H2_CAP_KG - tank_h2_kg)
		var r_w := w_room / (0.60 * ice_ratio)
		var r_o := o_room / (0.40 * ice_ratio * (8.0 / 9.0))
		var r_h := h_room / (0.40 * ice_ratio * (1.0 / 9.0))
		var min_r := minf(r_w, minf(r_o, r_h))
		if min_r < batch_r - 0.05:
			if r_w <= r_o and r_w <= r_h:
				partial_tank = "water"
			elif r_o <= r_h:
				partial_tank = "o2"
			else:
				partial_tank = "h2"
			batch_r = snappedf(maxf(0.0, min_r), 0.1)
			if batch_r <= 0.05:
				return {"ok": false, "reason": "tank_full", "tank": partial_tank}
			print("[PROCESS] PARTIAL reason=tank_full tank=%s" % partial_tank)
	var batch_i := snappedf(batch_r * ice_ratio, 0.1)
	stockpile_kg = maxf(0.0, snappedf(stockpile_kg - batch_r, 0.1))
	stockpile_ice_kg = maxf(0.0, snappedf(stockpile_ice_kg - batch_i, 0.1))
	processing = true
	process_timer = 0.0
	process_raw_kg = batch_r
	process_ice_kg = batch_i
	process_half_called = false
	print("[PROCESS] START raw=%.1f ice=%.1f" % [batch_r, batch_i])
	return {"ok": true, "raw": batch_r, "ice": batch_i, "partial_tank": partial_tank}


func finish_process_batch() -> Dictionary:
	var r := process_raw_kg
	var i := process_ice_kg
	var out_w := snappedf(0.60 * i, 0.1)
	var out_o := snappedf(0.40 * i * (8.0 / 9.0), 0.1)
	var out_h := snappedf(0.40 * i * (1.0 / 9.0), 0.1)
	var out_res := snappedf(maxf(0.0, r - i), 0.1)
	tank_water_L = minf(TANK_WATER_CAP_L, snappedf(tank_water_L + out_w, 0.1))
	tank_o2_kg = minf(TANK_O2_CAP_KG, snappedf(tank_o2_kg + out_o, 0.1))
	tank_h2_kg = minf(TANK_H2_CAP_KG, snappedf(tank_h2_kg + out_h, 0.1))
	residue_kg = snappedf(residue_kg + out_res, 0.1)
	processing = false
	process_timer = 0.0
	process_raw_kg = 0.0
	process_ice_kg = 0.0
	print("[PROCESS] DONE water=%.1f o2=%.1f h2=%.1f residue=%.1f" % [out_w, out_o, out_h, out_res])
	print("[PROCESS] TANKS water=%.1f o2=%.1f h2=%.1f" % [tank_water_L, tank_o2_kg, tank_h2_kg])
	return {"water": out_w, "o2": out_o, "h2": out_h, "residue": out_res}
