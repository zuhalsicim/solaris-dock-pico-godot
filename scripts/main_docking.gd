extends Node3D
## SOLARIS DOCK — Main Spatial XR Cockpit & Mission Controller (Godot 4.8 / PICO OS 6).
## Automatically initializes OpenXR on PICO headsets/emulator and seamlessly supports
## desktop/emulator keyboard & mouse piloting + one-touch AI Autopilot demonstration mode.

const OrbitalPhysicsScript = preload("res://scripts/orbital_physics.gd")
const StationBuilderScript = preload("res://scripts/station_builder.gd")
const AIFlightDirectorScript = preload("res://scripts/ai_flight_director.gd")

var physics
var station
var director

var xr_origin: XROrigin3D
var xr_camera: XRCamera3D
var left_ctrl: XRController3D
var right_ctrl: XRController3D
var trajectory_mesh: ImmediateMesh
var trajectory_node: MeshInstance3D

var mission_idx: int = 0
var mission_cfg: Dictionary = {}
var autopilot_on: bool = false
var sim_time: float = 0.0
var ai_override_line: String = ""
var ai_override_until: float = -1.0
var capture_demo: bool = false
var captured_shots: Dictionary = {}
var post_dock_frames: int = 0

# Spatial HUD labels
var lbl_title: Label
var lbl_telemetry: Label
var lbl_guidance: Label
var lbl_controls: Label
var lbl_banner: Label
var btn_auto: Button
var btn_mission: Button


func _ready() -> void:
	physics = OrbitalPhysicsScript.new()
	station = StationBuilderScript.new()
	add_child(station)
	station.build_environment()

	director = AIFlightDirectorScript.new()
	add_child(director)
	director.guidance_ready.connect(_on_ai_guidance)

	_setup_xr_cockpit()
	_setup_trajectory_ribbon()
	_setup_hud()
	_start_mission(0)
	if "--capture-demo" in OS.get_cmdline_user_args():
		capture_demo = true
		autopilot_on = true
		btn_auto.text = "AI AUTOPILOT: ON [P]"
		Engine.time_scale = 8.0


