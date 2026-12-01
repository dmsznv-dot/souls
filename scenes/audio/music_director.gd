extends Node
## Autoload "Music". Every area has an exploration score and a separate combat theme, each a
## set of sample-aligned stems in one AudioStreamSynchronized. When a foe notices the player a
## stinger hits, the exploration score drops away and the combat theme starts from its top;
## when the fight ends the score returns. Areas crossfade, so walking across the bridge
## never cuts the music.
##
## Intensity: 0 = exploration base only (aftermath), 1 = exploration with melody, 2 = combat.
## Combat phase 2 adds the theme's third stem (choir and bells for the Gatekeeper).
##
## Scores are shared, not tied to one place. Exploring plays a score drawn from the ones already
## heard: an area's own score half the time, otherwise another unlocked one, and after each
## full turn of its melodies (about two to three minutes) another is drawn. An area's score
## unlocks the first time the area is reached, and stays unlocked between sessions
## (user://music.cfg). Fights in the forest and its branches draw one of three dark combat
## themes at random, never the same twice running; the bosses keep their own: the Gatekeeper
## draws one of his two, the Grown-Together has its own, and the one who went (at the summit)
## the most hostile of all. Two scores belong to no place (embers, hollow) and are open from the
## start; when a fight ends, the score that comes back is drawn afresh, never the one before it.

const MUSIC := "res://assets/audio/music/"
## Exploration scores: [base, melody three base loops long].
const SCORES := {
	&"court": [MUSIC + "court_pad.ogg", MUSIC + "court_melody.ogg"],
	&"ruins": [MUSIC + "ruins_base.ogg", MUSIC + "ruins_melody.ogg"],
	&"forest": [MUSIC + "forest_base.ogg", MUSIC + "forest_melody.ogg"],
	&"barrows": [MUSIC + "barrows_base.ogg", MUSIC + "barrows_melody.ogg"],
	&"crossing": [MUSIC + "crossing_base.ogg", MUSIC + "crossing_melody.ogg"],
	&"belfry": [MUSIC + "belfry_base.ogg", MUSIC + "belfry_melody.ogg"],
	&"hamlet": [MUSIC + "hamlet_base.ogg", MUSIC + "hamlet_melody.ogg"],
	&"embers": [MUSIC + "embers_base.ogg", MUSIC + "embers_melody.ogg"],
	&"hollow": [MUSIC + "hollow_base.ogg", MUSIC + "hollow_melody.ogg"],
}
## Combat themes: [rhythm, lead, phase-two layer].
const THEMES := {
	&"court": [MUSIC + "court_combat_rhythm.ogg", MUSIC + "court_combat_lead.ogg", MUSIC + "court_combat_phase.ogg"],
	&"hamlet": [MUSIC + "hamlet_combat_rhythm.ogg", MUSIC + "hamlet_combat_lead.ogg", MUSIC + "hamlet_combat_phase.ogg"],
	&"dread": [MUSIC + "dread_combat_rhythm.ogg", MUSIC + "dread_combat_lead.ogg", MUSIC + "dread_combat_phase.ogg"],
	&"siege": [MUSIC + "siege_combat_rhythm.ogg", MUSIC + "siege_combat_lead.ogg", MUSIC + "siege_combat_phase.ogg"],
	&"grown": [MUSIC + "grown_combat_rhythm.ogg", MUSIC + "grown_combat_lead.ogg", MUSIC + "grown_combat_phase.ogg"],
	&"warden": [MUSIC + "warden_combat_rhythm.ogg", MUSIC + "warden_combat_lead.ogg", MUSIC + "warden_combat_phase.ogg"],
	&"abyss": [MUSIC + "abyss_combat_rhythm.ogg", MUSIC + "abyss_combat_lead.ogg", MUSIC + "abyss_combat_phase.ogg"],
}
## The themes ordinary fights draw from.
const COMBAT_POOL: Array[StringName] = [&"hamlet", &"dread", &"siege"]
## Each area: its own exploration score and its combat theme (&"pool": one of COMBAT_POOL; a
## list: one of those, never the same twice running). A fixed area always plays its own score
## (the Gatekeeper's court, the hamlet's boss, the summit).
const AREAS := {
	&"court": {"explore": &"court", "combat": [&"court", &"warden"], "fixed": true},
	&"summit": {"explore": &"belfry", "combat": &"abyss", "fixed": true},
	&"ruins": {"explore": &"ruins", "combat": &"pool"},
	&"forest": {"explore": &"forest", "combat": &"pool"},
	&"barrows": {"explore": &"barrows", "combat": &"pool"},
	&"crossing": {"explore": &"crossing", "combat": &"pool"},
	&"belfry": {"explore": &"belfry", "combat": &"pool"},
	&"hamlet": {"explore": &"hamlet", "combat": &"pool"},
	&"grown": {"explore": &"hamlet", "combat": &"grown", "fixed": true},
}
## Heard from the start: the court and the ruins are where every run begins.
const OPEN_SCORES: Array[StringName] = [&"court", &"ruins", &"embers", &"hollow"]
const SAVE_PATH := "user://music.cfg"
## The score of each zone of the Thornwood; the boss fight in the hamlet's square has its own.
const ZONE_SCORES := {&"forest": &"forest", &"crossing": &"crossing", &"belfry": &"belfry", &"barrows": &"barrows",
	&"hamlet": &"hamlet", &"wastes": &"crossing"}


