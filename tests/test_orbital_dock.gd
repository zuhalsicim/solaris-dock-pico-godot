extends SceneTree
## Headless automated verification of SOLARIS DOCK 6-DOF Clohessy-Wiltshire orbital physics & autopilot
## across all 3 docking missions. Run via: godot_console.exe --headless --path . -s res://tests/test_orbital_dock.gd

func _init() -> void:
	var phys_script: GDScript = load("res://scripts/orbital_physics.gd")
	var all_ok := true
	for idx in range(3):
		var phys = phys_script.new()
		var mission: Dictionary = phys.configure_mission(idx)
		var steps := 0
		var tel: Dictionary = {}
		while steps < 12000 and not phys.docked:
			var rec: Dictionary = phys.recommended_autopilot_input(mission)
			tel = phys.step(0.02, rec["thrust"], rec["torque"], mission)
			steps += 1
		var status := "PASS" if phys.docked else "FAIL"
		print("[%s] %s | steps=%d (%.1fs) | score=%d/100 | grade=%s | fuel=%.1f%% | dV=%.2f m/s" % [
			status,
			str(mission["name"]),
			steps,
			steps * 0.02,
			int(tel.get("dock_score", 0)),
			str(tel.get("dock_grade", "NONE")),
			float(tel.get("fuel_pct", 0.0)),
			float(tel.get("delta_v", 0.0)),
		])
		if not phys.docked or int(tel.get("dock_score", 0)) < 85:
			all_ok = false

	# Also verify Main.tscn loads & instantiates cleanly with zero parse/runtime errors
	var main_scene: PackedScene = load("res://scenes/Main.tscn")
	if main_scene == null:
		printerr("[FAIL] Main.tscn failed to load")
		all_ok = false
	else:
		var inst := main_scene.instantiate()
		if inst == null or inst.get_script() == null:
			printerr("[FAIL] Main.tscn script failed to attach")
			all_ok = false
		else:
			print("[PASS] Main.tscn loaded and instantiated with script cleanly")
			inst.free()

	quit(0 if all_ok else 1)
