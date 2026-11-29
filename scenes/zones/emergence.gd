extends Node3D
## Foes that wake where they lie: graves that heave open, doors pushed from inside, steps
## behind a corner. A zone places points in groups; the player's route decides which groups
## wake (sight of the group or noise near it), and a waking group raises two to four of its
## points one after another. Each point goes Dormant -> Warning -> Emerging -> Active -> Spent.
##
## A point never raises a body on top of the hero (3 m), on another body, or when the zone
## already has its cap of foes up; it waits for a better moment or gives up. The bodies rise on
## floor already checked by the author; they cannot be hit, locked or hurt anyone until they
## are fully up, and then hold their first blow for a moment. Which points are spent is kept
## outside the zone (state), so unloading and loading it again within an attempt keeps them.

const DUST := Color(0.32, 0.27, 0.22)

enum State { DORMANT, WARNING, EMERGING, ACTIVE, SPENT }

## Kind -> seconds of warning before the body appears.
const WARNING := {&"grave": Vector2(0.65, 1.0), &"door": Vector2(0.45, 0.75), &"corner": Vector2(0.45, 0.75)}
## Gap between two points of one group starting to rise.
const STAGGER := Vector2(0.35, 0.65)
## Seconds a fully risen foe waits before its first blow.
const FIRST_BLOW := Vector2(0.35, 0.55)
const RISE_TIME := 0.8

var area: Node3D
## Most foes up at once in this zone (risen and rising).
var cap := 7
## A group's dead began to rise (by sight, by noise, or woken on purpose).
signal group_woken(group: StringName)
## Shared with the forest: {"spent": {id: true}, "woken": {group: true}}.
var state: Dictionary = {}
var points: Array[Dictionary] = []
var groups: Dictionary = {}
## Why a point did not rise, newest last (diagnostics and tests).
var log: Array[String] = []
var _rng := RandomNumberGenerator.new()
var _queue: Array = []
var _clock := 0.0


func setup(owner_area: Node3D, shared: Dictionary, seed: int) -> void:
	area = owner_area
	state = shared
	if not state.has("spent"):
		state["spent"] = {}
	if not state.has("woken"):
		state["woken"] = {}
	_rng.seed = seed


## A group wakes when the player comes within radius of its centre and can see it (or makes
## noise within radius + 4 m). wake = how many of its points rise (min, max).
func add_group(id: StringName, center: Vector3, radius: float, wake := Vector2i(2, 4)) -> void:
	groups[id] = {center = center, radius = radius, wake = wake}


func add_point(id: String, group: StringName, at: Vector3, yaw: float, kind: StringName, foe: StringName,
		tint := Color(0, 0, 0, 0), voice_at := Vector3.INF) -> void:
	var spent: bool = state.get("spent", {}).has(id)
	var voice_source: Marker3D
	if voice_at != Vector3.INF:
		voice_source = Marker3D.new()
		voice_source.name = "Voice_%s" % id
		add_child(voice_source)
		voice_source.global_position = area.to_global(voice_at)
	points.append({id = id, group = group, at = at, yaw = yaw, kind = kind, foe = foe, tint = tint,
			state = State.SPENT if spent else State.DORMANT, timer = 0.0, body = null, tries = 0.0,
			voice_source = voice_source, voice_in = -1.0})


## Wakes a group at once (a burst near the stone circle, an event). Returns how many rise.
func wake(group: StringName, count: int = -1) -> int:
	if not groups.has(group):
		return 0
	state["woken"][group] = true
	group_woken.emit(group)
	var dormant: Array = points.filter(func(p: Dictionary) -> bool: return p.group == group and p.state == State.DORMANT)
	if dormant.is_empty():
		return 0
	var span: Vector2i = groups[group].wake
	var n := count if count > 0 else _rng.randi_range(span.x, span.y)
	n = mini(n, dormant.size())
	# A stable order per group: the same seed and route wake the same graves in the same order.
	var delay := 0.0
	for i in n:
		var point: Dictionary = dormant[i]
		point.state = State.WARNING
		var warn: Vector2 = WARNING.get(point.kind, Vector2(0.6, 0.9))
		point.timer = delay + _rng.randf_range(warn.x, warn.y)
		point.tries = 0.0
		_warn(point)
		if i < 2:
			# The first two of a waking group are heard from the earth (or the doorway) before
			# they are seen, a few tenths of a second apart; the rest rise silent.
			point.voice_in = 0.1 + i * _rng.randf_range(0.28, 0.42)
		delay += _rng.randf_range(STAGGER.x, STAGGER.y)
	return n


## Back to sleep (a rest at the bonfire, a death): every point dormant, every body gone.
func reset(keep_spent: bool = false) -> void:
	for point in points:
		if is_instance_valid(point.body):
			point.body.queue_free()
		point.body = null
		point.voice_in = -1.0
		if not keep_spent or point.state != State.SPENT:
			point.state = State.DORMANT
	if not keep_spent:
		state["spent"] = {}
	state["woken"] = {}


