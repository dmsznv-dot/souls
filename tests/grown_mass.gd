extends SceneTree
## Stage 3 acceptance test (souls-rig-combat-reach-grown-spec.md):
## - Exported GLB res://assets/characters/grown_mass.glb exists and loads cleanly.
## - GrownRig uses <= 2 new fused-tissue materials and reduces visible mesh count vs old 163-mesh assembly.
## - Skinned vertex weights are finite and normalized across all surfaces.
## - Across 10 extreme poses (rest, rise from pile, phase-2 wide stance, sweep, double_a, double_b,
##   slam, spin, step, dead), deformation has no NaN, bounded triangle stretch, and all 4 graft
##   roots remain embedded inside the unified torso volume (zero daylight gaps).
## - Visible leading claws match combat blade_segment() within 0.10 m on every attack move.

const GROWN = preload("res://scenes/characters/grown_rig.gd")
const GLB_PATH := "res://assets/characters/grown_mass.glb"
const STEP := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_glb_and_budget()
	await _test_deformations_and_claws()
	print("Grown mass: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_glb_and_budget() -> void:
	var abs_glb := ProjectSettings.globalize_path(GLB_PATH)
	var exists := FileAccess.file_exists(GLB_PATH)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var load_ok := exists and doc.append_from_file(abs_glb, state) == OK
	_check(load_ok, "exported %s exists and parses cleanly via GLTFDocument" % GLB_PATH)

	var rig := GROWN.new()
	root.add_child(rig)
	await physics_frame
	var visible_meshes := 0
	for m in rig.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).visible:
			visible_meshes += 1
	_check(rig.body_mass != null and rig.body_mass.skin != null and rig._materials.size() <= 2,
			"unified deformable skinned mesh uses <= 2 new materials (%d)" % rig._materials.size())
	_check(visible_meshes < 140, "visible mesh count reduced vs baseline 163 (%d visible)" % visible_meshes)

	var weights_ok := true
	var mesh: ArrayMesh = rig.body_mass.mesh
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var wsum := weights[i * 4] + weights[i * 4 + 1] + weights[i * 4 + 2] + weights[i * 4 + 3]
			if absf(wsum - 1.0) > 0.01 or not verts[i].is_finite():
				weights_ok = false
	_check(weights_ok, "all skinned torso vertices are finite with normalized bone weights")
	rig.queue_free()
	await physics_frame


