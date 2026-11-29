extends RefCounted
## Unified deformable skinned torso & graft-base mass for the Grown-Together boss.
## Replaces the core's thin torso/pelvis boxes and disconnected local flesh blobs with one
## contiguous, flat-faceted PS1/N64 low-poly mass weighted smoothly across Pelvis, Chest,
## ThighL/R, and ArmL/R (2 materials total: dead flesh + wound seams/protruding bone).
##
## Coordinates are in DuelistRig's Skeleton3D rest space (Pelvis y=0.82, Chest y=0.96,
## Head y=1.28, Thighs x=+-0.122 y=0.802, Arms x=+-0.259 y=1.18; facing -Z).

const FLESH_BASE := Color(0.24, 0.23, 0.20)
const FLESH_DARK := Color(0.13, 0.12, 0.11)
const FLESH_RIDGE := Color(0.32, 0.30, 0.26)
const WOUND_BASE := Color(0.30, 0.085, 0.075)
const WOUND_DARK := Color(0.15, 0.04, 0.04)
const BONE_PROTRUDE := Color(0.56, 0.52, 0.44)

## Bone indices in DuelistRig Skeleton3D:
const B_PELVIS := 0
const B_CHEST := 1
const B_THIGH_L := 4
const B_ARM_L := 7
const B_THIGH_R := 10
const B_ARM_R := 13


static func build_materials() -> Dictionary:
	var flesh := StandardMaterial3D.new()
	flesh.vertex_color_use_as_albedo = true
	flesh.roughness = 0.72
	flesh.metallic = 0.0
	flesh.metallic_specular = 0.62
	flesh.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	flesh.specular_mode = BaseMaterial3D.SPECULAR_TOON
	flesh.rim_enabled = true
	flesh.rim = 0.42
	flesh.rim_tint = 0.15
	var seam := StandardMaterial3D.new()
	seam.vertex_color_use_as_albedo = true
	seam.roughness = 0.58
	seam.metallic = 0.0
	seam.metallic_specular = 0.72
	seam.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	seam.specular_mode = BaseMaterial3D.SPECULAR_TOON
	seam.rim_enabled = true
	seam.rim = 0.48
	seam.rim_tint = 0.15
	return {"flesh": flesh, "seam": seam}


