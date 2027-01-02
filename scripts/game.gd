extends Node3D

const VehicleScript = preload("res://scripts/vehicle.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const GroundShader = preload("res://shaders/ground.gdshader")
const WaterShader = preload("res://shaders/water.gdshader")
const MudShader = preload("res://shaders/mud.gdshader")
const DirtAlbedo = preload("res://assets/textures/pbr_ground/dirt_albedo.png")
const GrassAlbedo = preload("res://assets/textures/pbr_ground/grass_albedo.png")
const DirtNormal = preload("res://assets/textures/pbr_ground/dirt_normal.png")
const GrassNormal = preload("res://assets/textures/pbr_ground/grass_normal.png")
const DirtRoughness = preload("res://assets/textures/pbr_ground/dirt_roughness.png")
const GrassRoughness = preload("res://assets/textures/pbr_ground/grass_roughness.png")
const MudAlbedo = preload("res://assets/textures/pbr_ground/mud_albedo.png")
const MudNormal = preload("res://assets/textures/pbr_ground/mud_normal.png")
const MudRoughness = preload("res://assets/textures/pbr_ground/mud_roughness.png")
const RockAlbedo = preload("res://assets/textures/pbr_ground/rock_albedo.png")
const RockNormal = preload("res://assets/textures/pbr_ground/rock_normal.png")
const RockRoughness = preload("res://assets/textures/pbr_ground/rock_roughness.png")
const SEGMENT_LENGTH := 10.0
const GENERATE_AHEAD := 115.0
const KEEP_BEHIND := 190.0
const CHECKPOINT_DISTANCE := 500.0
# Enable temporarily to replay the same procedural terrain and pickup layout.
const PHYSICS_TEST_MODE: bool = false
const PHYSICS_TEST_SEED: int = 20261231
const SOFT_BRIDGE_INTERVAL: float = 420.0
const SOFT_BRIDGE_START: float = 240.0
const SOFT_BRIDGE_MIN_LENGTH: float = 30.0
const SOFT_BRIDGE_MAX_LENGTH: float = 60.0
const SOFT_BRIDGE_PLANK_COUNT: int = 40

var vehicle: RigidBody3D
var terrain_root: Node3D
var pickup_root: Node3D
var distance_label: Label
var speed_label: Label
var rpm_label: Label
var fuel_bar: ProgressBar
var turbo_bar: ProgressBar
var coins_label: Label
var checkpoint_label: Label
var status_label: Label
var reset_button: Button
var menu_layer: CanvasLayer
var game_over_panel: PanelContainer
var garage_panel: PanelContainer
var menu_panel: PanelContainer
var segment_material: StandardMaterial3D
var terrain_materials: Array[ShaderMaterial] = []
var terrain_side_material: ShaderMaterial
var grass_tuft_materials: Array[StandardMaterial3D] = []
var tree_trunk_materials: Array[StandardMaterial3D] = []
var tree_leaf_materials: Array[StandardMaterial3D] = []
var dirt_ground_texture: Texture2D
var grass_ground_texture: Texture2D
var dirt_normal_texture: Texture2D
var grass_normal_texture: Texture2D
var dirt_roughness_texture: Texture2D
var grass_roughness_texture: Texture2D
var mud_albedo_texture: Texture2D
var mud_normal_texture: Texture2D
var mud_roughness_texture: Texture2D
var rock_albedo_texture: Texture2D
var rock_normal_texture: Texture2D
var rock_roughness_texture: Texture2D
var rng := RandomNumberGenerator.new()
var weather_rng := RandomNumberGenerator.new()
var next_x := -20.0
var terrain_y := 0.0
var terrain_slope := 0.0
var run_distance := 0.0
var best_distance := 0.0
var coins := 0
var run_coins := 0
var fuel := 100.0
var fuel_capacity := 100.0
var next_fuel_pickup_x: float = 400.0
var checkpoint_next := CHECKPOINT_DISTANCE
var checkpoint_bonus := 25
var run_active := false
var game_finished := false
var save := ConfigFile.new()
var save_dirty: bool = false
var save_elapsed: float = 0.0
var language_code: String = "en"
var upgrades := {"engine": 0, "suspension": 0, "tires": 0, "fuel": 0}
var upgrade_costs := {"engine": 100, "suspension": 100, "tires": 100, "fuel": 100}
var upgrade_labels := {}
var touch_layer: CanvasLayer
var surface_hazards: Array[Dictionary] = []
var soft_bridge_planks: Array[Dictionary] = []
var soft_bridge_rope_segments: Array[Dictionary] = []
var soft_bridge_sections: Array[Dictionary] = []
var mud_material: ShaderMaterial
var water_material: ShaderMaterial
var bridge_material: StandardMaterial3D
var rock_material: StandardMaterial3D
var trail_width_current: float = 6.0
var trail_width_target: float = 6.0
var trail_width_change_countdown: int = 0
var tire_mark_timer: float = 0.0
var tire_mark_nodes: Array[MeshInstance3D] = []
var tire_mark_material: StandardMaterial3D
var dust_particles: Array[CPUParticles3D] = []
var splash_particles: Array[CPUParticles3D] = []
var nearby_terrain_bases: Array[Dictionary] = []
var world_environment: Environment
var sky_visual: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var rain_particles: CPUParticles3D
var environment_clock: float = 105.0
var weather_clock: float = 0.0
var weather_initialized: bool = false
var weather_target: float = 0.0
var rain_strength: float = 0.0
var vehicle_mud: float = 0.0
var vehicle_dust: float = 0.0
var vehicle_water_stains: float = 0.0
var backdrop_sky: ColorRect
var backdrop_far: Polygon2D
var backdrop_mid: Polygon2D
var backdrop_near: Polygon2D
var backdrop_material: StandardMaterial3D


func _ready() -> void:
	# Keep weather rolls independent so changing weather never shifts procedural terrain.
	weather_rng.randomize()
	# Run after the vehicle so bridge deformation reads suspension loads from this physics tick.
	process_physics_priority = 1
	_load_save()
	_setup_environment()
	terrain_root = Node3D.new()
	terrain_root.name = "GeneratedTerrain"
	add_child(terrain_root)
	pickup_root = Node3D.new()
	pickup_root.name = "Pickups"
	add_child(pickup_root)
	segment_material = StandardMaterial3D.new()
	segment_material.albedo_texture = _build_dirt_texture()
	segment_material.uv1_triplanar = true
	segment_material.uv1_scale = Vector3(0.22, 0.22, 0.22)
	segment_material.roughness = 1.0
	dirt_ground_texture = _prepare_ground_texture(DirtAlbedo)
	grass_ground_texture = _prepare_ground_texture(GrassAlbedo)
	dirt_normal_texture = _prepare_ground_texture(DirtNormal)
	grass_normal_texture = _prepare_ground_texture(GrassNormal)
	dirt_roughness_texture = _prepare_ground_texture(DirtRoughness)
	grass_roughness_texture = _prepare_ground_texture(GrassRoughness)
	mud_albedo_texture = MudAlbedo
	mud_normal_texture = MudNormal
	mud_roughness_texture = MudRoughness
	rock_albedo_texture = RockAlbedo
	rock_normal_texture = RockNormal
	rock_roughness_texture = RockRoughness
	print("[PBR] Ground shader textures loaded | dirt: ", dirt_ground_texture.get_size(), " | grass: ", grass_ground_texture.get_size())
	# The top surface and exposed slab sides share one stylized soil shader,
	# keeping the whole terrain in a single cohesive art direction.
	terrain_side_material = ShaderMaterial.new()
	terrain_side_material.shader = GroundShader
	terrain_side_material.set_shader_parameter("side_surface", true)
	terrain_side_material.set_shader_parameter("grass_albedo", grass_ground_texture)
	terrain_side_material.set_shader_parameter("texture_tile_scale", 0.20)
	for grass_color: Color in [Color(0.23, 0.32, 0.16), Color(0.26, 0.33, 0.17), Color(0.21, 0.29, 0.15)]:
		var grass_material := StandardMaterial3D.new()
		grass_material.albedo_color = grass_color
		grass_material.roughness = 1.0
		grass_tuft_materials.append(grass_material)
	for trunk_color: Color in [Color(0.24, 0.18, 0.13), Color(0.29, 0.21, 0.14)]:
		var trunk_material := StandardMaterial3D.new()
		trunk_material.albedo_color = trunk_color
		trunk_material.roughness = 1.0
		tree_trunk_materials.append(trunk_material)
	for leaf_color: Color in [Color(0.19, 0.28, 0.16), Color(0.23, 0.30, 0.17), Color(0.17, 0.25, 0.15), Color(0.26, 0.31, 0.18)]:
		var leaf_material := StandardMaterial3D.new()
		leaf_material.albedo_color = leaf_color
		leaf_material.roughness = 1.0
		tree_leaf_materials.append(leaf_material)
	mud_material = ShaderMaterial.new()
	mud_material.shader = MudShader
	mud_material.set_shader_parameter("puddle_surface", false)
	tire_mark_material = StandardMaterial3D.new()
	tire_mark_material.albedo_color = Color(0.12, 0.075, 0.045, 0.34)
	tire_mark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tire_mark_material.roughness = 1.0
	water_material = ShaderMaterial.new()
	water_material.shader = WaterShader
	bridge_material = StandardMaterial3D.new()
	bridge_material.albedo_color = Color(0.34, 0.22, 0.12)
	bridge_material.roughness = 0.95
	rock_material = _build_pbr_material(rock_albedo_texture, rock_normal_texture, rock_roughness_texture, 0.82, Vector3(0.72, 0.72, 0.72))
	if PHYSICS_TEST_MODE:
		rng.seed = PHYSICS_TEST_SEED
	else:
		rng.randomize()
	_generate_until(GENERATE_AHEAD)
	_create_vehicle()
	_setup_hud()
	_setup_touch_controls()
	_show_main_menu()


func _process(delta: float) -> void:
	_update_environment_cycle(delta)
	if save_dirty:
		save_elapsed += delta
		if save_elapsed >= 10.0:
			_save_game()
	if not run_active or not is_instance_valid(vehicle):
		return
	run_distance = maxf(0.0, vehicle.global_position.x)
	var throttle := Input.get_action_strength("accelerate")
	var uphill_grade := 0.0
	if is_instance_valid(vehicle) and vehicle.grounded_wheels > 0:
		var ground_normal: Vector3 = vehicle.last_ground_normal.normalized()
		uphill_grade = clampf(-ground_normal.x / maxf(ground_normal.y, 0.25), 0.0, 1.8)
	# Cruising costs little; throttle, wheelspin and steep uphill load consume more.
	var fuel_load: float = 0.32 + throttle * (0.72 + uphill_grade * 1.65 + vehicle.slip_amount * 0.55)
	var distance_factor: float = 1.0 + run_distance / 6500.0
	fuel = maxf(0.0, fuel - delta * fuel_load * distance_factor)
	_generate_until(vehicle.global_position.x + GENERATE_AHEAD)
	_update_nearby_terrain_bases()
	_collect_nearby_pickups()
	_cleanup_terrain(vehicle.global_position.x - KEEP_BEHIND)
	_update_hud()
	if run_distance >= checkpoint_next:
		_reach_checkpoint()
	if fuel <= 0.0:
		_end_run("OUT OF FUEL")
	if vehicle.global_position.y < -18.0:
		_end_run("LOST IN THE VALLEY")


func _physics_process(delta: float) -> void:
	_update_soft_bridges(delta)
	_check_bridge_lane_fall()
	_update_vehicle_surface()
	_update_visual_effects(delta)


func _check_bridge_lane_fall() -> void:
	if not is_instance_valid(vehicle):
		return
	# The vehicle may roll sideways only while its chassis is over a soft bridge.
	vehicle.bridge_roll_enabled = false
	if not run_active:
		return
	var vehicle_position: Vector3 = vehicle.global_position
	for bridge in soft_bridge_sections:
		var bridge_start: float = float(bridge["start_x"])
		var bridge_end: float = float(bridge["end_x"])
		if vehicle_position.x < bridge_start - 1.0 or vehicle_position.x > bridge_end + 1.0:
			continue
		vehicle.bridge_roll_enabled = true
		var bridge_length: float = maxf(bridge_end - bridge_start, 0.001)
		var progress: float = clampf((vehicle_position.x - bridge_start) / bridge_length, 0.0, 1.0)
		var deck_y: float = lerpf(float(bridge["start_y"]), float(bridge["end_y"]), progress)
		# Do not fail while airborne above the bridge. End the run only after
		# the vehicle has visibly dropped below the deck after losing support.
		if vehicle_position.y < deck_y - 0.65:
			_end_run("FELL OFF BRIDGE")
		return


func _update_vehicle_surface() -> void:
	if not is_instance_valid(vehicle):
		return
	var wheel_grips: Array[float] = [1.0, 1.0, 1.0, 1.0]
	var wheel_drags: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for wheel_index in range(vehicle.wheel_contact_points.size()):
		if vehicle.wheel_normal_load[wheel_index] <= 0.5:
			continue
		var contact_point: Vector3 = vehicle.wheel_contact_points[wheel_index]
		var contact_normal: Vector3 = vehicle.wheel_contact_normals[wheel_index]
		for hazard in surface_hazards:
			var x_start: float = float(hazard["x_start"])
			var x_end: float = float(hazard["x_end"])
			if contact_point.x < x_start or contact_point.x > x_end:
				continue
			var progress: float = clampf((contact_point.x - x_start) / maxf(x_end - x_start, 0.001), 0.0, 1.0)
			var ground_y: float = lerpf(float(hazard["y_start"]), float(hazard["y_end"]), progress)
			var expected_contact_y: float = ground_y + contact_normal.y * 0.36
			if absf(contact_point.y - expected_contact_y) <= 0.7:
				wheel_grips[wheel_index] = float(hazard["grip"])
				wheel_drags[wheel_index] = float(hazard["drag"])
				break
	vehicle.set("wheel_surface_grip", wheel_grips)
	vehicle.set("wheel_surface_drag", wheel_drags)


func _update_soft_bridges(delta: float) -> void:
	if soft_bridge_planks.is_empty():
		return

	# Keep a compact list of valid boards so every calculation pass uses the
	# same indices, even if a board was removed while terrain is being cleaned.
	var active_planks: Array[Dictionary] = []
	for plank_data in soft_bridge_planks:
		var plank_ref: Variant = plank_data.get("body")
		if not is_instance_valid(plank_ref) or plank_ref.is_queued_for_deletion():
			continue
		var plank: AnimatableBody3D = plank_ref as AnimatableBody3D
		if plank == null:
			continue
		active_planks.append(plank_data)
	soft_bridge_planks = active_planks
	if active_planks.is_empty():
		return

	# Pass 1: calculate the load target for every board. Both wheel and board
	# positions are read in world space to avoid relying on parent transforms.
	var raw_targets: Array[float] = []
	for plank_data in active_planks:
		var plank_ref: AnimatableBody3D = plank_data["body"] as AnimatableBody3D
		var plank_world_x: float = plank_ref.global_position.x
		var target_displacement: float = 0.0
		if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion():
			for wheel_index in range(vehicle.wheel_contact_points.size()):
				var wheel_load: float = vehicle.wheel_normal_load[wheel_index]
				if wheel_load <= 0.5:
					continue
				var wheel_x: float = vehicle.wheel_contact_points[wheel_index].x
				var distance_from_wheel: float = absf(wheel_x - plank_world_x)
				var wheel_load_factor: float = clampf(wheel_load / 5.0, 0.0, 1.0)
				var wheel_influence: float = 0.62 * wheel_load_factor * exp(-pow(distance_from_wheel / 3.5, 2.0))
				target_displacement += wheel_influence
		raw_targets.append(clampf(target_displacement, 0.0, 0.68))

	# Pass 2: smooth the spatial target while retaining the existing supported
	# ends that made the transition back to fixed terrain visually continuous.
	var smoothed_targets: Array[float] = []
	for i in range(active_planks.size()):
		var neighbor_total: float = raw_targets[i] * 0.6
		var neighbor_weight: float = 0.6
		if i > 0:
			neighbor_total += raw_targets[i - 1] * 0.2
			neighbor_weight += 0.2
		if i < raw_targets.size() - 1:
			neighbor_total += raw_targets[i + 1] * 0.2
			neighbor_weight += 0.2
		var target_displacement: float = neighbor_total / neighbor_weight
		var edge_distance: int = mini(i, raw_targets.size() - 1 - i)
		var edge_support: float = lerpf(0.15, 1.0, smoothstep(0.0, 4.0, float(edge_distance)))
		smoothed_targets.append(target_displacement * edge_support)

	# Pass 3: integrate all springs from the same previous-frame snapshot.
	# This keeps neighbor coupling symmetric instead of depending on loop order.
	var previous_displacements: Array[float] = []
	for plank_data in active_planks:
		previous_displacements.append(float(plank_data["displacement"]))

	var vehicle_speed: float = absf(vehicle.linear_velocity.x) if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion() else 0.0
	var instant_blend: float = clampf((vehicle_speed - 6.0) / 22.0, 0.0, 0.65)
	var next_displacements: Array[float] = []
	var next_velocities: Array[float] = []
	var pre_limit_displacements: Array[float] = []
	for i in range(active_planks.size()):
		var plank_data: Dictionary = active_planks[i]
		var displacement: float = previous_displacements[i]
		var spring_velocity: float = float(plank_data["velocity"])
		var neighbor_total: float = displacement
		var neighbor_weight: float = 1.0
		if i > 0:
			neighbor_total += previous_displacements[i - 1]
			neighbor_weight += 1.0
		if i < active_planks.size() - 1:
			neighbor_total += previous_displacements[i + 1]
			neighbor_weight += 1.0
		var neighbor_displacement: float = neighbor_total / neighbor_weight
		var spring_acceleration: float = (smoothed_targets[i] - displacement) * 45.0 - spring_velocity * 12.5 + (neighbor_displacement - displacement) * 4.0
		spring_velocity += spring_acceleration * delta
		displacement = clampf(displacement + spring_velocity * delta, 0.0, 0.68)
		# At higher speeds, let part of the local load target affect the deck
		# in the same tick. Keep unloaded boards on their natural spring recovery.
		var board_instant_blend: float = instant_blend * clampf(smoothed_targets[i] / 0.25, 0.0, 1.0)
		displacement = lerpf(displacement, smoothed_targets[i], board_instant_blend)
		spring_velocity *= 1.0 - board_instant_blend * 0.75
		next_displacements.append(displacement)
		next_velocities.append(spring_velocity)
		pre_limit_displacements.append(displacement)

	# Pass 4: constrain adjacent height differences. Pair corrections are
	# symmetric in the bridge interior; the two end boards stay anchored to
	# preserve the already-correct joins with fixed terrain.
	var bridge_spacing: float = 1.0
	if active_planks.size() > 1:
		var first_plank_x: float = float(active_planks[0]["x"])
		var second_plank_x: float = float(active_planks[1]["x"])
		bridge_spacing = absf(second_plank_x - first_plank_x)
	var max_neighbor_step: float = clampf(bridge_spacing * 0.055, 0.045, 0.065)
	for pass_index in range(4):
		for i in range(next_displacements.size() - 1):
			var left_displacement: float = next_displacements[i]
			var right_displacement: float = next_displacements[i + 1]
			var difference: float = right_displacement - left_displacement
			var excess: float = absf(difference) - max_neighbor_step
			if excess <= 0.0:
				continue
			var correction: float = excess * 0.5
			if i == 0:
				# Keep the entrance board fixed; move only its inner neighbor.
				next_displacements[i + 1] = left_displacement + signf(difference) * max_neighbor_step
			elif i + 1 == next_displacements.size() - 1:
				# Keep the exit board fixed for the same terrain-join reason.
				next_displacements[i] = right_displacement - signf(difference) * max_neighbor_step
			else:
				next_displacements[i] += correction * signf(difference)
				next_displacements[i + 1] -= correction * signf(difference)
		# Sweep back in the opposite direction to avoid a left-to-right bias.
		for i in range(next_displacements.size() - 2, -1, -1):
			var left_displacement: float = next_displacements[i]
			var right_displacement: float = next_displacements[i + 1]
			var difference: float = right_displacement - left_displacement
			var excess: float = absf(difference) - max_neighbor_step
			if excess <= 0.0:
				continue
			var correction: float = excess * 0.5
			if i == 0:
				next_displacements[i + 1] = left_displacement + signf(difference) * max_neighbor_step
			elif i + 1 == next_displacements.size() - 1:
				next_displacements[i] = right_displacement - signf(difference) * max_neighbor_step
			else:
				next_displacements[i] += correction * signf(difference)
				next_displacements[i + 1] -= correction * signf(difference)

	# Reconcile spring velocity with the position correction introduced by
	# the limiter. This reduces motion that would immediately fight the clamp.
	for i in range(next_velocities.size()):
		var correction: float = next_displacements[i] - pre_limit_displacements[i]
		if absf(correction) <= 0.00001:
			continue
		var correction_speed: float = clampf(correction / maxf(delta, 0.0001), -4.0, 4.0)
		var alignment: float = clampf(absf(correction) / maxf(max_neighbor_step, 0.001), 0.0, 1.0) * 0.35
		var aligned_velocity: float = lerpf(next_velocities[i], correction_speed, alignment)
		if correction * aligned_velocity < 0.0:
			aligned_velocity *= 0.35
		next_velocities[i] = aligned_velocity

	# Apply the exact same final height profile to each collider and its mesh.
	for i in range(active_planks.size()):
		var plank_data: Dictionary = active_planks[i]
		var plank: AnimatableBody3D = plank_data["body"] as AnimatableBody3D
		var displacement: float = clampf(next_displacements[i], 0.0, 0.68)
		plank.position.y = float(plank_data["base_y"]) - displacement
		plank_data["displacement"] = displacement
		plank_data["velocity"] = next_velocities[i]

	var retained_ropes: Array[Dictionary] = []
	for rope_data in soft_bridge_rope_segments:
		var cable_ref: Variant = rope_data.get("mesh")
		var start_ref: Variant = rope_data.get("start")
		var end_ref: Variant = rope_data.get("end")
		if not is_instance_valid(cable_ref) or cable_ref.is_queued_for_deletion():
			continue
		if not is_instance_valid(start_ref) or start_ref.is_queued_for_deletion():
			continue
		if not is_instance_valid(end_ref) or end_ref.is_queued_for_deletion():
			continue
		var cable: MeshInstance3D = cable_ref as MeshInstance3D
		var start_plank: AnimatableBody3D = start_ref as AnimatableBody3D
		var end_plank: AnimatableBody3D = end_ref as AnimatableBody3D
		if cable == null or start_plank == null or end_plank == null:
			continue
		var side: float = float(rope_data["side"])
		var rope_start: Vector3 = start_plank.position + Vector3(0.0, 0.08, side * 1.3)
		var rope_end: Vector3 = end_plank.position + Vector3(0.0, 0.08, side * 1.3)
		var rope_vector: Vector3 = rope_end - rope_start
		var rope_length: float = rope_vector.length()
		cable.position = (rope_start + rope_end) * 0.5
		cable.quaternion = Quaternion(Vector3.UP, rope_vector.normalized())
		cable.scale = Vector3.ONE
		cable.scale.y = rope_length * 0.5
		retained_ropes.append(rope_data)
	soft_bridge_rope_segments = retained_ropes


func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.42, 0.64)
	sky_material.sky_horizon_color = Color(0.66, 0.76, 0.82)
	sky_material.ground_bottom_color = Color(0.24, 0.27, 0.24)
	sky_material.ground_horizon_color = Color(0.58, 0.62, 0.56)
	sky_material.sun_angle_max = 32.0
	sky_material.use_debanding = true
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.79, 0.9)
	environment.ambient_light_energy = 0.76
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.69, 0.77, 0.81)
	environment.fog_density = 0.0020
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.03
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 0.92
	world.environment = environment
	world_environment = environment
	sky_visual = sky_material
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 0.12
	sun.shadow_blur = 0.8
	sun_light = sun
	add_child(sun)
	rain_particles = CPUParticles3D.new()
	rain_particles.name = "RainWeather"
	rain_particles.visibility_aabb = AABB(Vector3(-22.0, -14.0, -10.0), Vector3(44.0, 30.0, 20.0))
	rain_particles.amount = 420
	rain_particles.lifetime = 0.85
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(17.0, 0.1, 7.0)
	rain_particles.direction = Vector3(0.0, -1.0, 0.0)
	rain_particles.spread = 4.0
	rain_particles.initial_velocity_min = 19.0
	rain_particles.initial_velocity_max = 25.0
	rain_particles.gravity = Vector3(0.0, -3.0, 0.0)
	rain_particles.scale_amount_min = 0.70
	rain_particles.scale_amount_max = 1.0
	rain_particles.color = Color(0.76, 0.86, 0.98, 0.88)
	var rain_streak_mesh := BoxMesh.new()
	rain_streak_mesh.size = Vector3(0.018, 0.42, 0.018)
	var rain_streak_material := StandardMaterial3D.new()
	rain_streak_material.albedo_color = Color(0.72, 0.83, 0.96, 0.82)
	rain_streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_streak_mesh.material = rain_streak_material
	rain_particles.mesh = rain_streak_mesh
	rain_particles.emitting = false
	add_child(rain_particles)


