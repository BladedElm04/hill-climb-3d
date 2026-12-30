extends RigidBody3D

signal died(reason: String)

const WHEEL_RADIUS := 0.48
const SUSPENSION_REST_LENGTH := 0.62
const SUSPENSION_MAX_LENGTH := 1.18
const SPRING_STIFFNESS := 105.0
const SPRING_DAMPING := 15.0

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
var wheel_spin := [0.0, 0.0, 0.0, 0.0]
var last_ground_normal := Vector3.UP
var grounded_wheels := 0
var slip_amount := 0.0
var was_grounded: bool = false
var engine_rpm: float = 900.0
var turbo_charge: float = 0.0
var turbo_active: bool = false


func _ready() -> void:
	mass = 1.4
	gravity_scale = 1.0
	linear_damp = 0.08
	angular_damp = 2.2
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
	var throttle := Input.get_action_strength("accelerate")
	var brake := Input.get_action_strength("brake")
	var drive := throttle - brake
	grounded_wheels = _apply_suspension(delta)
	var grounded := grounded_wheels > 0
	# A short rebound impulse on touchdown adds a readable arcade bounce.
	if grounded and not was_grounded and linear_velocity.dot(last_ground_normal) < -2.0:
		var landing_speed: float = -linear_velocity.dot(last_ground_normal)
		var rebound_strength: float = clampf(landing_speed * 0.28, 0.0, 5.5)
		apply_central_impulse(last_ground_normal * rebound_strength * mass)
	was_grounded = grounded
	engine_rpm = clampf(900.0 + absf(linear_velocity.x) * 310.0 + absf(drive) * 2200.0 + slip_amount * 1800.0, 900.0, 8500.0)
	if throttle > 0.65 and turbo_charge < 100.0:
		turbo_charge = minf(100.0, turbo_charge + delta * (10.0 + absf(linear_velocity.x) * 0.8))
	if not turbo_active and throttle > 0.65 and turbo_charge >= 99.0:
		turbo_active = true
	if turbo_active:
		turbo_charge = maxf(0.0, turbo_charge - delta * 38.0)
		if turbo_charge <= 0.0:
			turbo_active = false
	var upright_amount := global_basis.y.dot(Vector3.UP)
	var upright := upright_amount > 0.1

	# Engine torque is converted to traction along the ground plane. The
	# available force is limited by normal load and tire grip, so steep hills
	# and weak upgrades naturally cause wheelspin instead of free climbing.
	slip_amount = 0.0
	if grounded and upright and absf(drive) > 0.01:
		var ground_normal := last_ground_normal.normalized()
		var forward := global_basis.x.slide(ground_normal).normalized()
		if forward.length_squared() > 0.01:
			var turbo_multiplier: float = 1.0 if not turbo_active else 1.65
			var engine_force: float = (18.0 + engine_level * 2.8) * drive * turbo_multiplier
			var normal_load := mass * 9.8 * float(grounded_wheels) / 4.0
			var grip: float = 0.48 + tire_level * 0.16
			var max_traction: float = normal_load * grip
			var actual_force: float = clampf(engine_force, -max_traction, max_traction)
			slip_amount = clampf((absf(engine_force) - max_traction) / maxf(engine_force, 1.0), 0.0, 1.0)
			apply_central_force(forward * actual_force)
			# Tire spin increases when engine torque exceeds available grip.
			for i in range(wheel_spin.size()):
				wheel_spin[i] += (linear_velocity.length() / WHEEL_RADIUS + drive * slip_amount * 18.0) * delta
	else:
		for i in range(wheel_spin.size()):
			wheel_spin[i] += linear_velocity.length() / WHEEL_RADIUS * delta

	# Air controls only change pitch. Ground braking is ordinary tire braking.
	if not grounded:
		apply_torque(Vector3(0.0, 0.0, (throttle - brake) * 7.0 - angular_velocity.z * 3.5))
	else:
		if brake > 0.01:
			var tangent_velocity := linear_velocity.slide(last_ground_normal)
			apply_central_force(-tangent_velocity * (mass * (2.0 + tire_level * 0.15)))
		apply_torque(Vector3(0.0, 0.0, -angular_velocity.z * 3.2))
	angular_velocity.z = clampf(angular_velocity.z, -2.2, 2.2)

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


func _apply_suspension(_delta: float) -> int:
	var space_state := get_world_3d().direct_space_state
	var spring_strength := SPRING_STIFFNESS + suspension_level * 18.0
	var contacts := 0
	var normal_sum := Vector3.ZERO
	for i in range(wheel_anchors.size()):
		var anchor := wheel_anchors[i]
		var ray_start := to_global(anchor)
		var down := -global_basis.y.normalized()
		var ray_end := ray_start + down * (SUSPENSION_MAX_LENGTH + 0.12)
		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
		query.exclude = [get_rid()]
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			var rest_target := anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH
			wheel_nodes[i].position = wheel_nodes[i].position.lerp(rest_target, 0.25)
			continue
		var distance := ray_start.distance_to(hit.position)
		var compression := SUSPENSION_REST_LENGTH - distance
		var normal: Vector3 = hit.normal.normalized()
		var offset: Vector3 = hit.position - global_position
		var point_velocity := linear_velocity + angular_velocity.cross(offset)
		if compression > 0.0:
			var damping := SPRING_DAMPING + suspension_level * 1.8
			var spring_force := clampf(compression * spring_strength - point_velocity.dot(normal) * damping, 0.0, 230.0)
			apply_force(normal * spring_force, offset)
			contacts += 1
			normal_sum += normal
		var target_position := to_local(hit.position) + normal * WHEEL_RADIUS
		wheel_nodes[i].position = wheel_nodes[i].position.lerp(target_position, 0.65)
	if contacts > 0:
		last_ground_normal = (normal_sum / float(contacts)).normalized()
	return contacts

func _has_ground_contact() -> bool:
	var space_state := get_world_3d().direct_space_state
	for anchor in wheel_anchors:
		var start := to_global(anchor)
		var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * (SUSPENSION_REST_LENGTH + 0.07))
		query.exclude = [get_rid()]
		if not space_state.intersect_ray(query).is_empty():
			return true
	return false


func _build_vehicle() -> void:
	var chassis := BoxMesh.new()
	chassis.size = Vector3(2.8, 0.65, 1.5)
	body_visual = MeshInstance3D.new()
	body_visual.mesh = chassis
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.95, 0.31, 0.08)
	paint.metallic = 0.25
	paint.roughness = 0.35
	body_visual.material_override = paint
	body_visual.position = Vector3(0.0, 0.2, 0.0)
	add_child(body_visual)
	var collision := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(2.65, 0.7, 1.35)
	collision.shape = body_shape
	collision.position = Vector3(0.0, 0.2, 0.0)
	add_child(collision)
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.15, 0.65, 1.2)
	cabin.mesh = cabin_mesh
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.24, 0.3)
	glass.metallic = 0.35
	glass.roughness = 0.2
	cabin.material_override = glass
	cabin.position = Vector3(-0.15, 0.78, 0.0)
	add_child(cabin)
	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = Color(0.055, 0.06, 0.07)
	wheel_material.roughness = 0.95
	for x in [-0.92, 0.92]:
		for z in [-0.68, 0.68]:
			var anchor := Vector3(x, -0.08, z)
			wheel_anchors.append(anchor)
			var wheel_pivot := Node3D.new()
			wheel_pivot.position = anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH
			add_child(wheel_pivot)
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = WHEEL_RADIUS
			wheel_mesh.bottom_radius = WHEEL_RADIUS
			wheel_mesh.height = 0.38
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