static func score_for(zone: StringName, boss_fight: bool = false) -> StringName:
	if boss_fight:
		return &"summit" if zone == &"belfry" else &"grown"
	return ZONE_SCORES.get(zone, &"forest")
const STINGERS := {
	&"victory": "res://assets/audio/music/victory.ogg",
	&"defeat": "res://assets/audio/music/defeat.ogg",
	&"notice": "res://assets/audio/music/notice.ogg",
}
const WIND := "res://assets/audio/ambience/wind.ogg"
const TORCH := "res://assets/audio/ambience/torch.ogg"
const SILENT_DB := -60.0
## Seconds before another notice stinger may play.
const NOTICE_REST := 10.0

var area: StringName
## The exploration score and the combat theme now chosen.
var explore_score: StringName
var combat_theme: StringName
var unlocked: Array[StringName] = []
var intensity: int = 1
var _last_theme: StringName
var _explore_time := 0.0
var _rng := RandomNumberGenerator.new()
var combat_phase: int = 1
var _players: Dictionary = {}
var _gain: Dictionary = {}
var _layer_db: Dictionary = {}
var _wind: AudioStreamPlayer
var _stinger: AudioStreamPlayer
var _duck: float
var _notice_rest: float


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_wind = AudioStreamPlayer.new()
	_wind.stream = _looping(WIND)
	_wind.bus = &"Ambience"
	_wind.volume_db = -4.0
	add_child(_wind)
	_stinger = AudioStreamPlayer.new()
	_stinger.bus = &"Music"
	add_child(_stinger)
	_rng.randomize()
	unlocked.assign(OPEN_SCORES)
	var saved := ConfigFile.new()
	if saved.load(SAVE_PATH) == OK:
		for score: String in saved.get_value("music", "unlocked", []):
			if SCORES.has(StringName(score)) and not unlocked.has(StringName(score)):
				unlocked.append(StringName(score))


func _exit_tree() -> void:
	stop_all()
	_stinger.stop()
	for player: AudioStreamPlayer in _players.values():
		player.stream = null
	_players.clear()


## Starts reading an area's scores from disk on worker threads, so play_area finds them loaded.
func preload_area(next: StringName) -> void:
	if not AREAS.has(next):
		return
	var paths: Array = SCORES[AREAS[next]["explore"]].duplicate()
	var combat: Variant = AREAS[next]["combat"]
	for theme: StringName in (COMBAT_POOL if combat is StringName and combat == &"pool" else (combat if combat is Array else [combat])):
		paths.append_array(THEMES[theme])
	for path: String in paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)


func play_area(next: StringName, crossfade: float = 3.0) -> void:
	if not AREAS.has(next):
		return
	var home: StringName = AREAS[next]["explore"]
	unlock(home)
	if next != area:
		_choose_score(next)
	area = next
	if intensity == 2:
		_choose_theme()
	if not _wind.playing:
		_wind.play()
	set_meta(&"crossfade", maxf(crossfade, 0.05))


