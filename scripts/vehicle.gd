extends RigidBody3D

signal died(reason: String)

const WHEEL_RADIUS: float = 0.36
const VISUAL_WHEEL_RADIUS: float = 0.37
const SUSPENSION_REST_LENGTH: float = 0.62
const SUSPENSION_MAX_LENGTH: float = 1.22
const SUSPENSION_MIN_LENGTH: float = 0.28
const MAX_VISUAL_DROOP: float = SUSPENSION_MAX_LENGTH - WHEEL_RADIUS
const WHEEL_VISUAL_FOLLOW: float = 9.0
const RAYCAST_ORIGIN_LIFT: float = 0.20
const BUMP_STOP_RANGE: float = 0.14
const BUMP_STOP_STRENGTH: float = 105.0
const BUMP_STOP_DAMPING: float = 14.0
const MAX_TOTAL_SUSPENSION_FORCE: float = 210.0
const MIN_SPRING_STIFFNESS: float = 34.0
const MAX_SPRING_STIFFNESS: float = 62.0
const MIN_SPRING_DAMPING: float = 1.4
const MAX_SPRING_DAMPING: float = 3.2
const WHEEL_INERTIA: float = 0.32
const AIR_PITCH_TORQUE: float = 4.4
const AIR_PITCH_DAMPING: float = 1.15
const LANE_SPACING: float = 2.20
const MIN_LANE_CHANGE_SPEED: float = 3.5
const LANE_CHANGE_COOLDOWN: float = 0.30
const MAX_ROLL_ANGULAR_SPEED: float = 3.8
const MAX_GROUNDED_LATERAL_SPEED: float = 3.2

var lane_index: int = 1
var lane_change_cooldown: float = 0.0
var steering_visual_angle: float = 0.0
var wheel_nodes: Array[Node3D] = []
var wheel_anchors: Array[Vector3] = []
var suspension_visual_roots: Array[Node3D] = []
var axle_visual_roots: Array[Node3D] = []
var camera_rig: Node3D
var camera_target := Vector3.ZERO
var body_visual: MeshInstance3D
var paint_material: StandardMaterial3D
var headlight_lights: Array[SpotLight3D] = []
var dirt_layer_nodes: Array[MultiMeshInstance3D] = []
var dirt_layer_materials: Array[StandardMaterial3D] = []
var surface_dirt: float = 0.0
var engine_level := 0
var suspension_level := 0
var tire_level := 0
var inverted_time := 0.0
var death_sent := false
var wheel_spin: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_angular_speed: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_normal_load: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_contact_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var wheel_contact_normals: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
var controls_enabled: bool = false
var last_ground_normal := Vector3.UP
var grounded_wheels := 0
var slip_amount := 0.0
var was_grounded: bool = false
var engine_rpm: float = 900.0
var turbo_charge: float = 0.0
var turbo_active: bool = false
var wheel_surface_drag: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_surface_grip: Array[float] = [1.0, 1.0, 1.0, 1.0]
var driver_visual_root: Node3D
var driver_head_root: Node3D
var driver_previous_vertical_velocity: float = 0.0
var driver_visual_tilt: float = 0.0


func _ready() -> void:
	mass = 1.4
	gravity_scale = 1.0
	linear_damp = 0.08
	angular_damp = 0.45
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(-0.18, 0.22, 0.0)
	# Raycast springs provide the normal ride feel. A smaller, low-friction
	# chassis collider is retained as a hard safety limit for extreme impacts.
	collision_layer = 2
	collision_mask = 1
	var safety_material: PhysicsMaterial = PhysicsMaterial.new()
	safety_material.friction = 0.0
	safety_material.bounce = 0.0
	physics_material_override = safety_material
	continuous_cd = true
	can_sleep = false
	# Lateral movement is reserved for the three arcade lanes; pitch/yaw locks remain.
	axis_lock_linear_z = false
	# Allow natural roll when only one side of the vehicle remains supported.
	axis_lock_angular_x = false
	axis_lock_angular_y = true
	_build_vehicle()
	camera_target = global_position


