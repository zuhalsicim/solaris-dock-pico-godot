class_name OrbitalPhysics
extends RefCounted
## Exact 6-DOF Clohessy-Wiltshire (Hill-frame) relative orbital dynamics for spacecraft rendezvous & docking.
## Frame convention:
##   +X = R-bar (radial outward from Earth)
##   +Y = H-bar (cross-track / orbit normal)
##   -Z = V-bar (along-track velocity direction toward docking port at origin)

const EARTH_MU: float = 3.986004418e14
const EARTH_RADIUS: float = 6371000.0

var orbit_altitude_m: float = 420000.0
var mean_motion: float = 0.0011268  # rad/s at 420 km LEO

var rel_pos: Vector3 = Vector3(0.0, 2.5, 42.0)
var rel_vel: Vector3 = Vector3(0.0, 0.0, -0.45)
var attitude: Basis = Basis.IDENTITY
var ang_vel: Vector3 = Vector3.ZERO

var dry_mass_kg: float = 4200.0
var fuel_kg: float = 120.0
var max_fuel_kg: float = 120.0
var rcs_thrust_n: float = 1800.0
var rcs_torque_nm: float = 520.0
var isp_s: float = 285.0
var sas_enabled: bool = true

var total_delta_v: float = 0.0
var contact_triggered: bool = false
var docked: bool = false
var dock_grade: String = ""
var dock_score: int = 0


func configure_mission(mission_idx: int) -> Dictionary:
	var r: float = EARTH_RADIUS + orbit_altitude_m
	mean_motion = sqrt(EARTH_MU / (r * r * r))
	attitude = Basis.IDENTITY
	ang_vel = Vector3.ZERO
	total_delta_v = 0.0
	contact_triggered = false
	docked = false
	dock_grade = ""
	dock_score = 0

	match mission_idx:
		0:
			# V-bar Final Approach — calm LEO alignment
			rel_pos = Vector3(1.8, -1.2, 34.0)
			rel_vel = Vector3(-0.04, 0.02, -0.35)
			fuel_kg = 120.0
			max_fuel_kg = 120.0
			return {
				"name": "MISSION 01: V-BAR FINAL APPROACH",
				"brief": "420 km LEO · Align on the -Z docking corridor and dock below 0.25 m/s.",
				"max_closing_speed": 0.28,
				"max_lateral_err": 0.65,
				"max_angle_deg": 6.5,
			}
		1:
			# R-bar Offset Fly-Around — radial perturbation + pitch bias
			rel_pos = Vector3(8.5, 4.2, 46.0)
			rel_vel = Vector3(-0.18, -0.10, -0.55)
			attitude = Basis.from_euler(Vector3(deg_to_rad(8.0), deg_to_rad(-11.0), deg_to_rad(5.0)))
			fuel_kg = 95.0
			max_fuel_kg = 95.0
			return {
				"name": "MISSION 02: R-BAR CROSS-TRACK CAPTURE",
				"brief": "Radial offset + attitude skew · Cancel Clohessy-Wiltshire drift before capture.",
				"max_closing_speed": 0.24,
				"max_lateral_err": 0.55,
				"max_angle_deg": 5.5,
			}
		_:
			# Eclipse Emergency Re-Dock — rotating tumble & tight propellant reserve
			rel_pos = Vector3(-6.2, 5.5, 52.0)
			rel_vel = Vector3(0.22, -0.16, -0.68)
			attitude = Basis.from_euler(Vector3(deg_to_rad(-12.0), deg_to_rad(14.0), deg_to_rad(-16.0)))
			ang_vel = Vector3(0.06, -0.05, 0.08)
			fuel_kg = 72.0
			max_fuel_kg = 72.0
			return {
				"name": "MISSION 03: ECLIPSE CONTINGENCY DOCK",
				"brief": "Detumble attitude, conserve RCS propellant, nail precision soft-capture.",
				"max_closing_speed": 0.22,
				"max_lateral_err": 0.48,
				"max_angle_deg": 4.5,
			}


