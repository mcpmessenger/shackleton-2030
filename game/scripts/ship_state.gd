# Live spacecraft state for Shackleton 2030 (Wave 1).
# Initialized from FACTS.md / UI anchor baselines and ticked continuously
# so displays and ShipComputer callouts always read real runtime state.
class_name ShipState
extends Node

const BOILOFF_PCT_PER_SEC := 0.00018

var met_seconds: float = 8078.0        # T+02:14:38 mission elapsed baseline
var lox_pct: float = 78.4
var ch4_pct: float = 82.1
var prop_press_kpa: float = 6120.0
var prop_temp_c: float = -162.0

var batt1_pct: float = 98.2
var batt2_pct: float = 97.6
var bus_voltage_v: float = 28.4
var bus_load_kw: float = 1.24

var cabin_pressure_kpa: float = 101.2
var cabin_o2_pct: float = 21.4
var cabin_co2_pct: float = 0.32
var cabin_temp_c: float = 21.4

var altitude_km: float = 100.0
var orbital_vel_ms: float = 1633.0
var inclination_deg: float = 89.9

var pitch_deg: float = -2.4
var roll_deg: float = 1.1
var yaw_deg: float = -0.6

var target_site: String = "SHACKLETON RIM"
var hatch_status: String = "SEALED"
var computer_mode: String = "LOCAL"

var _elapsed: float = 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	met_seconds += delta

	# Cryo boil-off drift (subtle, real mutable state per FACTS.md)
	lox_pct = maxf(0.0, lox_pct - BOILOFF_PCT_PER_SEC * delta)
	ch4_pct = maxf(0.0, ch4_pct - BOILOFF_PCT_PER_SEC * 0.85 * delta)
	prop_press_kpa = 6120.0 + sin(_elapsed * 0.11) * 4.5
	prop_temp_c = -162.0 + sin(_elapsed * 0.07) * 0.15

	# Gentle power/ECLSS ripple
	bus_load_kw = 1.24 + sin(_elapsed * 0.23) * 0.04
	bus_voltage_v = 28.4 + sin(_elapsed * 0.19) * 0.06
	cabin_pressure_kpa = 101.2 + sin(_elapsed * 0.09) * 0.04
	cabin_temp_c = 21.4 + sin(_elapsed * 0.05) * 0.1

	# RCS attitude deadband micro-oscillation in low lunar orbit
	pitch_deg = -2.4 + sin(_elapsed * 0.17) * 0.18
	roll_deg = 1.1 + cos(_elapsed * 0.13) * 0.14
	yaw_deg = -0.6 + sin(_elapsed * 0.11 + 1.2) * 0.16


func format_met() -> String:
	var total := int(floor(met_seconds))
	var h := total / 3600
	var m := (total % 3600) / 60
	var s := total % 60
	return "T+%02d:%02d:%02d" % [h, m, s]


func get_telemetry_dict() -> Dictionary:
	return {
		"met": format_met(),
		"lox_pct": "%.1f" % lox_pct,
		"ch4_pct": "%.1f" % ch4_pct,
		"prop_press_kpa": "%.0f" % prop_press_kpa,
		"prop_temp_c": "%.1f" % prop_temp_c,
		"batt1_pct": "%.1f" % batt1_pct,
		"batt2_pct": "%.1f" % batt2_pct,
		"bus_voltage_v": "%.1f" % bus_voltage_v,
		"bus_load_kw": "%.2f" % bus_load_kw,
		"cabin_pressure_kpa": "%.1f" % cabin_pressure_kpa,
		"cabin_o2_pct": "%.1f" % cabin_o2_pct,
		"cabin_co2_pct": "%.2f" % cabin_co2_pct,
		"cabin_temp_c": "%.1f" % cabin_temp_c,
		"altitude_km": "%.1f" % altitude_km,
		"orbital_vel_ms": "%.0f" % orbital_vel_ms,
		"inclination_deg": "%.1f" % inclination_deg,
		"pitch_deg": "%+.1f" % pitch_deg,
		"roll_deg": "%+.1f" % roll_deg,
		"yaw_deg": "%+.1f" % yaw_deg,
		"target_site": target_site,
		"hatch_status": hatch_status,
		"computer_mode": computer_mode,
	}


func format_template(tpl: String) -> String:
	var out := tpl
	var data := get_telemetry_dict()
	for k in data.keys():
		out = out.replace("{%s}" % k, str(data[k]))
	return out