func _physics_process(delta: float) -> void:
	if death_sent:
		return
	# Sample suspension first so lane input cannot steer the vehicle in mid-air.
	grounded_wheels = _apply_suspension(delta)
	var grounded: bool = grounded_wheels > 0
	var upright_amount: float = global_basis.y.dot(Vector3.UP)
	var upright: bool = upright_amount > 0.1
	var grounded_upright: bool = grounded and upright
	was_grounded = grounded
	lane_change_cooldown = maxf(0.0, lane_change_cooldown - delta)
	if controls_enabled and grounded_upright and absf(linear_velocity.x) >= MIN_LANE_CHANGE_SPEED and lane_change_cooldown <= 0.0:
		if Input.is_action_just_pressed("tilt_left") and lane_index > 0:
			lane_index -= 1
			lane_change_cooldown = LANE_CHANGE_COOLDOWN
		elif Input.is_action_just_pressed("tilt_right") and lane_index < 2:
			lane_index += 1
			lane_change_cooldown = LANE_CHANGE_COOLDOWN
	var lane_target_z: float = float(lane_index - 1) * LANE_SPACING
	if controls_enabled and grounded_upright:
		# Once the jeep is back on its wheels, guide it toward its selected
		# lane and prevent rollover momentum from carrying it across the track.
		var lane_error: float = lane_target_z - global_position.z
		var lateral_acceleration: float = clampf(lane_error * 14.0 - linear_velocity.z * 7.0, -24.0, 24.0)
		apply_central_force(Vector3(0.0, 0.0, lateral_acceleration * mass))
		linear_velocity.z = clampf(linear_velocity.z, -MAX_GROUNDED_LATERAL_SPEED, MAX_GROUNDED_LATERAL_SPEED)
	elif not controls_enabled:
		apply_central_force(Vector3(0.0, 0.0, -linear_velocity.z * mass * 5.0))
	var target_steering: float = clampf(-linear_velocity.z * 0.055, -0.34, 0.34)
	steering_visual_angle = lerpf(steering_visual_angle, target_steering, minf(delta * 10.0, 1.0))
	var throttle: float = Input.get_action_strength("accelerate") if controls_enabled else 0.0
	var brake: float = Input.get_action_strength("brake") if controls_enabled else 0.0
	# Rear-wheel drive: each driven wheel gets its own spring load and grip limit.
	slip_amount = 0.0
	var total_slip: float = 0.0
	var driven_wheels: int = 0
	var forward: Vector3 = global_basis.x.normalized()
	var turbo_multiplier: float = 1.0 if not turbo_active else 1.65
	var drive_input: float = throttle - brake
	var drive_multiplier: float = turbo_multiplier if throttle > brake else 1.0
	var engine_force: float = (24.0 + float(engine_level) * 3.2) * drive_input * drive_multiplier
	for i in range(wheel_nodes.size()):
		# Wheel anchors are created rear axle first (negative X), then front axle.
		var is_driven_wheel: bool = i < 2
		var normal_load: float = wheel_normal_load[i]
		if grounded and upright and normal_load > 0.0:
			var contact_normal: Vector3 = wheel_contact_normals[i]
			var wheel_forward: Vector3 = forward.slide(contact_normal).normalized()
			var wheel_right: Vector3 = wheel_forward.cross(contact_normal).normalized()
			var contact_offset: Vector3 = wheel_contact_points[i] - global_position
			var contact_velocity: Vector3 = linear_velocity + angular_velocity.cross(contact_offset)
			var longitudinal_speed: float = contact_velocity.dot(wheel_forward)
			var lateral_speed: float = contact_velocity.dot(wheel_right)
			var grip: float = (0.82 + float(tire_level) * 0.16) * wheel_surface_grip[i]
			var traction_limit: float = normal_load * grip
			# Tire side grip counters unwanted sideways travel after a landing or
			# partial rollover, but only while this wheel is actually on the road.
			var lateral_force: float = clampf(-lateral_speed * normal_load * 1.65, -traction_limit * 0.82, traction_limit * 0.82)
			apply_force(wheel_right * lateral_force, contact_offset)
			var requested_force: float = 0.0
			if is_driven_wheel:
				requested_force = engine_force * 0.5
			var actual_force: float = clampf(requested_force, -traction_limit, traction_limit)
			apply_force(wheel_forward * actual_force, contact_offset)
			var wheel_drag: float = wheel_surface_drag[i] * 0.25 * clampf(normal_load / 45.0, 0.0, 1.0)
			if wheel_drag > 0.0 and absf(longitudinal_speed) > 0.1:
				apply_force(-wheel_forward * signf(longitudinal_speed) * wheel_drag, contact_offset)
			if is_driven_wheel:
				var excess_force: float = absf(requested_force) - absf(actual_force)
				var wheel_torque: float = requested_force * WHEEL_RADIUS
				var tire_torque: float = actual_force * WHEEL_RADIUS
				wheel_angular_speed[i] += (wheel_torque - tire_torque) / WHEEL_INERTIA * delta
				if absf(requested_force) > traction_limit:
					total_slip += clampf(excess_force / maxf(absf(requested_force), 0.1), 0.0, 1.0)
					wheel_angular_speed[i] += signf(requested_force) * 5.0 * delta
				else:
					var target_angular_speed: float = longitudinal_speed / WHEEL_RADIUS
					wheel_angular_speed[i] = lerpf(wheel_angular_speed[i], target_angular_speed, minf(delta * 8.0, 1.0))
			else:
				var target_passive_speed: float = longitudinal_speed / WHEEL_RADIUS
				wheel_angular_speed[i] = lerpf(wheel_angular_speed[i], target_passive_speed, minf(delta * 10.0, 1.0))
			wheel_spin[i] -= wheel_angular_speed[i] * delta
			if is_driven_wheel:
				driven_wheels += 1
		else:
			wheel_normal_load[i] = 0.0
			wheel_angular_speed[i] = lerpf(wheel_angular_speed[i], 0.0, minf(delta * 2.0, 1.0))
			wheel_spin[i] -= wheel_angular_speed[i] * delta
	if driven_wheels > 0:
		slip_amount = total_slip / float(driven_wheels)
	engine_rpm = clampf(900.0 + absf((wheel_angular_speed[0] + wheel_angular_speed[1]) * 0.5) * 115.0, 900.0, 8500.0)
	if throttle > 0.65 and turbo_charge < 100.0:
		turbo_charge = minf(100.0, turbo_charge + delta * (10.0 + absf(linear_velocity.x) * 0.8))
	if not turbo_active and throttle > 0.65 and turbo_charge >= 99.0:
		turbo_active = true
	if turbo_active:
		turbo_charge = maxf(0.0, turbo_charge - delta * 38.0)
		if turbo_charge <= 0.0:
			turbo_active = false

	# Air controls change pitch more gradually; on the ground, brake input drives reverse.
	if not grounded:
		apply_torque(Vector3(0.0, 0.0, (throttle - brake) * AIR_PITCH_TORQUE - angular_velocity.z * AIR_PITCH_DAMPING))
	else:
		# Keep light pitch damping so suspension and landings can rock the chassis.
		apply_torque(Vector3(0.0, 0.0, -angular_velocity.z * 0.75))
	if grounded_upright:
		# A landed, upright jeep should settle instead of continuing a huge roll.
		apply_torque(Vector3(-angular_velocity.x * 4.0, 0.0, 0.0))
	angular_velocity.x = clampf(angular_velocity.x, -MAX_ROLL_ANGULAR_SPEED, MAX_ROLL_ANGULAR_SPEED)
	angular_velocity.z = clampf(angular_velocity.z, -5.5, 5.5)

	for i in range(wheel_nodes.size()):
		wheel_nodes[i].rotation.z = wheel_spin[i]
		wheel_nodes[i].rotation.y = steering_visual_angle if i >= 2 else 0.0
	_update_suspension_visuals()

	if upright_amount < -0.55:
		inverted_time += delta
	else:
		inverted_time = maxf(0.0, inverted_time - delta * 2.5)
	if inverted_time >= 1.0:
		death_sent = true
		died.emit("ROLLOVER")