func cw_accel(pos: Vector3, vel: Vector3) -> Vector3:
	# Clohessy-Wiltshire linearized relative equations of motion in Hill frame
	# x'' = 3*n^2*x + 2*n*z'
	# y'' = -n^2*y
	# z'' = -2*n*x'
	var n: float = mean_motion
	var n2: float = n * n
	return Vector3(
		3.0 * n2 * pos.x + 2.0 * n * vel.z,
		-n2 * pos.y,
		-2.0 * n * vel.x
	)


func step(dt: float, thrust_body: Vector3, torque_body: Vector3, mission: Dictionary) -> Dictionary:
	if docked:
		return evaluate_telemetry(mission)

	var clamped_t := Vector3(
		clampf(thrust_body.x, -1.0, 1.0),
		clampf(thrust_body.y, -1.0, 1.0),
		clampf(thrust_body.z, -1.0, 1.0)
	)
	var clamped_q := Vector3(
		clampf(torque_body.x, -1.0, 1.0),
		clampf(torque_body.y, -1.0, 1.0),
		clampf(torque_body.z, -1.0, 1.0)
	)

	# SAS automatic angular rate damping when pilot releases rotation controls
	if sas_enabled and clamped_q.length() < 0.05:
		clamped_q = (-ang_vel * 2.4).limit_length(0.65)

	var mass: float = dry_mass_kg + maxf(fuel_kg, 0.0)
	var thrust_accel_world := Vector3.ZERO

	var burn_demand: float = clamped_t.length() + clamped_q.length() * 0.22
	if fuel_kg > 0.001 and burn_demand > 0.001:
		var mdot: float = (rcs_thrust_n / (isp_s * 9.80665)) * burn_demand
		fuel_kg = maxf(0.0, fuel_kg - mdot * dt)
		var thrust_world: Vector3 = attitude * (clamped_t * rcs_thrust_n)
		thrust_accel_world = thrust_world / mass
		total_delta_v += thrust_accel_world.length() * dt
		var inertia: float = mass * 2.4
		ang_vel += (clamped_q * rcs_torque_nm / inertia) * dt

	# Symplectic RK2 integration of Hill-frame relative motion
	var a1: Vector3 = cw_accel(rel_pos, rel_vel) + thrust_accel_world
	var mid_pos: Vector3 = rel_pos + rel_vel * (0.5 * dt)
	var mid_vel: Vector3 = rel_vel + a1 * (0.5 * dt)
	var a2: Vector3 = cw_accel(mid_pos, mid_vel) + thrust_accel_world

	rel_pos += mid_vel * dt
	rel_vel += a2 * dt

	# Update attitude quaternion cleanly
	var w_mag: float = ang_vel.length()
	if w_mag > 1e-5:
		var dq := Quaternion(ang_vel / w_mag, w_mag * dt)
		attitude = (attitude * Basis(dq)).orthonormalized()

	# Check docking collar capture plane (z <= 1.65 m, cockpit stays cleanly outside the glowing collar)
	if rel_pos.z <= 1.65 and rel_pos.z >= -0.5:
		var lat_err: float = Vector2(rel_pos.x, rel_pos.y).length()
		var closing: float = -rel_vel.z
		var ang_err: float = alignment_error_deg()
		if lat_err <= 2.4:
			contact_triggered = true
			if (
				lat_err <= float(mission.get("max_lateral_err", 0.65))
				and absf(closing) <= float(mission.get("max_closing_speed", 0.28))
				and ang_err <= float(mission.get("max_angle_deg", 6.5))
			):
				docked = true
				rel_pos = Vector3(0.0, 0.0, 1.62)
				rel_vel = Vector3.ZERO
				ang_vel = Vector3.ZERO
				var fuel_pct: float = fuel_kg / maxf(1.0, max_fuel_kg)
				var precision: float = clampf(1.0 - (lat_err / 0.7) * 0.45 - (ang_err / 8.0) * 0.35 - (absf(closing) / 0.3) * 0.20, 0.0, 1.0)
				dock_score = int(round(65.0 + precision * 25.0 + fuel_pct * 10.0))
				dock_grade = "S-CLASS HARD CAPTURE" if dock_score >= 92 else ("A-CLASS NOMINAL DOCK" if dock_score >= 82 else "B-CLASS SOFT CAPTURE")
			else:
				# Elastic bumper rebound off docking collar
				rel_pos.z = 1.78
				rel_vel.z = absf(rel_vel.z) * 0.45 + 0.12
				rel_vel.x *= 0.7
				rel_vel.y *= 0.7
				dock_grade = "COLLAR REBOUND — RE-ALIGN & SLOW CLOSING RATE"

	return evaluate_telemetry(mission)