## Adds a score to the ones exploration may draw (remembered between sessions).
func unlock(score: StringName) -> void:
	if not SCORES.has(score) or unlocked.has(score):
		return
	unlocked.append(score)
	var saved := ConfigFile.new()
	saved.load(SAVE_PATH)
	saved.set_value("music", "unlocked", unlocked.map(func(s: StringName) -> String: return String(s)))
	saved.save(SAVE_PATH)


## The exploration score for an area: its own half the time, else another unlocked one.
func _choose_score(for_area: StringName, avoid: StringName = &"") -> void:
	var home: StringName = AREAS[for_area]["explore"]
	var others := unlocked.filter(func(s: StringName) -> bool: return s != home and s != avoid)
	var pick := home
	if not AREAS[for_area].get("fixed", false) and not others.is_empty() and (home == avoid or _rng.randf() < 0.5):
		pick = others[_rng.randi() % others.size()]
	explore_score = pick
	_explore_time = 0.0
	_ensure(pick, "explore")


## The combat theme for the area: fixed for the bosses, else drawn from the pool.
func _choose_theme() -> void:
	var wanted: Variant = AREAS[area]["combat"] if AREAS.has(area) else &"court"
	var options: Array = COMBAT_POOL if wanted is StringName and wanted == &"pool" else (wanted if wanted is Array else [wanted])
	var combat: StringName = options[0]
	if options.size() > 1:
		var choices := options.filter(func(t: StringName) -> bool: return t != _last_theme)
		combat = choices[_rng.randi() % choices.size()]
		_last_theme = combat
	combat_theme = combat
	_ensure(combat, "combat")


## The player for a score or theme, made on first use.
func _ensure(name: StringName, kind: String) -> AudioStreamPlayer:
	var key := _key(name, kind)
	if _players.has(key):
		return _players[key]
	var paths: Array = SCORES[name] if kind == "explore" else THEMES[name]
	var synced := AudioStreamSynchronized.new()
	synced.stream_count = paths.size()
	for i in paths.size():
		synced.set_sync_stream(i, _looping(paths[i]))
		synced.set_sync_stream_volume(i, SILENT_DB)
	var player := AudioStreamPlayer.new()
	player.name = "Score_%s" % String(key).replace(":", "_")
	player.stream = synced
	player.bus = &"Music"
	player.volume_db = SILENT_DB
	add_child(player)
	_players[key] = player
	_gain[key] = 0.0
	var layers := PackedFloat32Array()
	layers.resize(paths.size())
	layers.fill(SILENT_DB)
	_layer_db[key] = layers
	return player


## 0..2. Entering combat plays the notice stinger and restarts the combat theme.
func set_intensity(level: int) -> void:
	level = clampi(level, 0, 2)
	if level == 2 and intensity < 2 and not area.is_empty():
		_choose_theme()
		var combat := _ensure(combat_theme, "combat")
		if _gain[_key(combat_theme, "combat")] < 0.05:
			combat.play()
		if _notice_rest <= 0.0:
			stinger(&"notice")
			_notice_rest = NOTICE_REST
	if level < 2:
		combat_phase = 1
		# A fight is over: the score that comes back is drawn afresh from all that are open.
		if intensity == 2 and AREAS.has(area) and not AREAS[area].get("fixed", false):
			_after_fight()
	intensity = level


## After a fight, any open score but the one before it (the ones that belong nowhere too).
func _after_fight() -> void:
	var choices := unlocked.filter(func(s: StringName) -> bool: return s != explore_score)
	if choices.is_empty():
		return
	explore_score = choices[_rng.randi() % choices.size()]
	_explore_time = 0.0
	_ensure(explore_score, "explore")


func set_combat_phase(phase: int) -> void:
	combat_phase = clampi(phase, 1, 2)


func stinger(name: StringName) -> void:
	if not STINGERS.has(name):
		return
	_stinger.stream = load(STINGERS[name])
	_stinger.play()
	_duck = 0.8 if name == &"notice" else 3.5