func _process(delta: float) -> void:
	_update_driver_visual(delta)
	if not is_instance_valid(camera_rig):
		return
	var target := global_position + Vector3(0.0, 0.9, 0.0)
	target.x += clampf(linear_velocity.x * 0.2, -1.0, 4.0)
	target.y += clampf(linear_velocity.y * 0.1, -0.5, 1.2)
	camera_target = camera_target.lerp(target, minf(delta * 3.2, 1.0))
	camera_rig.global_position = camera_target
	camera_rig.global_basis = Basis.IDENTITY


func _apply_suspension(delta: float) -> int:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var suspension_progress: float = clampf(float(suspension_level) / 8.0, 0.0, 1.0)
	var spring_strength: float = lerpf(MIN_SPRING_STIFFNESS, MAX_SPRING_STIFFNESS, suspension_progress)
	var damping: float = lerpf(MIN_SPRING_DAMPING, MAX_SPRING_DAMPING, suspension_progress)
	var suspension_travel: float = SUSPENSION_MAX_LENGTH
	var contacts: int = 0
	var normal_sum := Vector3.ZERO
	for i in range(wheel_anchors.size()):
		wheel_normal_load[i] = 0.0
		var anchor: Vector3 = wheel_anchors[i]
		var anchor_world: Vector3 = to_global(anchor)
		var suspension_up: Vector3 = global_basis.y.normalized()
		var down: Vector3 = -suspension_up
		# Start slightly above the suspension anchor so a brief chassis/terrain
		# overlap does not immediately put the probe origin inside the ground.
		var ray_start: Vector3 = anchor_world + suspension_up * RAYCAST_ORIGIN_LIFT
		var ray_end: Vector3 = ray_start + down * (suspension_travel + RAYCAST_ORIGIN_LIFT + 0.12)
		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
		query.collision_mask = 1
		query.exclude = [get_rid()]
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			# Keep the wheel visually attached to the chassis during flight.
			var droop_target: Vector3 = anchor + Vector3.DOWN * MAX_VISUAL_DROOP
			var airborne_visual_follow: float = minf(delta * 12.0, 1.0)
			wheel_nodes[i].position = wheel_nodes[i].position.lerp(droop_target, airborne_visual_follow)
			continue
		var distance: float = maxf(0.0, ray_start.distance_to(hit.position) - RAYCAST_ORIGIN_LIFT)
		if distance > SUSPENSION_MAX_LENGTH:
			# A ray may still see the ground after the suspension has reached full droop.
			# Do not visually pin the wheel to that distant surface during a wheelie.
			var droop_target: Vector3 = anchor + Vector3.DOWN * MAX_VISUAL_DROOP
			var airborne_visual_follow: float = minf(delta * 12.0, 1.0)
			wheel_nodes[i].position = wheel_nodes[i].position.lerp(droop_target, airborne_visual_follow)
			continue
		var suspension_length: float = clampf(distance, SUSPENSION_MIN_LENGTH, SUSPENSION_MAX_LENGTH)
		var compression: float = SUSPENSION_REST_LENGTH - suspension_length
		var normal: Vector3 = hit.normal.normalized()
		var contact_point: Vector3 = hit.position + normal * WHEEL_RADIUS
		var offset: Vector3 = contact_point - global_position
		var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(offset)
		# The chassis receives spring support at the suspension anchor. The
		# visual wheel can extend toward the ground, but the spring never pulls
		# the chassis down when the wheel unloads or leaves a crest.
		var spring_force: float = clampf(compression * spring_strength - point_velocity.dot(normal) * damping, 0.0, 85.0)
		# Progressive bump stop adds resistance only near maximum compression;
		# it is not active during ordinary suspension travel or takeoff.
		var bump_stop_progress: float = clampf((SUSPENSION_MIN_LENGTH + BUMP_STOP_RANGE - distance) / BUMP_STOP_RANGE, 0.0, 1.0)
		var closing_speed: float = maxf(0.0, -point_velocity.dot(normal))
		var bump_stop_force: float = pow(bump_stop_progress, 2.0) * BUMP_STOP_STRENGTH + closing_speed * bump_stop_progress * BUMP_STOP_DAMPING
		var total_suspension_force: float = clampf(spring_force + bump_stop_force, 0.0, MAX_TOTAL_SUSPENSION_FORCE)
		if total_suspension_force > 0.5:
			var anchor_offset: Vector3 = anchor_world - global_position
			apply_force(normal * total_suspension_force, anchor_offset)
			wheel_normal_load[i] = total_suspension_force
			wheel_contact_points[i] = contact_point
			wheel_contact_normals[i] = normal
			contacts += 1
			normal_sum += normal
		var wheel_center: Vector3 = hit.position + normal * WHEEL_RADIUS
		var target_position: Vector3 = to_local(wheel_center)
		var grounded_visual_follow: float = minf(delta * WHEEL_VISUAL_FOLLOW, 1.0)
		wheel_nodes[i].position = wheel_nodes[i].position.lerp(target_position, grounded_visual_follow)
	if contacts > 0:
		last_ground_normal = (normal_sum / float(contacts)).normalized()
	return contacts