func alignment_error_deg() -> float:
	# Spacecraft forward (-Z) should align with station docking axis (-Z) and up (+Y) with +Y
	var fwd_dot: float = clampf((-attitude.z).dot(Vector3.FORWARD), -1.0, 1.0)
	var up_dot: float = clampf(attitude.y.dot(Vector3.UP), -1.0, 1.0)
	return rad_to_deg(maxf(acos(fwd_dot), acos(up_dot) * 0.5))


func recommended_autopilot_input(mission: Dictionary) -> Dictionary:
	# PD Clohessy-Wiltshire guidance law (computes optimal thrust & torque commands)
	var dist_z: float = maxf(0.0, rel_pos.z - 1.60)
	var desired_vz: float = -clampf(dist_z * 0.11, 0.10, 1.4)
	if Vector2(rel_pos.x, rel_pos.y).length() > 1.2 and dist_z < 8.0:
		desired_vz = 0.0  # Hold range until lateral corridor is centered
	var desired_vel := Vector3(
		clampf(-rel_pos.x * 0.28, -0.9, 0.9),
		clampf(-rel_pos.y * 0.28, -0.9, 0.9),
		desired_vz
	)
	var vel_err_world: Vector3 = desired_vel - rel_vel
	var thrust_world: Vector3 = vel_err_world * 3.8 - cw_accel(rel_pos, rel_vel) * 2.5
	var thrust_body: Vector3 = (attitude.inverse() * thrust_world).limit_length(1.0)

	# Attitude quaternion error to identity
	var q_err: Quaternion = attitude.get_rotation_quaternion().inverse()
	if q_err.w < 0.0:
		q_err = -q_err
	var rot_vec := Vector3(q_err.x, q_err.y, q_err.z) * 2.0
	var torque_body: Vector3 = (rot_vec * 3.2 - ang_vel * 2.8).limit_length(1.0)
	return {"thrust": thrust_body, "torque": torque_body, "desired_vz": desired_vz}


func predict_trajectory(steps: int = 28, step_dt: float = 0.65) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var p := rel_pos
	var v := rel_vel
	for i in range(steps):
		pts.append(p)
		var a := cw_accel(p, v)
		v += a * step_dt
		p += v * step_dt
	return pts


func evaluate_telemetry(mission: Dictionary) -> Dictionary:
	var lat_err: float = Vector2(rel_pos.x, rel_pos.y).length()
	var rng: float = rel_pos.length()
	var closing: float = -rel_vel.z
	var ang_err: float = alignment_error_deg()
	var max_v: float = float(mission.get("max_closing_speed", 0.28))
	var corridor_ok: bool = lat_err <= float(mission.get("max_lateral_err", 0.65)) * maxf(1.0, rel_pos.z * 0.14)
	var speed_ok: bool = closing <= max_v * maxf(1.0, rel_pos.z * 0.12)
	var att_ok: bool = ang_err <= float(mission.get("max_angle_deg", 6.5))
	return {
		"range_m": rng,
		"z_m": rel_pos.z,
		"lat_err_m": lat_err,
		"closing_ms": closing,
		"ang_err_deg": ang_err,
		"fuel_kg": fuel_kg,
		"fuel_pct": 100.0 * fuel_kg / maxf(1.0, max_fuel_kg),
		"delta_v": total_delta_v,
		"corridor_ok": corridor_ok,
		"speed_ok": speed_ok,
		"att_ok": att_ok,
		"docked": docked,
		"dock_score": dock_score,
		"dock_grade": dock_grade,
	}
