# SOLARIS DOCK — Spatial XR Orbital Rendezvous & Docking Lab (Godot 4.8 / PICO OS 6)

**Track:** Unity / Godot Track (`Godot projects may submit to the Unity track`) + Best Use of Agentic Workflow + Best Use of Frontier Models
**Repository:** `https://github.com/zuhalsicim/solaris-dock-pico-godot`
**Live Zero-Headset Browser Cockpit:** `https://zuhalsicimkaradavut.com/solaris-dock-pico-godot/`
**PICO OS 6 OpenXR Universal APK (`v1.0.0`):** `https://github.com/zuhalsicim/solaris-dock-pico-godot/releases/tag/v1.0.0`

## Inspiration
Orbital rendezvous is deeply counterintuitive on a flat 2D screen: firing prograde actually raises your orbit and slows your angular velocity relative to the target station. **SOLARIS DOCK** brings true **6-DOF Clohessy–Wiltshire (Hill-frame) orbital mechanics** into a stereoscopic PICO OpenXR cockpit where pilots perceive lateral drift, closing velocity, and laser corridor alignment naturally in 3D space.

## What it does
- **Real-Time Clohessy–Wiltshire Orbital Dynamics (`scripts/orbital_physics.gd`)**: Integrates linearized Low-Earth-Orbit relative equations of motion at 420 km altitude ($\ddot{x} = 3n^2 x + 2n\dot{z}$, $\ddot{y} = -n^2 y$, $\ddot{z} = -2n\dot{x}$) using symplectic RK2, full 3D attitude quaternion kinematics, SAS angular rate damping, realistic RCS propellant mass depletion ($I_{sp} = 285\text{ s}$), and a 24-step predicted trajectory ribbon.
- **Procedural Zero-Asset 3D Orbital Environment (`scripts/station_builder.gd`)**: Builds an ISS-class orbital station (docking collar, glowing cyan capture ring, golden COAS optical alignment cross, habitation core, thermal foil node, twin photovoltaic wing arrays, Earth horizon limb with atmospheric glow, 900-star skybox, and stereoscopic docking guide rings pulsing green/red on corridor & closing-speed safety envelopes) in pure Godot 4.8 Mobile Forward+ Vulkan geometry.
- **PICO OpenXR + Desktop Dual-Mode Cockpit (`scripts/main_docking.gd`)**: Automatically activates `XRServer.find_interface("OpenXR")` with dual `XRController3D` thumbsticks for 6-DOF translation/attitude on PICO OS 6 headsets & PICO Emulator, plus keyboard piloting and a 1-touch Clohessy–Wiltshire PD Autopilot (`[P]`).
- **Frontier AI Flight Director (`scripts/ai_flight_director.gd`)**: Connects to Gemini 2.5 Flash as a real-time CAPCOM mission-control advisor (when `GEMINI_API_KEY` is provided) with deterministic, zero-latency physics-grounded guidance callouts offline.
- **3 Progressive Orbital Missions**:
  1. *Mission 01 — V-Bar Final Approach* (420 km LEO corridor alignment)
  2. *Mission 02 — R-Bar Cross-Track Capture* (radial offset + attitude skew recovery)
  3. *Mission 03 — Eclipse Contingency Dock* (initial rotational tumble + tight propellant budget)

## Verification Results
Automated headless Godot 4.8 verification (`godot_console.exe --headless --path . -s res://tests/test_orbital_dock.gd`) passes all 3 missions autonomously:
- **Mission 01**: `S-CLASS HARD CAPTURE` (`98/100`, `45.9s`, `96.4%` fuel remaining, `2.82 m/s` $\Delta v$)
- **Mission 02**: `S-CLASS HARD CAPTURE` (`97/100`, `54.5s`, `92.5%` fuel remaining, `4.09 m/s` $\Delta v$)
- **Mission 03**: `S-CLASS HARD CAPTURE` (`97/100`, `58.5s`, `89.7%` fuel remaining, `3.79 m/s` $\Delta v$)