## Builds the complete skinned ArrayMesh with 2 surfaces (surface 0: flesh, surface 1: seams/ribs).
static func build_mesh(mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40917
	var mesh := ArrayMesh.new()

	# Surface 0: unified asymmetric body mass + 4 seamlessly merged graft trunks + dorsal web.
	var st_flesh := SurfaceTool.new()
	st_flesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_flesh.set_smooth_group(-1)
	_build_core_torso_mass(st_flesh, rng)
	# Fused shoulder graft trunk (right/high heavy side: bridges core chest into shoulder's torso at (0.73, 1.54, 0.23))
	_build_graft_collar(st_flesh, Vector3(0.14, 1.06, 0.04), Vector3(0.73, 1.54, 0.23),
			Vector3(0.25, 0.24, 0.23), Vector3(0.15, 0.16, 0.15), B_CHEST, B_CHEST, 0.0, rng)
	# Fused left flank graft trunk (left/lower crooked side: bridges core left chest into left's torso at (-0.64, 1.41, 0.09))
	_build_graft_collar(st_flesh, Vector3(-0.16, 1.02, -0.02), Vector3(-0.64, 1.41, 0.09),
			Vector3(0.22, 0.21, 0.20), Vector3(0.13, 0.14, 0.13), B_CHEST, B_CHEST, 0.0, rng)
	# Fused dorsal hump / back body trunk (bridges core upper back into back's torso at (0.0, 1.56, 0.51))
	_build_graft_collar(st_flesh, Vector3(0.0, 1.04, 0.12), Vector3(0.0, 1.56, 0.51),
			Vector3(0.27, 0.24, 0.22), Vector3(0.15, 0.16, 0.14), B_CHEST, B_CHEST, 0.0, rng)
	# Fused dorsal shoulder-to-back webbing so the right & back growths coalesce into one heavy hunchback mound.
	_build_graft_collar(st_flesh, Vector3(0.40, 1.28, 0.14), Vector3(0.02, 1.32, 0.34),
			Vector3(0.21, 0.19, 0.18), Vector3(0.20, 0.19, 0.18), B_CHEST, B_CHEST, 0.0, rng)
	# Fused low left hip collar (Pelvis -> hip graft legs/waist at (-0.42, 0.75, 0.25))
	_build_graft_collar(st_flesh, Vector3(-0.10, 0.80, 0.04), Vector3(-0.42, 0.75, 0.25),
			Vector3(0.19, 0.17, 0.17), Vector3(0.11, 0.11, 0.11), B_PELVIS, B_PELVIS, 0.0, rng)
	st_flesh.generate_normals()
	st_flesh.commit(mesh)
	mesh.surface_set_material(0, mats["flesh"])

	# Surface 1: crimson-soot fused wound seams + protruding ribs/vertebrae ridges along the mass.
	var st_seam := SurfaceTool.new()
	st_seam.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_seam.set_smooth_group(-1)
	_build_seam_ridges(st_seam, rng)
	st_seam.generate_normals()
	st_seam.commit(mesh)
	mesh.surface_set_material(1, mats["seam"])
	return mesh


## Main fused torso from lower pelvis (y=0.63) to asymmetric shoulder crest (y=1.35).
## Uses 10 controlled vertical rings (14 sides) so waist bending & twisting deform smoothly
## without tearing or flat-plane collapsing.
static func _build_core_torso_mass(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# [y, rx_left, rx_right, rz_front, rz_back, x_shift, z_shift]
	var profile := [
		[0.64, 0.17, 0.17, 0.12, 0.13, -0.02, 0.01],   # 0: lower pelvic bridge between thighs
		[0.72, 0.25, 0.22, 0.16, 0.18, -0.03, 0.02],   # 1: hip swell (heavier low-left for hip graft)
		[0.80, 0.28, 0.24, 0.18, 0.20, -0.03, 0.02],   # 2: pelvis band (controlled loop)
		[0.88, 0.26, 0.25, 0.18, 0.22, -0.01, 0.03],   # 3: lower waist loop (Pelvis/Chest blend)
		[0.96, 0.28, 0.29, 0.20, 0.25, 0.01, 0.03],    # 4: mid waist / solar plexus loop
		[1.04, 0.30, 0.34, 0.21, 0.27, 0.03, 0.04],    # 5: chest / dorsal hump widest cross-section
		[1.12, 0.29, 0.36, 0.20, 0.26, 0.05, 0.03],    # 6: upper rib / right heavy shoulder mass
		[1.20, 0.24, 0.33, 0.18, 0.22, 0.06, 0.02],    # 7: asymmetric shoulder slope (right higher!)
		[1.27, 0.17, 0.25, 0.14, 0.17, 0.05, 0.01],    # 8: upper hunch crest
		[1.34, 0.10, 0.14, 0.09, 0.11, 0.03, 0.00],    # 9: neck / shoulder top cap
	]
	var sides := 14
	var rings: Array = []
	for r_idx in profile.size():
		var row: Array = profile[r_idx]
		var y_base: float = row[0]
		var rxl: float = row[1]
		var rxr: float = row[2]
		var rzf: float = row[3]
		var rzb: float = row[4]
		var xs: float = row[5]
		var zs: float = row[6]
		var ring: Array = []
		for i in sides:
			var ang := TAU * float(i) / float(sides)
			var sx := sin(ang)
			var cz := cos(ang)
			var rx := rxr if sx >= 0.0 else rxl
			var rz := rzb if cz >= 0.0 else rzf
			# Deterministic organic folds & lumpiness (keeps silhouette heavy & uneven, no gaps).
			var lump := 1.0 + 0.07 * sin(ang * 3.0 + float(r_idx) * 1.1) + 0.05 * cos(ang * 2.0 - float(r_idx) * 0.7)
			if r_idx == 0 or r_idx == profile.size() - 1:
				lump = 1.0
			var x := xs + sx * rx * lump
			var z := zs + cz * rz * lump
			# Asymmetric vertical slope at upper chest: right shoulder (+X) rises higher, left droops.
			var y := y_base
			if r_idx >= 5 and r_idx < profile.size() - 1:
				y += sx * 0.045 * smoothstep(4.0, 8.0, float(r_idx))
			# Vertex color: darker in waist/creases and underside, slightly lighter on upper ridges.
			var height_t := clampf((y - 0.64) / 0.70, 0.0, 1.0)
			var crease := clampf((lump - 0.90) / 0.22, 0.0, 1.0)
			var col := FLESH_DARK.lerp(FLESH_BASE, 0.35 + 0.65 * height_t).lerp(FLESH_RIDGE, crease * 0.35)
			col = col.darkened(rng.randf_range(0.0, 0.08))
			ring.append({"pos": Vector3(x, y, z), "col": col})
		rings.append(ring)

	# Connect rings with flat-faceted triangles.
	for j in range(rings.size() - 1):
		var ra: Array = rings[j]
		var rb: Array = rings[j + 1]
		for i in sides:
			var n := (i + 1) % sides
			_emit_tri(st, ra[i]["pos"], rb[i]["pos"], ra[n]["pos"], ra[i]["col"], rb[i]["col"], ra[n]["col"])
			_emit_tri(st, ra[n]["pos"], rb[i]["pos"], rb[n]["pos"], ra[n]["col"], rb[i]["col"], rb[n]["col"])
	# Watertight bottom & top caps.
	var bot_center := Vector3(-0.02, 0.61, 0.01)
	var top_center := Vector3(0.03, 1.36, 0.00)
	for i in sides:
		var n := (i + 1) % sides
		_emit_tri(st, bot_center, rings[0][i]["pos"], rings[0][n]["pos"], FLESH_DARK, rings[0][i]["col"], rings[0][n]["col"])
		_emit_tri(st, top_center, rings[-1][n]["pos"], rings[-1][i]["pos"], FLESH_BASE, rings[-1][n]["col"], rings[-1][i]["col"])


## Builds a tapered, organically lumpy collar that fuses a graft root into the main torso mass.
static func _build_graft_collar(st: SurfaceTool, root_pos: Vector3, tip_pos: Vector3,
		root_rad: Vector3, tip_rad: Vector3, bone_a: int, bone_b: int, b_share: float,
		rng: RandomNumberGenerator) -> void:
	var axis := (tip_pos - root_pos)
	var length := maxf(axis.length(), 0.05)
	var dir := axis / length
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
	var u := dir.cross(up_ref).normalized()
	var v := dir.cross(u).normalized()
	var sides := 8
	var steps := 5
	var rings: Array = []
	for s in range(steps + 1):
		var t := float(s) / float(steps)
		var center := root_pos.lerp(tip_pos, t)
		# Organic gnarled swell along the trunk so fused limbs read as twisted sinew/flesh, not cylinders.
		var swell := 1.0 + 0.16 * sin(PI * t) + 0.06 * sin(TAU * t * 1.5)
		var rad := root_rad.lerp(tip_rad, t) * swell
		var ring: Array = []
		for i in sides:
			var ang := TAU * float(i) / float(sides)
			var lump := 1.0 + 0.12 * sin(ang * 3.0 + float(s) * 1.4) + 0.06 * cos(ang * 2.0 - float(s) * 0.9)
			var local := u * (cos(ang) * rad.x * lump) + v * (sin(ang) * rad.y * lump)
			var pos := center + local
			var col := FLESH_DARK.lerp(FLESH_BASE, 0.35 + 0.45 * t).darkened(rng.randf_range(0.0, 0.1))
			ring.append({"pos": pos, "col": col, "t": t})
		rings.append(ring)
	for j in range(rings.size() - 1):
		var ra: Array = rings[j]
		var rb: Array = rings[j + 1]
		for i in sides:
			var n := (i + 1) % sides
			_emit_tri_weighted(st, ra[i]["pos"], rb[i]["pos"], ra[n]["pos"],
					ra[i]["col"], rb[i]["col"], ra[n]["col"], bone_a, bone_b, b_share * float(ra[i]["t"]))
			_emit_tri_weighted(st, ra[n]["pos"], rb[i]["pos"], rb[n]["pos"],
					ra[n]["col"], rb[i]["col"], rb[n]["col"], bone_a, bone_b, b_share * float(rb[n]["t"]))
	# Cap the outer tip cleanly inside the graft so no open edge is ever visible.
	for i in sides:
		var n := (i + 1) % sides
		_emit_tri_weighted(st, tip_pos, rings[-1][n]["pos"], rings[-1][i]["pos"],
				FLESH_DARK, rings[-1][n]["col"], rings[-1][i]["col"], bone_a, bone_b, b_share)


## Crimson-soot fused wound seams and exposed rib/bone ridges on Surface 1 (material #2).
static func _build_seam_ridges(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# Wound seams ringing each graft merge zone (weighted to the same bone as the collar).
	var chest_seams := [
		[Vector3(0.48, 1.34, 0.06), Vector3(0.11, 0.16, 0.10)],
		[Vector3(0.60, 1.46, 0.18), Vector3(0.10, 0.12, 0.10)],
		[Vector3(-0.42, 1.24, -0.05), Vector3(0.09, 0.14, 0.09)],
		[Vector3(0.02, 1.32, 0.41), Vector3(0.14, 0.12, 0.08)],
	]
	for spec: Array in chest_seams:
		_add_faceted_lump_bone(st, spec[0], spec[1], WOUND_BASE, WOUND_DARK, B_CHEST, rng)
	_add_faceted_lump_bone(st, Vector3(-0.28, 0.77, 0.14), Vector3(0.10, 0.10, 0.10), WOUND_BASE, WOUND_DARK, B_PELVIS, rng)
	# Diagonal torso sutures across chest & ribs.
	var torso_seams := [
		[Vector3(0.05, 1.02, -0.19), Vector3(0.13, 0.04, 0.04)],
		[Vector3(-0.04, 0.90, -0.17), Vector3(0.11, 0.035, 0.04)],
	]
	for spec: Array in torso_seams:
		_add_faceted_lump(st, spec[0], spec[1], WOUND_BASE, WOUND_DARK, rng)
	# Protruding pale ribs & dorsal spine nubs emerging from the fused chest/back & shoulder mound.
	for k in 4:
		var y := 0.92 + float(k) * 0.065
		var side := -1.0 if k % 2 == 0 else 1.0
		var rib_pos := Vector3(side * (0.14 + float(k) * 0.015), y, -0.19)
		_add_faceted_lump(st, rib_pos, Vector3(0.08, 0.018, 0.028), BONE_PROTRUDE, BONE_PROTRUDE.darkened(0.3), rng)
	for k in 3:
		var spine_pos := Vector3(0.02, 0.94 + float(k) * 0.12, 0.28 + float(k) * 0.06)
		_add_faceted_lump_bone(st, spine_pos, Vector3(0.035, 0.032, 0.048), BONE_PROTRUDE, BONE_PROTRUDE.darkened(0.35), B_CHEST, rng)


static func _add_faceted_lump_bone(st: SurfaceTool, center: Vector3, rad: Vector3,
		col_a: Color, col_b: Color, bone_idx: int, rng: RandomNumberGenerator) -> void:
	var pts := [
		center + Vector3(0, rad.y, 0),
		center + Vector3(rad.x, 0, 0),
		center + Vector3(0, 0, rad.z),
		center + Vector3(-rad.x, 0, 0),
		center + Vector3(0, 0, -rad.z),
		center + Vector3(0, -rad.y, 0),
	]
	var tris := [
		[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1],
		[5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4],
	]
	for tri: Array in tris:
		var c := col_a.lerp(col_b, rng.randf_range(0.0, 0.6))
		_emit_tri_weighted(st, pts[tri[0]], pts[tri[1]], pts[tri[2]], c, c, c, bone_idx, bone_idx, 0.0)


static func _add_faceted_lump(st: SurfaceTool, center: Vector3, rad: Vector3,
		col_a: Color, col_b: Color, rng: RandomNumberGenerator) -> void:
	# Low-poly octahedron/icosahedron-like lump with smooth skeleton weights.
	var pts := [
		center + Vector3(0, rad.y, 0),
		center + Vector3(rad.x, 0, 0),
		center + Vector3(0, 0, rad.z),
		center + Vector3(-rad.x, 0, 0),
		center + Vector3(0, 0, -rad.z),
		center + Vector3(0, -rad.y, 0),
	]
	var tris := [
		[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1],
		[5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4],
	]
	for tri: Array in tris:
		var c := col_a.lerp(col_b, rng.randf_range(0.0, 0.6))
		_emit_tri(st, pts[tri[0]], pts[tri[1]], pts[tri[2]], c, c, c)


## Computes smooth 4-bone skin weights for any vertex in the core skeleton rest space.
static func _skin_for_point(p: Vector3) -> Array:
	# Wide linear Pelvis <-> Chest blend across [0.64 .. 1.18] distributes deep hunch/twist
	# bends evenly across all controlled torso loops with minimal edge stretching.
	var chest_w := clampf((p.y - 0.64) / 0.54, 0.0, 1.0)
	var pelvis_w := 1.0 - chest_w
	var arm_r_w := 0.0
	var arm_l_w := 0.0
	var thigh_r_w := 0.0
	var thigh_l_w := 0.0
	# Subtle shoulder socket falloff near ArmR/ArmL without tearing under 140-deg claw swings.
	if p.y > 1.12:
		if p.x > 0.28:
			arm_r_w = clampf((p.x - 0.28) / 0.32, 0.0, 0.06) * clampf((p.y - 1.12) / 0.14, 0.0, 1.0)
		elif p.x < -0.28:
			arm_l_w = clampf((-p.x - 0.28) / 0.32, 0.0, 0.06) * clampf((p.y - 1.12) / 0.14, 0.0, 1.0)
	# Gentle hip socket follow near ThighL/R on the lowest ring.
	if p.y < 0.70:
		var low := clampf((0.70 - p.y) / 0.08, 0.0, 1.0)
		if p.x > 0.12:
			thigh_r_w = clampf((p.x - 0.12) / 0.18, 0.0, 0.08) * low
		elif p.x < -0.12:
			thigh_l_w = clampf((-p.x - 0.12) / 0.18, 0.0, 0.08) * low
	var limb_sum := arm_r_w + arm_l_w + thigh_r_w + thigh_l_w
	chest_w *= (1.0 - limb_sum)
	pelvis_w *= (1.0 - limb_sum)
	# Pack top-4 influences into PackedInt32Array(4) and PackedFloat32Array(4).
	var b2 := B_ARM_R if arm_r_w >= thigh_r_w else B_THIGH_R
	var w2 := maxf(arm_r_w, thigh_r_w)
	var b3 := B_ARM_L if arm_l_w >= thigh_l_w else B_THIGH_L
	var w3 := maxf(arm_l_w, thigh_l_w)
	var total := maxf(pelvis_w + chest_w + w2 + w3, 0.0001)
	return [
		PackedInt32Array([B_PELVIS, B_CHEST, b2, b3]),
		PackedFloat32Array([pelvis_w / total, chest_w / total, w2 / total, w3 / total]),
	]


static func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	for pair: Array in [[a, ca], [b, cb], [c, cc]]:
		var p: Vector3 = pair[0]
		var skin := _skin_for_point(p)
		st.set_bones(skin[0])
		st.set_weights(skin[1])
		st.set_color(pair[1])
		st.add_vertex(p)


static func _emit_tri_weighted(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, bone_a: int, bone_b: int, wb: float) -> void:
	var wa := clampf(1.0 - wb, 0.0, 1.0)
	var wb_c := clampf(wb, 0.0, 1.0)
	var bones := PackedInt32Array([bone_a, bone_b, 0, 0])
	var weights := PackedFloat32Array([wa, wb_c, 0.0, 0.0])
	for pair: Array in [[a, ca], [b, cb], [c, cc]]:
		st.set_bones(bones)
		st.set_weights(weights)
		st.set_color(pair[1])
		st.add_vertex(pair[0])
