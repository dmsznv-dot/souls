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
##
## Inside a line:
## - a sentence that ends in "!" is said with irritation: the speaker's "irritated" voice where it
##   has one, quicker and louder, and its letters tremble;
## - a word or phrase between asterisks (*Опомнись!*) is stressed: larger, shaking hard, a shade
##   brighter, said slowly in the speaker's "accent" voice, every letter voiced, with a jolt
##   (<speaker>/sting.wav) as it starts; the `accent` signal lets the scene shake the camera;
## - a word between tildes (~отдых~) is drawn out: pale blue, swaying slowly, revealed letter by
##   letter in the speaker's "drawl" voice, a sinking sigh (<speaker>/sink.wav) under it;
## - a word between carets (^страшно^) is frightened: blood red and underlined, trembling fast,
##   said slowly in the speaker's "tremble" voice, a cold shiver (<speaker>/shiver.wav) under it;
##   the `fright` signal lets the scene shudder the camera.

signal line_done
signal accent
signal drawl
signal fright

const BANK := "res://assets/audio/speech/%s/%s_%02d.wav"
const STING := "res://assets/audio/speech/%s/sting.wav"
const SINK := "res://assets/audio/speech/%s/sink.wav"
const SHIVER := "res://assets/audio/speech/%s/shiver.wav"
const TAKES := 12
const SIZE := 24
const ACCENT_SIZE := 40
## emotion -> [seconds per letter, letters per syllable, pitch spread]
const PACE := {
	&"calm": [0.06, 3, 0.04],
	&"tense": [0.04, 2, 0.07],
	&"nervous": [0.032, 2, 0.1],
	&"panic": [0.026, 2, 0.13],
	&"resigned": [0.075, 3, 0.03],
	&"irritated": [0.04, 2, 0.08],
	&"accent": [0.1, 1, 0.05],
	&"drawl": [0.17, 1, 0.02],
	&"tremble": [0.16, 1, 0.03],
}
## speaker -> emotion -> pace, where a speaker talks at its own speed (Anxiety is tired: slow).
const SPEAKER_PACE := {
	&"anxiety": {
		&"calm": [0.075, 3, 0.03],
		&"nervous": [0.052, 2, 0.06],
		&"panic": [0.042, 2, 0.08],
		&"resigned": [0.09, 3, 0.025],
		&"irritated": [0.045, 2, 0.08],
		&"accent": [0.11, 1, 0.04],
	},
	&"apathy": {
		&"weary": [0.1, 3, 0.02],
		&"drawl": [0.19, 1, 0.015],
	},
	# Fear: hesitant, a syllable every other letter, the pitch barely moved (the notes are its own).
	&"fear": {
		&"scared": [0.07, 2, 0.015],
		&"tremble": [0.17, 1, 0.01],
	},
}
## Letter styles within a line.
enum Style { PLAIN, IRRITATED, STRESSED, DRAWN, FRIGHTENED }

var speaking := false
var _label: RichTextLabel
var _name: Label
var _voice: AudioStreamPlayer
var _sting: AudioStreamPlayer
var _banks := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 40
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_label = RichTextLabel.new()
	_label.name = "Line"
	_label.bbcode_enabled = true
	_label.scroll_active = false
	_label.fit_content = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.anchor_left = 0.1
	_label.anchor_right = 0.9
	_label.anchor_top = 0.68
	_label.anchor_bottom = 0.86
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override(&"normal_font_size", SIZE)
	_label.add_theme_color_override(&"default_color", Color(0.92, 0.9, 0.86))
	_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.03))
	_label.add_theme_constant_override(&"outline_size", 6)
	_label.add_theme_constant_override(&"line_separation", 8)
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.visible_characters = 0
	frame.add_child(_label)
	_name = Label.new()
	_name.name = "Speaker"
	_name.anchor_left = 0.1
	_name.anchor_right = 0.9
	_name.anchor_top = 0.63
	_name.anchor_bottom = 0.67
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override(&"font_size", SIZE)
	_name.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.03))
	_name.add_theme_constant_override(&"outline_size", 5)
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	frame.add_child(_name)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"SFX"
	_voice.volume_db = -6.0
	add_child(_voice)
	_sting = AudioStreamPlayer.new()
	_sting.bus = &"SFX"
	_sting.volume_db = -3.0
	add_child(_sting)


## The text as shown, without the stress marks.
func shown_text() -> String:
	return _label.get_parsed_text()


## Speaks one line; returns when it has faded. name_text and name_color label the speaker
## (empty for the hero's own thoughts).
func say(speaker: StringName, emotion: StringName, text: String, hold: float = 2.2,
		name_text: String = "", name_color := Color(0.8, 0.8, 0.8)) -> void:
	speaking = true
	# Revealed letter by letter, so the line is put into the player's language here, whole.
	text = tr(text)
	name_text = tr(name_text)
	var parts := _parse(text)
	var plain: String = parts[0]
	var styles: PackedInt32Array = parts[1]
	_label.text = _bbcode(plain, styles)
	_label.visible_characters = 0
	_label.modulate.a = 1.0
	_name.text = name_text
	_name.modulate = name_color
	var letters := 0
	var last := Style.PLAIN
	for i in plain.length():
		_label.visible_characters = i + 1
		var style := styles[i]
		var voice := emotion
		if style == Style.IRRITATED and _has_bank(speaker, &"irritated"):
			voice = &"irritated"
		elif style == Style.STRESSED:
			voice = &"accent" if _has_bank(speaker, &"accent") else emotion
			if last != Style.STRESSED:
				_jolt(speaker)
		elif style == Style.DRAWN:
			voice = &"drawl" if _has_bank(speaker, &"drawl") else emotion
			if last != Style.DRAWN:
				_sink(speaker)
		elif style == Style.FRIGHTENED:
			voice = &"tremble" if _has_bank(speaker, &"tremble") else emotion
			if last != Style.FRIGHTENED:
				_shiver(speaker)
		if style != last:
			letters = 0
		last = style
		var pace := _pace(speaker, voice)
		var ch := plain[i]
		if ch.strip_edges() != "" and not ch in ".,!?…—-:;\"'":
			if letters % int(pace[1]) == 0:
				_blip(speaker, voice, float(pace[2]), 4.0 if style == Style.STRESSED else (2.0 if style == Style.IRRITATED else (1.0 if style in [Style.DRAWN, Style.FRIGHTENED] else 0.0)))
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


