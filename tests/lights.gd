extends SceneTree
## Light budget: with the Thornwood and the Barrow Downs loaded and every grave fire lit, the
## lights drawn stay within the renderer's 32 and every lit fire near the hero is among them
## (the renderer used to drop lights in no useful order, so a fire beside the hero could light
## neither him nor the ground).

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/forest/forest.tscn")
	await scene_changed
	var area: Node = current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	var hero: Node3D = current_scene.get_node("Player")
	var zone: Node3D = area.get("barrows")
	hero.global_position = zone.entrance_transform().origin + Vector3(0, 0.5, 0)
	var waited := 0
	while not zone.prepared and waited < 1200:
		await physics_frame
		waited += 1
	for fire in zone.find_children("GraveFire*", "Node3D", true, false):
		if fire.has_method(&"kindle"):
			fire.kindle()
	hero.global_position = zone.to_global(Vector3(10, 1, -36))
	await _ticks(150)
	var budget := root.get_node("LightBudget")
	var wanted := 0
	var drawn := 0
	var near_missing := []
	var camera := root.get_viewport().get_camera_3d()
	for light: Light3D in current_scene.find_children("*", "Light3D", true, false):
		if light is DirectionalLight3D:
			continue
		if light.get_meta(&"owner_on", true) and light.light_energy > 0.0:
			wanted += 1
		if light.is_visible_in_tree():
			drawn += 1
		var close := light.global_position.distance_to(camera.global_position) < 14.0
		if close and light.get_meta(&"owner_on", true) and light.get_parent() is Node3D and (light.get_parent() as Node3D).is_visible_in_tree() and not light.visible:
			near_missing.append(String(light.name))
	_check(wanted > 32, "the scene wants more lights than the renderer draws (%d)" % wanted)
	_check(drawn <= budget.BUDGET, "the lights drawn stay within the budget (%d of %d)" % [drawn, budget.BUDGET])
	_check(near_missing.is_empty(), "every light within 14 m of the camera is drawn %s" % [near_missing])
	# Verify violet grave fires retain full energy after kindling (regression for base_energy=0 bug)
	# and that hero rig materials have toon + light-driven rim reflection enabled.
	var max_violet := 0.0
	for fire in zone.find_children("GraveFire*", "Node3D", true, false):
		var l: OmniLight3D = fire.get("light")
		if l != null and l.is_visible_in_tree():
			max_violet = maxf(max_violet, l.light_energy)
	_check(max_violet >= 7.0, "kindled violet grave fires shine at full energy (max=%.2f >= 7.0)" % max_violet)
	var bonfire_flicker := area.find_child("BonfireLight", true, false).get_node("Flicker")
	_check(bonfire_flicker.base_energy >= 10.0, "bonfire keeps full base_energy after fire tuning (%.2f >= 10.0)" % bonfire_flicker.base_energy)
	var hero_rig := hero.get_node("Heading/Rig")
	var rim_parts := 0
	for view in hero_rig.find_children("*", "MeshInstance3D", true, false):
		var mat := (view as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.rim_enabled and mat.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON:
			rim_parts += 1
	_check(rim_parts > 5, "hero rig materials enable toon shading and light-driven rim reflections (%d parts)" % rim_parts)
	# Verify RetroFX particle/shockwave bursts reuse persistent pools without adding scene children.
	var fx := root.get_node("RetroFX")
	var before_children := current_scene.get_child_count()
	for k in 12:
		fx.dust(hero.global_position, 6, 0.3)
		fx.sparks(hero.global_position + Vector3.UP, Color(0.75, 0.35, 1.0), 8)
		fx.shockwave(hero.global_position, 2.0, Color(0.75, 0.35, 1.0))
	_check(current_scene.get_child_count() == before_children, "pooled RetroFX bursts allocate zero scene nodes")
	print("Lights: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