func _update_environment_cycle(delta: float) -> void:
	environment_clock = fposmod(environment_clock + delta, 210.0)
	weather_clock += delta
	if not weather_initialized:
		weather_initialized = true
		var initial_weather_roll: float = weather_rng.randf()
		weather_target = 1.0 if initial_weather_roll < 0.32 else (0.58 if initial_weather_roll < 0.58 else 0.0)
		# Start clear and let the selected weather fade in naturally.
		rain_strength = 0.0
	if weather_clock >= 75.0:
		weather_clock = 0.0
		var weather_roll: float = rng.randf()
		# Rotate between rain, drizzle and dry spells instead of making rain almost constant.
		weather_target = 1.0 if weather_roll < 0.32 else (0.58 if weather_roll < 0.58 else 0.0)
	rain_strength = lerpf(rain_strength, weather_target, minf(delta * 0.42, 1.0))
	var day_phase: float = environment_clock / 210.0
	var sun_height: float = sin(day_phase * TAU - PI * 0.5)
	var daylight: float = clampf((sun_height + 0.16) / 0.72, 0.06, 1.0)
	var sunset_amount: float = 1.0 - clampf(absf(sun_height) * 3.0, 0.0, 1.0)
	if is_instance_valid(vehicle) and vehicle.has_method("set_headlights_enabled"):
		vehicle.call("set_headlights_enabled", daylight < 0.30)
	if is_instance_valid(sun_light):
		sun_light.light_energy = lerpf(0.12, 1.45, daylight) * (1.0 - rain_strength * 0.28)
		sun_light.light_color = Color(1.0, 0.61, 0.39).lerp(Color(1.0, 0.94, 0.82), 1.0 - sunset_amount * 0.82)
		sun_light.rotation_degrees = Vector3(-lerpf(-8.0, 72.0, day_phase), -32.0, 0.0)
	if is_instance_valid(world_environment):
		world_environment.ambient_light_energy = lerpf(0.22, 0.82, daylight) * (1.0 - rain_strength * 0.22)
		world_environment.fog_light_color = Color(0.34, 0.40, 0.47).lerp(Color(0.69, 0.77, 0.81), daylight)
		world_environment.fog_density = 0.0020 + rain_strength * 0.0014
	if is_instance_valid(backdrop_sky):
		backdrop_sky.color = Color(0.018, 0.028, 0.065).lerp(Color(0.43, 0.68, 0.86), daylight)
		if rain_strength > 0.05:
			backdrop_sky.color = backdrop_sky.color.lerp(Color(0.22, 0.28, 0.34), rain_strength * 0.62)
	if is_instance_valid(backdrop_far):
		backdrop_far.color = Color(0.035, 0.075, 0.10).lerp(Color(0.34, 0.48, 0.48), daylight)
		backdrop_mid.color = Color(0.025, 0.055, 0.065).lerp(Color(0.22, 0.37, 0.30), daylight)
		backdrop_near.color = Color(0.015, 0.035, 0.035).lerp(Color(0.13, 0.27, 0.16), daylight)
	if is_instance_valid(sky_visual):
		sky_visual.sky_top_color = Color(0.025, 0.045, 0.10).lerp(Color(0.22, 0.42, 0.64), daylight)
		sky_visual.sky_horizon_color = Color(0.08, 0.10, 0.17).lerp(Color(0.66, 0.76, 0.82), daylight)
		if rain_strength > 0.05:
			sky_visual.sky_top_color = sky_visual.sky_top_color.lerp(Color(0.20, 0.25, 0.31), rain_strength * 0.72)
			sky_visual.sky_horizon_color = sky_visual.sky_horizon_color.lerp(Color(0.42, 0.48, 0.53), rain_strength * 0.72)
	if is_instance_valid(backdrop_material):
		var backdrop_tint := Color(0.16, 0.20, 0.31).lerp(Color.WHITE, daylight)
		backdrop_material.albedo_color = backdrop_tint.lerp(Color(0.55, 0.61, 0.66), rain_strength * 0.58)
	if is_instance_valid(rain_particles):
		rain_particles.emitting = run_active and rain_strength > 0.12
		if is_instance_valid(vehicle):
			rain_particles.global_position = vehicle.global_position + Vector3(0.0, 7.5, 0.0)