func _has_ground_contact() -> bool:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for anchor in wheel_anchors:
		var start: Vector3 = to_global(anchor) + global_basis.y.normalized() * RAYCAST_ORIGIN_LIFT
		var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * (SUSPENSION_REST_LENGTH + RAYCAST_ORIGIN_LIFT + 0.07))
		query.collision_mask = 1
		query.exclude = [get_rid()]
		if not space_state.intersect_ray(query).is_empty():
			return true
	return false


func _build_vehicle() -> void:
	# Classic open-top utility jeep. All parts below are visual only;
	# the original chassis collider, suspension anchors and wheel physics stay intact.
	paint_material = StandardMaterial3D.new()
	paint_material.albedo_color = Color(0.31, 0.39, 0.22)
	var paint := paint_material
	paint.metallic = 0.05
	paint.roughness = 0.82
	var dark_paint := StandardMaterial3D.new()
	dark_paint.albedo_color = Color(0.075, 0.085, 0.065)
	dark_paint.roughness = 0.92
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.035, 0.04, 0.038)
	rubber.roughness = 0.98
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.42, 0.44, 0.39)
	metal.metallic = 0.68
	metal.roughness = 0.42
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.10, 0.19, 0.21, 0.48)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.18
	var seat_material := StandardMaterial3D.new()
	seat_material.albedo_color = Color(0.16, 0.105, 0.065)
	seat_material.roughness = 0.95
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.72, 0.48, 0.32)
	skin.roughness = 0.9
	var clothes := StandardMaterial3D.new()
	clothes.albedo_color = Color(0.22, 0.28, 0.19)
	clothes.roughness = 0.95
	var pants := StandardMaterial3D.new()
	pants.albedo_color = Color(0.12, 0.16, 0.12)
	pants.roughness = 0.98
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.12, 0.075, 0.045)
	hair.roughness = 1.0

	# Lower tub and front engine hood.
	body_visual = _add_box_visual("JeepBodyTub", Vector3(2.65, 0.48, 1.48), Vector3(-0.05, 0.12, 0.0), paint)
	_create_mud_splatter_visuals()
	_add_box_visual("FlatEngineHood", Vector3(1.12, 0.25, 1.52), Vector3(0.91, 0.57, 0.0), paint)
	_add_box_visual("FrontGrille", Vector3(0.055, 0.43, 0.78), Vector3(1.49, 0.48, 0.0), dark_paint)
	for grille_z in [-0.27, -0.18, -0.09, 0.0, 0.09, 0.18, 0.27]:
		_add_box_visual("GrilleSlat", Vector3(0.07, 0.31, 0.035), Vector3(1.525, 0.48, grille_z), metal)
	_add_box_visual("FrontBumper", Vector3(0.22, 0.16, 1.88), Vector3(1.62, 0.12, 0.0), metal)
	_add_box_visual("RearBumper", Vector3(0.18, 0.15, 1.78), Vector3(-1.47, 0.02, 0.0), metal)

	# Open side panels, steps and wheel arches.
	for side: float in [-1.0, 1.0]:
		# Keep the tub and running board between the wheel wells. The tires
		# travel upward by over 0.3 m at full compression, so the fender lips
		# sit above the complete visual tire envelope instead of cutting through it.
		_add_box_visual("SideTubPanel", Vector3(1.30, 0.43, 0.08), Vector3(-0.02, 0.31, side * 0.58), paint)
		_add_box_visual("SideStep", Vector3(1.25, 0.09, 0.16), Vector3(-0.02, -0.02, side * 0.78), dark_paint)
		_add_box_visual("FrontFender", Vector3(0.82, 0.13, 0.20), Vector3(1.08, 0.25, side * 0.84), paint)
		_add_box_visual("RearFender", Vector3(0.82, 0.13, 0.20), Vector3(-1.12, 0.25, side * 0.84), paint)
		_add_box_visual("HeadlightHousing", Vector3(0.10, 0.30, 0.34), Vector3(1.48, 0.57, side * 0.58), dark_paint)
		var headlamp_material := StandardMaterial3D.new()
		headlamp_material.albedo_color = Color(0.92, 0.84, 0.58)
		headlamp_material.emission_enabled = true
		headlamp_material.emission = Color(1.0, 0.82, 0.48)
		headlamp_material.emission_energy_multiplier = 0.18
		_add_sphere_visual("RoundHeadlight", Vector3(1.545, 0.59, side * 0.58), 0.115, headlamp_material)
		var headlight := SpotLight3D.new()
		headlight.name = "FunctionalHeadlight"
		headlight.position = Vector3(1.66, 0.52, side * 0.58)
		# Aim the cone down onto the road from the normal driving position,
		# while keeping enough width to illuminate nearby terrain props too.
		headlight.light_color = Color(1.0, 0.84, 0.58)
		headlight.light_energy = 9.5
		headlight.spot_range = 28.0
		headlight.spot_angle = 58.0
		headlight.spot_angle_attenuation = 0.8
		headlight.shadow_enabled = false
		headlight.light_specular = 0.12
		headlight.visible = false
		add_child(headlight)
		headlight.look_at(headlight.global_position + Vector3(1.0, -0.18, 0.0), Vector3.UP)
		headlight_lights.append(headlight)
		_add_box_visual("TailLight", Vector3(0.09, 0.22, 0.16), Vector3(-1.42, 0.25, side * 0.70), dark_paint)

	# Upright split windshield frame, with a subtle glass panel.
	_add_box_visual("WindshieldGlass", Vector3(0.045, 0.66, 1.40), Vector3(0.43, 1.02, 0.0), glass, -0.10)
	_add_box_visual("WindshieldTop", Vector3(0.11, 0.10, 1.62), Vector3(0.39, 1.39, 0.0), dark_paint, -0.10)
	for side: float in [-1.0, 1.0]:
		_add_box_visual("WindshieldPillar", Vector3(0.10, 0.78, 0.11), Vector3(0.43, 1.02, side * 0.76), paint, -0.10)
	# Rear roll bar: the cabin remains completely open.
	_add_box_visual("RollBarCross", Vector3(0.11, 0.11, 1.52), Vector3(-1.12, 1.32, 0.0), dark_paint)
	for side: float in [-1.0, 1.0]:
		_add_box_visual("RollBarLeg", Vector3(0.11, 0.86, 0.11), Vector3(-1.12, 0.91, side * 0.70), dark_paint, -0.08)

	# Seats and a more readable stylized driver. The character is grouped
	# under a visual pivot so bumps can animate him without affecting physics.
	_add_box_visual("DriverSeatBase", Vector3(0.62, 0.16, 0.60), Vector3(-0.43, 0.43, 0.0), seat_material)
	_add_box_visual("DriverSeatBack", Vector3(0.18, 0.68, 0.60), Vector3(-0.72, 0.77, 0.0), seat_material, -0.12)
	_add_box_visual("PassengerSeatBase", Vector3(0.62, 0.16, 0.48), Vector3(-0.43, 0.43, -0.48), seat_material)
	_add_box_visual("PassengerSeatBack", Vector3(0.18, 0.68, 0.48), Vector3(-0.72, 0.77, -0.48), seat_material, -0.12)
	var eye_white := StandardMaterial3D.new()
	eye_white.albedo_color = Color(0.94, 0.90, 0.78)
	var eye_pupil := StandardMaterial3D.new()
	eye_pupil.albedo_color = Color(0.055, 0.035, 0.025)
	driver_visual_root = Node3D.new()
	driver_visual_root.name = "DriverVisualRoot"
	driver_visual_root.position = Vector3(-0.25, 0.95, 0.30)
	add_child(driver_visual_root)
	_add_capsule_visual("DriverTorso", Vector3.ZERO, 0.23, 0.62, clothes, -0.08, driver_visual_root)
	_add_box_visual("DriverJacketFront", Vector3(0.30, 0.34, 0.035), Vector3(0.13, -0.03, 0.0), clothes, -0.08, driver_visual_root)
	_add_box_visual("DriverCollar", Vector3(0.19, 0.08, 0.30), Vector3(0.02, 0.27, 0.0), dark_paint, -0.08, driver_visual_root)
	_add_box_visual("DriverLegs", Vector3(0.49, 0.20, 0.42), Vector3(0.22, -0.39, 0.0), pants, -0.10, driver_visual_root)
	_add_capsule_visual("DriverArmNear", Vector3(0.19, -0.02, 0.19), 0.075, 0.47, clothes, 1.00, driver_visual_root)
	_add_capsule_visual("DriverArmFar", Vector3(0.19, -0.02, -0.19), 0.075, 0.47, clothes, 1.00, driver_visual_root)
	_add_sphere_visual("DriverHandNear", Vector3(0.43, -0.15, 0.19), 0.078, skin, driver_visual_root)
	_add_sphere_visual("DriverHandFar", Vector3(0.43, -0.15, -0.19), 0.078, skin, driver_visual_root)
	driver_head_root = Node3D.new()
	driver_head_root.name = "DriverHeadPivot"
	driver_head_root.position = Vector3(0.06, 0.43, 0.0)
	driver_visual_root.add_child(driver_head_root)
	_add_sphere_visual("DriverHead", Vector3.ZERO, 0.205, skin, driver_head_root)
	_add_sphere_visual("DriverHair", Vector3(-0.035, 0.105, 0.0), 0.178, hair, driver_head_root)
	_add_sphere_visual("DriverEyeNear", Vector3(0.155, 0.035, 0.105), 0.034, eye_white, driver_head_root)
	_add_sphere_visual("DriverEyeFar", Vector3(0.155, 0.035, -0.105), 0.034, eye_white, driver_head_root)
	_add_sphere_visual("DriverPupilNear", Vector3(0.183, 0.035, 0.115), 0.016, eye_pupil, driver_head_root)
	_add_sphere_visual("DriverPupilFar", Vector3(0.183, 0.035, -0.095), 0.016, eye_pupil, driver_head_root)
	_add_sphere_visual("DriverNose", Vector3(0.195, -0.025, 0.0), 0.045, skin, driver_head_root)
	_add_box_visual("DriverMouth", Vector3(0.025, 0.018, 0.075), Vector3(0.18, -0.085, 0.0), hair, 0.0, driver_head_root)
	_add_torus_visual("SteeringWheel", Vector3(0.40, 0.83, 0.30), 0.17, 0.205, dark_paint)

	# Main chassis safety collider.
	var collision := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(2.95, 0.46, 1.2)
	collision.shape = body_shape
	collision.position = Vector3(0.0, 0.34, 0.0)
	add_child(collision)

	# Protective collision rails keep the open jeep's roll cage and occupants
	# from visually clipping through the terrain during a rollover.
	var roof_guard := CollisionShape3D.new()
	roof_guard.name = "RolloverRoofGuard"
	var roof_guard_shape := BoxShape3D.new()
	roof_guard_shape.size = Vector3(2.65, 0.18, 1.35)
	roof_guard.shape = roof_guard_shape
	roof_guard.position = Vector3(-0.08, 1.02, 0.0)
	add_child(roof_guard)

	for side in [-1.0, 1.0]:
		var side_guard := CollisionShape3D.new()
		side_guard.name = "RolloverSideGuard"
		var side_guard_shape := BoxShape3D.new()
		side_guard_shape.size = Vector3(2.65, 0.72, 0.16)
		side_guard.shape = side_guard_shape
		side_guard.position = Vector3(-0.08, 0.70, side * 0.66)
		add_child(side_guard)

	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = Color(0.035, 0.042, 0.045)
	wheel_material.roughness = 0.98
	var tread_material := StandardMaterial3D.new()
	tread_material.albedo_color = Color(0.075, 0.082, 0.078)
	tread_material.roughness = 1.0
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = Color(0.48, 0.50, 0.45)
	rim_material.metallic = 0.48
	rim_material.roughness = 0.52
	var hub_material := StandardMaterial3D.new()
	hub_material.albedo_color = Color(0.16, 0.18, 0.16)
	hub_material.metallic = 0.35
	hub_material.roughness = 0.72
	for x in [-1.125, 1.125]:
		for z in [-0.68, 0.68]:
			var anchor := Vector3(x, -0.08, z)
			wheel_anchors.append(anchor)
			var wheel_pivot := Node3D.new()
			wheel_pivot.name = "WheelPivot"
			wheel_pivot.position = anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH
			add_child(wheel_pivot)
			var tire := MeshInstance3D.new()
			var tire_mesh := CylinderMesh.new()
			tire_mesh.top_radius = VISUAL_WHEEL_RADIUS
			tire_mesh.bottom_radius = VISUAL_WHEEL_RADIUS
			tire_mesh.height = 0.36
			tire_mesh.radial_segments = 40
			tire.mesh = tire_mesh
			tire.material_override = wheel_material
			tire.rotation.x = PI / 2.0
			wheel_pivot.add_child(tire)
			# Raised tread blocks are batched into one MultiMesh per wheel.
			var tread_mesh := BoxMesh.new()
			tread_mesh.size = Vector3(0.125, 0.075, 0.34)
			var tread_batch := MultiMesh.new()
			tread_batch.transform_format = MultiMesh.TRANSFORM_3D
			tread_batch.mesh = tread_mesh
			tread_batch.instance_count = 20
			for tread_index in range(20):
				var angle := TAU * float(tread_index) / 20.0
				var tread_basis := Basis(Vector3.FORWARD, angle)
				var tread_position := Vector3(cos(angle) * 0.32, sin(angle) * 0.32, 0.0)
				tread_batch.set_instance_transform(tread_index, Transform3D(tread_basis, tread_position))
			var tread_visual := MultiMeshInstance3D.new()
			tread_visual.name = "BatchedTireTread"
			tread_visual.multimesh = tread_batch
			tread_visual.material_override = tread_material
			tread_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wheel_pivot.add_child(tread_visual)
			# Both sidewalls receive a raised ring and a simple steel rim.
			for side: float in [-1.0, 1.0]:
				_add_torus_visual("TireSidewallRing", Vector3(0.0, 0.0, side * 0.185), 0.265, 0.345, tread_material, wheel_pivot)
				_add_cylinder_visual("SteelRim", Vector3(0.0, 0.0, side * 0.194), 0.255, 0.045, rim_material, wheel_pivot)
				_add_cylinder_visual("WheelHub", Vector3(0.0, 0.0, side * 0.222), 0.105, 0.055, hub_material, wheel_pivot)
				for lug_index in range(6):
					var lug_angle := TAU * float(lug_index) / 6.0
					var lug := _add_sphere_visual("WheelLug", Vector3(cos(lug_angle) * 0.17, sin(lug_angle) * 0.17, side * 0.225), 0.022, hub_material, wheel_pivot)
					lug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wheel_nodes.append(wheel_pivot)

	# Visible suspension assemblies: dark dampers with exposed steel coil springs.
	# They are purely decorative and follow the existing raycast wheel travel.
	var shock_material := StandardMaterial3D.new()
	shock_material.albedo_color = Color(0.12, 0.14, 0.13)
	shock_material.metallic = 0.42
	shock_material.roughness = 0.58
	var spring_material := StandardMaterial3D.new()
	spring_material.albedo_color = Color(0.62, 0.64, 0.57)
	spring_material.metallic = 0.72
	spring_material.roughness = 0.38
	for i in range(4):
		var suspension_root := Node3D.new()
		suspension_root.name = "VisibleCoilover"
		add_child(suspension_root)
		_add_cylinder_visual("ShockAbsorber", Vector3.ZERO, 0.075, 0.72, shock_material, suspension_root)
		_add_cylinder_visual("ShockRod", Vector3(0.0, 0.0, 0.0), 0.035, 0.84, metal, suspension_root)
		for coil_index in range(7):
			var coil_axis_position := -0.27 + float(coil_index) * 0.09
			_add_torus_visual("CoilSpring", Vector3(0.0, 0.0, coil_axis_position), 0.085, 0.125, spring_material, suspension_root)
		suspension_visual_roots.append(suspension_root)

	# One solid axle per wheel pair, kept between the inner tire sidewalls.
	for axle_index in range(2):
		var axle_root := Node3D.new()
		axle_root.name = "VisibleAxle"
		add_child(axle_root)
		_add_cylinder_visual("AxleTube", Vector3.ZERO, 0.075, 1.0, shock_material, axle_root)
		_add_cylinder_visual("DifferentialHousing", Vector3.ZERO, 0.13, 0.24, shock_material, axle_root)
		axle_visual_roots.append(axle_root)

	_update_suspension_visuals()

	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	var camera := Camera3D.new()
	camera.position = Vector3(-6.8, 3.4, 12.5)
	camera.rotation_degrees = Vector3(-12.0, -25.0, 0.0)
	camera.fov = 58.0
	camera.current = true
	camera_rig.add_child(camera)


