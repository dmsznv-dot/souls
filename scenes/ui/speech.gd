extends CanvasLayer
## Lines of speech as subtitles with a voice of syllables (docs/story.md, "Voices"), as in
## Celeste: no words are spoken; as a line is revealed letter by letter, a syllable of the
## speaker's voice plays every few letters, drawn from the set for the line's emotion
## (tools/audio/generate_speech.py, assets/audio/speech/<speaker>/<emotion>_<nn>.wav).
##
##     await speech.say(&"hero", &"calm", "We all tend to dwell on our mistakes.")
##
## Each emotion sets the pace: how long a letter takes, how many letters between syllables, the
## pitch's spread. A line holds a moment after it is complete, then fades.

signal line_done

const BANK := "res://assets/audio/speech/%s/%s_%02d.wav"
const TAKES := 12
## emotion -> [seconds per letter, letters per syllable, pitch spread]
const PACE := {
	&"calm": [0.06, 3, 0.04],
	&"tense": [0.04, 2, 0.07],
	&"nervous": [0.032, 2, 0.1],
	&"panic": [0.026, 2, 0.13],
	&"resigned": [0.075, 3, 0.03],
}

## speaker -> emotion -> pace, where a speaker talks at its own speed (Anxiety is tired: slow).
const SPEAKER_PACE := {
	&"anxiety": {
		&"calm": [0.075, 3, 0.03],
		&"nervous": [0.052, 2, 0.06],
		&"panic": [0.042, 2, 0.08],
		&"resigned": [0.09, 3, 0.025],
	},
}

var speaking := false
var _label: Label
var _name: Label
var _voice: AudioStreamPlayer
var _banks := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 40
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_label = Label.new()
	_label.name = "Line"
	_label.anchor_left = 0.1
	_label.anchor_right = 0.9
	_label.anchor_top = 0.7
	_label.anchor_bottom = 0.84
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override(&"font_size", 16)
	_label.add_theme_constant_override(&"line_spacing", 8)
	_label.add_theme_color_override(&"font_color", Color(0.92, 0.9, 0.86))
	_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.03))
	_label.add_theme_constant_override(&"outline_size", 6)
	_label.visible_ratio = 0.0
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	frame.add_child(_label)
	_name = Label.new()
	_name.name = "Speaker"
	_name.anchor_left = 0.1
	_name.anchor_right = 0.9
	_name.anchor_top = 0.65
	_name.anchor_bottom = 0.69
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override(&"font_size", 16)
	_name.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.03))
	_name.add_theme_constant_override(&"outline_size", 5)
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	frame.add_child(_name)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"SFX"
	_voice.volume_db = -6.0
	add_child(_voice)


## Speaks one line; returns when it has faded. name_text and name_color label the speaker
## (empty for the hero's own thoughts).
func say(speaker: StringName, emotion: StringName, text: String, hold: float = 2.2,
		name_text: String = "", name_color := Color(0.8, 0.8, 0.8)) -> void:
	speaking = true
	# Revealed letter by letter, so the line is put into the player's language here, whole.
	text = tr(text)
	name_text = tr(name_text)
	var pace: Array = SPEAKER_PACE.get(speaker, {}).get(emotion, PACE.get(emotion, PACE[&"calm"]))
	_label.text = text
	_label.visible_characters = 0
	_label.modulate.a = 1.0
	_name.text = name_text
	_name.modulate = name_color
	var letters := 0
	for i in text.length():
		_label.visible_characters = i + 1
		var ch := text[i]
		if ch.strip_edges() != "" and not ch in ".,!?…—-:;\"'":
			if letters % int(pace[1]) == 0:
				_blip(speaker, emotion, float(pace[2]))
			letters += 1
		var wait: float = pace[0]
		if ch in ".!?…":
			wait *= 5.0
		elif ch in ",;:—":
			wait *= 3.0
		await get_tree().create_timer(wait, false).timeout
	await get_tree().create_timer(hold, false).timeout
	var fade := create_tween()
	fade.tween_property(_label, ^"modulate:a", 0.0, 0.6)
	fade.parallel().tween_property(_name, ^"modulate:a", 0.0, 0.6)
	await fade.finished
	_label.text = ""
	_name.text = ""
	speaking = false
	line_done.emit()


func _blip(speaker: StringName, emotion: StringName, spread: float) -> void:
	var key := "%s/%s" % [speaker, emotion]
	if not _banks.has(key):
		var pool := AudioStreamRandomizer.new()
		pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for take in range(1, TAKES + 1):
			var path := BANK % [speaker, emotion, take]
			if ResourceLoader.exists(path):
				pool.add_stream(-1, load(path))
		_banks[key] = pool if pool.streams_count > 0 else null
	var bank: AudioStream = _banks[key]
	if bank == null:
		return
	_voice.stream = bank
	_voice.pitch_scale = 1.0 + _rng.randf_range(-spread, spread)
	_voice.play()