func up_count() -> int:
	var count := 0
	for point in points:
		if point.state in [State.EMERGING, State.ACTIVE] and is_instance_valid(point.body):
			count += 1
	return count


func _physics_process(delta: float) -> void:
	if area == null or not area.active or not is_instance_valid(area.player):
		return
	_clock += delta
	var hero: Vector3 = area.player.global_position
	for id in groups:
		if state["woken"].has(id):
			continue
		var group: Dictionary = groups[id]
		var center: Vector3 = area.to_global(group.center)
		var distance := hero.distance_to(center)
		var noisy: bool = bool(area.player.get(&"sprinting")) and distance < group.radius + 4.0
		if (distance < group.radius and _sees(hero, center)) or noisy:
			_note("wake %s (%s)" % [id, "noise" if noisy else "sight"])
			wake(id)
	for point in points:
		match point.state:
			State.WARNING:
				if point.voice_in > 0.0:
					point.voice_in -= delta
					if point.voice_in <= 0.0:
						_voice_from(point)
				point.timer -= delta
				if point.timer <= 0.0:
					_try_emerge(point, hero)
			State.EMERGING:
				point.timer -= delta
				if is_instance_valid(point.body):
					var rig: Node3D = point.body.get_node(^"Heading/Rig")
					rig.position.y = lerpf(-1.7, 0.0, clampf(1.0 - point.timer / RISE_TIME, 0.0, 1.0))
				if point.timer <= 0.0:
					_finish_emerging(point)
			State.ACTIVE:
				if not is_instance_valid(point.body) or point.body.get_node(^"Combat").health <= 0.0:
					point.state = State.SPENT
					state["spent"][point.id] = true


func _try_emerge(point: Dictionary, hero: Vector3) -> void:
	var at: Vector3 = area.to_global(point.at)
	var reason := ""
	if hero.distance_to(at) < 3.0:
		reason = "hero too close"
	elif up_count() >= cap:
		reason = "cap"
	elif _occupied(at):
		reason = "another body there"
	if not reason.is_empty():
		point.tries += 0.25
		point.timer = 0.25
		if point.tries > 3.0:
			# Give up for now: the point sleeps again and its group may wake it later.
			_note("%s cancelled (%s)" % [point.id, reason])
			point.state = State.DORMANT
		return
	var body: CharacterBody3D = area.spawn_foe(point.foe, point.at, point.yaw, point.tint)
	if body == null:
		point.state = State.DORMANT
		return
	point.body = body
	point.state = State.EMERGING
	point.timer = RISE_TIME if point.kind == &"grave" else 0.35
	# Not there yet for the fight: no collision with the hero's blade, no lock, no thinking.
	body.ai_enabled = false
	body.set_meta(&"saved_layer", body.collision_layer)
	body.collision_layer = 0
	body.remove_from_group(&"foes")
	body.get_node(^"LockPoint").visible = false
	if point.kind == &"grave":
		body.get_node(^"Heading/Rig").position.y = -1.7
	_note("%s emerging" % point.id)


func _finish_emerging(point: Dictionary) -> void:
	var body = point.body
	if not is_instance_valid(body):
		point.state = State.SPENT
		return
	body.get_node(^"Heading/Rig").position.y = 0.0
	body.collision_layer = int(body.get_meta(&"saved_layer", 4))
	body.add_to_group(&"foes")
	body.get_node(^"LockPoint").visible = true
	body.ai_enabled = area.active
	body.hold_attacks(_rng.randf_range(FIRST_BLOW.x, FIRST_BLOW.y))
	if body.has_method(&"rouse"):
		body.rouse()
	point.state = State.ACTIVE


func _warn(point: Dictionary) -> void:
	var at: Vector3 = area.to_global(point.at)
	var fx := get_node_or_null(^"/root/RetroFX")
	if fx != null and fx.has_method(&"dust"):
		fx.dust(at + Vector3(0, 0.1, 0), 5 if point.kind == &"grave" else 2)


func _sees(hero: Vector3, center: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(hero + Vector3.UP * 1.5, center + Vector3.UP * 0.8, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _occupied(at: Vector3) -> bool:
	for foe in get_tree().get_nodes_in_group(&"foes"):
		if foe is Node3D and (foe as Node3D).global_position.distance_to(at) < 1.2:
			return true
	return false


func _note(line: String) -> void:
	log.append(line)
	if log.size() > 64:
		log.pop_front()


func _voice_from(point: Dictionary) -> void:
	var pool := get_node_or_null(^"/root/Voices")
	if pool == null or area == null:
		return
	var at: Vector3 = area.to_global(point.at) + Vector3(0, -0.4 if point.kind == &"grave" else 1.2, 0)
	var profile := NpcVoiceProfile.for_role(&"husk")
	pool.play(profile, &"emerge", point.voice_source, at, hash(point.id), 1, point.kind == &"door")
