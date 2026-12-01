extends RefCounted
## The Ash Court drawn out behind the Gatekeeper's yard: the south parapet gives way to a long
## walled forecourt (about 17 x 18 m) with the hero's bonfire in its middle, so he wakes by the
## fire, walks up through the old parapet's gap and meets the Gatekeeper in the yard by the gate.
## Pillars and torches line its side walls; a blind wall closes it at the back. The court's
## navigation is baked again over both parts, so the Gatekeeper can follow him in.
## (scenes/intro/court_prologue.gd places the fire, Anxiety and the waking spot here.)

const SetDressing = preload("res://scenes/environment/set_dressing.gd")
const STONE := preload("res://scenes/expedition/gate/court_stone.tres")
const FireLight = preload("res://scenes/fx/fire_light.gd")

## The forecourt, in the court's space: from the old parapet back to its blind wall.
const FRONT := 8.6
const BACK := 27.0
const HALF := 8.6
const WALL_HEIGHT := 4.6
## The yard's south parapet stays as two stubs at the sides; the gap between is the way up.
const GAP := 5.0


static func build(court: Node3D) -> void:
	var environment := court.get_node_or_null(^"Environment") as Node3D
	if environment == null or environment.has_node(^"Forecourt"):
		return
	# The old parapet across the yard's back: its full collider goes, two stubs take its place.
	var parapet := environment.get_node_or_null(^"Masonry/SouthParapet") as CollisionShape3D
	if parapet != null:
		parapet.disabled = true
	var art := environment.get_node_or_null(^"Court/SouthParapet") as Node3D
	if art != null:
		art.visible = false
	var root := Node3D.new()
	root.name = "Forecourt"
	environment.add_child(root)
	var body := StaticBody3D.new()
	body.name = "Masonry"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.25, 0.25, 0.24)
	floor_mat.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.17, 0.17, 0.17)
	dark.roughness = 0.9
	var length := BACK - FRONT
	var mid_z := (FRONT + BACK) * 0.5
	# Floor, a hand lower at its seams, and flagstone lines across it.
	_block(root, body, Vector3(HALF * 2.0 + 1.6, 0.5, length + 0.6), Vector3(0, -0.25, mid_z), floor_mat)
	for k in int(length / 1.5):
		_block(root, null, Vector3(HALF * 2.0, 0.02, 0.06), Vector3(0, 0.005, FRONT + 0.75 + k * 1.5), dark)
	# Side walls with pillars, and a blind back wall.
	for side: float in [-1.0, 1.0]:
		_block(root, body, Vector3(0.9, WALL_HEIGHT, length), Vector3(side * (HALF + 0.45), WALL_HEIGHT * 0.5, mid_z), STONE)
		var z := FRONT + 1.5
		while z < BACK - 0.5:
			_block(root, body, Vector3(1.1, WALL_HEIGHT + 0.6, 1.1), Vector3(side * (HALF - 0.1), (WALL_HEIGHT + 0.6) * 0.5, z), dark)
			z += 4.0
		# The parapet's stubs, framing the gap up to the yard.
		var stub := HALF - GAP
		_block(root, body, Vector3(stub, 3.0, 0.8), Vector3(side * (GAP + stub * 0.5), 1.5, 9.1), STONE)
	_block(root, body, Vector3(HALF * 2.0 + 1.8, WALL_HEIGHT + 1.4, 1.0), Vector3(0, (WALL_HEIGHT + 1.4) * 0.5, BACK + 0.5), STONE)
	# A sealed arch in the back wall, darker stone set into it.
	_block(root, null, Vector3(3.6, 4.2, 0.2), Vector3(0, 2.1, BACK - 0.02), dark)
	# Torches on the side walls, warm against the cold of the yard.
	for side: float in [-1.0, 1.0]:
		for z: float in [FRONT + 3.5, FRONT + 11.5]:
			_torch(root, Vector3(side * (HALF - 0.75), 2.6, z))
	# Navigation over the yard and the forecourt together.
	var region := environment.get_node_or_null(^"WalkableCourt") as NavigationRegion3D
	if region != null:
		SetDressing.rebake_navigation(region, environment, AABB(Vector3(-HALF - 1.0, -1.0, -12.5), Vector3(HALF * 2.0 + 2.0, 4.0, BACK + 13.0)), 1.0)


static func _block(root: Node3D, body: StaticBody3D, size: Vector3, at: Vector3, material: Material) -> void:
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	view.mesh = mesh
	view.material_override = material
	root.add_child(view)
	view.position = at
	if body != null:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		shape.position = at


static func _torch(root: Node3D, at: Vector3) -> void:
	var bracket := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.18, 0.5, 0.18)
	bracket.mesh = mesh
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.12, 0.1, 0.09)
	bracket.material_override = iron
	root.add_child(bracket)
	bracket.position = at
	var flame := MeshInstance3D.new()
	var tip := SphereMesh.new()
	tip.radius = 0.13
	tip.height = 0.34
	flame.mesh = tip
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.62, 0.26)
	flame.material_override = glow
	root.add_child(flame)
	flame.position = at + Vector3(0, 0.38, 0)
	var light := OmniLight3D.new()
	light.name = "ForecourtTorch"
	light.light_color = Color(1.0, 0.58, 0.28)
	light.light_energy = 2.4
	light.omni_range = 7.0
	light.omni_attenuation = 1.2
	root.add_child(light)
	light.position = at + Vector3(0, 0.5, 0)
	var flicker := FireLight.new()
	flicker.name = "Flicker"
	flicker.profile = &"torch"
	light.add_child(flicker)
