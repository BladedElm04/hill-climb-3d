extends RigidBody3D

signal died(reason: String)

const WHEEL_RADIUS := 0.48
const SUSPENSION_REST_LENGTH := 0.62
const SUSPENSION_MAX_LENGTH := 1.18
const SPRING_STIFFNESS := 105.0
const SPRING_DAMPING := 15.0

var wheel_nodes: Array[MeshInstance3D] = []
var wheel_anchors: Array[Vector3] = []
var camera_rig: Node3D
var camera_target := Vector3.ZERO
var body_visual: MeshInstance3D
var engine_level := 0
var suspension_level := 0
var tire_level := 0
var inverted_time := 0.0
var death_sent := false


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
	var upright_amount := global_basis.y.dot(Vector3.UP)
	var upright := upright_amount > 0.15
	var grounded := _has_ground_contact()

	_apply_suspension()

	# Ground drive changes forward speed. In the air, gas/brake only rotate the car.
	if grounded and upright:
		var drive_force := drive * (34.0 + engine_level * 4.0) * (1.0 + tire_level * 0.055)
		var max_speed := 24.0 + engine_level * 1.5
		if absf(linear_velocity.x) > max_speed and signf(linear_velocity.x) == signf(drive):
			drive_force *= 0.18
		apply_central_force(Vector3(drive_force, 0.0, 0.0))

	# Classic Hill Climb behavior: gas raises the nose; brake lowers it in flight.
	if not grounded:
		apply_torque(Vector3(0.0, 0.0, (throttle - brake) * 27.0 - angular_velocity.z * 1.8))
	else:
		apply_torque(Vector3(0.0, 0.0, -angular_velocity.z * 3.0))
	angular_velocity.z = clampf(angular_velocity.z, -4.2, 4.2)

	for wheel in wheel_nodes:
		wheel.rotate_object_local(Vector3.UP, linear_velocity.x * delta / WHEEL_RADIUS)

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


func _apply_suspension() -> void:
	var space_state := get_world_3d().direct_space_state
	var spring_strength := SPRING_STIFFNESS + suspension_level * 12.0
	for i in range(wheel_anchors.size()):
		var anchor := wheel_anchors[i]
		var ray_start := to_global(anchor)
		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_start + Vector3.DOWN * SUSPENSION_MAX_LENGTH)
		query.exclude = [get_rid()]
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			wheel_nodes[i].position = wheel_nodes[i].position.lerp(anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH, 0.35)
			continue
		var distance := ray_start.distance_to(hit.position)
		var compression := SUSPENSION_REST_LENGTH - distance
		var offset := ray_start - global_position
		var normal: Vector3 = hit.normal.normalized()
		var point_velocity := linear_velocity + angular_velocity.cross(offset)
		# A spring only pushes when compressed. It never pulls the chassis toward terrain.
		if compression > 0.0:
			var force := clampf(compression * spring_strength - point_velocity.dot(normal) * SPRING_DAMPING, 0.0, 190.0)
			apply_force(normal * force, offset)
		var target_position := to_local(hit.position) + normal * WHEEL_RADIUS
		wheel_nodes[i].position = wheel_nodes[i].position.lerp(target_position, 0.72)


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
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = WHEEL_RADIUS
			wheel_mesh.bottom_radius = WHEEL_RADIUS
			wheel_mesh.height = 0.38
			wheel_mesh.radial_segments = 32
			wheel.mesh = wheel_mesh
			wheel.material_override = wheel_material
			wheel.rotation.x = PI / 2.0
			wheel.position = anchor + Vector3.DOWN * SUSPENSION_REST_LENGTH
			add_child(wheel)
			wheel_nodes.append(wheel)
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	var camera := Camera3D.new()
	camera.position = Vector3(-6.8, 3.4, 12.5)
	camera.rotation_degrees = Vector3(-12.0, -25.0, 0.0)
	camera.fov = 58.0
	camera.current = true
	camera_rig.add_child(camera)
