extends SceneTree
## Writes the notices a build must carry next to it (THIRD_PARTY_LICENSES.txt): Godot Engine's
## MIT license and the licenses of the libraries inside it, as the engine itself reports them,
## then the game's own third-party assets (THIRD_PARTY.md) with the Tiny5 font's SIL OFL 1.1 and
## the CC0 dedication in full.
##
##     godot --headless --path . --script res://tools/licenses.gd -- <out file>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "build/THIRD_PARTY_LICENSES.txt"
	var text := PackedStringArray()
	text.append("Night Grave — third-party notices")
	text.append("")
	text.append("This game uses Godot Engine, available under the following license:")
	text.append("")
	text.append(Engine.get_license_text())
	text.append("")
	text.append("Godot Engine contains the following third-party components:")
	text.append("")
	for entry: Dictionary in Engine.get_copyright_info():
		text.append("- %s" % entry.name)
		for part: Dictionary in entry.parts:
			for holder: String in part.copyright:
				text.append("    © %s" % holder)
			text.append("    License: %s" % part.license)
	text.append("")
	var licenses := Engine.get_license_info()
	for name: String in licenses:
		text.append("== %s ==" % name)
		text.append(licenses[name])
		text.append("")
	text.append("== Game assets ==")
	text.append(FileAccess.get_file_as_string("res://THIRD_PARTY.md"))
	text.append("")
	text.append("== Tiny5 font: SIL Open Font License 1.1 ==")
	text.append(FileAccess.get_file_as_string("res://assets/fonts/Tiny5-OFL.txt"))
	text.append("")
	text.append("== Kenney and Quaternius assets: CC0 1.0 Universal ==")
	text.append(FileAccess.get_file_as_string("res://assets/environment/CC0-1.0.txt"))
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string("\n".join(text))
	file.close()
	print("written ", out, " (", "\n".join(text).length(), " characters)")
	quit()
