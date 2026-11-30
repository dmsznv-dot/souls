class_name NpcVoice
extends Node3D
## A foe's voice: the point at its head the voice comes from, and its own state (cooldowns,
## which events it has already answered, idle and breath timers). Requests go through the
## Voices pool. A request with the same cue and event id as one already played is dropped, so
## a contact resolved twice, or a swing re-entered, never sounds twice.

var profile: NpcVoiceProfile
## A new id for each life: a respawned foe does not inherit the voice of its last life.
var life_id := 0
var _rng := RandomNumberGenerator.new()
var _ready_at := {}
var _answered := {}
var _idle_in := 0.0
var _breath_in := 0.0
var _clock := 0.0
static var _lives := 0


func setup(role: StringName, seed_value: int) -> void:
	profile = NpcVoiceProfile.for_role(role)
	_rng.seed = seed_value
	new_life()
	var pool := get_node_or_null(^"/root/Voices")
	if pool != null:
		pool.prepare(profile)


func new_life() -> void:
	_lives += 1
	life_id = _lives
	_answered.clear()
	_ready_at.clear()
	_idle_in = _rng.randf_range(profile.idle_every.x, profile.idle_every.y) if profile != null else 8.0
	_breath_in = _rng.randf_range(profile.breath_every.x, profile.breath_every.y) if profile != null else 3.0


## Says a cue for an event (event -1: no event, cooldown only). Returns the outcome.
func say(cue: StringName, event: int = -1) -> StringName:
	var pool := get_node_or_null(^"/root/Voices")
	if profile == null or pool == null or not profile.cues.has(cue):
		return &"silent"
	var key := "%s|%d" % [cue, event]
	if event >= 0 and _answered.has(key):
		pool.refused[&"repeat"] += 1
		return &"repeat"
	var settings: Dictionary = profile.cues[cue]
	if _clock < float(_ready_at.get(cue, -1.0)):
		pool.refused[&"cooldown"] += 1
		return &"cooldown"
	if _rng.randf() > float(settings.get("chance", 1.0)):
		pool.refused[&"chance"] += 1
		return &"chance"
	if event >= 0:
		_answered[key] = true
		if _answered.size() > 48:
			_answered.erase(_answered.keys()[0])
	_ready_at[cue] = _clock + float(settings.get("cooldown", 0.0))
	return pool.play(profile, cue, self, Vector3.ZERO, life_id, event)


## Called every physics tick by the body: idle sounds while it stands about, breath while it
## moves hard. Quiet: no idle in a fight, nothing at all once dead.
## Seconds between sounds made in a fight between blows.
const MENACE_EVERY := Vector2(2.4, 4.6)
var _menace_in := 1.5


## busy: in an attack or a reaction (its own cues speak then).
func tick(delta: float, alive: bool, fighting: bool, speed: float, busy: bool = false) -> void:
	_clock += delta
	if not alive or profile == null:
		return
	_idle_in -= delta
	if _idle_in <= 0.0:
		_idle_in = _rng.randf_range(profile.idle_every.x, profile.idle_every.y)
		if not fighting and speed < 0.6:
			say(&"idle")
	# In a fight it is never long silent: a growl, a moan or a hard breath every few seconds
	# between its blows (the pool keeps quiet ones to three at once).
	if fighting and not busy:
		_menace_in -= delta
		if _menace_in <= 0.0:
			_menace_in = _rng.randf_range(MENACE_EVERY.x, MENACE_EVERY.y)
			say(&"menace")
	if speed > 1.2:
		_breath_in -= delta
		if _breath_in <= 0.0:
			_breath_in = _rng.randf_range(profile.breath_every.x, profile.breath_every.y)
			say(&"breath")


func _exit_tree() -> void:
	var pool := get_node_or_null(^"/root/Voices")
	if pool != null:
		pool.silence(life_id)
