extends SceneTree
## Foe voices (docs/npc-voices.md): the buses exist; every family's cues have takes on disk;
## a contact gives one voice for its final outcome; an event never sounds twice; the pool keeps
## at most 8 voices with room for urgent ones; a wall muffles; a freed foe leaves no voice.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(AudioServer.get_bus_index(&"MobVoice") >= 0 and AudioServer.get_bus_index(&"MobVoiceMuffled") >= 0
			and AudioServer.get_bus_send(AudioServer.get_bus_index(&"MobVoiceMuffled")) == &"MobVoice",
			"the MobVoice bus and its muffled bus (sent through it) exist")
	var pool: Node = root.get_node("Voices")
	var missing := []
	for role: StringName in NpcVoiceProfile.ROLES:
		var profile := NpcVoiceProfile.for_role(role)
		for cue: StringName in profile.cues:
			if pool._stream(profile.family, profile.bank(cue)) == null:
				missing.append("%s/%s" % [profile.family, cue])
	_check(missing.is_empty(), "every role's cues have takes on disk %s" % [missing])
	var watchman := NpcVoiceProfile.for_role(&"watchman")
	var spearman := NpcVoiceProfile.for_role(&"spearman")
	_check(watchman.family == &"human" and watchman.bank(&"warning") == &"warning" and spearman.bank(&"warning") == &"warning",
			"the sharp inhale before a heavy blow (the watchman's before his torch) is in the human bank")
	var hooker := NpcVoiceProfile.for_role(&"hooker")
	var brute := NpcVoiceProfile.for_role(&"brute")
	var strain := pool._stream(hooker.family, hooker.bank(&"strain")) as AudioStreamRandomizer
	_check(brute.bank(&"strain").is_empty() and strain != null
			and strain.streams_count >= 2 and strain.get_stream(0).get_length() / hooker.pitch >= 0.45,
			"the hooker has its own sustained strain takes")
	await _test_outcomes(pool)
	await _test_pool(pool)
	_test_levels()
	var mute := []
	for role: StringName in NpcVoiceProfile.ROLES:
		var profile := NpcVoiceProfile.for_role(role)
		if profile.bank(&"menace") == &"" or profile.bank(&"effort") == &"":
			mute.append(role)
	_check(mute.is_empty(), "every foe has a sound between blows and an effort on each (silent: %s)" % [mute])
	var soldier := NpcVoiceProfile.for_role(&"spearman")
	_check(soldier.bank(&"warning") != &"" and float(soldier.cues[&"hurt_light"].chance) >= 0.6,
			"soldiers warn before heavy blows and cry at most light hits")
	print("Voices: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _arena() -> Array:
	change_scene_to_file(ARENA)
	await scene_changed
	await physics_frame
	var hero: CharacterBody3D = current_scene.get_node("Player")
	var guard: CharacterBody3D = current_scene.get_node("Guard")
	guard.set("ai_enabled", false)
	hero.global_position = Vector3(0, 0.02, 0)
	guard.global_position = Vector3(0, 0.02, -1.6)
	await physics_frame
	return [hero, guard]


func _requests(pool: Node, emitter: int, from: int) -> Array:
	return pool.journal.slice(from).filter(func(e: Dictionary) -> bool: return e.emitter == emitter)


func _test_outcomes(pool: Node) -> void:
	var bodies := await _arena()
	var hero: CharacterBody3D = bodies[0]
	var guard: CharacterBody3D = bodies[1]
	var voice: NpcVoice = guard.get_node_or_null("Heading/Rig/VoicePoint") if guard.has_node("Heading/Rig/VoicePoint") else guard.find_child("VoicePoint", true, false)
	_check(voice != null, "a foe carries its voice at its head")
	if voice == null:
		return
	var combat: Node = guard.get_node("Combat")
	combat.max_health = 1000.0
	combat.health = 1000.0
	var start: int = pool.journal.size()
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
	await physics_frame
	var heard := _requests(pool, voice.life_id, start).map(func(e: Dictionary) -> StringName: return e.cue)
	_check(heard.size() == 1 and heard[0] in [&"hurt_heavy", &"hurt_light"], "one heavy blow, one voice for its outcome %s" % [heard])
	start = pool.journal.size()
	voice.say(&"notice", 77)
	voice.say(&"notice", 77)
	var notices := _requests(pool, voice.life_id, start).filter(func(e: Dictionary) -> bool: return e.cue == &"notice")
	_check(notices.size() <= 1, "the same event never sounds twice (%d)" % notices.size())
	combat.health = 1.0
	start = pool.journal.size()
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
	await physics_frame
	heard = _requests(pool, voice.life_id, start).map(func(e: Dictionary) -> StringName: return e.cue)
	_check(heard == [&"death"], "the killing blow gives the death voice alone %s" % [heard])
	start = pool.journal.size()
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
	await physics_frame
	_check(_requests(pool, voice.life_id, start).is_empty(), "a blow on the dead body says nothing")
	guard.queue_free()
	await physics_frame
	await physics_frame
	_check(pool.active_count() == 0 or pool._active.all(func(e: Dictionary) -> bool: return e.emitter != voice.life_id),
			"a freed foe leaves no voice playing")


func _test_pool(pool: Node) -> void:
	var bodies := await _arena()
	var guard: CharacterBody3D = bodies[1]
	guard.get_node("Combat").max_health = 1000.0
	var profile := NpcVoiceProfile.for_role(&"husk")
	var point := Node3D.new()
	current_scene.add_child(point)
	point.global_position = guard.global_position
	for i in 14:
		pool.play(profile, &"hurt_heavy", point, Vector3.ZERO, 9000 + i, i)
	_check(pool.active_count() <= pool.SLOTS - pool.RESERVED, "ordinary voices fill at most 6 of the 8 places (%d)" % pool.active_count())
	var urgent: StringName = pool.play(profile, &"death", point, Vector3.ZERO, 9100, 1)
	_check(urgent == &"played", "a death still finds a place in a full pool")
	pool.clear()
	var quiet := 0
	for i in 6:
		if pool.play(profile, &"idle", point, Vector3.ZERO, 9200 + i, i) == &"played":
			quiet += 1
	_check(quiet >= 1 and quiet <= pool.QUIET_LIMIT, "quiet idle voices at most 3 at once (%d)" % quiet)
	# A wall between the camera and the voice: the court's wall.
	var camera := root.get_viewport().get_camera_3d()
	var space := camera.get_world_3d().direct_space_state
	var behind := Vector3.INF
	for probe in [Vector3(0, 1.5, -18), Vector3(0, 1.5, 18), Vector3(18, 1.5, 0), Vector3(-18, 1.5, 0), Vector3(0, 1.5, -30)]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, probe, 1))
		if not hit.is_empty():
			behind = probe
			break
	if behind != Vector3.INF:
		var start: int = pool.journal.size()
		pool.clear()
		var keeper := NpcVoiceProfile.for_role(&"gatekeeper")
		pool.play(keeper, &"boss_intro", null, behind, 9300, 1)
		var entry: Dictionary = pool.journal[start] if pool.journal.size() > start else {}
		_check(entry.get("bus", &"") == &"MobVoiceMuffled" and entry.get("result", &"") == &"played",
				"a voice behind a wall plays through the muffled bus (%s, %s)" % [entry.get("bus", ""), entry.get("result", "")])


## Heard in a fight: a foe's voice at 6 m from the camera against a blow's sound at 6 m (the
## duel audio plays blows at -4 dB with full level out to 10 m). Voices used to fall off from
## 2-3 m and sat 10-17 dB under the blows: only the bosses could be heard.
func _test_levels() -> void:
	var pool := load("res://scenes/audio/voice_pool.gd")
	var bus_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"MobVoice"))
	var blow := -4.0 + 20.0 * log(10.0 / 6.0) / log(10.0)
	var profile := NpcVoiceProfile.for_role(&"spearman")
	var worst := INF
	var report := []
	for cue: StringName in [&"notice", &"warning", &"effort", &"hurt_heavy", &"death"]:
		if not profile.cues.has(cue):
			continue
		var settings: Dictionary = profile.cues[cue]
		var unit := clampf(float(settings.reach) * 0.5, pool.UNIT_MIN, pool.UNIT_MAX)
		var level := float(settings.gain_db) + 20.0 * log(unit / 6.0) / log(10.0) + bus_db
		worst = minf(worst, level - blow)
		report.append("%s %+.1f" % [cue, level - blow])
	_check(worst > -6.0, "a foe's cries at 6 m are within 6 dB of its blows (%s dB)" % ", ".join(report))


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
