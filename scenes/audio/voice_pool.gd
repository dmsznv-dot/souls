extends Node
## Autoload "Voices": the one pool every foe's voice plays through (docs/npc-voices.md).
##
## At most 8 voices sound at once, 2 of the places kept for urgent telegraphs, deaths and the
## bosses (priority 4 and up); quiet breath and idle sounds at most 3 at a time. When the pool
## is full a more important voice takes the place of the quietest or farthest less important
## one. A voice whose line to the camera is blocked by the world plays through the muffled bus
## (lower and darker). Each take is drawn without an immediate repeat, with a little pitch and
## level spread. Footsteps, weapons and the other effects never use these places.

const SLOTS := 8
const RESERVED := 2
const URGENT := 4
const QUIET_LIMIT := 3
const PATH := "res://assets/audio/voices/%s/%s_%02d.wav"
const BUS := &"MobVoice"
const UNIT_MIN := 6.0
const UNIT_MAX := 10.0
const MUFFLED_BUS := &"MobVoiceMuffled"

var _streams: Dictionary = {}
## [{player, priority, emitter, cue, distance}]
var _active: Array = []
## The last voice requests: {tick, emitter, event, cue, priority, distance, bus, result}.
var journal: Array = []
var refused := {&"cooldown": 0, &"repeat": 0, &"chance": 0, &"distance": 0, &"budget": 0, &"silent": 0}


func _ready() -> void:
	# A new scene starts silent: no voice of the last one goes on (or holds a place).
	get_tree().scene_changed.connect(clear)


## Loads a family's banks ahead of the fight (never a first load() on the tick of a blow).
func prepare(profile: NpcVoiceProfile) -> void:
	for cue: StringName in profile.cues:
		_stream(profile.family, profile.bank(cue))


func active_count() -> int:
	_prune()
	return _active.size()


## Plays a cue from a voice point (attached: the voice follows the body) or, with `point` null,
## at a world position (a grave). A source behind a closed door is muffled on every camera angle.
func play(profile: NpcVoiceProfile, cue: StringName, point: Node3D, at: Vector3 = Vector3.ZERO,
		emitter: int = 0, event: int = -1, muffled: bool = false) -> StringName:
	var settings: Dictionary = profile.cues.get(cue, {})
	var stream: AudioStream = _stream(profile.family, profile.bank(cue)) if not settings.is_empty() else null
	var where := point.global_position if point != null and point.is_inside_tree() else at
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(where) if camera != null else 0.0
	var priority: int = settings.get("priority", 0)
	var result := &"played"
	if stream == null:
		result = &"silent"
	elif distance > float(settings.get("reach", 16.0)):
		result = &"distance"
	elif not _make_room(priority, distance):
		result = &"budget"
	var bus := BUS
	if result == &"played":
		bus = MUFFLED_BUS if muffled or _blocked(camera, where) else BUS
		var player := AudioStreamPlayer3D.new()
		player.stream = stream
		player.bus = bus
		player.volume_db = float(settings.get("gain_db", -3.0))
		player.pitch_scale = profile.pitch
		# Full level out to UNIT_SIZE (half the cue's reach, 6-10 m: a fight is heard as loud as
		# its blows, whose players use 10 m), then the inverse falloff; heard past the reach it
		# was started within, so a voice that walks off fades instead of cutting out.
		var reach := float(settings.get("reach", 16.0))
		player.unit_size = clampf(reach * 0.5, UNIT_MIN, UNIT_MAX)
		player.max_distance = reach * 1.6
		if point != null and point.is_inside_tree():
			point.add_child(player)
		else:
			get_tree().current_scene.add_child(player)
			player.global_position = at
		player.play()
		var entry := {player = player, priority = priority, emitter = emitter, cue = cue, distance = distance}
		_active.append(entry)
		player.finished.connect(func() -> void: _release(player))
		player.tree_exiting.connect(func() -> void: _active.erase(entry))
	else:
		refused[result] = int(refused.get(result, 0)) + 1
	note(emitter, event, cue, priority, distance, bus, result)
	return result


func note(emitter: int, event: int, cue: StringName, priority: int, distance: float, bus: StringName, result: StringName) -> void:
	journal.append({tick = Engine.get_physics_frames(), emitter = emitter, event = event, cue = cue,
			priority = priority, distance = snappedf(distance, 0.1), bus = bus, result = result})
	if journal.size() > 64:
		journal.pop_front()


## Stops every voice (a scene change, a rest at the bonfire).
func clear() -> void:
	for entry: Dictionary in _active.duplicate():
		if is_instance_valid(entry.player):
			_release(entry.player)
	_active.clear()


## Stops every voice of an emitter (its zone unloaded, it respawned).
func silence(emitter: int) -> void:
	for entry: Dictionary in _active.duplicate():
		if entry.emitter == emitter and is_instance_valid(entry.player):
			_release(entry.player)


func _release(player: AudioStreamPlayer3D) -> void:
	for entry: Dictionary in _active.duplicate():
		if entry.player == player:
			_active.erase(entry)
	if is_instance_valid(player):
		player.queue_free()


func _prune() -> void:
	_active = _active.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.player) and e.player.playing)


## Room for a voice of this priority: a free place (the last two only for urgent voices), or
## the place of the least important (then farthest) voice below it.
func _make_room(priority: int, distance: float) -> bool:
	_prune()
	if priority <= 1:
		var quiet := _active.filter(func(e: Dictionary) -> bool: return e.priority <= 1).size()
		if quiet >= QUIET_LIMIT:
			return false
	var limit := SLOTS if priority >= URGENT else SLOTS - RESERVED
	var usable := _active.filter(func(e: Dictionary) -> bool: return priority >= URGENT or e.priority < URGENT).size()
	if _active.size() < SLOTS and usable < limit:
		return true
	var weakest: Dictionary = {}
	for entry: Dictionary in _active:
		if entry.priority >= priority:
			continue
		if weakest.is_empty() or entry.priority < weakest.priority or (entry.priority == weakest.priority and entry.distance > weakest.distance):
			weakest = entry
	if weakest.is_empty():
		return false
	_release(weakest.player)
	return true


## Whether the world stands between the camera and the voice (walls, the earth of a grave).
func _blocked(camera: Camera3D, where: Vector3) -> bool:
	if camera == null or not camera.is_inside_tree():
		return false
	var space := camera.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, where, 1)
	return not space.intersect_ray(query).is_empty()


func _stream(family: StringName, cue: StringName) -> AudioStream:
	if cue.is_empty():
		return null
	var key := "%s/%s" % [family, cue]
	if _streams.has(key):
		return _streams[key]
	var pool := AudioStreamRandomizer.new()
	pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	pool.random_pitch = 1.04
	pool.random_volume_offset_db = 1.5
	for take in range(1, 6):
		var path := PATH % [family, cue, take]
		if ResourceLoader.exists(path):
			pool.add_stream(-1, load(path))
	var stream: AudioStream = pool if pool.streams_count > 0 else null
	_streams[key] = stream
	return stream