func _generate_until(target_x: float) -> void:
	while next_x < target_x:
		# Layered terrain: broad hills, short bumps, nested dips and occasional
		# sharp crests. The profile keeps changing so the route is not one long climb.
		var difficulty := clampf(maxf(next_x, 0.0) / 1500.0, 0.0, 1.0)
		var bridge_section: float = fposmod(next_x, SOFT_BRIDGE_INTERVAL)
		var bridge_cycle_start: float = floorf(next_x / SOFT_BRIDGE_INTERVAL) * SOFT_BRIDGE_INTERVAL
		var bridge_start_x: float = bridge_cycle_start + SOFT_BRIDGE_START
		# Use a deterministic per-cycle variation so generation remains stable
		# even when terrain is created in several smaller batches.
		var bridge_variation: float = absf(sin(bridge_cycle_start * 0.017 + 1.3))
		var bridge_length: float = SOFT_BRIDGE_MIN_LENGTH + float(roundi(bridge_variation * ((SOFT_BRIDGE_MAX_LENGTH - SOFT_BRIDGE_MIN_LENGTH) / 10.0))) * 10.0
		# Shuffle the three lanes once per group of three bridge cycles.
		# This guarantees that successive bridges do not all land in the center,
		# while the seeded order remains stable during incremental generation.
		var bridge_cycle_index: int = roundi(bridge_cycle_start / SOFT_BRIDGE_INTERVAL)
		var bridge_group_index: int = floori(float(bridge_cycle_index) / 3.0)
		var bridge_lane_order: Array[int] = [0, 1, 2]
		var bridge_lane_rng := RandomNumberGenerator.new()
		bridge_lane_rng.seed = bridge_group_index * 7919 + 104729
		for lane_shuffle_index in range(2, 0, -1):
			var swap_index: int = bridge_lane_rng.randi_range(0, lane_shuffle_index)
			var swap_lane: int = bridge_lane_order[lane_shuffle_index]
			bridge_lane_order[lane_shuffle_index] = bridge_lane_order[swap_index]
			bridge_lane_order[swap_index] = swap_lane
		# Keep the first bridge of each group off-center so the lane change is
		# immediately visible during a test run.
		if bridge_lane_order[0] == 1:
			var side_lane: int = bridge_lane_order[1]
			bridge_lane_order[1] = bridge_lane_order[0]
			bridge_lane_order[0] = side_lane
		var bridge_lane_index: int = bridge_lane_order[posmod(bridge_cycle_index, 3)]
		var bridge_lane_z: float = float(bridge_lane_index - 1) * 2.20
		var in_soft_bridge: bool = bridge_section >= SOFT_BRIDGE_START and bridge_section < SOFT_BRIDGE_START + bridge_length
		var in_bridge_approach: bool = next_x >= bridge_start_x - 40.0 and next_x < bridge_start_x
		if next_x < 70.0:
			terrain_slope = 0.0
		else:
			var broad := sin(next_x / (48.0 - difficulty * 9.0)) * (0.34 + difficulty * 0.24)
			var medium := sin(next_x / (15.0 - difficulty * 2.0) + 0.8) * (0.18 + difficulty * 0.12)
			var bumps := sin(next_x / 6.8 + 1.4) * (0.08 + difficulty * 0.07)
			var target_slope := broad + medium + bumps + rng.randf_range(-0.022, 0.022)
			# A repeating challenge sequence: steep climb, sharp crest, deep valley,
			# then a steep downhill and closely spaced rolling bumps.
			var section := fposmod(next_x, 420.0)
			if section > 55.0 and section < 125.0:
				target_slope += 0.12 + difficulty * 0.08
			elif section > 125.0 and section < 155.0:
				target_slope -= 0.28 + difficulty * 0.12
			elif section > 155.0 and section < 215.0:
				target_slope -= 0.18 + difficulty * 0.12
			elif section > 215.0 and section < 260.0:
				target_slope += 0.26 + difficulty * 0.18
			elif section > 300.0 and section < 365.0:
				target_slope += sin((section - 300.0) / 7.0) * (0.20 + difficulty * 0.12)
			if in_bridge_approach:
				# Build a deliberate climb toward the bridge crest. Smoothly blend
				# the procedural profile into a steeper approach over the last 40 m.
				var approach_progress: float = clampf((next_x - (bridge_start_x - 40.0)) / 40.0, 0.0, 1.0)
				var approach_blend: float = approach_progress * approach_progress * (3.0 - 2.0 * approach_progress)
				var approach_slope: float = 0.40 + difficulty * 0.10
				target_slope = lerpf(target_slope, approach_slope, approach_blend)
			terrain_slope = lerpf(terrain_slope, target_slope, 0.46)
			# Keep sustained grades within the traction range observed in testing.
			terrain_slope = clampf(terrain_slope, -0.50, 0.50)
			if in_soft_bridge:
				# The bridge begins at the crest of the approach hill. Keep the
				# climb leading into it, then level only the suspended deck itself.
				terrain_slope = 0.0
		var rise := terrain_slope * SEGMENT_LENGTH
		var next_y := clampf(terrain_y + rise, -5.0, 42.0 + next_x * 0.045)
		if in_soft_bridge:
			# Spawn on the first generated segment inside the bridge interval.
			# This avoids relying on floating-point equality at one exact X value.
			if bridge_section < SOFT_BRIDGE_START + SEGMENT_LENGTH:
				_create_soft_bridge(next_x, terrain_y, next_y, bridge_length, bridge_lane_z)
		else:
			if in_bridge_approach and next_x + SEGMENT_LENGTH >= bridge_start_x:
				_create_bridge_transition_segment(next_x, terrain_y, next_x + SEGMENT_LENGTH, next_y)
			else:
				_create_track_segment(next_x, terrain_y, next_x + SEGMENT_LENGTH, next_y)
		# Place one roadside warning sign 75 m before the bridge entrance.
		var bridge_warning_x: float = bridge_start_x - 75.0
		if not in_soft_bridge and next_x <= bridge_warning_x and next_x + SEGMENT_LENGTH > bridge_warning_x:
			var warning_progress: float = (bridge_warning_x - next_x) / SEGMENT_LENGTH
			var warning_y: float = lerpf(terrain_y, next_y, warning_progress)
			_create_bridge_warning_sign(bridge_warning_x, warning_y, bridge_lane_z)
		var hazard_kind: String = ""
		if not in_soft_bridge and next_x > 150.0:
			var segment_grade: float = absf(next_y - terrain_y) / SEGMENT_LENGTH
			var water_crossing_due: bool = segment_grade <= 0.08 and fposmod(next_x, 330.0) < SEGMENT_LENGTH
			var hazard_chance: float = (0.075 + difficulty * 0.035) * (1.0 + rain_strength * 2.0)
			# Keep mud and water out of steep sections where their drag can trap the vehicle.
			if segment_grade <= 0.12 and (water_crossing_due or rng.randf() < hazard_chance):
				if segment_grade <= 0.08 and (water_crossing_due or rng.randf() < 0.52 + rain_strength * 0.25):
					hazard_kind = "water"
				else:
					hazard_kind = "mud"
			if not hazard_kind.is_empty():
				_create_surface_hazard(next_x, terrain_y, next_x + SEGMENT_LENGTH, next_y, hazard_kind)
			elif rng.randf() < 0.16 + difficulty * 0.12:
				var rock_radius: float = rng.randf_range(0.22, 0.43 + difficulty * 0.06)
				var rock_x: float = next_x + rng.randf_range(2.0, 7.5)
				var rock_progress: float = (rock_x - next_x) / SEGMENT_LENGTH
				var rock_ground_y: float = lerpf(terrain_y, next_y, rock_progress)
				var rock_lane: int = rng.randi_range(0, 2)
				_create_rock(rock_x, rock_ground_y, rock_radius, float(rock_lane - 1) * 2.20)
				if rng.randf() < 0.24:
					var second_rock_x: float = next_x + 7.8
					var second_rock_y: float = lerpf(terrain_y, next_y, 0.78)
					var second_lane: int = (rock_lane + rng.randi_range(1, 2)) % 3
					_create_rock(second_rock_x, second_rock_y, rng.randf_range(0.18, 0.29), float(second_lane - 1) * 2.20)
			elif rng.randf() < 0.075 + difficulty * 0.055:
				var log_x: float = next_x + rng.randf_range(3.0, 7.0)
				var log_progress: float = (log_x - next_x) / SEGMENT_LENGTH
				var log_ground_y: float = lerpf(terrain_y, next_y, log_progress)
				var log_lane: int = rng.randi_range(0, 2)
				_create_fallen_log(log_x, log_ground_y, float(log_lane - 1) * 2.20)
		# Reward short clusters of coins on demanding climbs and crests.
		# Each cluster has at most five coins arranged in a shallow arc.
		if next_x > 90.0 and not in_soft_bridge and rng.randf() < 0.24:
			var coin_count: int = rng.randi_range(3, 6)
			var coin_start_x: float = next_x + rng.randf_range(2.5, 4.0)
			var coin_lane: int = rng.randi_range(0, 2)
			for coin_index in range(coin_count):
				var coin_x: float = coin_start_x + float(coin_index) * 1.45
				var coin_progress: float = clampf((coin_x - next_x) / SEGMENT_LENGTH, 0.0, 1.0)
				var ground_y: float = lerpf(terrain_y, next_y, coin_progress)
				var arc_height: float = sin(float(coin_index) / maxf(float(coin_count - 1), 1.0) * PI) * 0.38
				_spawn_pickup(coin_x, ground_y + 1.45 + arc_height, "coin", float(coin_lane - 1) * 2.20)
		# Place fuel at predictable intervals close to the expected range limit,
		# rather than relying on a long streak of random misses.
		if next_x >= next_fuel_pickup_x and not in_soft_bridge:
			var fuel_x: float = next_x + 5.0
			var fuel_y: float = lerpf(terrain_y, next_y, 0.5) + 1.25
			var fuel_lane: int = rng.randi_range(0, 2)
			_spawn_pickup(fuel_x, fuel_y, "fuel", float(fuel_lane - 1) * 2.20)
			next_fuel_pickup_x = fuel_x + rng.randf_range(420.0, 560.0)
		terrain_y = next_y
		next_x += SEGMENT_LENGTH


func _create_track_segment(x1: float, y1: float, x2: float, y2: float) -> void:
	var midpoint := Vector2((x1 + x2) * 0.5, (y1 + y2) * 0.5)
	var segment := StaticBody3D.new()
	segment.position = Vector3(midpoint.x, midpoint.y - 0.25, 0.0)
	segment.rotation.z = atan2(y2 - y1, x2 - x1)
	terrain_root.add_child(segment)
	var surface_length := Vector2(x2 - x1, y2 - y1).length()
	var length: float = surface_length + 0.5
	var visual := MeshInstance3D.new()
	# Deep side walls continue below the playable surface as a continuous earth bank.
	# The top remains open so the existing textured surface is still the only road face.
	visual.mesh = _create_terrain_base_mesh(surface_length, 8.0, 12.0, 38.0)
	visual.position.y = -3.70
	visual.visible = false
	nearby_terrain_bases.append({"visual": visual, "x": midpoint.x})
	# Render only the slab sides; the shader-driven terrain surface provides the top.
	# Keep the original extended length exclusively for collision and safety rails.
	if trail_width_change_countdown <= 0:
		trail_width_target = rng.randf_range(5.5, 7.5)
		trail_width_change_countdown = rng.randi_range(3, 7)
	trail_width_current = lerpf(trail_width_current, trail_width_target, 0.34)
	trail_width_change_countdown -= 1
	visual.material_override = terrain_side_material
	segment.add_child(visual)
	_create_track_surface(segment, x1, y1, x2, y2, trail_width_current)

	# Varied grass clusters grow along the outer shoulders, away from the wheels.
	for side: float in [-1.0, 1.0]:
		_create_grass_tufts(segment, side, length)
		_create_ground_pebbles(segment, side, length)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, 0.6, 12.0)
	collision.shape = shape
	segment.add_child(collision)

	# Invisible safety rails on both sides of the playable lane.
	for side in [-1.0, 1.0]:
		var rail := StaticBody3D.new()
		rail.position = Vector3(0.0, 2.8, side * 5.85)
		segment.add_child(rail)
		var rail_collision := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(length, 7.0, 0.45)
		rail_collision.shape = rail_shape
		rail.add_child(rail_collision)

	# Trees vary in scale, foliage color and canopy spacing along the route.
	if int(roundi(x1 / SEGMENT_LENGTH)) % 4 == 0:
		var segment_slope: float = atan2(y2 - y1, x2 - x1)
		var tree_x: float = (x1 + x2) * 0.5
		var tree_z: float = 6.55
		var tree_drop: float = (tree_z - 6.0) * 0.425
		var tree_y: float = (y1 + y2) * 0.5 + 0.05 - cos(segment_slope) * tree_drop
		var tree_base_x: float = tree_x + sin(segment_slope) * tree_drop
		# Sparse trees and shrubs are planted directly on the shoulder, not scattered over the slope.
		_create_background_tree(Vector3(tree_base_x, tree_y, -tree_z), rng.randf_range(0.78, 1.02))
		_create_background_tree(Vector3(tree_base_x, tree_y, tree_z), rng.randf_range(0.72, 0.94))
		for bush_side: float in [-1.0, 1.0]:
			var bush_z: float = bush_side * 6.28
			var bush_drop: float = (absf(bush_z) - 6.0) * 0.425
			var bush_y: float = (y1 + y2) * 0.5 + 0.05 - cos(segment_slope) * bush_drop
			var bush_x: float = tree_x + sin(segment_slope) * bush_drop
			_create_background_bush(Vector3(bush_x, bush_y, bush_z), rng.randf_range(0.62, 0.82))


func _build_dirt_texture() -> ImageTexture:
	var image: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var texture_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	texture_rng.seed = 734921
	for y: int in range(128):
		for x: int in range(128):
			var grain: float = texture_rng.randf()
			var variation: float = texture_rng.randf_range(-0.035, 0.035)
			var base_color: Color = Color(0.34, 0.255, 0.18)
			if grain > 0.965:
				base_color = Color(0.20, 0.155, 0.115)
			elif grain < 0.045:
				base_color = Color(0.43, 0.335, 0.245)
			base_color.r = clampf(base_color.r + variation, 0.0, 1.0)
			base_color.g = clampf(base_color.g + variation, 0.0, 1.0)
			base_color.b = clampf(base_color.b + variation, 0.0, 1.0)
			image.set_pixel(x, y, base_color)
	return ImageTexture.create_from_image(image)