func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()
	_wind.stop()
	area = &""


## Positional crackle on every lantern light under root (names starting with "Lamp").
## Paced: a few voices per frame, so a big streamed area does not start forty players at once.
func attach_torches(root: Node, paced: bool = false) -> void:
	var started := 0
	for light in root.find_children("*", "OmniLight3D", true, false):
		if not is_instance_valid(light) or light.has_node("Crackle") or not (light.name.begins_with("Lamp") or light.name.begins_with("WatchFire")):
			continue
		started += 1
		if paced and started % 4 == 0:
			await get_tree().process_frame
			if not is_instance_valid(light):
				continue
		var crackle := attach_torch(light)
		crackle.play(randf() * 7.0)


## The same positional crackle can follow a held torch. Its owner controls playback.
func attach_torch(source: Node3D, gain_db: float = -6.0) -> AudioStreamPlayer3D:
	var crackle := source.get_node_or_null(^"Crackle") as AudioStreamPlayer3D
	if crackle == null:
		crackle = AudioStreamPlayer3D.new()
		crackle.name = "Crackle"
		crackle.stream = _looping(TORCH)
		crackle.bus = &"Ambience"
		crackle.unit_size = 2.5
		crackle.max_distance = 14.0
		crackle.volume_db = gain_db
		source.add_child(crackle)
	return crackle


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.0001)
	_duck = maxf(0.0, _duck - real_delta)
	_notice_rest = maxf(0.0, _notice_rest - real_delta)
	var fade_time: float = get_meta(&"crossfade", 3.0)
	if intensity < 2 and not area.is_empty() and AREAS.has(area) and not AREAS[area].get("fixed", false):
		# After a full turn of the score's melodies, another score is drawn.
		_explore_time += real_delta
		var melody := (_players.get(_key(explore_score, "explore")) as AudioStreamPlayer)
		var turn := 150.0
		if melody != null:
			turn = maxf(60.0, (melody.stream as AudioStreamSynchronized).get_sync_stream(1).get_length())
		if _explore_time >= turn:
			_choose_score(area, explore_score)
			set_meta(&"crossfade", 5.0)
	for key: StringName in _players:
		var player: AudioStreamPlayer = _players[key]
		var parts := String(key).split(":")
		var combat := parts[1] == "combat"
		var in_area := StringName(parts[0]) == (combat_theme if combat else explore_score)
		var wanted := in_area and (combat == (intensity == 2))
		# Into a fight quickly, out of it slowly; area changes use the crossfade time.
		var rate := (1.0 / 0.6 if combat else 1.0 / 1.6) if in_area else 1.0 / fade_time
		_gain[key] = move_toward(_gain[key], 1.0 if wanted else 0.0, real_delta * rate)
		if wanted and not player.playing:
			player.play()
		var ducked := 0.45 if _duck > 0.0 else 1.0
		player.volume_db = linear_to_db(maxf(_gain[key] * ducked, 0.001))
		if _gain[key] <= 0.0 and player.playing:
			player.stop()
		var synced := player.stream as AudioStreamSynchronized
		var layers: PackedFloat32Array = _layer_db[key]
		for i in layers.size():
			var target := _layer_target(combat, i)
			var current := db_to_linear(layers[i])
			var next := move_toward(current, db_to_linear(target), real_delta / 1.2)
			layers[i] = linear_to_db(maxf(next, 0.001))
			synced.set_sync_stream_volume(i, layers[i])
		_layer_db[key] = layers


func _layer_target(combat: bool, layer: int) -> float:
	if combat:
		return 0.0 if layer < 2 or combat_phase == 2 else SILENT_DB
	if layer == 0:
		return 0.0
	return -1.5 if intensity >= 1 else SILENT_DB


func _key(area_name: StringName, kind: String) -> StringName:
	return StringName("%s:%s" % [area_name, kind])


func _looping(path: String) -> AudioStream:
	var stream := load(path)
	if stream is AudioStreamOggVorbis:
		stream = stream.duplicate()
		stream.loop = true
	return stream
