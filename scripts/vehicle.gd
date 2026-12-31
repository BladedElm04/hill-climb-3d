extends RigidBody3D

signal died(reason: String)

const WHEEL_RADIUS: float = 0.36
const VISUAL_WHEEL_RADIUS: float = 0.43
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

var wheel_nodes: Array[Node3D] = []
var wheel_anchors: Array[Vector3] = []
var camera_rig: Node3D
var camera_target := Vector3.ZERO
var body_visual: MeshInstance3D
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
	axis_lock_linear_z = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	_build_vehicle()
	camera_target = global_position


func _physics_process(delta: float) -> void:
	if death_sent:
		return
	var throttle: float = Input.get_action_strength("accelerate") if controls_enabled else 0.0
	var brake: float = Input.get_action_strength("brake") if controls_enabled else 0.0
	grounded_wheels = _apply_suspension(delta)
	var grounded: bool = grounded_wheels > 0
	was_grounded = grounded
	# Rear-wheel drive: each driven wheel gets its own spring load and grip limit.
	slip_amount = 0.0
	var total_slip: float = 0.0
	var driven_wheels: int = 0
	var forward: Vector3 = global_basis.x.normalized()
	var turbo_multiplier: float = 1.0 if not turbo_active else 1.65
	var drive_input: float = throttle - brake
	var drive_multiplier: float = turbo_multiplier if throttle > brake else 1.0
	var engine_force: float = (24.0 + float(engine_level) * 3.2) * drive_input * drive_multiplier
	var upright_amount: float = global_basis.y.dot(Vector3.UP)
	var upright: bool = upright_amount > 0.1
	for i in range(wheel_nodes.size()):
		# Wheel anchors are created rear axle first (negative X), then front axle.
		var is_driven_wheel: bool = i < 2
		var normal_load: float = wheel_normal_load[i]
		if grounded and upright and normal_load > 0.0:
			var contact_normal: Vector3 = wheel_contact_normals[i]
			var wheel_forward: Vector3 = forward.slide(contact_normal).normalized()
			var contact_offset: Vector3 = wheel_contact_points[i] - global_position
			var contact_velocity: Vector3 = linear_velocity + angular_velocity.cross(contact_offset)
			var longitudinal_speed: float = contact_velocity.dot(wheel_forward)
			var grip: float = (0.82 + float(tire_level) * 0.16) * wheel_surface_grip[i]
			var traction_limit: float = normal_load * grip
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
		# Keep only light rotational damping so suspension and landings can rock the chassis.
		apply_torque(Vector3(0.0, 0.0, -angular_velocity.z * 0.75))
	angular_velocity.z = clampf(angular_velocity.z, -5.5, 5.5)

	for i in range(wheel_nodes.size()):
		wheel_nodes[i].rotation.z = wheel_spin[i]

	if upright_amount < -0.55:
		inverted_time += delta
	else:
		inverted_time = maxf(0.0, inverted_time - delta * 2.5)
	if inverted_time >= 1.0:
		death_sent = true
		died.emit("ROLLOVER")

func _process(delta: float) -> void:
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
	var chassis: BoxMesh = BoxMesh.new()
	chassis.size = Vector3(2.9, 0.88, 1.62)
	body_visual = MeshInstance3D.new()
	body_visual.mesh = chassis
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.95, 0.31, 0.08)
	paint.metallic = 0.25
	paint.roughness = 0.35
	body_visual.material_override = paint
	body_visual.position = Vector3(0.0, 0.2, 0.0)
	add_child(body_visual)
	var hood_mesh: BoxMesh = BoxMesh.new()
	hood_mesh.size = Vector3(0.95, 0.20, 1.58)
	var hood_visual: MeshInstance3D = MeshInstance3D.new()
	hood_visual.mesh = hood_mesh
	hood_visual.material_override = paint
	hood_visual.position = Vector3(0.88, 0.70, 0.0)
	add_child(hood_visual)
	var collision := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	# This collider sits inside the visible chassis footprint and above the
	# normal wheel contact envelope. It should engage only as an impact safeguard.
	body_shape.size = Vector3(2.95, 0.46, 1.2)
	collision.shape = body_shape
	collision.position = Vector3(0.0, 0.34, 0.0)
	add_child(collision)
	var cabin := MeshInstance3D.new()
	var cabin_mesh: BoxMesh = BoxMesh.new()
	cabin_mesh.size = Vector3(1.55, 0.82, 1.42)
	cabin.mesh = cabin_mesh
	cabin.material_override = paint
	cabin.position = Vector3(-0.25, 0.88, 0.0)
	add_child(cabin)
	var glass: StandardMaterial3D = StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.18, 0.23)
	glass.metallic = 0.25
	glass.roughness = 0.22
	var fender_material: StandardMaterial3D = StandardMaterial3D.new()
	fender_material.albedo_color = Color(0.045, 0.05, 0.055)
	fender_material.roughness = 0.95
	for side: float in [-1.0, 1.0]:
		var side_window_mesh: BoxMesh = BoxMesh.new()
		side_window_mesh.size = Vector3(1.22, 0.48, 0.045)
		var side_window: MeshInstance3D = MeshInstance3D.new()
		side_window.mesh = side_window_mesh
		side_window.material_override = glass
		side_window.position = Vector3(-0.25, 0.98, side * 0.735)
		add_child(side_window)
		var fender_mesh: BoxMesh = BoxMesh.new()
		fender_mesh.size = Vector3(0.78, 0.16, 0.12)
		for axle_x: float in [-1.125, 1.125]:
			var fender: MeshInstance3D = MeshInstance3D.new()
			fender.mesh = fender_mesh
			fender.material_override = fender_material
			fender.position = Vector3(axle_x, -0.12, side * 0.84)
			add_child(fender)
	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = Color(0.055, 0.06, 0.07)
	wheel_material.roughness = 0.95
	for x in [-1.125, 1.125]:
		for z in [-0.68, 0.68]:
			var anchor := Vector3(x, -0.08, z)
			wheel_anchors.append(anchor)
			var wheel_pivot := Node3D.new()
			wheel_pivot.position = anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH
			add_child(wheel_pivot)
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = VISUAL_WHEEL_RADIUS
			wheel_mesh.bottom_radius = VISUAL_WHEEL_RADIUS
			wheel_mesh.height = 0.34
			wheel_mesh.radial_segments = 32
			wheel.mesh = wheel_mesh
			wheel.material_override = wheel_material
			# Keep the cylinder's axle on the vehicle's Z axis. The pivot spins
			# around that axle without changing the mesh's wheel orientation.
			wheel.rotation.x = PI / 2.0
			wheel_pivot.add_child(wheel)
			wheel_nodes.append(wheel_pivot)
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	var camera := Camera3D.new()
	camera.position = Vector3(-6.8, 3.4, 12.5)
	camera.rotation_degrees = Vector3(-12.0, -25.0, 0.0)
	camera.fov = 58.0
	camera.current = true
	camera_rig.add_child(camera)