func _update_suspension_visuals() -> void:
	# Coilovers sit just inboard of each tire. Their endpoints are recalculated
	# from the live wheel pivots every frame, so they follow full suspension travel.
	for i in range(mini(4, suspension_visual_roots.size())):
		var root := suspension_visual_roots[i]
		if not is_instance_valid(root) or i >= wheel_nodes.size():
			continue
		var side_sign := signf(wheel_anchors[i].z)
		var inward_offset := Vector3(0.08, 0.0, -side_sign * 0.32)
		var upper: Vector3 = wheel_anchors[i] + Vector3(0.0, 0.02, 0.0) + inward_offset
		var lower: Vector3 = wheel_nodes[i].position + Vector3(0.0, 0.10, 0.0) + inward_offset
		var span := lower - upper
		var length := maxf(span.length(), 0.22)
		root.position = (upper + lower) * 0.5
		root.basis = Basis(Quaternion(Vector3.FORWARD, span.normalized()))
		# Cylinder and torus helpers are rotated so their longitudinal axis is local Z.
		# Scale on Z to extend the damper and keep spring rings on the same axis.
		root.scale = Vector3(1.0, 1.0, length / 0.84)


	# Keep the axle centered between each pair and stop it before the tire sidewalls.
	for axle_index in range(mini(2, axle_visual_roots.size())):
		var left_index := axle_index * 2
		var right_index := left_index + 1
		if right_index >= wheel_nodes.size():
			continue
		var axle_root := axle_visual_roots[axle_index]
		if not is_instance_valid(axle_root):
			continue
		var left_pos: Vector3 = wheel_nodes[left_index].position
		var right_pos: Vector3 = wheel_nodes[right_index].position
		var axle_vector := right_pos - left_pos
		var axle_length := maxf(axle_vector.length() - 0.78, 0.20)
		axle_root.position = (left_pos + right_pos) * 0.5
		axle_root.basis = Basis(Quaternion(Vector3.FORWARD, axle_vector.normalized()))
		axle_root.scale = Vector3(1.0, 1.0, axle_length)