func _build_ground_textures() -> Array[ImageTexture]:
	# Generate tileable, world-scale ground maps once at startup. The 512px
	# textures provide enough detail for close gameplay views without large
	# external assets or per-frame texture work.
	const texture_size: int = 512
	var dirt_image: Image = Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var grass_image: Image = Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(texture_size * texture_size)
	var roughness_image: Image = Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var texture_rng := RandomNumberGenerator.new()
	texture_rng.seed = 194725
	var noise_grids: Array[PackedFloat32Array] = []
	var noise_frequencies: Array[int] = [8, 24, 64, 128, 256]
	for frequency: int in noise_frequencies:
		var noise_grid := PackedFloat32Array()
		noise_grid.resize(frequency * frequency)
		for cell_index: int in range(noise_grid.size()):
			noise_grid[cell_index] = texture_rng.randf_range(-1.0, 1.0)
		noise_grids.append(noise_grid)
	for y: int in range(texture_size):
		for x: int in range(texture_size):
			var u: float = float(x) / float(texture_size)
			var v: float = float(y) / float(texture_size)
			var broad: float = _sample_periodic_noise(u, v, 8, noise_grids[0])
			var medium: float = _sample_periodic_noise(u, v, 24, noise_grids[1])
			var fine: float = _sample_periodic_noise(u, v, 64, noise_grids[2])
			var grain: float = _sample_periodic_noise(u, v, 128, noise_grids[3])
			var micro: float = _sample_periodic_noise(u, v, 256, noise_grids[4])
			var dirt_variation: float = broad * 0.060 + medium * 0.052 + fine * 0.034 + grain * 0.020 + micro * 0.012
			var pebble_signal: float = fine * 0.52 + grain * 0.33 + micro * 0.15
			var dirt_color: Color = Color(
				0.31 + dirt_variation,
				0.225 + dirt_variation * 0.78,
				0.145 + dirt_variation * 0.55
			)
			if pebble_signal > 0.66:
				var pebble_amount: float = clampf((pebble_signal - 0.66) * 1.9, 0.0, 0.48)
				dirt_color = dirt_color.lerp(Color(0.43, 0.385, 0.31), pebble_amount)
			elif pebble_signal < -0.70:
				var dark_soil_amount: float = clampf((-pebble_signal - 0.70) * 1.8, 0.0, 0.28)
				dirt_color = dirt_color.lerp(Color(0.16, 0.115, 0.075), dark_soil_amount)
			dirt_image.set_pixel(x, y, dirt_color)

			# Grass uses longer, directional noise streaks plus fine color breakup.
			var blade_noise: float = _sample_periodic_noise(u, v * 2.0, 128, noise_grids[3])
			var grass_variation: float = broad * 0.060 + medium * 0.040 + fine * 0.020 + blade_noise * 0.025
			var grass_color: Color = Color(
				0.19 + grass_variation * 0.62,
				0.265 + grass_variation,
				0.115 + grass_variation * 0.46
			)
			if blade_noise > 0.58:
				grass_color = grass_color.lerp(Color(0.34, 0.36, 0.16), 0.16)
			elif blade_noise < -0.62:
				grass_color = grass_color.lerp(Color(0.105, 0.17, 0.075), 0.18)
			grass_image.set_pixel(x, y, grass_color)

			# A restrained height field drives the tangent-space normal map.
			heights[x + y * texture_size] = broad * 0.010 + medium * 0.007 + fine * 0.004 + grain * 0.002
			var roughness_value: float = clampf(0.91 + broad * 0.025 - medium * 0.018 + micro * 0.012, 0.84, 0.98)
			roughness_image.set_pixel(x, y, Color(roughness_value, roughness_value, roughness_value, 1.0))

	var normal_image: Image = Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	for y: int in range(texture_size):
		for x: int in range(texture_size):
			var left_x: int = posmod(x - 1, texture_size)
			var right_x: int = posmod(x + 1, texture_size)
			var down_y: int = posmod(y - 1, texture_size)
			var up_y: int = posmod(y + 1, texture_size)
			var dx: float = (heights[right_x + y * texture_size] - heights[left_x + y * texture_size]) * 46.0
			var dy: float = (heights[x + up_y * texture_size] - heights[x + down_y * texture_size]) * 46.0
			var normal: Vector3 = Vector3(-dx, -dy, 1.0).normalized()
			normal_image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	dirt_image.generate_mipmaps()
	grass_image.generate_mipmaps()
	normal_image.generate_mipmaps()
	roughness_image.generate_mipmaps()
	return [
		ImageTexture.create_from_image(dirt_image),
		ImageTexture.create_from_image(grass_image),
		ImageTexture.create_from_image(normal_image),
		ImageTexture.create_from_image(roughness_image)
	]

func _sample_periodic_noise(u: float, v: float, frequency: int, grid: PackedFloat32Array) -> float:
	# Wrap both coordinates before indexing. Some callers sample beyond one
	# texture period (for example v * 2.0), which can otherwise produce
	# cell_y == frequency and read one element past the PackedFloat32Array.
	if frequency <= 0 or grid.size() < frequency * frequency:
		return 0.0
	var grid_x: float = u * frequency
	var grid_y: float = v * frequency
	var raw_cell_x: int = floori(grid_x)
	var raw_cell_y: int = floori(grid_y)
	var blend_x: float = grid_x - float(raw_cell_x)
	var blend_y: float = grid_y - float(raw_cell_y)
	var cell_x: int = posmod(raw_cell_x, frequency)
	var cell_y: int = posmod(raw_cell_y, frequency)
	blend_x = blend_x * blend_x * (3.0 - 2.0 * blend_x)
	blend_y = blend_y * blend_y * (3.0 - 2.0 * blend_y)
	var grid_next_x: int = posmod(cell_x + 1, frequency)
	var next_y: int = posmod(cell_y + 1, frequency)
	var top: float = lerpf(grid[cell_x + cell_y * frequency], grid[grid_next_x + cell_y * frequency], blend_x)
	var bottom: float = lerpf(grid[cell_x + next_y * frequency], grid[grid_next_x + next_y * frequency], blend_x)
	return lerpf(top, bottom, blend_y)


func _build_pbr_material(albedo: Texture2D, normal: Texture2D, roughness_map: Texture2D, normal_strength: float, texture_scale: Vector3) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = albedo
	material.normal_enabled = normal != null
	material.normal_texture = normal
	material.normal_scale = normal_strength
	material.roughness_texture = roughness_map
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness = 0.9
	material.uv1_triplanar = false
	material.uv1_scale = texture_scale
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _build_terrain_material(trail_width: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GroundShader
	material.set_shader_parameter("trail_width", trail_width)
	material.set_shader_parameter("side_surface", false)
	material.set_shader_parameter("dirt_albedo", dirt_ground_texture)
	material.set_shader_parameter("grass_albedo", grass_ground_texture)
	material.set_shader_parameter("dirt_normal", dirt_normal_texture)
	material.set_shader_parameter("grass_normal", grass_normal_texture)
	material.set_shader_parameter("dirt_roughness", dirt_roughness_texture)
	material.set_shader_parameter("grass_roughness", grass_roughness_texture)
	material.set_shader_parameter("texture_tile_scale", 0.20)
	material.set_shader_parameter("normal_strength", 0.24)
	return material


func _prepare_ground_texture(source: Texture2D) -> Texture2D:
	# Generate mipmaps once for the ground maps. This reduces shimmer and
	# texture blur/aliasing when the camera views the surface at a shallow angle.
	if source == null:
		return null
	var image: Image = source.get_image()
	if image == null:
		push_warning("Could not read ground texture image; using imported texture as-is.")
		return source
	if not image.has_mipmaps():
		var mipmap_error: Error = image.generate_mipmaps()
		if mipmap_error != OK:
			push_warning("Could not generate ground texture mipmaps; using imported texture as-is.")
			return source
	return ImageTexture.create_from_image(image)


func _create_slab_side_mesh(length: float, height: float, width: float) -> ArrayMesh:
	# The collision slab remains a full box, but its render mesh deliberately
	# omits the top face. The textured top strips are the only visible top,
	# preventing z-fighting between two nearly coplanar surfaces.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := length * 0.5
	var y := height * 0.5
	var z := width * 0.5
	_add_slab_quad(surface, Vector3(-x, -y, -z), Vector3(x, -y, -z), Vector3(x, -y, z), Vector3(-x, -y, z), Vector3.DOWN)
	_add_slab_quad(surface, Vector3(-x, -y, -z), Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, -y, -z), Vector3.BACK)
	_add_slab_quad(surface, Vector3(-x, -y, z), Vector3(x, -y, z), Vector3(x, y, z), Vector3(-x, y, z), Vector3.FORWARD)
	# Do not render the two end caps: adjacent terrain slabs meet here, and
	# drawing both caps creates visible vertical seams between every segment.
	# The terrain start/end are outside normal gameplay view; side walls remain.
	return surface.commit()

func _create_terrain_base_mesh(length: float, height: float, top_width: float, bottom_width: float) -> ArrayMesh:
	# The bank joins the road exactly at its 12 m top width, then widens toward
	# the bottom to form a continuous earthen foundation instead of a floating box.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_length: float = length * 0.5
	var top_y: float = height * 0.5
	var bottom_y: float = -height * 0.5
	var top_z: float = top_width * 0.5
	var bottom_z: float = bottom_width * 0.5
	_add_slab_quad(surface, Vector3(-half_length, bottom_y, -bottom_z), Vector3(-half_length, top_y, -top_z), Vector3(half_length, top_y, -top_z), Vector3(half_length, bottom_y, -bottom_z), Vector3.BACK)
	_add_slab_quad(surface, Vector3(-half_length, bottom_y, bottom_z), Vector3(half_length, bottom_y, bottom_z), Vector3(half_length, top_y, top_z), Vector3(-half_length, top_y, top_z), Vector3.FORWARD)
	_add_slab_quad(surface, Vector3(-half_length, bottom_y, -bottom_z), Vector3(half_length, bottom_y, -bottom_z), Vector3(half_length, bottom_y, bottom_z), Vector3(-half_length, bottom_y, bottom_z), Vector3.DOWN)
	return surface.commit()


func _add_slab_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		surface.set_normal(normal)
		surface.add_vertex(vertex)


func _create_track_surface(parent: Node3D, x1: float, y1: float, x2: float, y2: float, trail_width: float) -> void:
	# Build the top from the exact world-space endpoints of this terrain segment.
	# A local Y offset rotated with each segment shifts its ends in X by an amount
	# that depends on slope, exposing wedge-shaped gaps at sharp hill folds.
	var start_left_world := Vector3(x1, y1 + 0.05, -6.0)
	var start_right_world := Vector3(x1, y1 + 0.05, 6.0)
	var end_right_world := Vector3(x2, y2 + 0.05, 6.0)
	var end_left_world := Vector3(x2, y2 + 0.05, -6.0)
	var surface_normal := Vector3.UP # Vertices are transformed into the segment's local, slope-aligned space.
	var ground_material: ShaderMaterial = _build_terrain_material(trail_width)
	_create_ground_strip(
		parent,
		parent.to_local(start_left_world),
		parent.to_local(start_right_world),
		parent.to_local(end_right_world),
		parent.to_local(end_left_world),
		x1,
		x2,
		surface_normal,
		ground_material
	)


func _create_ground_strip(parent: Node3D, start_left: Vector3, start_right: Vector3, end_right: Vector3, end_left: Vector3, texture_start_x: float, texture_end_x: float, surface_normal: Vector3, material: ShaderMaterial) -> void:
	# UVs use world X/Z metres and remain continuous across independently
	# generated segments. Shared endpoint positions now match exactly in 3D.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Reverse triangle winding so the generated top faces point upward. UVs stay attached to each vertex.
	_add_ground_vertex(surface, start_left, Vector2(texture_start_x, -6.0), surface_normal)
	_add_ground_vertex(surface, end_right, Vector2(texture_end_x, 6.0), surface_normal)
	_add_ground_vertex(surface, start_right, Vector2(texture_start_x, 6.0), surface_normal)
	_add_ground_vertex(surface, start_left, Vector2(texture_start_x, -6.0), surface_normal)
	_add_ground_vertex(surface, end_left, Vector2(texture_end_x, -6.0), surface_normal)
	_add_ground_vertex(surface, end_right, Vector2(texture_end_x, 6.0), surface_normal)
	surface.generate_tangents()
	var surface_instance := MeshInstance3D.new()
	surface_instance.name = "GroundShaderSurface"
	surface_instance.mesh = surface.commit()
	surface_instance.material_override = material
	# Prevent adjacent terrain strips from self-shadowing across tiny seams; the surface still receives shadows from the jeep and props.
	surface_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(surface_instance)


func _add_ground_vertex(surface: SurfaceTool, world_position: Vector3, uv: Vector2, surface_normal: Vector3) -> void:
	surface.set_normal(surface_normal)
	surface.set_uv(uv)
	surface.add_vertex(world_position)


func _create_grass_tufts(parent: Node3D, side: float, segment_length: float) -> void:
	# One MultiMesh per shoulder batches all grass blades in this segment.
	var tuft_count: int = rng.randi_range(1, 2)
	var blade_count: int = rng.randi_range(2, 3)
	var total_blades: int = tuft_count * blade_count
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.0
	blade_mesh.bottom_radius = 0.07
	blade_mesh.height = 0.5
	blade_mesh.radial_segments = 4
	var blade_material := StandardMaterial3D.new()
	blade_material.albedo_color = Color.WHITE
	blade_material.vertex_color_use_as_albedo = true
	blade_material.roughness = 1.0
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = blade_mesh
	batch.instance_count = total_blades
	var instance_index := 0
	var palette: Array[Color] = [Color(0.23, 0.32, 0.16), Color(0.26, 0.33, 0.17), Color(0.21, 0.29, 0.15)]
	for tuft_index in range(tuft_count):
		var tuft_z: float = side * rng.randf_range(6.08, 6.48)
		var bank_drop: float = (absf(tuft_z) - 6.0) * 0.425
		var tuft_x: float = rng.randf_range(-segment_length * 0.44, segment_length * 0.44)
		var tuft_origin := Vector3(tuft_x + sin(parent.rotation.z) * bank_drop, 0.05 - bank_drop, tuft_z)
		for blade_index in range(blade_count):
			var blade_height: float = rng.randf_range(0.28, 0.62)
			var blade_angle: float = rng.randf_range(-0.34, 0.34)
			var blade_offset := Vector3(rng.randf_range(-0.18, 0.18), blade_height * 0.42, rng.randf_range(-0.16, 0.16))
			var blade_position: Vector3 = tuft_origin + blade_offset
			var blade_basis := Basis(Vector3.FORWARD, blade_angle) * Basis.from_scale(Vector3(1.0, blade_height / 0.5, 1.0))
			batch.set_instance_transform(instance_index, Transform3D(blade_basis, blade_position))
			batch.set_instance_color(instance_index, palette[rng.randi_range(0, palette.size() - 1)])
			instance_index += 1
	var grass_batch := MultiMeshInstance3D.new()
	grass_batch.name = "BatchedGrassShoulder"
	grass_batch.multimesh = batch
	grass_batch.material_override = blade_material
	grass_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(grass_batch)


