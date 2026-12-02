extends Node
## Autoload "Settings": the player's choices, kept in user://settings.cfg and applied at start
## and whenever one changes (the title's Settings page, scenes/menu/title.gd).
##
## Each option is a list of choices; the value stored is the choice's index. OPTIONS gives, in
## order: the key, the row's label (a Russian key, see scenes/ui/locale.gd), and the choices as
## [label, value].
##
## The resolution waits for "Apply" (confirm()): stepping through it only marks the choice; leaving
## the page without applying goes back to the one in force (discard()). In a window it sizes the
## window; full screen fills the screen whatever is chosen, so there it is the size the 3D is drawn
## at, stretched to the screen. In the editor's Game tab the editor sizes the game, so there it
## cannot be applied (blocked()).

const Locale = preload("res://scenes/ui/locale.gd")
const PATH := "user://settings.cfg"

const OPTIONS := [
	[&"language", "Язык", [["Русский", "ru"], ["English", "en"]]],
	[&"window", "Режим окна", [["Оконный", DisplayServer.WINDOW_MODE_WINDOWED], ["Полный экран", DisplayServer.WINDOW_MODE_FULLSCREEN],
			["Эксклюзивный", DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]]],
	[&"resolution", "Разрешение", [["1280 x 720", Vector2i(1280, 720)], ["1600 x 900", Vector2i(1600, 900)],
			["1920 x 1080", Vector2i(1920, 1080)], ["2560 x 1440", Vector2i(2560, 1440)], ["3840 x 2160", Vector2i(3840, 2160)]]],
	[&"vsync", "Вертикальная синхронизация", [["Вкл", true], ["Выкл", false]]],
	[&"fps", "Ограничение FPS", [["30", 30], ["60", 60], ["120", 120], ["144", 144], ["Без ограничения", 0]]],
	[&"render_scale", "Масштаб 3D", [["50%", 0.5], ["75%", 0.75], ["100%", 1.0]]],
	[&"pixels", "Пикселизация", [["Крупная", 180.0], ["Средняя", 216.0], ["Мелкая", 288.0]]],
	[&"shadows", "Тени", [["Вкл", true], ["Выкл", false]]],
	[&"volume", "Громкость", [["0%", 0.0], ["20%", 0.2], ["40%", 0.4], ["60%", 0.6], ["80%", 0.8], ["100%", 1.0]]],
]
const DEFAULTS := {
	&"language": 0, &"window": 0, &"resolution": 0, &"vsync": 0, &"fps": 4, &"render_scale": 2,
	&"pixels": 1, &"shadows": 0, &"volume": 4,
}

signal changed(key: StringName)

## Options that wait for Apply instead of taking effect as they are stepped.
const DEFERRED := [&"resolution"]

var choice := DEFAULTS.duplicate()
## The choice of each deferred option that is in force.
var applied := {}


func _ready() -> void:
	Locale.install()
	_load()
	for key: StringName in DEFERRED:
		applied[key] = choice[key]
	get_tree().node_added.connect(_on_node_added)
	apply_all()


func _exit_tree() -> void:
	Locale.uninstall()


## The option's row: [key, label, choices].
static func option(key: StringName) -> Array:
	for row: Array in OPTIONS:
		if row[0] == key:
			return row
	return []


func value(key: StringName) -> Variant:
	var choices: Array = option(key)[2]
	return choices[clampi(int(choice.get(key, 0)), 0, choices.size() - 1)][1]


func label(key: StringName) -> String:
	var choices: Array = option(key)[2]
	return String(choices[clampi(int(choice.get(key, 0)), 0, choices.size() - 1)][0])


## Moves an option by step through its choices (wrapping), applies and saves it; a deferred one
## (the resolution) only marks the new choice until confirm().
func step(key: StringName, by: int) -> void:
	var choices: Array = option(key)[2]
	choice[key] = posmod(int(choice.get(key, 0)) + by, choices.size())
	if key not in DEFERRED:
		apply(key)
		save()
	changed.emit(key)


## Whether a deferred option has a choice waiting for Apply.
func is_pending(key: StringName) -> bool:
	return key in DEFERRED and int(choice.get(key, 0)) != int(applied.get(key, choice.get(key, 0)))