func _create_mud_splatter_visuals() -> void:
	# Three batched surface layers replace dozens of transparent patch meshes.
	# Every instance is flush with a real body panel; none is suspended in space.
	var patch_rng := RandomNumberGenerator.new()
	patch_rng.seed = 817263
	var layer_colors: Array[Color] = [
		Color(0.24, 0.12, 0.055, 0.0),
		Color(0.62, 0.49, 0.31, 0.0),
		Color(0.10, 0.19, 0.21, 0.0)
	]
	for layer_index in range(3):
		var layer_mesh := SphereMesh.new()
		layer_mesh.radial_segments = 8
		layer_mesh.rings = 4
		layer_mesh.radius = 1.0
		layer_mesh.height = 2.0
		var layer_material := StandardMaterial3D.new()
		layer_material.albedo_color = layer_colors[layer_index]
		layer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		layer_material.roughness = 1.0 if layer_index != 2 else 0.42
		layer_material.metallic = 0.0
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = layer_mesh
		batch.instance_count = 26
		var instance_index := 0
		for side: float in [-1.0, 1.0]:
			for patch_index in range(10):
				var patch_x := patch_rng.randf_range(-0.64, 0.64)
				var patch_y := patch_rng.randf_range(0.08, 0.47)
				var patch_scale := Vector3(patch_rng.randf_range(0.07, 0.19), patch_rng.randf_range(0.035, 0.10), 0.006)
				patch_scale *= 1.0 if layer_index == 0 else (0.78 if layer_index == 1 else 0.58)
				var patch_transform := Transform3D(Basis.from_scale(patch_scale), Vector3(patch_x, patch_y, side * 0.626))
				batch.set_instance_transform(instance_index, patch_transform)
				instance_index += 1
		for patch_index in range(6):
			var hood_x := patch_rng.randf_range(0.48, 1.31)
			var hood_z := patch_rng.randf_range(-0.65, 0.65)
			var hood_scale := Vector3(patch_rng.randf_range(0.06, 0.16), 0.006, patch_rng.randf_range(0.045, 0.13))
			hood_scale *= 1.0 if layer_index == 0 else (0.78 if layer_index == 1 else 0.58)
			batch.set_instance_transform(instance_index, Transform3D(Basis.from_scale(hood_scale), Vector3(hood_x, 0.696, hood_z)))
			instance_index += 1
		var layer_node := MultiMeshInstance3D.new()
		layer_node.name = "VehicleDirtLayer%d" % layer_index
		layer_node.multimesh = batch
		layer_node.material_override = layer_material
		layer_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(layer_node)
		dirt_layer_nodes.append(layer_node)
		dirt_layer_materials.append(layer_material)