func _setup_xr_cockpit() -> void:
	xr_origin = XROrigin3D.new()
	xr_origin.name = "CockpitXROrigin"
	add_child(xr_origin)

	xr_camera = XRCamera3D.new()
	xr_camera.name = "PilotCamera"
	xr_camera.fov = 72.0
	xr_camera.near = 0.1
	xr_camera.far = 900.0
	xr_origin.add_child(xr_camera)

	left_ctrl = XRController3D.new()
	left_ctrl.tracker = &"left_hand"
	xr_origin.add_child(left_ctrl)

	right_ctrl = XRController3D.new()
	right_ctrl.tracker = &"right_hand"
	xr_origin.add_child(right_ctrl)

	# Cockpit structural frame around pilot view for grounded spatial XR comfort
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.11, 0.14, 0.19)
	frame_mat.metallic = 0.7
	frame_mat.roughness = 0.35
	for side in [-1.0, 1.0]:
		var strut := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, 1.15, 0.06)
		strut.mesh = sm
		strut.position = Vector3(side * 0.72, -0.05, -0.92)
		strut.rotation_degrees = Vector3(0.0, 0.0, side * 12.0)
		strut.material_override = frame_mat
		xr_origin.add_child(strut)

	var dash := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(1.55, 0.16, 0.28)
	dash.mesh = dm
	dash.position = Vector3(0.0, -0.58, -0.88)
	dash.material_override = frame_mat
	xr_origin.add_child(dash)

	# Activate OpenXR automatically when running on PICO XR runtime
	var xr_iface := XRServer.find_interface("OpenXR")
	if xr_iface and xr_iface.initialize():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _setup_trajectory_ribbon() -> void:
	trajectory_mesh = ImmediateMesh.new()
	trajectory_node = MeshInstance3D.new()
	trajectory_node.mesh = trajectory_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.25, 0.96, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.9, 1.0)
	mat.emission_energy_multiplier = 1.8
	trajectory_node.material_override = mat
	add_child(trajectory_node)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 20
	top_bar.offset_top = 16
	top_bar.offset_right = -20
	top_bar.offset_bottom = 86
	layer.add_child(top_bar)

	var top_h := HBoxContainer.new()
	top_bar.add_child(top_h)

	lbl_title = Label.new()
	lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_title.add_theme_font_size_override("font_size", 22)
	top_h.add_child(lbl_title)

	btn_auto = Button.new()
	btn_auto.text = "AI AUTOPILOT: OFF [P]"
	btn_auto.pressed.connect(_toggle_autopilot)
	top_h.add_child(btn_auto)

	btn_mission = Button.new()
	btn_mission.text = "NEXT MISSION [M]"
	btn_mission.pressed.connect(func(): _start_mission((mission_idx + 1) % 3))
	top_h.add_child(btn_mission)

	var left_panel := PanelContainer.new()
	left_panel.position = Vector2(20, 102)
	left_panel.size = Vector2(440, 290)
	layer.add_child(left_panel)

	lbl_telemetry = Label.new()
	lbl_telemetry.add_theme_font_size_override("font_size", 18)
	left_panel.add_child(lbl_telemetry)

	var bot_panel := PanelContainer.new()
	bot_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_panel.offset_left = 20
	bot_panel.offset_top = -132
	bot_panel.offset_right = -20
	bot_panel.offset_bottom = -16
	layer.add_child(bot_panel)

	var bot_v := VBoxContainer.new()
	bot_panel.add_child(bot_v)

	lbl_guidance = Label.new()
	lbl_guidance.add_theme_font_size_override("font_size", 20)
	bot_v.add_child(lbl_guidance)

	lbl_controls = Label.new()
	lbl_controls.text = "RCS Translate: WASD + R/F | Attitude: Arrows + Q/E | [P] AI Autopilot | [M] Mission | [Space] Reset | PICO XR Thumbsticks Supported"
	lbl_controls.add_theme_font_size_override("font_size", 15)
	bot_v.add_child(lbl_controls)

	lbl_banner = Label.new()
	lbl_banner.set_anchors_preset(Control.PRESET_CENTER)
	lbl_banner.offset_left = -360
	lbl_banner.offset_right = 360
	lbl_banner.offset_top = -40
	lbl_banner.offset_bottom = 40
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_banner.add_theme_font_size_override("font_size", 32)
	layer.add_child(lbl_banner)


func _start_mission(idx: int) -> void:
	mission_idx = idx
	mission_cfg = physics.configure_mission(idx)
	lbl_title.text = "SOLARIS DOCK · %s  |  %s" % [str(mission_cfg["name"]), str(mission_cfg["brief"])]
	lbl_banner.text = ""
	ai_override_line = ""


func _toggle_autopilot() -> void:
	autopilot_on = not autopilot_on
	btn_auto.text = "AI AUTOPILOT: ON [P]" if autopilot_on else "AI AUTOPILOT: OFF [P]"


func _on_ai_guidance(callout: String, _burn: String, _risk: String) -> void:
	ai_override_line = callout
	ai_override_until = sim_time + 10.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_P:
				_toggle_autopilot()
			KEY_M:
				_start_mission((mission_idx + 1) % 3)
			KEY_SPACE:
				_start_mission(mission_idx)


func _read_pilot_inputs(rec: Dictionary) -> Dictionary:
	if autopilot_on:
		return rec
	var t := Vector3.ZERO
	var q := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): t.z -= 1.0
	if Input.is_key_pressed(KEY_S): t.z += 1.0
	if Input.is_key_pressed(KEY_A): t.x -= 1.0
	if Input.is_key_pressed(KEY_D): t.x += 1.0
	if Input.is_key_pressed(KEY_R): t.y += 1.0
	if Input.is_key_pressed(KEY_F): t.y -= 1.0

	if Input.is_key_pressed(KEY_UP): q.x -= 1.0
	if Input.is_key_pressed(KEY_DOWN): q.x += 1.0
	if Input.is_key_pressed(KEY_LEFT): q.y += 1.0
	if Input.is_key_pressed(KEY_RIGHT): q.y -= 1.0
	if Input.is_key_pressed(KEY_Q): q.z += 1.0
	if Input.is_key_pressed(KEY_E): q.z -= 1.0

	# Read PICO OpenXR thumbsticks when controllers are active
	if left_ctrl and left_ctrl.get_is_active():
		var lv: Vector2 = left_ctrl.get_vector2("primary")
		t.x += lv.x
		t.z -= lv.y
	if right_ctrl and right_ctrl.get_is_active():
		var rv: Vector2 = right_ctrl.get_vector2("primary")
		q.y -= rv.x
		q.x -= rv.y

	return {"thrust": t, "torque": q}


