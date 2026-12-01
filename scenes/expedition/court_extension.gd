extends RefCounted
## The Ash Court drawn out behind the Gatekeeper's yard: the yard itself goes on, one more length
## of it (22 m) behind where its south parapet stood. The same paving, the same arcaded galleries
## on both sides, a pair of lantern piers with their lamps, and the parapet closing the far end;
## the parapet between the two halves is gone, so it is one long court from the hero's bonfire,
## in the middle of the near half, to the seal gate. Each piece is the yard's own mesh, moved, with
## its own collider moved too. The court's navigation is baked again over the whole length, so the
## Gatekeeper can follow him back. (scenes/intro/court_prologue.gd places the fire, Anxiety and
## the waking spot here.)

const SetDressing = preload("res://scenes/environment/set_dressing.gd")

## How far back the second half lies: exactly one yard's length, so the galleries meet end to end.
const SHIFT := 22.0
## The yard's pieces that are repeated: [art mesh, its collider in Masonry, or ""].
const PIECES := [
	["Paving", "Ground"],
	["WestGallery", "WestGallery"],
	["EastGallery", "EastGallery"],
	["LanternPiers", ""],
	["SouthParapet", "SouthParapet"],
]
const PIERS := ["WestPier", "EastPier"]
const LAMPS := ["LampLight1", "LampLight2"]
## Kept for the prologue and tests: the far end of the court and its half width.
const BACK := 31.3
const HALF := 8.6


static func build(court: Node3D) -> void:
	var environment := court.get_node_or_null(^"Environment") as Node3D
	if environment == null or environment.has_node(^"Forecourt"):
		return
	var art := environment.get_node_or_null(^"Court") as Node3D
	var masonry := environment.get_node_or_null(^"Masonry") as StaticBody3D
	if art == null or masonry == null:
		return
	var root := Node3D.new()
	root.name = "Forecourt"
	environment.add_child(root)
	var body := StaticBody3D.new()
	body.name = "Masonry"
	body.collision_layer = masonry.collision_layer
	body.collision_mask = 0
	root.add_child(body)
	var back := Vector3(0, 0, SHIFT)
	for piece: Array in PIECES:
		var source := art.get_node_or_null(NodePath(piece[0])) as MeshInstance3D
		if source != null:
			var copy := MeshInstance3D.new()
			copy.name = piece[0]
			copy.mesh = source.mesh
			copy.material_override = source.material_override
			copy.transform = source.transform.translated(back)
			root.add_child(copy)
		if piece[1] != "":
			_copy_shape(masonry, body, piece[1], back)
	for pier: String in PIERS:
		_copy_shape(masonry, body, pier, back)
	for lamp: String in LAMPS:
		var source := environment.get_node_or_null(NodePath(lamp)) as OmniLight3D
		if source != null:
			var copy := source.duplicate() as OmniLight3D
			copy.name = "Forecourt" + lamp
			copy.position = source.position + back
			root.add_child(copy)
	# The parapet between the halves goes: art and collider.
	var parapet := art.get_node_or_null(^"SouthParapet") as Node3D
	if parapet != null:
		parapet.visible = false
	var wall := masonry.get_node_or_null(^"SouthParapet") as CollisionShape3D
	if wall != null:
		wall.disabled = true
	# Navigation over the whole long court.
	var region := environment.get_node_or_null(^"WalkableCourt") as NavigationRegion3D
	if region != null:
		SetDressing.rebake_navigation(region, environment, AABB(Vector3(-HALF - 1.0, -1.0, -12.5), Vector3(HALF * 2.0 + 2.0, 4.0, BACK + 12.5)), 1.0)


static func _copy_shape(masonry: StaticBody3D, body: StaticBody3D, name: String, back: Vector3) -> void:
	var source := masonry.get_node_or_null(NodePath(name)) as CollisionShape3D
	if source == null:
		return
	var copy := CollisionShape3D.new()
	copy.name = name
	copy.shape = source.shape
	copy.transform = source.transform.translated(back)
	body.add_child(copy)