func _create_ground_pebbles(parent: Node3D, side: float, segment_length: float) -> void:
	var pebble_count: int = rng.randi_range(0, 1)
	for pebble_index: int in range(pebble_count):
		var pebble := MeshInstance3D.new()
		var pebble_mesh := SphereMesh.new()
		var pebble_radius: float = rng.randf_range(0.035, 0.12)
		pebble_mesh.radius = pebble_radius
		pebble_mesh.height = pebble_radius * rng.randf_range(1.2, 2.0)
		pebble_mesh.radial_segments = 8
		pebble_mesh.rings = 4
		pebble.mesh = pebble_mesh
		pebble.material_override = rock_material
		var pebble_z: float = side * rng.randf_range(4.8, 5.7)
		pebble.position = Vector3(rng.randf_range(-segment_length * 0.46, segment_length * 0.46), pebble_radius * 0.35, pebble_z)
		pebble.rotation = Vector3(
			rng.randf_range(-0.35, 0.35),
			rng.randf_range(-PI, PI),
			rng.randf_range(-0.35, 0.35)
		)
		parent.add_child(pebble)


func _create_distant_mountain_range(world_position: Vector3, width: float, height: float, depth: float, mountain_color: Color) -> void:
	# Build a real foothill mass first. Its sides slope outward toward the valley,
	# so the ridge cannot read as a floating strip of waves.
	var base_vertices: Array[Vector3] = [
		Vector3(-width * 0.43, height * 0.18, -depth * 0.48),
		Vector3(width * 0.43, height * 0.18, -depth * 0.48),
		Vector3(width * 0.43, height * 0.18, depth * 0.48),
		Vector3(-width * 0.43, height * 0.18, depth * 0.48),
		Vector3(-width * 0.58, -height * 0.42, -depth * 0.62),
		Vector3(width * 0.58, -height * 0.42, -depth * 0.62),
		Vector3(width * 0.58, -height * 0.42, depth * 0.62),
		Vector3(-width * 0.58, -height * 0.42, depth * 0.62)
	]
	var base_surface := SurfaceTool.new()
	base_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex_index in [0, 1, 2, 0, 2, 3, 0, 4, 5, 0, 5, 1, 1, 5, 6, 1, 6, 2, 2, 6, 7, 2, 7, 3, 3, 7, 4, 3, 4, 0, 4, 7, 6, 4, 6, 5]:
		base_surface.add_vertex(base_vertices[vertex_index])
	base_surface.generate_normals()
	var base := MeshInstance3D.new()
	base.name = "MountainFoothillMass"
	base.mesh = base_surface.commit()
	base.position = world_position
	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = mountain_color.darkened(0.22)
	base_material.roughness = 1.0
	base_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	base.material_override = base_material
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(base)

	# Broad foothills create the mountain's lower body; irregular peaks rise
	# from that continuous mass instead of sitting on a flat horizon line.
	var peak_centers: Array[float] = []
	var peak_heights: Array[float] = []
	var peak_widths: Array[float] = []
	var peak_count: int = rng.randi_range(4, 7)
	for peak_index in range(peak_count):
		peak_centers.append(lerpf(-0.40, 0.40, float(peak_index) / float(maxi(peak_count - 1, 1))) + rng.randf_range(-0.085, 0.085))
		peak_heights.append(rng.randf_range(0.52, 1.0))
		peak_widths.append(rng.randf_range(0.12, 0.25))
	var x_steps: int = 84
	var depth_steps: int = 10
	var vertices: Array[Vector3] = []
	var colors: Array[Color] = []
	for depth_index in range(depth_steps + 1):
		var depth_t: float = float(depth_index) / float(depth_steps)
		var z: float = lerpf(depth * 0.5, -depth * 0.5, depth_t)
		var depth_profile: float = 0.82 + sin(depth_t * PI) * 0.18
		for x_index in range(x_steps + 1):
			var x_t: float = float(x_index) / float(x_steps)
			var normalized_x: float = x_t - 0.5
			var foothill_profile: float = 0.16 + pow(maxf(sin(x_t * PI), 0.0), 0.62) * 0.20
			var ridge_height: float = foothill_profile
			for peak_index in range(peak_count):
				var distance_to_peak: float = (normalized_x - peak_centers[peak_index]) / peak_widths[peak_index]
				var peak_shape: float = exp(-distance_to_peak * distance_to_peak * 1.35)
				ridge_height += peak_shape * peak_heights[peak_index] * 0.68
			var erosion: float = sin(normalized_x * 17.0 + float(depth_index) * 0.29) * 0.025
			erosion += sin(normalized_x * 39.0 + float(depth_index) * 0.67) * 0.010
			var y: float = height * maxf(0.16, (ridge_height + erosion) * depth_profile)
			vertices.append(Vector3((x_t - 0.5) * width, y, z))
			var height_tint: float = clampf(y / maxf(height, 0.001), 0.0, 1.0)
			var shade: float = 0.76 + height_tint * 0.25 + sin(x_t * 11.0 + depth_t * 3.0) * 0.025
			colors.append(Color(mountain_color.r * shade, mountain_color.g * shade, mountain_color.b * shade))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for depth_index in range(depth_steps):
		for x_index in range(x_steps):
			var a: int = depth_index * (x_steps + 1) + x_index
			var b: int = a + 1
			var c: int = a + x_steps + 1
			var d: int = c + 1
			for vertex_index in [a, c, b, b, c, d]:
				surface.set_color(colors[vertex_index])
				surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	var mountain := MeshInstance3D.new()
	mountain.name = "DistantMountainRange"
	mountain.mesh = surface.commit()
	mountain.position = world_position
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mountain.material_override = material
	mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(mountain)

	# Plant trees and shrubs on the lower third of the actual foothill mass.
	# Their roots sit well below the ridge origin, not halfway up the mountain.
	var vegetation_count: int = int(clampf(width / 5.5, 16.0, 28.0))
	for vegetation_index in range(vegetation_count):
		var progress: float = (float(vegetation_index) + rng.randf_range(0.12, 0.88)) / float(vegetation_count)
		var tree_x: float = world_position.x + (progress - 0.5) * width * 0.94
		var local_profile: float = 0.16 + pow(maxf(sin(progress * PI), 0.0), 0.62) * 0.20
		var tree_y: float = world_position.y + height * (local_profile * 0.42 - 0.25)
		var tree_z: float = world_position.z + depth * rng.randf_range(0.32, 0.47)
		if rng.randf() < 0.68:
			_create_background_tree(Vector3(tree_x, tree_y, tree_z), rng.randf_range(0.72, 1.45))
		else:
			_create_background_bush(Vector3(tree_x, tree_y, tree_z), rng.randf_range(0.75, 1.45))

func _create_valley_backdrop(x1: float, y1: float, x2: float, y2: float, center_z: float = 0.0) -> void:
	# Decorative geometry only: no collision, no effect on vehicle handling.
	# The valley follows the route at a deep offset so even steep sections and
	# suspended bridges have a real landscape visible beneath them.
	var midpoint_x: float = (x1 + x2) * 0.5
	var midpoint_track_y: float = (y1 + y2) * 0.5
	var valley_y: float = midpoint_track_y - 12.0
	var valley_slope: float = atan2(y2 - y1, x2 - x1)
	var valley_floor_visual := MeshInstance3D.new()
	valley_floor_visual.name = "DistantValleyFloor"
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(Vector2(x2 - x1, y2 - y1).length() + 0.35, 0.7, 180.0)
	valley_floor_visual.mesh = floor_mesh
	valley_floor_visual.position = Vector3(midpoint_x, valley_y - 0.35, center_z)
	valley_floor_visual.rotation.z = valley_slope
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.19, 0.25, 0.20)
	floor_material.roughness = 1.0
	valley_floor_visual.material_override = floor_material
	valley_floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(valley_floor_visual)

	# A narrow, gently winding river sits in the valley. It is most apparent
	# through bridge gaps and remains below the playable surface everywhere.
	var river := MeshInstance3D.new()
	river.name = "DistantValleyRiver"
	var river_mesh := BoxMesh.new()
	river_mesh.size = Vector3(x2 - x1 + 0.45, 0.055, 7.5 + absf(sin(midpoint_x * 0.018)) * 3.0)
	river.mesh = river_mesh
	river.position = Vector3(midpoint_x, valley_y + 0.045, center_z + sin(midpoint_x * 0.012) * 5.0)
	river.rotation.z = valley_slope
	var river_material := StandardMaterial3D.new()
	river_material.albedo_color = Color(0.10, 0.30, 0.37, 0.88)
	river_material.roughness = 0.24
	river_material.metallic = 0.08
	river_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	river.material_override = river_material
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(river)


func _create_background_tree(world_position: Vector3, tree_scale: float) -> void:
	var tree_root: Node3D = Node3D.new()
	tree_root.name = "BackgroundTree"
	tree_root.position = world_position
	tree_root.scale = Vector3.ONE * tree_scale
	tree_root.rotation.y = rng.randf_range(-PI, PI)
	terrain_root.add_child(tree_root)

	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 2.8
	trunk_mesh.radial_segments = 10
	var trunk: MeshInstance3D = MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.material_override = tree_trunk_materials[rng.randi_range(0, tree_trunk_materials.size() - 1)]
	trunk.position.y = 1.35
	tree_root.add_child(trunk)

	# Rounded, overlapping foliage clusters avoid the stacked-cone cartoon look.
	for tier: int in range(3):
		var canopy_mesh: SphereMesh = SphereMesh.new()
		canopy_mesh.radius = 1.0
		canopy_mesh.height = 2.0
		canopy_mesh.radial_segments = 16
		canopy_mesh.rings = 10
		var canopy: MeshInstance3D = MeshInstance3D.new()
		canopy.mesh = canopy_mesh
		canopy.material_override = tree_leaf_materials[rng.randi_range(0, tree_leaf_materials.size() - 1)]
		canopy.scale = Vector3(1.0 - float(tier) * 0.12, 1.0 + float(tier) * 0.04, 0.9)
		canopy.position = Vector3(rng.randf_range(-0.16, 0.16), 2.35 + float(tier) * rng.randf_range(0.38, 0.55), rng.randf_range(-0.14, 0.14))
		tree_root.add_child(canopy)


func _create_background_bush(world_position: Vector3, bush_scale: float) -> void:
	var bush_root: Node3D = Node3D.new()
	bush_root.name = "BackgroundBush"
	bush_root.position = world_position
	bush_root.rotation.y = rng.randf_range(-PI, PI)
	bush_root.scale = Vector3.ONE * bush_scale
	terrain_root.add_child(bush_root)
	for cluster_index: int in range(rng.randi_range(3, 5)):
		var cluster_mesh := SphereMesh.new()
		cluster_mesh.radius = rng.randf_range(0.42, 0.72)
		cluster_mesh.height = cluster_mesh.radius * rng.randf_range(1.5, 2.1)
		cluster_mesh.radial_segments = 12
		cluster_mesh.rings = 6
		var cluster := MeshInstance3D.new()
		cluster.mesh = cluster_mesh
		cluster.material_override = tree_leaf_materials[rng.randi_range(0, tree_leaf_materials.size() - 1)]
		cluster.position = Vector3(
			rng.randf_range(-0.38, 0.38),
			rng.randf_range(0.35, 0.68),
			rng.randf_range(-0.30, 0.30)
		)
		cluster.rotation = Vector3(
			rng.randf_range(-0.25, 0.25),
			rng.randf_range(-PI, PI),
			rng.randf_range(-0.25, 0.25)
		)
		bush_root.add_child(cluster)


func _create_bridge_transition_segment(x1: float, y1: float, x2: float, y2: float) -> void:
	# The final 20% of the approach eases into a horizontal bridge deck.
	# Short rigid plates approximate a smooth bevel without a square end face.
	var transition_points: Array[Vector2] = []
	var sample_fractions: Array[float] = [0.0, 0.5, 0.7, 0.85, 1.0]
	for sample_fraction in sample_fractions:
		var sample_y: float = lerpf(y1, y2, sample_fraction)
		if sample_fraction > 0.7:
			var taper_progress: float = (sample_fraction - 0.7) / 0.3
			var smooth_taper: float = taper_progress * taper_progress * (3.0 - 2.0 * taper_progress)
			var taper_start_y: float = lerpf(y1, y2, 0.7)
			sample_y = lerpf(taper_start_y, y2, smooth_taper)
		transition_points.append(Vector2(lerpf(x1, x2, sample_fraction), sample_y))

	for i in range(transition_points.size() - 1):
		var point_a: Vector2 = transition_points[i]
		var point_b: Vector2 = transition_points[i + 1]
		var midpoint: Vector2 = (point_a + point_b) * 0.5
		var surface_length: float = point_a.distance_to(point_b)
		var collision_length: float = surface_length + 0.04
		var segment := StaticBody3D.new()
		segment.name = "BridgeApproachBevel_%02d" % i
		segment.position = Vector3(midpoint.x, midpoint.y - 0.25, 0.0)
		segment.rotation.z = atan2(point_b.y - point_a.y, point_b.x - point_a.x)
		terrain_root.add_child(segment)

		var visual := MeshInstance3D.new()
		visual.mesh = _create_slab_side_mesh(surface_length, 0.6, 12.0)
		visual.material_override = terrain_side_material
		segment.add_child(visual)
		_create_track_surface(segment, point_a.x, point_a.y, point_b.x, point_b.y, 6.0)

		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(collision_length, 0.6, 12.0)
		collision.shape = shape
		segment.add_child(collision)

		for side in [-1.0, 1.0]:
			var rail := StaticBody3D.new()
			rail.position = Vector3(0.0, 2.8, side * 5.85)
			segment.add_child(rail)
			var rail_collision := CollisionShape3D.new()
			var rail_shape := BoxShape3D.new()
			rail_shape.size = Vector3(collision_length, 7.0, 0.45)
			rail_collision.shape = rail_shape
			rail.add_child(rail_collision)