func set_surface_dirt(mud_amount: float, dust_amount: float = 0.0, water_amount: float = 0.0) -> void:
	var layer_amounts: Array[float] = [clampf(mud_amount, 0.0, 1.0), clampf(dust_amount, 0.0, 1.0), clampf(water_amount, 0.0, 1.0)]
	for layer_index in range(mini(3, dirt_layer_materials.size())):
		var layer_alpha: float = clampf((layer_amounts[layer_index] - 0.025) * 0.78, 0.0, 0.68)
		var layer_color: Color = dirt_layer_materials[layer_index].albedo_color
		layer_color.a = layer_alpha
		dirt_layer_materials[layer_index].albedo_color = layer_color
		dirt_layer_nodes[layer_index].visible = layer_alpha > 0.02


func set_headlights_enabled(enabled: bool) -> void:
	for headlight in headlight_lights:
		if is_instance_valid(headlight):
			headlight.visible = enabled


func _update_driver_visual(delta: float) -> void:
	if not is_instance_valid(driver_visual_root):
		return
	var vertical_acceleration := (linear_velocity.y - driver_previous_vertical_velocity) / maxf(delta, 0.001)
	driver_previous_vertical_velocity = linear_velocity.y
	# Counter-lean on climbs/landings, plus a small suspension-like body bob.
	var target_tilt := clampf(-angular_velocity.z * 0.105 - vertical_acceleration * 0.0018, -0.30, 0.30)
	driver_visual_tilt = lerpf(driver_visual_tilt, target_tilt, minf(delta * 7.5, 1.0))
	driver_visual_root.rotation.z = driver_visual_tilt
	driver_visual_root.position.y = 0.95 + clampf(-vertical_acceleration * 0.0012, -0.065, 0.065)
	if is_instance_valid(driver_head_root):
		driver_head_root.rotation.z = -driver_visual_tilt * 0.32


func _add_box_visual(part_name: String, size: Vector3, part_position: Vector3, material: Material, rotation_z: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	part.rotation.z = rotation_z
	(parent if parent != null else self).add_child(part)
	return part


func _add_sphere_visual(part_name: String, part_position: Vector3, radius: float, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	(parent if parent != null else self).add_child(part)
	return part


func _add_capsule_visual(part_name: String, part_position: Vector3, radius: float, height: float, material: Material, rotation_z: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	part.rotation.z = rotation_z
	(parent if parent != null else self).add_child(part)
	return part


func _add_torus_visual(part_name: String, part_position: Vector3, inner_radius: float, outer_radius: float, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = 20
	mesh.ring_segments = 8
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	part.rotation.x = PI / 2.0
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(part)
	return part


func _add_cylinder_visual(part_name: String, part_position: Vector3, radius: float, height: float, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.position = part_position
	part.rotation.x = PI / 2.0
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(part)
	return part