## Why a deferred option cannot be applied here, or "" when it can.
func blocked(key: StringName) -> String:
	if key == &"resolution" and Engine.is_embedded_in_editor():
		return "Во вкладке редактора размер задаёт Godot"
	return ""


## Applies a deferred option's waiting choice and keeps it.
func confirm(key: StringName) -> void:
	if not is_pending(key) or blocked(key) != "":
		return
	applied[key] = choice[key]
	apply(key)
	save()
	changed.emit(key)


## Leaves the deferred options as they are in force (the page was left without Apply).
func discard() -> void:
	for key: StringName in DEFERRED:
		if is_pending(key):
			choice[key] = applied[key]
			changed.emit(key)


func apply_all() -> void:
	for row: Array in OPTIONS:
		apply(row[0])


func apply(key: StringName) -> void:
	# The window is ours only in a real window of our own: not headless, and not the editor's
	# Game tab, which embeds the game and sizes it itself (setting a size or a mode there pins the
	# embedded window: it no longer stretches with the tab and draws oddly).
	var windowed := DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor()
	match key:
		&"language":
			TranslationServer.set_locale(value(key))
		&"window":
			if windowed:
				DisplayServer.window_set_mode(value(key))
				apply(&"resolution")
		&"resolution":
			var mode := DisplayServer.window_get_mode() if windowed else DisplayServer.WINDOW_MODE_FULLSCREEN
			if windowed and mode == DisplayServer.WINDOW_MODE_MAXIMIZED and value(&"window") == DisplayServer.WINDOW_MODE_WINDOWED:
				# A maximized window (the zoom button, a window manager) ignores a new size: back
				# to a plain window first, then the chosen size.
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				mode = DisplayServer.WINDOW_MODE_WINDOWED
			if windowed and mode == DisplayServer.WINDOW_MODE_WINDOWED:
				var size: Vector2i = _resolution()
				var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
			_scale_3d()
		&"vsync":
			if windowed:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value(key) else DisplayServer.VSYNC_DISABLED)
		&"fps":
			Engine.max_fps = value(key)
		&"render_scale":
			_scale_3d()
		&"pixels":
			var fx := get_node_or_null(^"/root/RetroFX")
			if fx != null and fx.has_method(&"set_parameter"):
				fx.set_parameter(&"virtual_lines", value(key))
		&"shadows":
			for light in get_tree().root.find_children("*", "Light3D", true, false):
				_shade(light as Light3D)
		&"volume":
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, value(key))))


## The resolution in force (not a choice still waiting for Apply).
func _resolution() -> Vector2i:
	var choices: Array = option(&"resolution")[2]
	return choices[clampi(int(applied.get(&"resolution", choice[&"resolution"])), 0, choices.size() - 1)][1]


## The 3D's draw size: the "3D scale" setting, and in full screen also the chosen resolution
## against the screen's (a 1280 x 720 choice on a 1080p screen draws the 3D at two thirds).
func _scale_3d() -> void:
	var scale: float = value(&"render_scale")
	var full := DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor() \
			and DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if full:
		var screen := DisplayServer.window_get_size()
		if screen.y > 0:
			scale *= clampf(float(_resolution().y) / float(screen.y), 0.25, 1.0)
	get_tree().root.scaling_3d_scale = scale


## A light's shadow follows the setting; the scene's own wish is kept for when shadows return.
func _shade(light: Light3D) -> void:
	if not light.has_meta(&"wants_shadow"):
		light.set_meta(&"wants_shadow", light.shadow_enabled)
	light.shadow_enabled = bool(light.get_meta(&"wants_shadow")) and bool(value(&"shadows"))


func _on_node_added(node: Node) -> void:
	if node is Light3D and not bool(value(&"shadows")):
		_shade.call_deferred(node)


func _load() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for row: Array in OPTIONS:
		var key: StringName = row[0]
		choice[key] = clampi(int(file.get_value("settings", String(key), DEFAULTS[key])), 0, (row[2] as Array).size() - 1)


func save() -> void:
	var file := ConfigFile.new()
	for key: StringName in choice:
		# A resolution not yet applied is not kept: the next start uses the one in force.
		file.set_value("settings", String(key), applied.get(key, choice[key]))
	file.save(PATH)
