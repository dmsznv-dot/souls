class_name NpcVoiceProfile
extends Resource
## How a family of foes sounds (docs/npc-voices.md): its voice bank (assets/audio/voices/<family>/
## <cue>_<nn>.wav) and, per cue, its priority, cooldown, chance, gain, reach and pitch. One
## profile serves every foe in a role; the instance's own state lives in its NpcVoice.
##
## Priorities: 6 boss staging, 5 death, 4 urgent telegraph, 3 heavy reaction, 2 notice and
## effort, 1 light pain, 0 breath and idle.

@export var family: StringName = &"husk"
## Pitch of the whole family (a hooker speaks with the brute's bank, a little higher).
@export var pitch := 1.0
## cue -> {priority, cooldown (s), chance (0..1), gain_db, reach (m)}
@export var cues: Dictionary = {}
## Seconds between idle sounds, and whether to breathe on the move.
@export var idle_every := Vector2(6.0, 14.0)
@export var breath_every := Vector2(2.0, 4.5)

const BASE := {
	&"idle": {priority = 0, cooldown = 4.0, chance = 1.0, gain_db = -6.0, reach = 10.0},
	# In a fight, between blows: a growl, a moan, a hard breath while it circles or closes in.
	&"menace": {priority = 1, cooldown = 2.2, chance = 1.0, gain_db = -3.0, reach = 16.0},
	&"breath": {priority = 0, cooldown = 2.0, chance = 1.0, gain_db = -8.0, reach = 9.0},
	&"search": {priority = 1, cooldown = 5.0, chance = 1.0, gain_db = -6.0, reach = 12.0},
	&"notice": {priority = 2, cooldown = 5.0, chance = 1.0, gain_db = -1.0, reach = 22.0},
	&"emerge": {priority = 2, cooldown = 1.0, chance = 1.0, gain_db = -4.0, reach = 16.0},
	&"warning": {priority = 4, cooldown = 0.5, chance = 1.0, gain_db = -2.0, reach = 22.0},
	&"effort": {priority = 2, cooldown = 0.3, chance = 1.0, gain_db = -3.0, reach = 16.0},
	&"strain": {priority = 2, cooldown = 0.3, chance = 1.0, gain_db = -3.0, reach = 16.0},
	&"hurt_light": {priority = 1, cooldown = 0.8, chance = 0.6, gain_db = -4.0, reach = 14.0},
	&"hurt_heavy": {priority = 3, cooldown = 0.4, chance = 1.0, gain_db = -2.0, reach = 16.0},
	&"guard_break": {priority = 3, cooldown = 0.4, chance = 1.0, gain_db = -2.0, reach = 16.0},
	&"block_effort": {priority = 2, cooldown = 0.6, chance = 1.0, gain_db = -5.0, reach = 12.0},
	&"death": {priority = 5, cooldown = 0.0, chance = 1.0, gain_db = -1.0, reach = 18.0},
	&"boss_intro": {priority = 6, cooldown = 0.0, chance = 1.0, gain_db = -1.0, reach = 36.0},
	&"boss_phase": {priority = 6, cooldown = 0.0, chance = 1.0, gain_db = -1.0, reach = 36.0},
}
## Which cues each family has (the rest stay silent) and what makes it differ.
const FAMILIES := {
	&"husk": {cues = [&"idle", &"breath", &"search", &"notice", &"emerge", &"effort", &"hurt_light", &"hurt_heavy", &"death"],
			idle = Vector2(4.0, 10.0), alias = {&"menace": &"idle"}, overrides = {&"hurt_light": {chance = 0.85}}},
	&"crawler": {cues = [&"idle", &"breath", &"notice", &"warning", &"effort", &"hurt_heavy", &"death"],
			idle = Vector2(6.0, 12.0), alias = {&"hurt_light": &"hurt_heavy", &"menace": &"idle"}, overrides = {&"hurt_light": {chance = 0.6}}},
	&"brute": {cues = [&"breath", &"notice", &"warning", &"effort", &"hurt_light", &"hurt_heavy", &"death"],
			idle = Vector2(7.0, 14.0), alias = {&"idle": &"breath", &"menace": &"warning"},
			overrides = {&"hurt_light": {chance = 0.65}, &"notice": {cooldown = 30.0}, &"menace": {gain_db = -6.0}}},
	&"human": {cues = [&"breath", &"search", &"notice", &"warning", &"effort", &"hurt_light", &"hurt_heavy", &"guard_break", &"block_effort", &"death"],
			idle = Vector2(8.0, 14.0), alias = {&"idle": &"breath", &"menace": &"breath"}, overrides = {&"hurt_light": {chance = 0.7}, &"menace": {gain_db = -1.0}}},
	&"sentry": {cues = [&"idle", &"notice", &"effort", &"hurt_heavy", &"death"], idle = Vector2(8.0, 14.0),
			alias = {&"hurt_light": &"hurt_heavy", &"menace": &"idle"}, overrides = {&"hurt_light": {chance = 0.5}}},
	&"gatekeeper": {cues = [&"boss_intro", &"boss_phase", &"warning", &"effort", &"death"], idle = Vector2(12.0, 20.0),
			alias = {&"menace": &"warning"}, overrides = {&"menace": {gain_db = -5.0, cooldown = 4.0}}},
	&"grown": {cues = [&"idle", &"boss_intro", &"boss_phase", &"effort", &"hurt_heavy", &"death"], idle = Vector2(8.0, 16.0),
			alias = {&"menace": &"idle"}},
}
## The family a role speaks with, and its pitch.
const ROLES := {
	&"husk": [&"husk", 1.0], &"ghoul": [&"crawler", 1.0], &"brute": [&"brute", 1.0],
	&"spearman": [&"human", 1.0], &"watcher": [&"human", 0.97], &"thrower": [&"human", 1.06],
	&"shield": [&"human", 0.9], &"sentry": [&"sentry", 1.0], &"watchman": [&"human", 1.03],
	&"hooker": [&"brute", 1.2], &"grown": [&"grown", 1.0], &"gatekeeper": [&"gatekeeper", 1.0],
}
const ROLE_CUES := {&"watchman": [&"warning"], &"hooker": [&"strain"]}
## Aliases: a cue a family lacks played from another of its banks.
var alias: Dictionary = {}

static var _cache := {}


static func for_role(role: StringName) -> NpcVoiceProfile:
	if _cache.has(role):
		return _cache[role]
	var entry: Array = ROLES.get(role, [&"human", 1.0])
	var made := NpcVoiceProfile.new()
	made.family = entry[0]
	made.pitch = entry[1]
	var spec: Dictionary = FAMILIES[made.family]
	made.idle_every = spec.get("idle", Vector2(6.0, 14.0))
	made.alias = spec.get("alias", {})
	var overrides: Dictionary = spec.get("overrides", {})
	var extra: Array = ROLE_CUES.get(role, [])
	for cue: StringName in BASE:
		var has: bool = cue in spec["cues"] or cue in extra or made.alias.has(cue)
		if not has:
			continue
		var settings: Dictionary = (BASE[cue] as Dictionary).duplicate()
		settings.merge(overrides.get(cue, {}), true)
		made.cues[cue] = settings
	_cache[role] = made
	return made


## The bank a cue plays from (an alias's), or empty for silence.
func bank(cue: StringName) -> StringName:
	if not cues.has(cue):
		return &""
	return alias.get(cue, cue)
