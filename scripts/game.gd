extends Node3D

const VehicleScript = preload("res://scripts/vehicle.gd")

var vehicle: RigidBody3D
var distance_label: Label
var speed_label: Label
var start_x := 0.0


func _ready() -> void:
	_setup_environment()
	_build_track()
	_create_vehicle()
	_setup_hud()
	_setup_touch_controls()


func _process(_delta: float) -> void:
	if not is_instance_valid(vehicle):
		return
	var distance := maxf(0.0, vehicle.global_position.x - start_x)
	distance_label.text = "DISTANCE  %04d m" % int(distance)
	speed_label.text = "SPEED  %03d km/h" % int(vehicle.linear_velocity.length() * 3.6)


func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.79, 0.9)
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)


func _build_track() -> void:
	var points: Array[Vector2] = [
		Vector2(-12, 0), Vector2(0, 0), Vector2(12, 1.2),
		Vector2(24, 4.2), Vector2(36, 2.0), Vector2(48, 5.0),
		Vector2(60, 9.0), Vector2(72, 6.5), Vector2(84, 8.0),
		Vector2(96, 12.0), Vector2(108, 9.0), Vector2(120, 11.0),
		Vector2(132, 15.0), Vector2(144, 12.0), Vector2(156, 14.0),
		Vector2(168, 18.0), Vector2(180, 15.0), Vector2(192, 17.0)
	]

	var track_material := StandardMaterial3D.new()
	track_material.albedo_color = Color(0.34, 0.29, 0.22)
	track_material.roughness = 1.0

	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var midpoint := (a + b) * 0.5
		var segment := StaticBody3D.new()
		segment.position = Vector3(midpoint.x, midpoint.y - 0.25, 0.0)
		segment.rotation.z = atan2(b.y - a.y, b.x - a.x)
		add_child(segment)

		var length := a.distance_to(b) + 0.4
		var mesh := BoxMesh.new()
		mesh.size = Vector3(length, 0.6, 12.0)
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.material_override = track_material
		segment.add_child(visual)

		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = mesh.size
		collision.shape = shape
		segment.add_child(collision)

	# Decorative distant hills.
	for i in range(8):
		var hill := MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radius = randf_range(7.0, 13.0)
		shape.height = shape.radius * 1.2
		hill.mesh = shape
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.43, 0.36).lerp(Color(0.42, 0.5, 0.35), randf())
		hill.material_override = mat
		hill.position = Vector3(i * 28.0 - 10.0, -shape.radius * 0.45, -22.0 - randf_range(0.0, 15.0))
		add_child(hill)


func _create_vehicle() -> void:
	vehicle = VehicleScript.new()
	vehicle.name = "PlayerVehicle"
	vehicle.position = Vector3(0.0, 2.0, 0.0)
	add_child(vehicle)
	start_x = vehicle.position.x


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(22, 20)
	panel.custom_minimum_size = Vector2(250, 82)
	layer.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)

	distance_label = Label.new()
	distance_label.text = "DISTANCE  0000 m"
	distance_label.add_theme_font_size_override("font_size", 20)
	column.add_child(distance_label)

	speed_label = Label.new()
	speed_label.text = "SPEED  000 km/h"
	speed_label.add_theme_font_size_override("font_size", 16)
	column.add_child(speed_label)

	var controls := Label.new()
	controls.text = "W / ↑  ACCELERATE     S / ↓  BRAKE\nA / ←  TILT LEFT       D / →  TILT RIGHT"
	controls.position = Vector2(22, 630)
	controls.add_theme_font_size_override("font_size", 15)
	layer.add_child(controls)



func _setup_touch_controls() -> void:
	if not OS.has_feature("mobile"):
		return

	var layer := get_node_or_null("TouchControls") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "TouchControls"
		add_child(layer)

	_add_touch_button(layer, "TILT\nLEFT", "tilt_left", Vector2(24, 500), Vector2(104, 76))
	_add_touch_button(layer, "TILT\nRIGHT", "tilt_right", Vector2(138, 500), Vector2(104, 76))
	_add_touch_button(layer, "BRAKE", "brake", Vector2(850, 500), Vector2(130, 76))
	_add_touch_button(layer, "GAS", "accelerate", Vector2(990, 500), Vector2(150, 76))


func _add_touch_button(layer: CanvasLayer, caption: String, action: String, position: Vector2, button_size: Vector2) -> void:
	var button := Button.new()
	button.text = caption
	button.position = position
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _make_touch_style(Color(0.08, 0.12, 0.16, 0.72)))
	button.add_theme_stylebox_override("pressed", _make_touch_style(Color(0.9, 0.32, 0.08, 0.9)))
	button.button_down.connect(_on_touch_action.bind(action, true))
	button.button_up.connect(_on_touch_action.bind(action, false))
	layer.add_child(button)


func _make_touch_style(color: Color) -> StyleBox:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(1.0, 1.0, 1.0, 0.25)
	return style


func _on_touch_action(action: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
