extends Node
## Autoload "Pad": which hands the player is using, from the last input: keyboard and mouse
## (&"pc"), an Xbox-style pad (&"xbox") or a PlayStation pad (&"ps", by the pad's name), and the
## names of its buttons.
##
## Button names in the interface's text are written once, the PC way and the Xbox way together
## ("E / A   Сесть"); scenes/ui/locale.gd swaps them for the device in use as the text is
## translated (glyphs()), and a change of device re-translates everything on screen.
## The PlayStation shapes (✕ ○ △ □) are drawn into Tiny5 (assets/fonts/tiny5.ttf).

signal device_changed(device: StringName)

const PC := &"pc"
const XBOX := &"xbox"
const PS := &"ps"

## What each written pair stands for, per device.
const SWAPS := {
	"E / A": {PC: "E", XBOX: "X", PS: "□"},
	"T / Menu": {PC: "T", XBOX: "A", PS: "✕"},
	"H / Select": {PC: "H", XBOX: "View", PS: "Create"},
	"C / Y": {PC: "C", XBOX: "Y", PS: "△"},
	"Tab / →": {PC: "Tab", XBOX: "→", PS: "→"},
	"Esc / B": {PC: "Esc", XBOX: "B", PS: "○"},
}

var device: StringName = PC


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		device = kind_of(pads[0])
	Input.joy_connection_changed.connect(func(pad: int, connected: bool) -> void:
		if connected:
			_use(kind_of(pad)))


## A pad's family from its name: Sony's pads report "PS4", "PS5", "DualSense", "DualShock" or
## "Wireless Controller"; every other pad reads as Xbox-style.
static func kind_of(pad: int) -> StringName:
	var name := Input.get_joy_name(pad).to_lower()
	for mark: String in ["sony", "playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "wireless controller"]:
		if name.contains(mark):
			return PS
	return XBOX


## The text with its button pairs named for the device.
static func glyphs(text: String, for_device: StringName) -> String:
	if not text.contains("/"):
		return text
	for pair: String in SWAPS:
		if text.contains(pair):
			text = text.replace(pair, SWAPS[pair][for_device])
	return text


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_use(kind_of(event.device))
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.45:
		_use(kind_of(event.device))
	elif (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 6.0):
		_use(PC)


func _use(next: StringName) -> void:
	if next == device:
		return
	device = next
	device_changed.emit(device)
	# Every label on screen translates its text again, with the new button names.
	get_tree().root.propagate_notification(NOTIFICATION_TRANSLATION_CHANGED)
