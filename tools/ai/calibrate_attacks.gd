extends SceneTree
## Calibrates every enemy attack through the real Godot physics, rig, and combat contact path.
## Measures body displacement, striking segment trajectory, landing/projectile events, and
## confirmed hit intervals against a standing hero capsule, saving scenes/ai/calibrated_attacks.json.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const OUT_PATH := "res://scenes/ai/calibrated_attacks.json"

## [scene_key, scene_path, move_id, attack_spec ("light", "heavy", or res:// path), mode ("front", "flank", "leap", "projectile")]
const CATALOG := [
	["husk", "res://scenes/expedition/enemies/husk.tscn", "claw", "light", "front"],
	["husk", "res://scenes/expedition/enemies/husk.tscn", "reach", "heavy", "front"],
	["spearman", "res://scenes/expedition/enemies/spearman.tscn", "thrust", "light", "front"],
	["spearman", "res://scenes/expedition/enemies/spearman.tscn", "lunge", "res://scenes/expedition/enemies/spear_lunge.tres", "front"],
	["shieldbearer", "res://scenes/expedition/enemies/shieldbearer.tscn", "strike", "light", "front"],
	["shieldbearer", "res://scenes/expedition/enemies/shieldbearer.tscn", "step", "res://scenes/expedition/enemies/shield_step.tres", "front"],
	["bone_sentry", "res://scenes/expedition/enemies/bone_sentry.tscn", "strike", "light", "front"],
	["bone_sentry", "res://scenes/expedition/enemies/bone_sentry.tscn", "heavy", "heavy", "front"],
	["thrower", "res://scenes/expedition/enemies/thrower.tscn", "throw", "light", "projectile"],
	["thrower", "res://scenes/expedition/enemies/thrower.tscn", "poke", "res://scenes/expedition/enemies/thrower_poke.tres", "front"],
	["ghoul", "res://scenes/expedition/enemies/ghoul.tscn", "claws", "light", "front"],
	["ghoul", "res://scenes/expedition/enemies/ghoul.tscn", "pounce", "heavy", "leap"],
	["brute", "res://scenes/expedition/enemies/brute.tscn", "strike", "light", "front"],
	["brute", "res://scenes/expedition/enemies/brute.tscn", "sweep", "res://scenes/expedition/enemies/brute_sweep.tres", "flank"],
	["brute", "res://scenes/expedition/enemies/brute.tscn", "slam", "heavy", "front"],
	["watchman", "res://scenes/expedition/enemies/watchman.tscn", "torch", "heavy", "front"],
	["watchman", "res://scenes/expedition/enemies/watchman.tscn", "blade", "light", "front"],
	["hooker", "res://scenes/expedition/enemies/hooker.tscn", "drag", "light", "front"],
	["hooker", "res://scenes/expedition/enemies/hooker.tscn", "flank", "res://scenes/expedition/enemies/hook_flank.tres", "flank"],
	["watcher", "res://scenes/duel/guard.tscn", "slash", "light", "front"],
	["watcher", "res://scenes/duel/guard.tscn", "thrust", "heavy", "front"],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old_guard: Node3D = current_scene.get_node("Guard")
	old_guard.set("ai_enabled", false)
	old_guard.set_physics_process(false)
	old_guard.global_position = Vector3(40, 0.02, 40)
	var hero: CharacterBody3D = current_scene.get_node("Player")
	hero.set_physics_process(false)
	var hcombat: Node = hero.get_node("Combat")
	hcombat.max_health = 100000.0
	hcombat.health = 100000.0

	var results := {}
	for item: Array in CATALOG:
		var key := "%s:%s" % [item[0], item[2]]
		var data := await _calibrate_one(hero, item[1], item[3], item[4])
		results[key] = data
		print("CAL %-22s hit=[%.2f..%.2f] work=[%.2f..%.2f] t_hit=%.2fs travel=%.2fm seg_max=%.2fm" % [
			key, data["hit_min"], data["hit_max"], data["work_min"], data["work_max"],
			data["first_contact_s"], data["body_travel"], data["seg_max_reach"]])

	var file := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(results, "\t") + "\n")
		file.close()
		print("Saved calibration to ", OUT_PATH)
	quit(0)


func _resolve_attack(foe: CharacterBody3D, spec: String) -> DuelAttack:
	var combat: Node = foe.get_node("Combat")
	if spec == "light":
		return combat.light_attack
	if spec == "heavy":
		return combat.heavy_attack
	return load(spec) as DuelAttack


