extends RefCounted
## Small HUD helpers shared by the area controllers.


static func weapon_notice(weapon: SoulsWeapon) -> String:
	return weapon.display_name + ("  ·  " + weapon.hint if not weapon.hint.is_empty() else "")


static func combat_debug_text(hero: CharacterBody3D) -> String:
	var lines := PackedStringArray([
		"Hero %s   |   Buffer %s" % [hero.get_node("Combat").phase_name(), hero.buffer_status()],
	])
	var hero_rig := hero.get_node_or_null(^"Heading/Rig")
	if hero_rig != null and hero_rig.has_method(&"motion_debug_line"):
		lines.append("Hero Rig: " + hero_rig.motion_debug_line())
	var nearest: Node3D = null
	var nearest_distance := INF
	for foe in hero.get_tree().get_nodes_in_group(&"foes"):
		if not foe.has_method(&"debug_line") or not foe.is_visible_in_tree():
			continue
		var distance: float = foe.global_position.distance_squared_to(hero.global_position)
		if distance < nearest_distance:
			nearest = foe
			nearest_distance = distance
	if nearest != null:
		lines.append(nearest.debug_line())
	var voice_pool := hero.get_tree().root.get_node(^"Voices")
	for entry: Dictionary in voice_pool.journal.slice(-4):
		lines.append("Voice #%d/%d  t%d  %s  P%d  %s  %.1f m  %s" % [
			entry.emitter, entry.event, entry.tick, entry.cue, entry.priority, entry.result, entry.distance, entry.bus])
	return "\n".join(lines)
