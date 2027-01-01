extends Area3D

signal collected(kind: String)
var kind := "coin"
var visual: MeshInstance3D
var spin := 0.0
var already_collected := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.25 if kind == "coin" else 1.45
	shape.shape = sphere
	add_child(shape)
	visual = MeshInstance3D.new()
	if kind == "coin":
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.42
		mesh.bottom_radius = 0.42
		mesh.height = 0.12
		visual.mesh = mesh
		visual.rotation.x = PI / 2.0
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.72, 0.08)
		material.metallic = 0.55
		material.roughness = 0.25
		visual.material_override = material
	else:
		# Classic red fuel can: rectangular body, tapered shoulders, neck,
		# cap and a clearly visible carry handle.
		var body_mesh := BoxMesh.new()
		body_mesh.size = Vector3(0.72, 0.78, 0.48)
		visual.mesh = body_mesh
		var red_material := StandardMaterial3D.new()
		red_material.albedo_color = Color(0.78, 0.035, 0.025)
		red_material.roughness = 0.48
		visual.material_override = red_material
		var shoulder := MeshInstance3D.new()
		var shoulder_mesh := BoxMesh.new()
		shoulder_mesh.size = Vector3(0.58, 0.18, 0.43)
		shoulder.mesh = shoulder_mesh
		shoulder.position = Vector3(0.0, 0.46, 0.0)
		shoulder.material_override = red_material
		visual.add_child(shoulder)
		var neck := MeshInstance3D.new()
		var neck_mesh := CylinderMesh.new()
		neck_mesh.top_radius = 0.105
		neck_mesh.bottom_radius = 0.105
		neck_mesh.height = 0.13
		neck.mesh = neck_mesh
		neck.position = Vector3(0.13, 0.58, 0.0)
		neck.material_override = red_material
		visual.add_child(neck)
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = 0.12
		cap_mesh.bottom_radius = 0.12
		cap_mesh.height = 0.055
		cap.mesh = cap_mesh
		cap.position = Vector3(0.13, 0.67, 0.0)
		var cap_material := StandardMaterial3D.new()
		cap_material.albedo_color = Color(0.12, 0.12, 0.11)
		cap_material.roughness = 0.72
		cap.material_override = cap_material
		visual.add_child(cap)
		var handle_material := StandardMaterial3D.new()
		handle_material.albedo_color = Color(0.18, 0.025, 0.02)
		handle_material.roughness = 0.7
		for handle_part in [
			{"size": Vector3(0.12, 0.30, 0.12), "position": Vector3(-0.22, 0.54, 0.0)},
			{"size": Vector3(0.12, 0.30, 0.12), "position": Vector3(0.02, 0.54, 0.0)},
			{"size": Vector3(0.34, 0.11, 0.12), "position": Vector3(-0.10, 0.69, 0.0)}
		]:
			var handle_bar := MeshInstance3D.new()
			var handle_mesh := BoxMesh.new()
			handle_mesh.size = handle_part["size"]
			handle_bar.mesh = handle_mesh
			handle_bar.position = handle_part["position"]
			handle_bar.material_override = handle_material
			visual.add_child(handle_bar)
	add_child(visual)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	spin += delta
	if is_instance_valid(visual):
		visual.rotation.z = spin * 2.0
		visual.position.y = sin(spin * 2.5) * 0.12


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player_vehicle"):
		collect()


func collect() -> void:
	if already_collected:
		return
	already_collected = true
	collected.emit(kind)
	queue_free()