func _calibrate_one(hero: CharacterBody3D, scene_path: String, attack_spec: String, mode: String) -> Dictionary:
	var foe: CharacterBody3D = (load(scene_path) as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	foe.set("player", hero)
	current_scene.add_child(foe)
	foe.set_physics_process(false)
	var combat: Node = foe.get_node("Combat")
	var heading: Node3D = foe.get_node("Heading")
	var rig: Node3D = foe.get_node("Heading/Rig")
	var hcombat: Node = hero.get_node("Combat")
	var attack := _resolve_attack(foe, attack_spec)
	var rig_scale := snappedf(absf(rig.scale.z), 0.001)
	var weapon_name := String(rig.weapon.resource_path) if rig.get("weapon") != null else ""
	var dt := 1.0 / 60.0

	# 1. Open-air trajectory measurement (body displacement & striking segment extent).
	foe.global_position = Vector3(0.0, 0.02, 2.0)
	foe.velocity = Vector3.ZERO
	heading.rotation.y = 0.0
	hero.global_position = Vector3(25.0, 0.02, 25.0)
	combat.revive()
	await physics_frame
	var start_pos := foe.global_position
	var seg_max := 0.0
	var body_travel := 0.0
	if mode == "leap":
		foe.set("_leap_target", start_pos + Vector3(0, 0, -3.0))
	elif mode == "flank":
		foe.set("_sweep_sign", 1.0)
	combat.start_attack(attack)
	var total_ticks := int((attack.windup + attack.active + attack.recovery) * 60.0) + 6
	for t in total_ticks:
		foe._physics_process(dt)
		if combat.attack == null:
			break
		var age: float = combat.action_age
		if age >= attack.windup and age <= attack.windup + attack.active + 0.02:
			body_travel = maxf(body_travel, Vector2(foe.global_position.x - start_pos.x, foe.global_position.z - start_pos.z).length())
			var seg: PackedVector3Array = rig.blade_segment()
			if seg.size() == 2:
				for pt in seg:
					var dist_from_start := Vector2(pt.x - start_pos.x, pt.z - start_pos.z).length()
					seg_max = maxf(seg_max, dist_from_start)

	# 2. Sweep start distances against a standing hero capsule.
	var hit_distances := PackedFloat32Array()
	var contact_times := PackedFloat32Array()
	var d_start := 4.0 if mode == "projectile" else 0.8
	var d_end := 8.8 if mode == "projectile" else 4.8
	var d_step := 0.8 if mode == "projectile" else 0.15
	var mask := int(combat.opponent_mask)
	var d := d_start
	while d <= d_end + 0.001:
		foe.global_position = Vector3(0.0, 0.02, 2.0)
		foe.velocity = Vector3.ZERO
		heading.rotation.y = 0.0
		if mode == "flank":
			hero.global_position = Vector3(-d, 0.02, 2.0)
		else:
			hero.global_position = Vector3(0.0, 0.02, 2.0 - d)
		combat.revive()
		hcombat.revive()
		hcombat.max_health = 100000.0
		hcombat.health = 100000.0
		rig.reset_motion()
		await physics_frame
		if mode == "leap":
			var landing: Vector3 = foe._landing_for(hero.global_position)
			if landing == Vector3.INF:
				d += d_step
				continue
			foe.set("_leap_target", landing)
			foe.set("_took_off", false)
		elif mode == "flank":
			var side: float = foe._flank_side(hero.global_position - foe.global_position)
			foe.set("_sweep_sign", side if side != 0.0 else 1.0)
		combat.start_attack(attack)
		var hp_before: float = hcombat.health
		var hit_t := -1.0
		var wait_ticks := (int((d / maxf(attack.projectile_speed, 1.0)) * 60.0) + total_ticks + 10) if mode == "projectile" else (total_ticks + 4)
		for t in wait_ticks:
			foe._physics_process(dt)
			if mode == "projectile":
				for child in current_scene.get_children():
					if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
						child._physics_process(dt)
			if hcombat.health < hp_before:
				hit_t = float(t + 1) / 60.0
				break
			if mode != "projectile" and combat.attack == null:
				break
		if mode == "projectile":
			for child in current_scene.get_children():
				if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
					child.queue_free()
		if hit_t > 0.0:
			hit_distances.append(d)
			contact_times.append(hit_t)
		d += d_step

	var hit_min := hit_distances[0] if not hit_distances.is_empty() else 0.0
	var hit_max := hit_distances[-1] if not hit_distances.is_empty() else 0.0
	# Safe working start interval: small inner/outer safety margin inside confirmed hit band.
	var margin_out := 0.25 if mode == "projectile" else (0.18 if mode == "leap" else 0.12)
	var margin_in := 0.10 if mode != "projectile" else 0.0
	var work_min := maxf(0.6, hit_min + margin_in) if hit_max > hit_min + 0.25 else hit_min
	var work_max := maxf(work_min, hit_max - margin_out)
	var avg_t := attack.windup + attack.active * 0.5
	if not contact_times.is_empty():
		var s := 0.0
		for ct in contact_times:
			s += ct
		avg_t = s / float(contact_times.size())
	var angle_half := clampf(attack.arc * 0.5, 22.0, 90.0)
	if mode == "flank":
		angle_half = 135.0
	foe.queue_free()
	await physics_frame
	return {
		"hit_min": snappedf(hit_min, 0.01),
		"hit_max": snappedf(hit_max, 0.01),
		"work_min": snappedf(work_min, 0.01),
		"work_max": snappedf(work_max, 0.01),
		"first_contact_s": snappedf(avg_t, 0.01),
		"body_travel": snappedf(body_travel, 0.01),
		"seg_max_reach": snappedf(seg_max, 0.01),
		"angle_half_deg": snappedf(angle_half, 1.0),
		"height_min": -0.6,
		"height_max": 0.65,
		"mode": mode,
		"signature": {
			"clip": String(attack.clip),
			"weapon": weapon_name,
			"scale": rig_scale,
			"windup": snappedf(attack.windup, 0.001),
			"active": snappedf(attack.active, 0.001),
			"lunge": snappedf(attack.lunge_speed, 0.01),
			"leap": snappedf(attack.leap, 0.01),
			"projectile": snappedf(attack.projectile_speed, 0.01),
			"contact_mask": mask,
		},
	}