func _create_bridge_warning_sign(sign_x: float, ground_y: float, lane_z: float) -> void:
	var sign_root := Node3D.new()
	sign_root.name = "BridgeWarningSign"
	sign_root.position = Vector3(sign_x, ground_y, -6.8)
	terrain_root.add_child(sign_root)

	var post_material := StandardMaterial3D.new()
	post_material.albedo_color = Color(0.20, 0.18, 0.14)
	post_material.roughness = 0.95
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.055
	post_mesh.bottom_radius = 0.075
	post_mesh.height = 1.35
	post_mesh.radial_segments = 8
	for post_z in [-0.53, 0.53]:
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = post_material
		var post_world_z: float = -6.8 + post_z
		var post_bank_drop: float = maxf(0.0, absf(post_world_z) - 6.0) * 0.425
		post.position = Vector3(0.0, 0.675 - post_bank_drop, post_z)
		sign_root.add_child(post)

	var board_material := StandardMaterial3D.new()
	board_material.albedo_color = Color(1.0, 0.76, 0.12)
	board_material.roughness = 0.82
	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(0.12, 0.92, 1.72)
	var board := MeshInstance3D.new()
	board.mesh = board_mesh
	board.material_override = board_material
	var sign_bank_drop: float = (maxf(0.0, absf(-6.8 - 0.53) - 6.0) * 0.425 + maxf(0.0, absf(-6.8 + 0.53) - 6.0) * 0.425) * 0.5
	var sign_bank_angle: float = atan(0.425)
	board.position = Vector3(0.0, 1.30 - sign_bank_drop, 0.0)
	board.rotation.x = -sign_bank_angle
	sign_root.add_child(board)

	var message := Label3D.new()
	message.text = tr("BRIDGE AHEAD") + "\n" + tr("USE LEFT" if lane_z < -0.5 else ("USE RIGHT" if lane_z > 0.5 else "USE CENTER"))
	message.font_size = 32
	message.pixel_size = 0.008
	message.width = 1.58
	message.modulate = Color(0.12, 0.10, 0.06)
	message.outline_size = 5
	message.outline_modulate = Color(1.0, 0.88, 0.38)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.position = Vector3(-0.066, 1.30 - sign_bank_drop, 0.0)
	message.rotation = Vector3(-sign_bank_angle, -PI / 2.0, 0.0)
	sign_root.add_child(message)


func _create_soft_bridge(start_x: float, start_y: float, end_y: float, bridge_length: float, lane_z: float) -> void:
	var slope: float = atan2(end_y - start_y, bridge_length)
	soft_bridge_sections.append({"start_x": start_x, "end_x": start_x + bridge_length, "start_y": start_y + 0.05, "end_y": end_y + 0.05, "lane_z": lane_z})
	# Extend the distant valley beneath the suspended deck so the camera never sees the world void.
	_create_valley_backdrop(start_x, start_y, start_x + bridge_length, end_y, lane_z)
	var plank_spacing: float = bridge_length / float(SOFT_BRIDGE_PLANK_COUNT)
	var bridge_planks: Array[AnimatableBody3D] = []
	for i in range(SOFT_BRIDGE_PLANK_COUNT):
		var progress: float = (float(i) + 0.5) / float(SOFT_BRIDGE_PLANK_COUNT)
		var plank_x: float = start_x + progress * bridge_length
		var surface_y: float = lerpf(start_y, end_y, progress) + 0.05
		var plank_base_y: float = surface_y - 0.08
		# Slightly varied board widths and offsets make the timber track feel hand-built.
		# Generous overlap keeps the deck physically continuous.
		var plank_width: float = plank_spacing * rng.randf_range(1.035, 1.12)
		var plank_z: float = rng.randf_range(-0.025, 0.025)
		var plank := AnimatableBody3D.new()
		plank.name = "SoftBridgePlank_%02d" % i
		plank.sync_to_physics = true
		plank.collision_layer = 1
		plank.collision_mask = 1
		plank.position = Vector3(plank_x, plank_base_y, lane_z + plank_z)
		plank.rotation.z = slope
		var plank_mesh := BoxMesh.new()
		plank_mesh.size = Vector3(plank_width, 0.16, 2.6)
		var visual := MeshInstance3D.new()
		visual.mesh = plank_mesh
		visual.material_override = bridge_material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plank.add_child(visual)
		var collision := CollisionShape3D.new()
		var plank_shape := BoxShape3D.new()
		plank_shape.size = plank_mesh.size
		collision.shape = plank_shape
		plank.add_child(collision)
		terrain_root.add_child(plank)
		bridge_planks.append(plank)
		soft_bridge_planks.append({"body": plank, "x": plank_x, "base_y": plank_base_y, "displacement": 0.0, "velocity": 0.0})
	# No grass panels are attached to the bridge: keep the timber deck and open underside visually clean.

	for i in range(bridge_planks.size() - 1):
		for side in [-1.0, 1.0]:
			var cable: MeshInstance3D = MeshInstance3D.new()
			var cable_mesh: CylinderMesh = CylinderMesh.new()
			cable_mesh.top_radius = 0.055
			cable_mesh.bottom_radius = 0.055
			cable_mesh.height = 2.0
			cable_mesh.radial_segments = 8
			cable.mesh = cable_mesh
			cable.material_override = bridge_material
			terrain_root.add_child(cable)
			soft_bridge_rope_segments.append({"mesh": cable, "start": bridge_planks[i], "end": bridge_planks[i + 1], "side": float(side)})


func _create_surface_hazard(x1: float, y1: float, x2: float, y2: float, kind: String) -> void:
	var midpoint_x: float = (x1 + x2) * 0.5
	var midpoint_y: float = (y1 + y2) * 0.5 + 0.045
	var slope: float = atan2(y2 - y1, x2 - x1)
	var patch := MeshInstance3D.new()
	patch.name = "MudPatch" if kind == "mud" else "WaterPatch"
	patch.mesh = _build_irregular_surface_mesh(midpoint_x, midpoint_y, slope, 4.25, 2.55, 0.035, 28)
	patch.material_override = mud_material if kind == "mud" else water_material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(patch)
	if kind == "mud":
		var puddle_material := ShaderMaterial.new()
		puddle_material.shader = MudShader
		puddle_material.set_shader_parameter("puddle_surface", true)
		for puddle_index in range(rng.randi_range(1, 3)):
			var puddle := MeshInstance3D.new()
			puddle.name = "MudWetPocket"
			var puddle_x: float = midpoint_x + rng.randf_range(-1.35, 1.35)
			var puddle_y: float = midpoint_y + (puddle_x - midpoint_x) * tan(slope) + 0.005
			var puddle_z: float = rng.randf_range(-1.45, 1.45)
			puddle.mesh = _build_irregular_surface_mesh(puddle_x, puddle_y, slope, rng.randf_range(0.45, 0.9), rng.randf_range(0.22, 0.52), 0.04, 20, puddle_z)
			puddle.material_override = puddle_material
			puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain_root.add_child(puddle)
	if kind == "water":
		# Pebble/gravel banks frame the clear stream without covering its water surface.
		for bank_side: float in [-1.0, 1.0]:
			var gravel_bank := MeshInstance3D.new()
			gravel_bank.name = "WaterGravelBank"
			gravel_bank.mesh = _build_irregular_surface_mesh(midpoint_x, midpoint_y + 0.018, slope, 3.9, 0.62, 0.018, 24, bank_side * 2.85)
			gravel_bank.material_override = rock_material
			gravel_bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain_root.add_child(gravel_bank)
		surface_hazards.append({"kind": kind, "x_start": x1 + 0.5, "x_end": x2 - 0.5, "y": (y1 + y2) * 0.5, "y_start": lerpf(y1, y2, 0.05), "y_end": lerpf(y1, y2, 0.95), "drag": 13.0, "grip": 0.72})
	else:
		surface_hazards.append({"kind": kind, "x_start": x1 + 0.5, "x_end": x2 - 0.5, "y": (y1 + y2) * 0.5, "y_start": lerpf(y1, y2, 0.05), "y_end": lerpf(y1, y2, 0.95), "drag": 44.0, "grip": 0.58})


func _build_irregular_surface_mesh(center_x: float, center_y: float, slope: float, radius_x: float, radius_z: float, height: float, segments: int, center_z: float = 0.0) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tangent := Vector2(cos(slope), sin(slope))
	var center := Vector3(center_x, center_y + height, center_z)
	var rings: Array[float] = [0.34, 0.72, 1.0]
	var previous_ring: Array[Vector3] = []
	var previous_alpha: float = 1.0
	for ring_index in range(rings.size()):
		var ring_radius: float = rings[ring_index]
		var ring_vertices: Array[Vector3] = []
		for point_index in range(segments):
			var angle: float = TAU * float(point_index) / float(segments)
			var wave: float = 1.0 + 0.10 * sin(angle * 3.0 + center_x * 0.31) + 0.055 * sin(angle * 7.0 + center_x * 0.17)
			var along: float = cos(angle) * radius_x * ring_radius * wave
			var across: float = sin(angle) * radius_z * ring_radius * wave
			var world_x: float = center_x + tangent.x * along
			var world_y: float = center_y + tangent.y * along + height
			ring_vertices.append(Vector3(world_x, world_y, center_z + across))
		var ring_alpha: float = 0.0 if ring_index == rings.size() - 1 else 1.0
		if ring_index == 0:
			for point_index in range(segments):
				var next_index: int = (point_index + 1) % segments
				_add_colored_surface_triangle(surface, center, ring_vertices[point_index], ring_vertices[next_index], 1.0, ring_alpha, ring_alpha, center_x, center_z, radius_x, radius_z)
		else:
			for point_index in range(segments):
				var next_index: int = (point_index + 1) % segments
				_add_colored_surface_triangle(surface, previous_ring[point_index], ring_vertices[point_index], ring_vertices[next_index], previous_alpha, ring_alpha, ring_alpha, center_x, center_z, radius_x, radius_z)
				_add_colored_surface_triangle(surface, previous_ring[point_index], ring_vertices[next_index], previous_ring[next_index], previous_alpha, ring_alpha, previous_alpha, center_x, center_z, radius_x, radius_z)
		previous_ring = ring_vertices
		previous_alpha = ring_alpha
	return surface.commit()


func _add_colored_surface_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, alpha_a: float, alpha_b: float, alpha_c: float, center_x: float, center_z: float, radius_x: float, radius_z: float) -> void:
	var surface_normal: Vector3 = (b - a).cross(c - a).normalized()
	if surface_normal.y < 0.0:
		surface_normal = -surface_normal
	for vertex_data in [[a, alpha_a], [b, alpha_b], [c, alpha_c]]:
		var vertex: Vector3 = vertex_data[0]
		var alpha: float = float(vertex_data[1])
		var uv := Vector2(
			(vertex.x - center_x) / maxf(radius_x * 2.0, 0.001) + 0.5,
			(vertex.z - center_z) / maxf(radius_z * 2.0, 0.001) + 0.5
		)
		surface.set_color(Color(1.0, 1.0, 1.0, alpha))
		surface.set_uv(uv)
		surface.set_normal(surface_normal)
		surface.add_vertex(vertex)


func _update_visual_effects(delta: float) -> void:
	if not is_instance_valid(vehicle) or not run_active:
		return
	var speed: float = absf(vehicle.linear_velocity.x)
	var surface_particle_color := Color(0.43, 0.29, 0.17, 0.52)
	var wheel_is_wet: Array[bool] = [false, false, false, false]
	var wheel_is_water: Array[bool] = [false, false, false, false]
	var mud_contact: bool = false
	var water_contact: bool = false
	for wheel_index in range(vehicle.wheel_contact_points.size()):
		if vehicle.wheel_normal_load[wheel_index] <= 0.5:
			continue
		var contact: Vector3 = vehicle.wheel_contact_points[wheel_index]
		for hazard in surface_hazards:
			if contact.x < float(hazard["x_start"]) or contact.x > float(hazard["x_end"]):
				continue
			var progress: float = clampf((contact.x - float(hazard["x_start"])) / maxf(float(hazard["x_end"]) - float(hazard["x_start"]), 0.001), 0.0, 1.0)
			var ground_y: float = lerpf(float(hazard["y_start"]), float(hazard["y_end"]), progress)
			if absf(contact.y - ground_y) > 0.8:
				continue
			wheel_is_wet[wheel_index] = true
			wheel_is_water[wheel_index] = str(hazard.get("kind", "mud")) == "water"
			if wheel_is_water[wheel_index]:
				water_contact = true
			else:
				mud_contact = true
			break
	if mud_contact:
		surface_particle_color = Color(0.16, 0.20, 0.16, 0.62)
	elif water_contact:
		surface_particle_color = Color(0.20, 0.55, 0.62, 0.62)
	# Dirt only accumulates while the jeep is actually moving on dry ground.
	if mud_contact:
		vehicle_mud = minf(1.0, vehicle_mud + delta * 1.25)
	elif water_contact:
		vehicle_mud = maxf(0.0, vehicle_mud - delta * 0.18)
	elif rain_strength > 0.12:
		vehicle_mud = maxf(0.0, vehicle_mud - delta * rain_strength * 0.035)
	if not mud_contact and not water_contact and rain_strength <= 0.12 and vehicle.grounded_wheels > 0 and speed > 2.0:
		vehicle_dust = minf(1.0, vehicle_dust + delta * 0.22)
	else:
		vehicle_dust = maxf(0.0, vehicle_dust - delta * (0.07 + rain_strength * 0.45 + (0.35 if water_contact else 0.0)))
	if water_contact:
		vehicle_water_stains = minf(1.0, vehicle_water_stains + delta * 1.45)
	elif rain_strength > 0.12:
		vehicle_water_stains = minf(1.0, vehicle_water_stains + delta * rain_strength * 0.025)
	else:
		vehicle_water_stains = maxf(0.0, vehicle_water_stains - delta * 0.035)
	if vehicle.has_method("set_surface_dirt"):
		vehicle.call("set_surface_dirt", vehicle_mud, vehicle_dust, vehicle_water_stains)
	for wheel_index in range(mini(2, dust_particles.size())):
		var particles: CPUParticles3D = dust_particles[wheel_index]
		if not is_instance_valid(particles):
			continue
		var has_contact: bool = vehicle.wheel_normal_load[wheel_index] > 0.5
		particles.color = surface_particle_color
		if has_contact:
			particles.global_position = vehicle.wheel_contact_points[wheel_index] + vehicle.wheel_contact_normals[wheel_index] * 0.08
		particles.emitting = has_contact and speed > 2.0 and not mud_contact and not water_contact and rain_strength < 0.18
	for wheel_index in range(mini(4, splash_particles.size())):
		var splash: CPUParticles3D = splash_particles[wheel_index]
		if not is_instance_valid(splash):
			continue
		if wheel_is_wet[wheel_index]:
			var droplet_color: Color = Color(0.24, 0.67, 0.78, 0.92) if wheel_is_water[wheel_index] else Color(0.24, 0.15, 0.075, 0.94)
			var splash_mesh := splash.mesh as SphereMesh
			if splash_mesh != null and splash_mesh.material is StandardMaterial3D:
				(splash_mesh.material as StandardMaterial3D).albedo_color = droplet_color
			splash.global_position = vehicle.wheel_contact_points[wheel_index] + vehicle.wheel_contact_normals[wheel_index] * 0.12
		else:
			splash.global_position = vehicle.global_position
		splash.emitting = wheel_is_wet[wheel_index] and speed > 1.8
	tire_mark_timer -= delta
	if tire_mark_timer > 0.0 or speed < 3.0:
		return
	tire_mark_timer = 0.11
	var forward: Vector3 = vehicle.global_basis.x.normalized()
	for wheel_index in range(vehicle.wheel_contact_points.size()):
		if vehicle.wheel_normal_load[wheel_index] < 3.0:
			continue
		# wheel_contact_points stores the wheel centre; place the mark at the actual ground contact.
		var contact: Vector3 = vehicle.wheel_contact_points[wheel_index] - vehicle.wheel_contact_normals[wheel_index] * 0.36
		var mark := MeshInstance3D.new()
		var mark_mesh := BoxMesh.new()
		mark_mesh.size = Vector3(0.72, 0.008, 0.13)
		mark.mesh = mark_mesh
		mark.material_override = tire_mark_material
		mark.position = contact + vehicle.wheel_contact_normals[wheel_index] * 0.012
		var mark_forward: Vector3 = forward.slide(vehicle.wheel_contact_normals[wheel_index]).normalized()
		var mark_side: Vector3 = mark_forward.cross(vehicle.wheel_contact_normals[wheel_index]).normalized()
		mark.basis = Basis(mark_forward, vehicle.wheel_contact_normals[wheel_index], mark_side)
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrain_root.add_child(mark)
		tire_mark_nodes.append(mark)
	while tire_mark_nodes.size() > 180:
		var oldest: Variant = tire_mark_nodes.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


