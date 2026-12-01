extends Node
## Autoload "Settings": the player's choices, kept in user://settings.cfg and applied at start
## and whenever one changes (the title's Settings page, scenes/menu/title.gd).
##
## Each option is a list of choices; the value stored is the choice's index. OPTIONS gives, in
## order: the key, the row's label (a Russian key, see scenes/ui/locale.gd), and the choices as
## [label, value].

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

var choice := DEFAULTS.duplicate()


func _ready() -> void:
	Locale.install()
	_load()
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


## Moves an option by step through its choices (wrapping), applies and saves it.
func step(key: StringName, by: int) -> void:
	var choices: Array = option(key)[2]
	choice[key] = posmod(int(choice.get(key, 0)) + by, choices.size())
	apply(key)
	save()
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
				if value(key) == DisplayServer.WINDOW_MODE_WINDOWED:
					apply(&"resolution")
		&"resolution":
			if windowed and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
				var size: Vector2i = value(key)
				var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
		&"vsync":
			if windowed:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value(key) else DisplayServer.VSYNC_DISABLED)
		&"fps":
			Engine.max_fps = value(key)
		&"render_scale":
			get_tree().root.scaling_3d_scale = value(key)
		&"pixels":
			var fx := get_node_or_null(^"/root/RetroFX")
			if fx != null and fx.has_method(&"set_parameter"):
				fx.set_parameter(&"virtual_lines", value(key))
		&"shadows":
			for light in get_tree().root.find_children("*", "Light3D", true, false):
				_shade(light as Light3D)
		&"volume":
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, value(key))))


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
		file.set_value("settings", String(key), choice[key])
	file.save(PATH)
