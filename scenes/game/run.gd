extends RefCounted
## The run: what the hero has done since he woke. While the game runs it lives in Engine metas
## (the prologue, the doubles and the weapon read them) and in the Thornwood's progress
## dictionary; at every bonfire it is written to user://save.cfg, and the title's "Продолжить"
## reads it back and wakes the hero by the last fire he lit.
##
## The bonfires: &"court" (the Ash Court's, where the weapon is taken), &"clearing" (the
## Thornwood's, by Apathy) and &"crossing" (the Flooded Crossing's, by Fear).

const PATH := "user://save.cfg"
## Headless test suites (run with --script) keep a file of their own: running the tests never
## touches the player's save.
const TEST_PATH := "user://save_tests.cfg"
## Engine metas that make up the run (court_prologue.gd, fire_double.gd).
const METAS: Array[StringName] = [&"prologue_seen", &"anxiety_spoken", &"hero_weapon", &"apathy_spoken", &"fear_spoken"]
## Set by the title when the game continues from the save: what the court reads in _ready.
const RESUME := &"run_resume"
const BONFIRES: Array[StringName] = [&"court", &"clearing", &"crossing"]


static func path() -> String:
	return TEST_PATH if OS.get_cmdline_args().has("--script") else PATH


## A new run: nothing done yet. The save on disk stays until the next bonfire writes over it.
static func reset() -> void:
	for key in METAS:
		Engine.remove_meta(key)
	Engine.remove_meta(RESUME)


static func has_save() -> bool:
	var file := ConfigFile.new()
	return file.load(path()) == OK and StringName(file.get_value("run", "bonfire", "")) in BONFIRES


## Writes the run as it stands, the hero at bonfire. forest: the Thornwood area (its progress
## and its clearing's fire), or null before the hero has reached it.
static func save(bonfire: StringName, forest: Node = null, gatekeeper_done := false) -> void:
	var file := ConfigFile.new()
	file.set_value("run", "bonfire", String(bonfire))
	file.set_value("run", "gatekeeper_done", gatekeeper_done or forest != null)
	file.set_value("run", "saved_at", Time.get_datetime_string_from_system())
	for key in METAS:
		if Engine.has_meta(key):
			file.set_value("meta", String(key), Engine.get_meta(key))
	if forest != null:
		file.set_value("forest", "progress", (forest.get("progress") as Dictionary).duplicate(true))
		file.set_value("forest", "clearing_lit", bool(forest.get("bonfire_lit")))
	file.save(path())


## Reads the save into a fresh run: the metas as they were, and RESUME for the court to act on.
## False when there is no save to read.
static func load_save() -> bool:
	var file := ConfigFile.new()
	if file.load(path()) != OK:
		return false
	var bonfire := StringName(file.get_value("run", "bonfire", ""))
	if bonfire not in BONFIRES:
		return false
	reset()
	for key in METAS:
		if file.has_section_key("meta", String(key)):
			Engine.set_meta(key, file.get_value("meta", String(key)))
	Engine.set_meta(RESUME, {
		bonfire = bonfire,
		gatekeeper_done = bool(file.get_value("run", "gatekeeper_done", false)),
		progress = file.get_value("forest", "progress", {}),
		clearing_lit = bool(file.get_value("forest", "clearing_lit", false)),
	})
	return true


## What the court is to resume (taken once: a death and reload later starts as usual), or {}.
static func take_resume() -> Dictionary:
	var resume: Dictionary = Engine.get_meta(RESUME, {})
	Engine.remove_meta(RESUME)
	return resume


## The road walked to its end: the save goes, the next waking is a new run.
static func erase() -> void:
	if FileAccess.file_exists(path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path()))
	reset()