func _physics_process(delta: float) -> void:
	sim_time += delta
	var sub_n: int = maxi(1, int(ceil(delta / 0.02)))
	var sub_dt: float = delta / float(sub_n)
	var rec: Dictionary = {}
	var tel: Dictionary = {}
	for _s in range(sub_n):
		rec = physics.recommended_autopilot_input(mission_cfg)
		var cmd: Dictionary = _read_pilot_inputs(rec)
		tel = physics.step(sub_dt, cmd["thrust"], cmd["torque"], mission_cfg)

	xr_origin.global_position = physics.rel_pos
	xr_origin.global_basis = physics.attitude
	station.update_corridor_status(bool(tel["corridor_ok"]), bool(tel["speed_ok"]), sim_time)
	_redraw_trajectory()

	var adv: Dictionary = director.analyze_telemetry(tel, rec, sim_time)
	var callout_text: String = ai_override_line if sim_time < ai_override_until else str(adv["callout"])

	lbl_telemetry.text = (
		"HILL-FRAME TELEMETRY (420 km LEO)\n"
		+ "Range to Port:   %6.2f m\n"
		+ "Lateral Offset:  %6.2f m  [%s]\n"
		+ "Closing Rate:    %+6.2f m/s [%s]\n"
		+ "Attitude Error:  %5.1f deg [%s]\n"
		+ "RCS Propellant:  %5.1f kg (%.0f%%)\n"
		+ "Total Delta-V:   %5.2f m/s\n"
		+ "Guidance Vector: %s"
	) % [
		float(tel["z_m"]),
		float(tel["lat_err_m"]), "OK" if bool(tel["corridor_ok"]) else "DRIFT",
		float(tel["closing_ms"]), "OK" if bool(tel["speed_ok"]) else "FAST",
		float(tel["ang_err_deg"]), "OK" if bool(tel["att_ok"]) else "SKEW",
		float(tel["fuel_kg"]), float(tel["fuel_pct"]),
		float(tel["delta_v"]),
		str(adv["burn"]),
	]
	lbl_guidance.text = "[%s] %s" % [str(adv["risk"]), callout_text]

	if bool(tel["docked"]):
		lbl_banner.text = "%s\nSCORE: %d / 100  —  Press [M] for Next Mission" % [str(tel["dock_grade"]), int(tel["dock_score"])]
	elif str(tel["dock_grade"]) != "":
		lbl_banner.text = str(tel["dock_grade"])
	else:
		lbl_banner.text = ""

	if capture_demo:
		_maybe_capture_shots(tel)


func _maybe_capture_shots(tel: Dictionary) -> void:
	var z_m: float = float(tel.get("z_m", 99.0))
	if not captured_shots.has("approach") and sim_time > 1.2:
		captured_shots["approach"] = true
		_save_shot("01_vbar_approach.png")
	elif not captured_shots.has("gate") and z_m < 9.0:
		captured_shots["gate"] = true
		_save_shot("02_final_gate.png")
	elif bool(tel.get("docked")):
		post_dock_frames += 1
		if post_dock_frames == 3 and not captured_shots.has("docked"):
			captured_shots["docked"] = true
			_save_shot("03_hard_capture.png")
			get_tree().quit(0)
	elif sim_time > 95.0:
		print("[capture-demo] timeout z=", z_m, " docked=", tel.get("docked"), " grade=", tel.get("dock_grade"))
		_save_shot("03_hard_capture.png")
		get_tree().quit(0)


func _save_shot(fname: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://media")
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png("res://media/" + fname)


func _redraw_trajectory() -> void:
	trajectory_mesh.clear_surfaces()
	var pts: PackedVector3Array = physics.predict_trajectory(24, 0.55)
	if pts.size() < 2:
		return
	trajectory_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in pts:
		trajectory_mesh.surface_add_vertex(p)
	trajectory_mesh.surface_end()