func _create_rock(x: float, terrain_ground_y: float, radius: float, lane_z: float) -> void:
	# Mix rounded stones with angular chunks and low, faceted boulders.
	# Every visual variant has a matching collision shape so appearance and
	# physical contact stay consistent.
	var rock_variant: int = rng.randi_range(0, 2)
	var rock_mesh: Mesh
	var rock_shape: Shape3D
	var rock_half_height: float = radius
	var rock := RigidBody3D.new()
	rock.name = "TerrainRock"
	rock.mass = 0.35
	rock.collision_layer = 1
	rock.collision_mask = 1
	rock.linear_damp = 0.45
	rock.angular_damp = 0.8
	rock.axis_lock_linear_z = true
	rock.axis_lock_angular_x = true
	rock.axis_lock_angular_y = true
	rock.position = Vector3(x, terrain_ground_y + radius + 0.04, lane_z)
	rock.rotation.z = rng.randf_range(-0.35, 0.35)
	if rock_variant == 0:
		var rounded_mesh: SphereMesh = SphereMesh.new()
		rounded_mesh.radius = radius
		rounded_mesh.height = radius * 2.0
		rounded_mesh.radial_segments = 12
		rounded_mesh.rings = 8
		rock_mesh = rounded_mesh
		var rounded_shape: SphereShape3D = SphereShape3D.new()
		rounded_shape.radius = radius
		rock_shape = rounded_shape
	elif rock_variant == 1:
		var angular_mesh: BoxMesh = BoxMesh.new()
		angular_mesh.size = Vector3(radius * 2.0, radius * 1.35, radius * 1.65)
		rock_mesh = angular_mesh
		var angular_shape: BoxShape3D = BoxShape3D.new()
		angular_shape.size = angular_mesh.size
		rock_shape = angular_shape
		rock_half_height = radius * 0.675
	else:
		var faceted_mesh: CylinderMesh = CylinderMesh.new()
		faceted_mesh.top_radius = radius * 0.68
		faceted_mesh.bottom_radius = radius
		faceted_mesh.height = radius * 1.6
		faceted_mesh.radial_segments = 6
		rock_mesh = faceted_mesh
		var faceted_shape: CylinderShape3D = CylinderShape3D.new()
		faceted_shape.radius = radius
		faceted_shape.height = radius * 1.6
		rock_shape = faceted_shape
		# With the cylinder axis rotated into the depth of the lane,
		# its vertical half-extent is its radius.
		rock_half_height = radius
		rock.rotation.x = PI * 0.5
	rock.position.y = terrain_ground_y + rock_half_height + 0.04
	var visual := MeshInstance3D.new()
	visual.mesh = rock_mesh
	visual.material_override = rock_material
	rock.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = rock_shape
	rock.add_child(collision)
	terrain_root.add_child(rock)


func _create_fallen_log(x: float, terrain_ground_y: float, lane_z: float) -> void:
	# A fallen trunk occupies one lane, leaving the other two as escape routes.
	var log_length: float = rng.randf_range(1.85, 2.0)
	var log_radius: float = rng.randf_range(0.22, 0.30)
	var log_body := StaticBody3D.new()
	log_body.name = "FallenTreeTrunk"
	# Keep logs out of wheel suspension raycasts; the chassis still collides with layer 4.
	log_body.collision_layer = 4
	log_body.collision_mask = 1
	log_body.position = Vector3(x, terrain_ground_y + log_radius + 0.035, lane_z)
	log_body.rotation.x = PI * 0.5
	log_body.rotation.z = rng.randf_range(-0.10, 0.10)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = log_radius * 0.88
	trunk_mesh.bottom_radius = log_radius
	trunk_mesh.height = log_length
	trunk_mesh.radial_segments = 10
	var trunk_visual := MeshInstance3D.new()
	trunk_visual.mesh = trunk_mesh
	trunk_visual.material_override = tree_trunk_materials[rng.randi_range(0, tree_trunk_materials.size() - 1)]
	log_body.add_child(trunk_visual)
	var collision := CollisionShape3D.new()
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = log_radius
	trunk_shape.height = log_length
	collision.shape = trunk_shape
	log_body.add_child(collision)
	terrain_root.add_child(log_body)


func _update_nearby_terrain_bases() -> void:
	if not is_instance_valid(vehicle):
		return
	var camera_center_x: float = vehicle.global_position.x
	for base_data in nearby_terrain_bases:
		var base_ref: Variant = base_data.get("visual")
		if not is_instance_valid(base_ref) or base_ref.is_queued_for_deletion():
			continue
		var base_visual: MeshInstance3D = base_ref as MeshInstance3D
		base_visual.visible = absf(float(base_data.get("x", 0.0)) - camera_center_x) <= 120.0


func _cleanup_terrain(before_x: float) -> void:
	var retained_bases: Array[Dictionary] = []
	for base_data in nearby_terrain_bases:
		var base_ref: Variant = base_data.get("visual")
		if is_instance_valid(base_ref) and not base_ref.is_queued_for_deletion() and float(base_data.get("x", 0.0)) >= before_x:
			retained_bases.append(base_data)
	nearby_terrain_bases = retained_bases
	for segment in terrain_root.get_children():
		if is_instance_valid(segment) and not segment.is_queued_for_deletion() and segment.global_position.x < before_x:
			segment.queue_free()
	for pickup in pickup_root.get_children():
		if is_instance_valid(pickup) and not pickup.is_queued_for_deletion() and pickup.global_position.x < before_x:
			pickup.queue_free()
	var retained_hazards: Array[Dictionary] = []
	for hazard in surface_hazards:
		if float(hazard["x_end"]) >= before_x:
			retained_hazards.append(hazard)
	surface_hazards = retained_hazards
	var retained_planks: Array[Dictionary] = []
	for plank_data in soft_bridge_planks:
		var plank_ref: Variant = plank_data.get("body")
		if not is_instance_valid(plank_ref) or plank_ref.is_queued_for_deletion():
			continue
		if plank_ref.global_position.x >= before_x:
			retained_planks.append(plank_data)
	soft_bridge_planks = retained_planks
	var retained_ropes: Array[Dictionary] = []
	for rope_data in soft_bridge_rope_segments:
		var cable_ref: Variant = rope_data.get("mesh")
		var start_ref: Variant = rope_data.get("start")
		var end_ref: Variant = rope_data.get("end")
		if not is_instance_valid(cable_ref) or cable_ref.is_queued_for_deletion():
			continue
		if not is_instance_valid(start_ref) or start_ref.is_queued_for_deletion():
			continue
		if not is_instance_valid(end_ref) or end_ref.is_queued_for_deletion():
			continue
		if cable_ref.global_position.x >= before_x:
			retained_ropes.append(rope_data)
	soft_bridge_rope_segments = retained_ropes
	var retained_bridges: Array[Dictionary] = []
	for bridge in soft_bridge_sections:
		if float(bridge["end_x"]) >= before_x:
			retained_bridges.append(bridge)
	soft_bridge_sections = retained_bridges

func _spawn_pickup(x: float, y: float, kind: String, lane_z: float = 0.0) -> void:
	var pickup = PickupScript.new()
	pickup.kind = kind
	pickup.position = Vector3(x, y, lane_z)
	pickup.collected.connect(_on_pickup_collected)
	pickup_root.add_child(pickup)


func _create_vehicle() -> void:
	vehicle = VehicleScript.new()
	vehicle.name = "PlayerVehicle"
	vehicle.add_to_group("player_vehicle")
	vehicle.controls_enabled = false
	vehicle.position = Vector3(0.0, 1.0, 0.0)
	vehicle.died.connect(_on_vehicle_died)
	add_child(vehicle)
	_setup_distant_backdrop()
	_setup_dust_particles()
	_apply_upgrades()


func _setup_distant_backdrop() -> void:
	# This is a real 3D quad parented to the follow camera, not a CanvasLayer.
	# Terrain and the vehicle stay closer to the camera and depth-test in front.
	if not is_instance_valid(vehicle):
		return
	var camera_rig_node := vehicle.get("camera_rig") as Node3D
	if not is_instance_valid(camera_rig_node) or camera_rig_node.get_child_count() == 0:
		return
	var camera := camera_rig_node.get_child(0) as Camera3D
	if not is_instance_valid(camera):
		return

	var image_width := 768
	var image_height := 432
	var image := Image.create(image_width, image_height, false, Image.FORMAT_RGBA8)
	for y in range(image_height):
		var vertical := float(y) / float(image_height)
		var sky_color := Color(0.31, 0.52, 0.69).lerp(Color(0.72, 0.79, 0.79), smoothstep(0.38, 1.0, vertical))
		for x in range(image_width):
			image.set_pixel(x, y, sky_color)

	# Three overlapping mountain ranges create depth without runtime 3D meshes.
	for x in range(image_width):
		var u := float(x) / float(image_width)
		var far_ridge := int(float(image_height) * (0.48 + sin(u * 15.0 + 0.7) * 0.035 + sin(u * 37.0) * 0.018))
		var mid_ridge := int(float(image_height) * (0.59 + sin(u * 11.0 + 1.8) * 0.045 + sin(u * 29.0 + 0.4) * 0.018))
		var near_ridge := int(float(image_height) * (0.72 + sin(u * 8.0 + 2.4) * 0.035 + sin(u * 43.0) * 0.012))
		for y in range(far_ridge, image_height):
			image.set_pixel(x, y, Color(0.39, 0.49, 0.51))
		for y in range(mid_ridge, image_height):
			image.set_pixel(x, y, Color(0.25, 0.39, 0.32))
		for y in range(near_ridge, image_height):
			image.set_pixel(x, y, Color(0.14, 0.27, 0.19))

	# Pine silhouettes along the lower foothills give the horizon a grounded scale.
	for tree_index in range(27):
		var center_x := int(float(tree_index) * float(image_width) / 26.0)
		var base_y := int(float(image_height) * (0.86 + sin(float(tree_index) * 1.73) * 0.025))
		var tree_height := 24 + (tree_index * 17 % 34)
		var tree_width := 7 + (tree_index * 11 % 9)
		for y in range(maxi(0, base_y - tree_height), base_y):
			var progress := float(y - (base_y - tree_height)) / float(tree_height)
			var half_width := int(progress * float(tree_width))
			for x in range(maxi(0, center_x - half_width), mini(image_width, center_x + half_width + 1)):
				image.set_pixel(x, y, Color(0.09, 0.19, 0.14))

	var backdrop_texture := ImageTexture.create_from_image(image)
	backdrop_material = StandardMaterial3D.new()
	backdrop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	backdrop_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	backdrop_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	backdrop_material.albedo_texture = backdrop_texture
	backdrop_material.albedo_color = Color.WHITE

	var backdrop_mesh := MeshInstance3D.new()
	backdrop_mesh.name = "DistantMountainBackdrop3D"
	var quad := QuadMesh.new()
	quad.size = Vector2(140.0, 78.75)
	backdrop_mesh.mesh = quad
	backdrop_mesh.material_override = backdrop_material
	backdrop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	backdrop_mesh.position = Vector3(0.0, 0.0, -70.0)
	camera.add_child(backdrop_mesh)


func _setup_dust_particles() -> void:
	for wheel_index in range(2):
		var particles := CPUParticles3D.new()
		particles.name = "RearWheelDust%d" % wheel_index
		particles.amount = 36
		particles.lifetime = 0.72
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = 0.22
		particles.direction = Vector3(-1.0, 0.42, 0.0)
		particles.spread = 34.0
		particles.initial_velocity_min = 0.8
		particles.initial_velocity_max = 2.8
		particles.gravity = Vector3(0.0, -1.5, 0.0)
		particles.damping_min = 0.8
		particles.damping_max = 1.8
		particles.scale_amount_min = 0.45
		particles.scale_amount_max = 1.15
		particles.color = Color(0.43, 0.29, 0.17, 0.52)
		var dust_mesh := SphereMesh.new()
		dust_mesh.radius = 0.075
		dust_mesh.height = 0.15
		dust_mesh.radial_segments = 6
		dust_mesh.rings = 4
		var dust_material := StandardMaterial3D.new()
		dust_material.albedo_color = Color(1.0, 1.0, 1.0, 0.72)
		dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dust_material.vertex_color_use_as_albedo = true
		dust_material.roughness = 1.0
		dust_mesh.material = dust_material
		particles.mesh = dust_mesh
		particles.position = Vector3(-1.125, -0.60, -0.68 if wheel_index == 0 else 0.68)
		particles.local_coords = false
		particles.emitting = false
		vehicle.add_child(particles)
		dust_particles.append(particles)
	# Separate droplet emitters create visible splashes only when a tire enters mud or water.
	for wheel_index in range(4):
		var splash := CPUParticles3D.new()
		splash.name = "WheelSurfaceSplash%d" % wheel_index
		splash.visibility_aabb = AABB(Vector3(-2.5, -2.5, -2.5), Vector3(5.0, 5.0, 5.0))
		splash.amount = 30
		splash.lifetime = 0.48
		splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		splash.emission_sphere_radius = 0.16
		splash.direction = Vector3(-0.35, 0.9, 0.0)
		splash.spread = 48.0
		splash.initial_velocity_min = 2.2
		splash.initial_velocity_max = 5.8
		splash.gravity = Vector3(0.0, -8.0, 0.0)
		splash.damping_min = 0.4
		splash.damping_max = 1.2
		splash.scale_amount_min = 0.55
		splash.scale_amount_max = 1.35
		splash.color = Color(0.20, 0.55, 0.62, 0.9)
		var droplet_mesh := SphereMesh.new()
		droplet_mesh.radius = 0.055
		droplet_mesh.height = 0.11
		droplet_mesh.radial_segments = 7
		droplet_mesh.rings = 4
		var droplet_material := StandardMaterial3D.new()
		droplet_material.albedo_color = Color(0.20, 0.55, 0.62, 0.9)
		droplet_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		droplet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		droplet_mesh.material = droplet_material
		splash.mesh = droplet_mesh
		splash.local_coords = false
		splash.emitting = false
		splash.position = Vector3.ZERO
		vehicle.add_child(splash)
		splash_particles.append(splash)