## The line without its stress marks, and a style for each of its letters: stressed between
## asterisks, irritated through a sentence that ends in "!".
static func _parse(text: String) -> Array:
	var plain := ""
	var marked := PackedByteArray()
	var stressed := false
	var drawn := false
	var frightened := false
	for ch in text:
		if ch == "*":
			stressed = not stressed
			continue
		if ch == "~":
			drawn = not drawn
			continue
		if ch == "^":
			frightened = not frightened
			continue
		plain += ch
		marked.append(1 if stressed else (2 if drawn else (3 if frightened else 0)))
	var styles := PackedInt32Array()
	styles.resize(plain.length())
	var start := 0
	var i := 0
	while i < plain.length():
		var end_here := plain[i] in ".!?…"
		if end_here:
			# A run of closing marks belongs to the same sentence.
			while i + 1 < plain.length() and plain[i + 1] in ".!?…":
				i += 1
			var angry := plain.substr(start, i - start + 1).contains("!")
			for j in range(start, i + 1):
				styles[j] = Style.IRRITATED if angry else Style.PLAIN
			start = i + 1
		i += 1
	for j in range(start, plain.length()):
		styles[j] = Style.PLAIN
	for j in plain.length():
		if marked[j] == 1:
			styles[j] = Style.STRESSED
		elif marked[j] == 2:
			styles[j] = Style.DRAWN
		elif marked[j] == 3:
			styles[j] = Style.FRIGHTENED
	return [plain, styles]


## BBCode for the line: runs of one style each in their own tags.
static func _bbcode(plain: String, styles: PackedInt32Array) -> String:
	var out := "[center]"
	var i := 0
	while i < plain.length():
		var style := styles[i]
		var j := i
		while j < plain.length() and styles[j] == style:
			j += 1
		var run := plain.substr(i, j - i).replace("[", "[lb]")
		match style:
			Style.IRRITATED:
				out += "[shake rate=16.0 level=4 connected=1]%s[/shake]" % run
			Style.STRESSED:
				out += "[font_size=%d][color=#ffdcae][shake rate=26.0 level=12 connected=1]%s[/shake][/color][/font_size]" % [ACCENT_SIZE, run]
			Style.DRAWN:
				out += "[color=#9ec4ff][wave amp=26.0 freq=1.6 connected=1]%s[/wave][/color]" % run
			Style.FRIGHTENED:
				out += "[color=#e23a32][u][shake rate=44.0 level=7 connected=0]%s[/shake][/u][/color]" % run
			_:
				out += run
		i = j
	return out + "[/center]"


func _pace(speaker: StringName, emotion: StringName) -> Array:
	return SPEAKER_PACE.get(speaker, {}).get(emotion, PACE.get(emotion, PACE[&"calm"]))


func _jolt(speaker: StringName) -> void:
	var path := STING % speaker
	if ResourceLoader.exists(path):
		_sting.stream = load(path)
		_sting.pitch_scale = _rng.randf_range(0.95, 1.05)
		_sting.play()
	accent.emit()


func _sink(speaker: StringName) -> void:
	var path := SINK % speaker
	if ResourceLoader.exists(path):
		_sting.stream = load(path)
		_sting.pitch_scale = 1.0
		_sting.play()
	drawl.emit()


func _shiver(speaker: StringName) -> void:
	var path := SHIVER % speaker
	if ResourceLoader.exists(path):
		_sting.stream = load(path)
		_sting.pitch_scale = 1.0
		_sting.play()
	fright.emit()


func _has_bank(speaker: StringName, emotion: StringName) -> bool:
	return _bank(speaker, emotion) != null


func _bank(speaker: StringName, emotion: StringName) -> AudioStream:
	var key := "%s/%s" % [speaker, emotion]
	if not _banks.has(key):
		var pool := AudioStreamRandomizer.new()
		pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for take in range(1, TAKES + 1):
			var path := BANK % [speaker, emotion, take]
			if ResourceLoader.exists(path):
				pool.add_stream(-1, load(path))
		_banks[key] = pool if pool.streams_count > 0 else null
	return _banks[key]


func _blip(speaker: StringName, emotion: StringName, spread: float, louder_db: float = 0.0) -> void:
	var bank := _bank(speaker, emotion)
	if bank == null:
		return
	_voice.stream = bank
	_voice.volume_db = -6.0 + louder_db
	_voice.pitch_scale = 1.0 + _rng.randf_range(-spread, spread)
	_voice.play()
