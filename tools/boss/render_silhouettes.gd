extends SceneTree
## Renders a 4-view silhouette sheet (front 0°, right 90°, back 180°, left 270°) of the
## Grown-Together boss in Compatibility/OpenGL3 renderer, saving both pure black-fill silhouettes
## (Valve TF2 readability check) and lit views to docs/grown_silhouettes.png.
## Usage: godot --path . --windowed --resolution 640x480 --rendering-driver opengl3 \
##        --audio-driver Dummy --script res://tools/boss/render_silhouettes.gd

const GROWN = preload("res://scenes/characters/grown_rig.gd")
const OUT_SHEET := "res://docs/grown_silhouettes.png"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.84, 0.85, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.56, 0.58)
	e.ambient_light_energy = 0.65
	env.environment = e
	stage.add_child(env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, 35, 0)
	light.light_energy = 1.4
	stage.add_child(light)

	var rig := GROWN.new()
	stage.add_child(rig)
	rig.risen = 1.0
	rig._rise_target = 1.0
	for k in 8:
		rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, 1.0 / 60.0)

	var cam := Camera3D.new()
	cam.fov = 38.0
	stage.add_child(cam)
	cam.make_current()

	var angles := [0.0, 90.0, 180.0, 270.0]
	var lit_shots: Array[Image] = []
	var sil_shots: Array[Image] = []

	# Pass 1: lit 4-view turnaround.
	for deg in angles:
		var rad := deg_to_rad(deg)
		cam.position = Vector3(sin(rad) * 6.6, 2.35, -cos(rad) * 6.6)
		cam.look_at(Vector3(0.0, 2.1, 0.0))
		await process_frame
		await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.resize(320, 240, Image.INTERPOLATE_NEAREST)
		lit_shots.append(img)

	# Pass 2: pure black unshaded silhouette fill (Valve TF2 check).
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.03, 0.03, 0.04)
	for m in rig.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = black
	for deg in angles:
		var rad := deg_to_rad(deg)
		cam.position = Vector3(sin(rad) * 6.6, 2.35, -cos(rad) * 6.6)
		cam.look_at(Vector3(0.0, 2.1, 0.0))
		await process_frame
		await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.resize(320, 240, Image.INTERPOLATE_NEAREST)
		sil_shots.append(img)

	# Compose 4x2 sheet: top row = black silhouettes, bottom row = lit views.
	var sheet := Image.create(320 * 4, 240 * 2, false, Image.FORMAT_RGBA8)
	for i in 4:
		var s_img := sil_shots[i]
		s_img.convert(Image.FORMAT_RGBA8)
		var l_img := lit_shots[i]
		l_img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s_img, Rect2i(0, 0, 320, 240), Vector2i(i * 320, 0))
		sheet.blit_rect(l_img, Rect2i(0, 0, 320, 240), Vector2i(i * 320, 240))
	var out_abs := ProjectSettings.globalize_path(OUT_SHEET)
	sheet.save_png(out_abs)
	print("Saved 4-view silhouette sheet to ", out_abs)
	quit(0)
