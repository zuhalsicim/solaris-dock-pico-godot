# SOLARIS DOCK — Spatial XR Orbital Rendezvous & Docking Lab (Godot 4.8 / PICO OS 6)

**SOLARIS DOCK** is a 6-DOF Newtonian orbital rendezvous and docking simulator built in **Godot 4.8 (Mobile Forward+ / OpenXR)** for the **Build with AI — PICO Space Program (Unity / Godot Track)**.

- **Live Zero-Headset 3D Browser Cockpit:** https://zuhalsicimkaradavut.com/solaris-dock-pico-godot/
- **PICO OS 6 OpenXR Universal APK (`v1.0.0`):** https://github.com/zuhalsicim/solaris-dock-pico-godot/releases/tag/v1.0.0

## Key Engineering Highlights
- **Exact Clohessy–Wiltshire (Hill-Frame) Orbital Mechanics** ([scripts/orbital_physics.gd](scripts/orbital_physics.gd)): Symplectic RK2 integration of linearized LEO relative dynamics ($\ddot{x} = 3n^2 x + 2n\dot{z}$, $\ddot{y} = -n^2 y$, $\ddot{z} = -2n\dot{x}$), quaternion attitude kinematics, SAS rate damping, propellant mass depletion ($I_{sp} = 285\text{ s}$), and live 24-step orbital trajectory ribbon prediction.
- **Procedural 3D Orbital Station & Spatial XR Corridor** ([scripts/station_builder.gd](scripts/station_builder.gd)): Zero-external-asset 3D ISS-class docking collar, COAS alignment cross-reticle, gold thermal node, four twin photovoltaic wing arrays, Earth horizon limb with atmospheric glow, 900-star skybox, and stereoscopic docking guide rings pulsing green/red on corridor & velocity safety envelopes.
- **PICO OpenXR + Desktop Dual-Mode Cockpit** ([scripts/main_docking.gd](scripts/main_docking.gd)): Auto-initializes `XRServer.find_interface("OpenXR")` with dual `XRController3D` thumbstick translation/rotation on PICO OS 6 headsets & PICO Emulator, plus full desktop keyboard piloting and 1-button Clohessy–Wiltshire PD Autopilot (`[P]`).
- **Frontier AI Flight Director** ([scripts/ai_flight_director.gd](scripts/ai_flight_director.gd)): Live Gemini 2.5 Flash CAPCOM mission-control advisory (when `GEMINI_API_KEY` is configured) with zero-latency deterministic physics-grounded fallback callouts.

## Automated Headless Verification
```powershell
godot_console.exe --headless --path . -s res://tests/test_orbital_dock.gd
```
Verifies all 3 campaign missions (`V-Bar Final Approach`, `R-Bar Cross-Track Capture`, `Eclipse Contingency Dock`) autonomously dock with `S-CLASS HARD CAPTURE` scores and clean `Main.tscn` loading.
