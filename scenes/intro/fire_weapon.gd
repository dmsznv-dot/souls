extends Node3D
## "Сменить оружие" over a bonfire. Near a lit fire, armed and out of danger, the prompt hangs
## above the flames (as "Сесть" hangs over a seat); Tab / d-pad right opens the same four frames
## the weapon was first taken from (scenes/intro/weapon_choice.gd), the one in hand in focus.
## Taking another arms the hero with it; Esc / B / ○ keeps the one he has.
##
## The owner places this node at the fire, calls setup() and decides with allowed when a
## change may happen (no foe hunting near, no talk in progress); changed is emitted with the
## weapon taken, for the owner to save the run.

signal changed(weapon: SoulsWeapon)

const WeaponChoice = preload("res://scenes/intro/weapon_choice.gd")
const ScreenPrompt = preload("res://scenes/ui/screen_prompt.gd")
const REACH := 3.0

var hero: CharacterBody3D
## Extra condition from the owner (Callable returning bool); empty means always.
var allowed: Callable
var choice: CanvasLayer
var prompt: Label3D


## height: how high over the fire's base the prompt hangs.
func setup(hero_node: CharacterBody3D, height: float = 2.15, condition: Callable = Callable()) -> void:
	hero = hero_node
	allowed = condition
	prompt = Label3D.new()
	prompt.name = "WeaponPrompt"
	prompt.text = "Tab / →   Сменить оружие"
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.font_size = 40
	prompt.pixel_size = 0.004
	prompt.outline_size = 8
	prompt.modulate = Color(1.0, 0.86, 0.62)
	prompt.visible = false
	add_child(prompt)
	prompt.position = Vector3(0, height, 0)
	ScreenPrompt.adopt(prompt, 22)


func _physics_process(_delta: float) -> void:
	if prompt != null:
		prompt.visible = can_change()


func can_change() -> bool:
	if choice != null or hero == null or not is_inside_tree() or not is_visible_in_tree():
		return false
	if (hero.get("weapons") as Array).is_empty() or not bool(hero.get("can_fight")) or not hero.is_physics_processing():
		return false
	var combat := hero.get_node_or_null(^"Combat")
	if combat != null and (combat.health <= 0.0 or combat.action != &""):
		return false
	if hero.global_position.distance_to(global_position) > REACH:
		return false
	return allowed.is_null() or bool(allowed.call())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"switch_weapon") and not event.is_echo() and can_change():
		get_viewport().set_input_as_handled()
		open()


## The four frames; the hero stands still while they are up.
func open() -> void:
	if choice != null:
		return
	var current: SoulsWeapon = (hero.get("weapons") as Array)[0]
	var scene := get_tree().current_scene
	hero.set_physics_process(false)
	hero.velocity = Vector3.ZERO
	var mouse_before := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	scene.add_to_group(&"no_pause")
	choice = WeaponChoice.new()
	choice.keep = current
	scene.add_child(choice)
	var weapon: SoulsWeapon = await choice.chosen
	choice = null
	if is_instance_valid(scene):
		scene.remove_from_group(&"no_pause")
	Input.mouse_mode = mouse_before
	if not is_instance_valid(hero):
		return
	hero.set_physics_process(true)
	if weapon != null and weapon.resource_path != current.resource_path:
		hero.arm(weapon)
		Engine.set_meta(&"hero_weapon", weapon.resource_path)
	changed.emit(hero.get("weapons")[0])
