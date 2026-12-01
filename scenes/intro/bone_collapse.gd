extends RefCounted
## A seated double comes apart like the skeleton it is (docs/story.md, "Prologue"): every piece
## of the rig's body leaves its bone and falls as a loose body of its own, the legs giving first,
## the skull last, tipping away from the fire. The heap lies a few seconds, then piece by piece
## shrinks into the ground and is gone: nothing of it stays, nothing is left hanging in the air.
## Used by every double by a fire (Anxiety in the court, Apathy in the Thornwood, Fear).

## The fallen pieces' own physics layer: they lie on the ground and on each other, nothing else
## touches them.
const LAYER := 1 << 11
## When the heap starts to go (seconds after the collapse), and how long a piece takes.
const VANISH_AFTER := 4.6
const VANISH_TIME := 0.9


## Breaks the rig into pieces under host and frees the rig. away: the way they tip (flat);
## middle: the body's centre. Returns the pieces.
static func scatter(rig: Node3D, host: Node, middle: Vector3, away: Vector3, seed_value: int = 7) -> Array[RigidBody3D]:
	var bones: Array[RigidBody3D] = []
	if not is_instance_valid(rig):
		return bones
	away.y = 0.0
	away = away.normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lowest := INF
	var highest := -INF
	var views := []
	for node in rig.find_children("*", "MeshInstance3D", true, false):
		var view := node as MeshInstance3D
		if not view.is_visible_in_tree() or view.mesh == null:
			continue
		if view.get_script() != null:
			# Cloth that simulates itself: it goes with the dust.
			view.visible = false
			continue
		if view.mesh.get_aabb().size.length() < 0.03:
			continue
		views.append(view)
		lowest = minf(lowest, view.global_position.y)
		highest = maxf(highest, view.global_position.y)
	var tree := host.get_tree()
	for view: MeshInstance3D in views:
		var place := view.global_transform
		var scale := place.basis.get_scale()
		var box := view.mesh.get_aabb()
		var piece := RigidBody3D.new()
		piece.name = "Bone"
		piece.collision_layer = LAYER
		piece.collision_mask = 1 | LAYER
		piece.mass = clampf(box.size.x * box.size.y * box.size.z * scale.x * scale.y * scale.z * 400.0, 0.08, 2.0)
		piece.freeze = true
		host.add_child(piece)
		piece.global_transform = Transform3D(place.basis.orthonormalized(), place.origin)
		view.get_parent().remove_child(view)
		piece.add_child(view)
		view.transform = Transform3D(Basis.from_scale(scale), Vector3.ZERO)
		var shape := CollisionShape3D.new()
		var hull := BoxShape3D.new()
		hull.size = (box.size * scale).max(Vector3.ONE * 0.04)
		shape.shape = hull
		shape.position = box.get_center() * scale
		piece.add_child(shape)
		bones.append(piece)
		var out := place.origin - middle
		out.y = 0.0
		var height := inverse_lerp(lowest, highest, place.origin.y) if highest > lowest else 0.5
		var push := away * rng.randf_range(0.2, 0.9) * (0.4 + height) + out.normalized() * rng.randf_range(0.1, 0.6) \
				+ Vector3.UP * rng.randf_range(-0.3, 0.4)
		var spin := Vector3(rng.randf_range(-5, 5), rng.randf_range(-5, 5), rng.randf_range(-5, 5))
		tree.create_timer(height * 0.35 + rng.randf_range(0.0, 0.06), false, true).timeout.connect(func() -> void:
			if is_instance_valid(piece):
				piece.freeze = false
				piece.linear_velocity = push
				piece.angular_velocity = spin)
		tree.create_timer(VANISH_AFTER + rng.randf_range(0.0, 0.7), false, true).timeout.connect(func() -> void:
			_vanish(piece))
	rig.queue_free()
	return bones


## Brushes whatever lies on a seat's top off to its foot, before someone sits there.
static func clear_seat(bones: Array, seat: Node3D, seat_top: float) -> void:
	var top := seat.global_position.y + seat_top - 0.12
	for piece in bones:
		if is_instance_valid(piece) and piece.global_position.y > top \
				and Vector2(piece.global_position.x - seat.global_position.x, piece.global_position.z - seat.global_position.z).length() < 0.6:
			var out: Vector3 = piece.global_position - seat.global_position
			out.y = 0.0
			piece.global_position = seat.global_position + out.normalized() * 0.55 + Vector3.UP * 0.05


## A piece shrinks and sinks a hand into the ground, then is freed.
static func _vanish(piece: RigidBody3D) -> void:
	if not is_instance_valid(piece) or not piece.is_inside_tree():
		return
	piece.freeze = true
	piece.collision_layer = 0
	piece.collision_mask = 0
	# The tree's own tween: a host that stops processing (a paused or disabled zone) does not
	# leave the heap stuck half-gone.
	var tween := piece.get_tree().create_tween()
	tween.set_parallel(true)
	# The mesh shrinks, not the body: a physics body is never scaled.
	for view in piece.get_children():
		if view is MeshInstance3D:
			tween.tween_property(view, ^"scale", (view as Node3D).scale * 0.02, VANISH_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(piece, ^"global_position", piece.global_position + Vector3.DOWN * 0.12, VANISH_TIME)
	tween.chain().tween_callback(piece.queue_free)
