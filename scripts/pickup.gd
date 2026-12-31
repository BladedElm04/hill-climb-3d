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
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.65, 0.9, 0.55)
		visual.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.15, 0.75, 0.25)
		material.roughness = 0.45
		visual.material_override = material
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