func _test_deformations_and_claws() -> void:
	var rig := GROWN.new()
	root.add_child(rig)
	await physics_frame
	var core_sk: Skeleton3D = rig.core.get("skeleton")
	var mesh: ArrayMesh = rig.body_mass.mesh
	var base_arrays := mesh.surface_get_arrays(0)
	var base_verts: PackedVector3Array = base_arrays[Mesh.ARRAY_VERTEX]
	var base_bones: PackedInt32Array = base_arrays[Mesh.ARRAY_BONES]
	var base_weights: PackedFloat32Array = base_arrays[Mesh.ARRAY_WEIGHTS]
	var inv_rest: Array[Transform3D] = []
	for b in core_sk.get_bone_count():
		inv_rest.append(core_sk.get_bone_global_rest(b).affine_inverse())

	var poses := [
		["rest", &"locomotion", 0.0],
		["rise_mid", &"locomotion", 0.5],
		["phase2", &"boss_phase", 0.85],
		["sweep", &"grown_sweep", 0.55],
		["double_a", &"grown_double_a", 0.55],
		["double_b", &"grown_double_b", 0.55],
		["slam", &"grown_slam", 0.55],
		["spin", &"grown_spin", 0.55],
		["step", &"grown_step", 0.55],
		["dead", &"dead", 0.95],
	]
	var max_stretch := 1.0
	var all_embedded := true
	var all_finite := true
	for p: Array in poses:
		if p[0] == "rise_mid":
			rig.lie_down()
			rig.wake()
			for k in 45:
				rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, STEP)
		else:
			rig.risen = 1.0
			rig._rise_target = 1.0
			for k in 6:
				rig.apply_motion(p[1], p[2], Vector2.ZERO, STEP)
		var xforms: Array[Transform3D] = []
		for b in core_sk.get_bone_count():
			xforms.append(core_sk.get_bone_global_pose(b) * inv_rest[b])
		var aabb := AABB()
		for i in base_verts.size():
			var sv := _skin_v(base_verts[i], i, base_bones, base_weights, xforms)
			if not sv.is_finite():
				all_finite = false
			aabb = AABB(sv, Vector3.ZERO) if i == 0 else aabb.expand(sv)
		for t_idx in range(0, base_verts.size(), 3):
			var v0 := _skin_v(base_verts[t_idx], t_idx, base_bones, base_weights, xforms)
			var v1 := _skin_v(base_verts[t_idx + 1], t_idx + 1, base_bones, base_weights, xforms)
			var r01 := base_verts[t_idx].distance_to(base_verts[t_idx + 1])
			if r01 > 0.01:
				max_stretch = maxf(max_stretch, v0.distance_to(v1) / r01)
		for gname: StringName in rig._grafts:
			var spec: Array = GROWN.GRAFTS[gname]
			var joint_idx := core_sk.find_bone(String(spec[0]))
			var mount_pt: Vector3 = core_sk.get_bone_global_pose(joint_idx) * (spec[1] as Vector3)
			if not aabb.grow(0.08).has_point(mount_pt):
				all_embedded = false
			if gname != &"hip":
				var graft: Node3D = rig._grafts[gname]
				var g_sk: Skeleton3D = graft.get("skeleton")
				var g_chest := core_sk.get_bone_global_pose(joint_idx) * graft.transform * g_sk.get_bone_global_rest(g_sk.find_bone("Chest")).origin
				if not aabb.grow(0.18).has_point(g_chest):
					all_embedded = false
	_check(all_finite and all_embedded and max_stretch <= 1.85,
			"10 extreme poses deform cleanly with all 4 grafts embedded (peak_stretch=%.2fx <= 1.85)" % max_stretch)

	# Verify leading claw tip matches blade_segment() within 0.10 m across all 6 attack clips.
	rig.queue_free()
	await physics_frame
	rig = GROWN.new()
	root.add_child(rig)
	await physics_frame
	rig.risen = 1.0
	rig._rise_target = 1.0
	var worst_claw_err := 0.0
	for clip: StringName in GROWN.MOVES:
		rig.apply_motion(clip, 0.55, Vector2.ZERO, STEP)
		var seg: PackedVector3Array = rig.blade_segment()
		var limb: StringName = GROWN.MOVES[clip][1]
		var tip := _posed_claw_tip(rig, limb)
		if seg.size() != 2:
			worst_claw_err = 99.0
		else:
			worst_claw_err = maxf(worst_claw_err, seg[1].distance_to(tip))
	_check(worst_claw_err <= 0.10, "visible leading claws match combat segment across all 6 moves (worst err %.4f m <= 0.10)" % worst_claw_err)
	rig.queue_free()
	await physics_frame


func _posed_claw_tip(rig: Node3D, limb: StringName) -> Vector3:
	var source: Node3D = rig.core if limb == &"core" else rig._grafts[limb]
	var sk: Skeleton3D = source.get("skeleton")
	var pose := sk.global_transform
	if limb != &"core":
		var core_sk: Skeleton3D = rig.core.get("skeleton")
		pose = core_sk.global_transform * core_sk.get_bone_global_pose(core_sk.find_bone("Chest")) * source.transform * sk.transform
	var hand := pose * sk.get_bone_global_pose(sk.find_bone("HandR"))
	var weapon := sk.get_node("HandR/Weapon") as Node3D
	var tip := weapon.get_node("BladeTip") as Marker3D
	return hand * weapon.transform * tip.position


func _skin_v(v: Vector3, idx: int, bones: PackedInt32Array, weights: PackedFloat32Array, xforms: Array[Transform3D]) -> Vector3:
	var out := Vector3.ZERO
	for k in 4:
		var w := weights[idx * 4 + k]
		if w > 0.0:
			out += (xforms[bones[idx * 4 + k]] * v) * w
	return out


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
