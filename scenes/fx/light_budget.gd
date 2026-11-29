extends Node
## Autoload "LightBudget". The Compatibility renderer draws at most 32 positional lights a frame
## (rendering/limits/opengl/max_renderable_lights) and drops the rest in no useful order: with
## the Thornwood and its branches loaded there are over sixty (28 grave fires alone), so a
## fire beside the hero could light neither him nor the ground. This keeps the nearest lights
## to the camera within the budget and switches the far ones off (they are deep in the fog);
## every light near the player is drawn, on him and on the world.
##
## Lights are tracked as they enter the tree. A light's own wish to be on (a fire that is out)
## is the meta &"owner_on" (set through set_wanted), so the owner and the budget never fight
## over `visible`.

## Below the renderer's 32 so a light that appears between two passes still fits.
const BUDGET := 28
const PASS_SECONDS := 0.2
## A light already on keeps its place against a rival this much nearer (no flicker at the cut).
const HOLD_METRES := 2.0

var _lights: Array[Light3D] = []
var _clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_added)
	get_tree().node_removed.connect(_on_removed)


## The owner's wish: a fire that is out, a lamp switched off. The budget decides the rest.
## When a light turns on (e.g. a graveyard fire kindling near the hero), refresh immediately so it
## illuminates the character on the same frame instead of waiting for the periodic pass.
func set_wanted(light: Light3D, on: bool) -> void:
	var was := bool(light.get_meta(&"owner_on", true))
	light.set_meta(&"owner_on", on)
	light.visible = on and light.get_meta(&"budget_on", true)
	if on and (not was or not light.visible):
		refresh()


func tracked() -> int:
	return _lights.size()


## Carried fires currently visible under the same light budget as the world.
func active_mobile_fires() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(&"mobile_fire_lights"):
		var light := node as Light3D
		if light != null and light.is_visible_in_tree() and light.light_energy > 0.0:
			count += 1
	return count


func _on_added(node: Node) -> void:
	if node is OmniLight3D or node is SpotLight3D:
		_lights.append(node as Light3D)


func _on_removed(node: Node) -> void:
	if node is OmniLight3D or node is SpotLight3D:
		_lights.erase(node as Light3D)


func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = PASS_SECONDS
	refresh()


## One pass: rank the lights that want to be on by distance to the player & camera (a wide light
## ranks a little nearer: its pool reaches further), keep the nearest BUDGET on so every fire
## beside the hero lights him and the world immediately.
func refresh() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var hero_pos := eye
	var scene := get_tree().current_scene
	if scene != null:
		var player := scene.get_node_or_null(^"Player") as Node3D
		if player != null and player.is_inside_tree():
			hero_pos = player.global_position + Vector3.UP * 1.1
	var ranked: Array = []
	for light in _lights:
		if not is_instance_valid(light) or not light.is_inside_tree():
			continue
		if not light.get_meta(&"owner_on", true) or not light.get_parent() is Node3D or not (light.get_parent() as Node3D).is_visible_in_tree():
			continue
		var reach: float = (light as OmniLight3D).omni_range if light is OmniLight3D else (light as SpotLight3D).spot_range
		var dist := minf(light.global_position.distance_to(eye), light.global_position.distance_to(hero_pos))
		var score := dist - reach * 0.5
		if light.get_meta(&"budget_on", true) and light.visible:
			score -= HOLD_METRES
		ranked.append([score, light])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in ranked.size():
		var light: Light3D = ranked[i][1]
		var on := i < BUDGET
		light.set_meta(&"budget_on", on)
		light.visible = on
