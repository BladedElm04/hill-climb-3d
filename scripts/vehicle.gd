extends RigidBody3D

var wheel_nodes: Array[MeshInstance3D] = []
var body_visual: MeshInstance3D


func _ready() -> void:
	mass = 1.4
	gravity_scale = 1.0
	linear_damp = 0.08
	angular_damp = 1.8
	continuous_cd = true
	can_sleep = false
	_build_vehicle()


func _physics_process(delta: float) -> void:
	var throttle := Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
	var tilt := Input.get_action_strength("tilt_right") - Input.get_action_strength("tilt_left")

	# Arcade drive force with a speed-sensitive falloff.
	var forward_speed := linear_velocity.x
	var drive_force := throttle * 30.0
	if absf(forward_speed) > 22.0 and signf(forward_speed) == signf(throttle):
		drive_force *= 0.25
	apply_central_force(Vector3(drive_force, 0.0, 0.0))

	# Air-control / pitch assistance. Ground contact is checked below so
	# the player can still correct the vehicle while airborne.
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, -0.2, 0.0),
		global_position + Vector3(0.0, -1.35, 0.0)
	)
	query.exclude = [get_rid()]
	var grounded := not space_state.intersect_ray(query).is_empty()
	if not grounded:
		apply_torque(Vector3(0.0, 0.0, -tilt * 8.0))
	else:
		apply_torque(Vector3(0.0, 0.0, -tilt * 2.0))

	# Keep the vehicle from spinning endlessly after a landing.
	if absf(angular_velocity.z) > 5.0:
		angular_velocity.z = signf(angular_velocity.z) * 5.0

	for wheel in wheel_nodes:
		wheel.rotate_object_local(Vector3(0.0, 0.0, 1.0), forward_speed * delta * 0.8)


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
		for z in [-0.78, 0.78]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.43
			wheel_mesh.bottom_radius = 0.43
			wheel_mesh.height = 0.28
			wheel_mesh.radial_segments = 16
			wheel.mesh = wheel_mesh
			wheel.material_override = wheel_material
			wheel.rotation.x = PI / 2.0
			wheel.position = Vector3(x, -0.28, z)
			add_child(wheel)
			wheel_nodes.append(wheel)

	var camera_rig := Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	var camera := Camera3D.new()
	camera.position = Vector3(-7.0, 4.2, 11.5)
	camera.rotation_degrees = Vector3(-13.0, -28.0, 0.0)
	camera.current = true
	camera.fov = 62.0
	camera_rig.add_child(camera)

	# The camera follows the car smoothly without inheriting its rotation.
	set_meta("camera_rig", camera_rig)


func _process(delta: float) -> void:
	var rig: Node3D = get_meta("camera_rig")
	var target := global_position + Vector3(0.0, 1.0, 0.0)
	rig.global_position = rig.global_position.lerp(target, minf(delta * 4.0, 1.0))
