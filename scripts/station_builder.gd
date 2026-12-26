class_name StationBuilder
extends Node3D
## Procedurally constructs the 3D Solaris Orbital Station, Earth horizon limb, starfield,
## and luminous docking corridor guides in pure Godot 4.8 Mobile XR geometry (zero external assets).

var ring_lights: Array[StandardMaterial3D] = []
var guide_rings: Array[MeshInstance3D] = []
var earth_mesh: MeshInstance3D
var station_root: Node3D


func build_environment() -> void:
	station_root = Node3D.new()
	station_root.name = "SolarisStation"
	add_child(station_root)

	_build_lighting()
	_build_starfield()
	_build_earth_horizon()
	_build_station_modules()
	_build_docking_corridor()


func _make_mat(col: Color, metallic: float = 0.35, rough: float = 0.42, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_e
	return m


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_energy = 2.4
	sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)

	var earthshine := DirectionalLight3D.new()
	earthshine.light_color = Color(0.28, 0.58, 1.0)
	earthshine.light_energy = 0.65
	earthshine.rotation_degrees = Vector3(68.0, -135.0, 0.0)
	add_child(earthshine)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.012, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.22, 0.38)
	env.ambient_light_energy = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.25
	env_node.environment = env
	add_child(env_node)


func _build_starfield() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270201
	var im := ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.use_point_size = true
	mat.point_size = 2.4
	mi.material_override = mat

	im.surface_begin(Mesh.PRIMITIVE_POINTS)
	for i in range(900):
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var b: float = rng.randf_range(0.45, 1.0)
		var tint := Color(b, b * rng.randf_range(0.92, 1.0), b * rng.randf_range(0.88, 1.0))
		im.surface_set_color(tint)
		im.surface_add_vertex(dir * rng.randf_range(260.0, 420.0))
	im.surface_end()
	add_child(mi)


func _build_earth_horizon() -> void:
	earth_mesh = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 220.0
	sph.height = 440.0
	sph.radial_segments = 48
	sph.rings = 24
	earth_mesh.mesh = sph
	earth_mesh.position = Vector3(-95.0, -238.0, -140.0)
	earth_mesh.material_override = _make_mat(
		Color(0.09, 0.28, 0.62), 0.08, 0.72, Color(0.05, 0.22, 0.52), 0.35
	)
	add_child(earth_mesh)

	var atmo := MeshInstance3D.new()
	var asph := SphereMesh.new()
	asph.radius = 224.5
	asph.height = 449.0
	atmo.mesh = asph
	atmo.position = earth_mesh.position
	var amat := StandardMaterial3D.new()
	amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	amat.albedo_color = Color(0.24, 0.66, 1.0, 0.14)
	amat.emission_enabled = true
	amat.emission = Color(0.20, 0.58, 1.0)
	amat.emission_energy_multiplier = 0.85
	amat.cull_mode = BaseMaterial3D.CULL_FRONT
	atmo.material_override = amat
	add_child(atmo)