func _apply_upgrades() -> void:
	if not is_instance_valid(vehicle):
		return
	vehicle.engine_level = upgrades.engine
	vehicle.suspension_level = upgrades.suspension
	vehicle.tire_level = upgrades.tires
	# Tire upgrades affect grip only; suspension damping is handled per wheel.
	vehicle.angular_damp = 0.45


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 18)
	panel.custom_minimum_size = Vector2(285, 142)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	distance_label = _make_label(column, tr("DISTANCE  0000 m"), 19)
	speed_label = _make_label(column, tr("SPEED  000 km/h"), 15)
	rpm_label = _make_label(column, tr("RPM  0900"), 14)
	var turbo_row := HBoxContainer.new()
	column.add_child(turbo_row)
	_make_label(turbo_row, tr("TURBO"), 14)
	turbo_bar = ProgressBar.new()
	turbo_bar.custom_minimum_size = Vector2(155, 16)
	turbo_bar.max_value = 100.0
	turbo_bar.value = 0.0
	turbo_bar.show_percentage = false
	turbo_row.add_child(turbo_bar)
	coins_label = _make_label(column, tr("COINS  0"), 15)
	var fuel_row := HBoxContainer.new()
	column.add_child(fuel_row)
	_make_label(fuel_row, tr("FUEL"), 14)
	fuel_bar = ProgressBar.new()
	fuel_bar.custom_minimum_size = Vector2(155, 18)
	fuel_bar.max_value = fuel_capacity
	fuel_bar.value = fuel_capacity
	fuel_bar.show_percentage = false
	fuel_row.add_child(fuel_bar)
	checkpoint_label = _make_label(column, tr("NEXT CHECKPOINT  500 m"), 12)
	status_label = _make_label(layer, "", 18)
	status_label.position = Vector2(440, 22)
	reset_button = Button.new()
	reset_button.text = tr("RESET RUN")
	reset_button.custom_minimum_size = Vector2(150, 44)
	reset_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	reset_button.offset_left = -170.0
	reset_button.offset_top = 18.0
	reset_button.offset_right = -20.0
	reset_button.offset_bottom = 62.0
	reset_button.visible = false
	reset_button.pressed.connect(_reset_run)
	layer.add_child(reset_button)
	var controls := Label.new()
	controls.text = tr("W / ↑ GAS     S / ↓ BRAKE     A / ← LEFT LANE     D / → RIGHT LANE")
	controls.position = Vector2(22, 670)
	controls.add_theme_font_size_override("font_size", 14)
	layer.add_child(controls)


func _make_label(parent: Node, value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label


func _update_hud() -> void:
	distance_label.text = tr("DISTANCE  %04d m") % int(run_distance)
	speed_label.text = tr("SPEED  %03d km/h") % int(vehicle.linear_velocity.length() * 3.6)
	rpm_label.text = tr("RPM  %04d") % int(vehicle.engine_rpm)
	turbo_bar.value = vehicle.turbo_charge
	coins_label.text = tr("COINS  %d  (+%d)") % [coins, run_coins]
	fuel_bar.value = fuel
	checkpoint_label.text = tr("NEXT CHECKPOINT  %d m") % int(checkpoint_next)


func _reach_checkpoint() -> void:
	coins += checkpoint_bonus
	run_coins += checkpoint_bonus
	checkpoint_bonus += 10
	checkpoint_next += CHECKPOINT_DISTANCE
	_save_game()
	status_label.text = tr("CHECKPOINT! +%d COINS") % (checkpoint_bonus - 10)
	_animate_status_feedback(Color(1.0, 0.82, 0.22))


func _collect_nearby_pickups() -> void:
	# Fallback proximity collection keeps pickups reliable even if a fast-moving
	# vehicle crosses an Area3D between physics overlap updates.
	for pickup in pickup_root.get_children():
		if not is_instance_valid(pickup) or pickup.is_queued_for_deletion():
			continue
		if vehicle.global_position.distance_to(pickup.global_position) <= 2.0:
			pickup.collect()

func _on_pickup_collected(kind: String) -> void:
	if not run_active:
		return
	if kind == "coin":
		coins += 1
		run_coins += 1
	elif kind == "fuel":
		fuel = fuel_capacity
		status_label.text = tr("FUEL FULL")
		_animate_status_feedback(Color(0.36, 1.0, 0.42))
	save_dirty = true
	if kind == "coin":
		status_label.text = tr("+1 COIN")
		_animate_status_feedback(Color(1.0, 0.78, 0.18))


func _animate_status_feedback(feedback_color: Color) -> void:
	if not is_instance_valid(status_label):
		return
	status_label.modulate = feedback_color
	status_label.scale = Vector2.ONE * 1.12
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(status_label, "modulate", Color.WHITE, 0.42)
	tween.tween_property(status_label, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_vehicle_died(reason: String) -> void:
	_end_run(reason)


func _end_run(reason: String) -> void:
	if not run_active:
		return
	run_active = false
	game_finished = true
	if is_instance_valid(vehicle):
		vehicle.controls_enabled = false
	for particles in dust_particles:
		if is_instance_valid(particles): particles.emitting = false
	for particles in splash_particles:
		if is_instance_valid(particles): particles.emitting = false
	if is_instance_valid(rain_particles): rain_particles.emitting = false
	# A finished run must leave the jeep clean, including the rollover state.
	vehicle_mud = 0.0
	vehicle_dust = 0.0
	vehicle_water_stains = 0.0
	if is_instance_valid(vehicle) and vehicle.has_method("set_surface_dirt"):
		vehicle.call("set_surface_dirt", 0.0, 0.0, 0.0)
	if is_instance_valid(reset_button):
		reset_button.visible = false
	coins += 0
	best_distance = maxf(best_distance, run_distance)
	_save_game()
	Input.action_release("accelerate")
	Input.action_release("brake")
	Input.action_release("tilt_left")
	Input.action_release("tilt_right")
	_show_game_over(reason)


func _reset_run() -> void:
	if not run_active:
		return
	best_distance = maxf(best_distance, run_distance)
	_save_game()
	Input.action_release("accelerate")
	Input.action_release("brake")
	Input.action_release("tilt_left")
	Input.action_release("tilt_right")
	_start_run()


func _start_run() -> void:
	get_tree().paused = false
	# Dirt is run-specific; never carry mud into a new vehicle/run.
	vehicle_mud = 0.0
	vehicle_dust = 0.0
	vehicle_water_stains = 0.0
	for child in terrain_root.get_children():
		child.queue_free()
	for child in pickup_root.get_children():
		child.queue_free()
	for particles in dust_particles:
		if is_instance_valid(particles):
			particles.emitting = false
	dust_particles.clear()
	for particles in splash_particles:
		if is_instance_valid(particles):
			particles.emitting = false
	splash_particles.clear()
	surface_hazards.clear()
	tire_mark_nodes.clear()
	tire_mark_timer = 0.0
	soft_bridge_planks.clear()
	soft_bridge_rope_segments.clear()
	soft_bridge_sections.clear()
	nearby_terrain_bases.clear()
	if is_instance_valid(vehicle):
		vehicle.queue_free()
	next_x = -20.0
	terrain_y = 0.0
	terrain_slope = 0.0
	trail_width_current = 7.2
	trail_width_target = 7.2
	trail_width_change_countdown = 0
	run_distance = 0.0
	run_coins = 0
	checkpoint_next = CHECKPOINT_DISTANCE
	checkpoint_bonus = 25
	fuel_capacity = 100.0 + upgrades.fuel * 18.0
	fuel = fuel_capacity
	next_fuel_pickup_x = 400.0
	if is_instance_valid(fuel_bar):
		fuel_bar.max_value = fuel_capacity
		fuel_bar.value = fuel_capacity
	if PHYSICS_TEST_MODE:
		rng.seed = PHYSICS_TEST_SEED
	_generate_until(GENERATE_AHEAD)
	_create_vehicle()
	vehicle.call("set_surface_dirt", 0.0, 0.0, 0.0)
	vehicle.controls_enabled = true
	run_active = true
	game_finished = false
	if is_instance_valid(reset_button):
		reset_button.visible = true
	status_label.text = ""
	_clear_menu()


func _show_main_menu() -> void:
	if is_instance_valid(reset_button):
		reset_button.visible = false
	_clear_menu()
	menu_panel = _make_menu_panel("HILL CLIMB 3D")
	var column := menu_panel.get_child(0) as VBoxContainer
	_make_label(column, tr("BEST DISTANCE  %d m") % int(best_distance), 15)
	_make_label(column, tr("Winding roads. One more run."), 13)
	_add_menu_button(column, tr("START DRIVE"), _start_run)
	_add_menu_button(column, tr("GARAGE / UPGRADES"), _show_garage)
	_add_menu_button(column, tr("QUIT"), func(): get_tree().quit())
	_make_label(column, tr("LANGUAGE / IDIOMA"), 12)
	var language_option := OptionButton.new()
	language_option.add_item(tr("ENGLISH"), 0)
	language_option.add_item(tr("PORTUGUESE"), 1)
	language_option.selected = 1 if language_code == "pt_BR" else 0
	language_option.item_selected.connect(_on_language_selected)
	column.add_child(language_option)


func _show_game_over(reason: String) -> void:
	_clear_menu()
	menu_panel = _make_menu_panel("RUN OVER")
	var column := menu_panel.get_child(0) as VBoxContainer
	_make_label(column, tr(reason), 17)
	_make_label(column, tr("DISTANCE  %d m") % int(run_distance), 15)
	_make_label(column, tr("COINS EARNED  %d") % run_coins, 15)
	_add_menu_button(column, tr("TRY AGAIN"), _start_run)
	_add_menu_button(column, tr("GARAGE"), _show_garage)
	_add_menu_button(column, tr("MAIN MENU"), _show_main_menu)


func _show_garage() -> void:
	_clear_menu()
	menu_panel = _make_menu_panel("GARAGE")
	var column := menu_panel.get_child(0) as VBoxContainer
	_make_label(column, tr("AVAILABLE COINS  %d") % coins, 16)
	_make_upgrade_row(column, tr("ENGINE"), "engine", tr("More acceleration"))
	_make_upgrade_row(column, tr("SUSPENSION"), "suspension", tr("Less bouncing and better landing control"))
	_make_upgrade_row(column, tr("TIRES"), "tires", tr("Better grip and stability"))
	_make_upgrade_row(column, tr("FUEL TANK"), "fuel", tr("More time per run"))
	_add_menu_button(column, tr("BACK TO MENU"), _show_main_menu)


func _make_upgrade_row(parent: VBoxContainer, title: String, key: String, description: String) -> void:
	var row := VBoxContainer.new()
	parent.add_child(row)
	var level := int(upgrades[key])
	var cost := int(upgrade_costs[key] * pow(1.65, level))
	var label := _make_label(row, tr("%s  LV.%d  -  %d COINS") % [title, level, cost], 14)
	upgrade_labels[key] = label
	_make_label(row, description, 11)
	var button := Button.new()
	button.text = tr("UPGRADE")
	button.disabled = level >= 8 or coins < cost
	button.pressed.connect(_buy_upgrade.bind(key, cost))
	row.add_child(button)


func _buy_upgrade(key: String, cost: int) -> void:
	if coins < cost or int(upgrades[key]) >= 8:
		return
	coins -= cost
	upgrades[key] = int(upgrades[key]) + 1
	_save_game()
	_show_garage()


func _make_menu_panel(title: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(390, 95)
	panel.custom_minimum_size = Vector2(500, 510)
	panel.size = Vector2(500, 510)
	menu_layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = tr(title)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)
	return panel


func _add_menu_button(parent: VBoxContainer, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = tr(caption)
	button.custom_minimum_size = Vector2(0, 42)
	button.pressed.connect(callback)
	parent.add_child(button)


func _clear_menu() -> void:
	if menu_layer == null:
		menu_layer = CanvasLayer.new()
		menu_layer.name = "Menus"
		add_child(menu_layer)
	for child in menu_layer.get_children():
		menu_layer.remove_child(child)
		child.queue_free()


func _load_save() -> void:
	save.load("user://hill_climb_save.cfg")
	language_code = str(save.get_value("settings", "language", "en"))
	TranslationServer.set_locale(language_code)
	coins = int(save.get_value("progress", "coins", 0))
	best_distance = float(save.get_value("progress", "best_distance", 0.0))
	for key in upgrades.keys():
		upgrades[key] = int(save.get_value("upgrades", key, 0))


func _on_language_selected(index: int) -> void:
	language_code = "pt_BR" if index == 1 else "en"
	TranslationServer.set_locale(language_code)
	_save_game()
	_show_main_menu()


func _save_game() -> void:
	save_dirty = false
	save_elapsed = 0.0
	save.set_value("settings", "language", language_code)
	save.set_value("progress", "coins", coins)
	save.set_value("progress", "best_distance", best_distance)
	for key in upgrades.keys():
		save.set_value("upgrades", key, upgrades[key])
	save.save("user://hill_climb_save.cfg")


func _setup_touch_controls() -> void:
	if not OS.has_feature("mobile"):
		return
	touch_layer = CanvasLayer.new()
	touch_layer.name = "TouchControls"
	add_child(touch_layer)
	_add_touch_button(touch_layer, "LEFT", "tilt_left", Vector2(570, 520), Vector2(120, 72))
	_add_touch_button(touch_layer, "RIGHT", "tilt_right", Vector2(700, 520), Vector2(120, 72))
	_add_touch_button(touch_layer, "BRAKE", "brake", Vector2(850, 520), Vector2(130, 72))
	_add_touch_button(touch_layer, "GAS", "accelerate", Vector2(990, 520), Vector2(150, 72))


func _add_touch_button(layer: CanvasLayer, caption: String, action: String, button_position: Vector2, button_size: Vector2) -> void:
	var button := Button.new()
	button.text = tr(caption)
	button.position = button_position
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override("font_size", 18)
	button.button_down.connect(_on_touch_action.bind(action, true))
	button.button_up.connect(_on_touch_action.bind(action, false))
	layer.add_child(button)


func _on_touch_action(action: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
