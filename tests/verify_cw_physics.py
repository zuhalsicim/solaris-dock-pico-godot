#!/usr/bin/env python3
"""Headless verification of SOLARIS DOCK 6-DOF Clohessy-Wiltshire orbital physics & autopilot.

Mirrors scripts/orbital_physics.gd exact RK2 equations and tests/test_orbital_dock.gd across
all 3 progressive LEO docking missions, plus validates Godot/PICO OpenXR project assets.
"""

from __future__ import annotations

import math
from pathlib import Path

EARTH_MU = 3.986004418e14
EARTH_RADIUS = 6371000.0


def v_add(a: tuple[float, float, float], b: tuple[float, float, float]) -> tuple[float, float, float]:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a: tuple[float, float, float], b: tuple[float, float, float]) -> tuple[float, float, float]:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_mul(a: tuple[float, float, float], s: float) -> tuple[float, float, float]:
    return (a[0] * s, a[1] * s, a[2] * s)


def v_len(a: tuple[float, float, float]) -> float:
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def v_limit(a: tuple[float, float, float], max_len: float) -> tuple[float, float, float]:
    l = v_len(a)
    if l <= max_len or l < 1e-12:
        return a
    return v_mul(a, max_len / l)


def q_mul(a: tuple[float, float, float, float], b: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def q_norm(q: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    l = math.sqrt(sum(c * c for c in q))
    return (0.0, 0.0, 0.0, 1.0) if l < 1e-12 else tuple(c / l for c in q)  # type: ignore[return-value]


def q_inv(q: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    return (-q[0], -q[1], -q[2], q[3])


def q_rot(q: tuple[float, float, float, float], v: tuple[float, float, float]) -> tuple[float, float, float]:
    qx, qy, qz, qw = q
    ux, uy, uz = v
    tx = 2.0 * (qy * uz - qz * uy)
    ty = 2.0 * (qz * ux - qx * uz)
    tz = 2.0 * (qx * uy - qy * ux)
    return (
        ux + qw * tx + (qy * tz - qz * ty),
        uy + qw * ty + (qz * tx - qx * tz),
        uz + qw * tz + (qx * ty - qy * tx),
    )


def q_from_euler(rx: float, ry: float, rz: float) -> tuple[float, float, float, float]:
    # YXZ order matching Godot Basis.from_euler
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    qy = (0.0, sy, 0.0, cy)
    qx = (sx, 0.0, 0.0, cx)
    qz = (0.0, 0.0, sz, cz)
    return q_norm(q_mul(q_mul(qy, qx), qz))


def q_from_axis_angle(axis: tuple[float, float, float], angle: float) -> tuple[float, float, float, float]:
    h = angle * 0.5
    s = math.sin(h)
    return q_norm((axis[0] * s, axis[1] * s, axis[2] * s, math.cos(h)))


def clamp(v: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, v))


class OrbitalPhysics:
    def __init__(self) -> None:
        r = EARTH_RADIUS + 420000.0
        self.mean_motion = math.sqrt(EARTH_MU / (r ** 3))
        self.dry_mass_kg = 4200.0
        self.rcs_thrust_n = 1800.0
        self.rcs_torque_nm = 520.0
        self.isp_s = 285.0
        self.sas_enabled = True
        self.rel_pos = (0.0, 2.5, 42.0)
        self.rel_vel = (0.0, 0.0, -0.45)
        self.q = (0.0, 0.0, 0.0, 1.0)
        self.ang_vel = (0.0, 0.0, 0.0)
        self.fuel_kg = 120.0
        self.max_fuel_kg = 120.0
        self.total_delta_v = 0.0
        self.docked = False
        self.dock_score = 0
        self.dock_grade = ""

    def configure_mission(self, idx: int) -> dict[str, float | str]:
        self.q = (0.0, 0.0, 0.0, 1.0)
        self.ang_vel = (0.0, 0.0, 0.0)
        self.total_delta_v = 0.0
        self.docked = False
        self.dock_score = 0
        self.dock_grade = ""
        if idx == 0:
            self.rel_pos = (1.8, -1.2, 34.0)
            self.rel_vel = (-0.04, 0.02, -0.35)
            self.fuel_kg = self.max_fuel_kg = 120.0
            return {"name": "MISSION 01: V-BAR FINAL APPROACH", "max_closing_speed": 0.28, "max_lateral_err": 0.65, "max_angle_deg": 6.5}
        if idx == 1:
            self.rel_pos = (8.5, 4.2, 46.0)
            self.rel_vel = (-0.18, -0.10, -0.55)
            self.q = q_from_euler(math.radians(8.0), math.radians(-11.0), math.radians(5.0))
            self.fuel_kg = self.max_fuel_kg = 95.0
            return {"name": "MISSION 02: R-BAR CROSS-TRACK CAPTURE", "max_closing_speed": 0.24, "max_lateral_err": 0.55, "max_angle_deg": 5.5}
        self.rel_pos = (-6.2, 5.5, 52.0)
        self.rel_vel = (0.22, -0.16, -0.68)
        self.q = q_from_euler(math.radians(-12.0), math.radians(14.0), math.radians(-16.0))
        self.ang_vel = (0.06, -0.05, 0.08)
        self.fuel_kg = self.max_fuel_kg = 72.0
        return {"name": "MISSION 03: ECLIPSE CONTINGENCY DOCK", "max_closing_speed": 0.22, "max_lateral_err": 0.48, "max_angle_deg": 4.5}

    def cw_accel(self, pos: tuple[float, float, float], vel: tuple[float, float, float]) -> tuple[float, float, float]:
        n = self.mean_motion
        n2 = n * n
        return (3.0 * n2 * pos[0] + 2.0 * n * vel[2], -n2 * pos[1], -2.0 * n * vel[0])

    def alignment_error_deg(self) -> float:
        fwd = q_rot(self.q, (0.0, 0.0, -1.0))
        up = q_rot(self.q, (0.0, 1.0, 0.0))
        fwd_dot = clamp(-fwd[2], -1.0, 1.0)
        up_dot = clamp(up[1], -1.0, 1.0)
        return math.degrees(max(math.acos(fwd_dot), math.acos(up_dot) * 0.5))

    def autopilot(self) -> tuple[tuple[float, float, float], tuple[float, float, float]]:
        dist_z = max(0.0, self.rel_pos[2] - 1.60)
        desired_vz = -clamp(dist_z * 0.11, 0.10, 1.4)
        if math.hypot(self.rel_pos[0], self.rel_pos[1]) > 1.2 and dist_z < 8.0:
            desired_vz = 0.0
        desired_vel = (clamp(-self.rel_pos[0] * 0.28, -0.9, 0.9), clamp(-self.rel_pos[1] * 0.28, -0.9, 0.9), desired_vz)
        vel_err = v_sub(desired_vel, self.rel_vel)
        thrust_world = v_sub(v_mul(vel_err, 3.8), v_mul(self.cw_accel(self.rel_pos, self.rel_vel), 2.5))
        thrust_body = v_limit(q_rot(q_inv(self.q), thrust_world), 1.0)
        qi = q_inv(self.q)
        if qi[3] < 0.0:
            qi = (-qi[0], -qi[1], -qi[2], -qi[3])
        rot_vec = (qi[0] * 2.0, qi[1] * 2.0, qi[2] * 2.0)
        torque_body = v_limit(v_sub(v_mul(rot_vec, 3.2), v_mul(self.ang_vel, 2.8)), 1.0)
        return thrust_body, torque_body

    def step(self, dt: float, thrust_body: tuple[float, float, float], torque_body: tuple[float, float, float], mission: dict[str, float | str]) -> None:
        if self.docked:
            return
        ct = tuple(clamp(c, -1.0, 1.0) for c in thrust_body)
        cq = tuple(clamp(c, -1.0, 1.0) for c in torque_body)
        if self.sas_enabled and v_len(cq) < 0.05:
            cq = v_limit(v_mul(self.ang_vel, -2.4), 0.65)
        mass = self.dry_mass_kg + max(self.fuel_kg, 0.0)
        thrust_accel_world = (0.0, 0.0, 0.0)
        burn_demand = v_len(ct) + v_len(cq) * 0.22
        if self.fuel_kg > 0.001 and burn_demand > 0.001:
            mdot = (self.rcs_thrust_n / (self.isp_s * 9.80665)) * burn_demand
            self.fuel_kg = max(0.0, self.fuel_kg - mdot * dt)
            thrust_world = q_rot(self.q, v_mul(ct, self.rcs_thrust_n))
            thrust_accel_world = v_mul(thrust_world, 1.0 / mass)
            self.total_delta_v += v_len(thrust_accel_world) * dt
            inertia = mass * 2.4
            self.ang_vel = v_add(self.ang_vel, v_mul(cq, (self.rcs_torque_nm / inertia) * dt))

        a1 = v_add(self.cw_accel(self.rel_pos, self.rel_vel), thrust_accel_world)
        mid_pos = v_add(self.rel_pos, v_mul(self.rel_vel, 0.5 * dt))
        mid_vel = v_add(self.rel_vel, v_mul(a1, 0.5 * dt))
        a2 = v_add(self.cw_accel(mid_pos, mid_vel), thrust_accel_world)
        self.rel_pos = v_add(self.rel_pos, v_mul(mid_vel, dt))
        self.rel_vel = v_add(self.rel_vel, v_mul(a2, dt))

        w_mag = v_len(self.ang_vel)
        if w_mag > 1e-5:
            dq = q_from_axis_angle(v_mul(self.ang_vel, 1.0 / w_mag), w_mag * dt)
            self.q = q_norm(q_mul(self.q, dq))

        if -0.5 <= self.rel_pos[2] <= 1.65:
            lat_err = math.hypot(self.rel_pos[0], self.rel_pos[1])
            closing = -self.rel_vel[2]
            ang_err = self.alignment_error_deg()
            if lat_err <= 2.4:
                if (
                    lat_err <= float(mission["max_lateral_err"])
                    and abs(closing) <= float(mission["max_closing_speed"])
                    and ang_err <= float(mission["max_angle_deg"])
                ):
                    self.docked = True
                    self.rel_pos = (0.0, 0.0, 1.62)
                    self.rel_vel = (0.0, 0.0, 0.0)
                    self.ang_vel = (0.0, 0.0, 0.0)
                    fuel_pct = self.fuel_kg / max(1.0, self.max_fuel_kg)
                    precision = clamp(1.0 - (lat_err / 0.7) * 0.45 - (ang_err / 8.0) * 0.35 - (abs(closing) / 0.3) * 0.20, 0.0, 1.0)
                    self.dock_score = int(round(65.0 + precision * 25.0 + fuel_pct * 10.0))
                    self.dock_grade = "S-CLASS HARD CAPTURE" if self.dock_score >= 92 else "A-CLASS NOMINAL DOCK"
                else:
                    self.rel_pos = (self.rel_pos[0], self.rel_pos[1], 1.78)
                    self.rel_vel = (self.rel_vel[0] * 0.7, self.rel_vel[1] * 0.7, abs(self.rel_vel[2]) * 0.45 + 0.12)


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    required = [
        "project.godot",
        "openxr_action_map.tres",
        "scenes/Main.tscn",
        "scripts/orbital_physics.gd",
        "scripts/main_docking.gd",
        "scripts/ai_flight_director.gd",
        "web/index.html",
    ]
    for rel in required:
        assert (root / rel).is_file(), f"Missing required project file: {rel}"

    for idx in range(3):
        phys = OrbitalPhysics()
        mission = phys.configure_mission(idx)
        steps = 0
        while steps < 12000 and not phys.docked:
            t_cmd, q_cmd = phys.autopilot()
            phys.step(0.02, t_cmd, q_cmd, mission)
            steps += 1
        assert phys.docked, f"Mission {idx + 1} failed to dock"
        assert phys.dock_score >= 92, f"Mission {idx + 1} score too low: {phys.dock_score}"
        fuel_pct = 100.0 * phys.fuel_kg / phys.max_fuel_kg
        print(
            f"[PASS] {mission['name']} | {steps * 0.02:.1f}s | {phys.dock_grade} ({phys.dock_score}/100) "
            f"| fuel={fuel_pct:.1f}% | dV={phys.total_delta_v:.2f} m/s"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