func _build_station_modules() -> void:
	var hull_white := _make_mat(Color(0.86, 0.89, 0.93), 0.25, 0.38)
	var hull_gold := _make_mat(Color(0.85, 0.66, 0.22), 0.82, 0.26)
	var hull_dark := _make_mat(Color(0.18, 0.22, 0.29), 0.65, 0.35)
	var solar_mat := _make_mat(Color(0.07, 0.18, 0.44), 0.78, 0.22, Color(0.04, 0.12, 0.32), 0.28)
	var beacon_cyan := _make_mat(Color(0.2, 0.95, 1.0), 0.0, 0.2, Color(0.15, 0.92, 1.0), 2.8)
	ring_lights.append(beacon_cyan)

	# Docking adapter collar facing +Z (at origin z = 0)
	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.45
	cm.bottom_radius = 1.65
	cm.height = 2.4
	collar.mesh = cm
	collar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	collar.position = Vector3(0.0, 0.0, -1.2)
	collar.material_override = hull_dark
	station_root.add_child(collar)

	# Glowing docking target torus right at z = 0
	var target_ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.15
	tm.outer_radius = 1.42
	target_ring.mesh = tm
	target_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	target_ring.position = Vector3(0.0, 0.0, 0.0)
	target_ring.material_override = beacon_cyan
	station_root.add_child(target_ring)

	# Alignment cross-target (COAS optical reticle)
	for axis_rot in [0.0, 90.0]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.2, 0.07, 0.06)
		bar.mesh = bm
		bar.rotation_degrees = Vector3(0.0, 0.0, axis_rot)
		bar.position = Vector3(0.0, 0.0, -0.05)
		bar.material_override = _make_mat(Color(0.95, 0.85, 0.25), 0.1, 0.3, Color(1.0, 0.8, 0.1), 1.6)
		station_root.add_child(bar)

	# Primary habitation core
	var core := MeshInstance3D.new()
	var core_m := CylinderMesh.new()
	core_m.top_radius = 2.6
	core_m.bottom_radius = 2.6
	core_m.height = 14.0
	core.mesh = core_m
	core.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	core.position = Vector3(0.0, 0.0, -9.4)
	core.material_override = hull_white
	station_root.add_child(core)

	# Gold thermal foil node
	var node_mod := MeshInstance3D.new()
	var nm := SphereMesh.new()
	nm.radius = 3.1
	nm.height = 6.2
	node_mod.mesh = nm
	node_mod.position = Vector3(0.0, 0.0, -16.5)
	node_mod.material_override = hull_gold
	station_root.add_child(node_mod)

	# Main structural truss spanning X (-26m to +26m)
	var truss := MeshInstance3D.new()
	var trm := BoxMesh.new()
	trm.size = Vector3(52.0, 1.3, 1.3)
	truss.mesh = trm
	truss.position = Vector3(0.0, 0.0, -11.5)
	truss.material_override = hull_dark
	station_root.add_child(truss)

	# 4 Pairs of Photovoltaic Solar Wing Arrays
	for side in [-1.0, 1.0]:
		for offset in [12.0, 21.5]:
			for wing_y in [-6.8, 6.8]:
				var wing := MeshInstance3D.new()
				var wm := BoxMesh.new()
				wm.size = Vector3(5.4, 11.2, 0.12)
				wing.mesh = wm
				wing.position = Vector3(side * offset, wing_y, -11.5)
				wing.material_override = solar_mat
				station_root.add_child(wing)


func _build_docking_corridor() -> void:
	# Spatial laser corridor rings along +Z so pilot sees alignment in stereoscopic XR depth
	for i in range(1, 7):
		var z_dist: float = i * 6.5
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.65 + i * 0.26
		tm.outer_radius = tm.inner_radius + 0.055
		ring.mesh = tm
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		ring.position = Vector3(0.0, 0.0, z_dist)
		var mat := _make_mat(Color(0.1, 0.85, 0.95), 0.0, 0.2, Color(0.1, 0.85, 0.95), 1.3)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.45
		ring.material_override = mat
		add_child(ring)
		guide_rings.append(ring)


func update_corridor_status(corridor_ok: bool, speed_ok: bool, t: float) -> void:
	var col := Color(0.15, 0.98, 0.62) if (corridor_ok and speed_ok) else Color(1.0, 0.35, 0.22)
	for i in range(guide_rings.size()):
		var mat := guide_rings[i].material_override as StandardMaterial3D
		if mat:
			var pulse: float = 0.75 + 0.55 * sin(t * 3.5 - i * 0.7)
			mat.emission = col
			mat.emission_energy_multiplier = pulse * 1.4
			mat.albedo_color = Color(col.r, col.g, col.b, 0.35)
	if earth_mesh:
		earth_mesh.rotate_y(0.002 * 0.016)
