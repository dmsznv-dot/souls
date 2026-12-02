extends Node3D
## The Thornwood: the first open stretch beyond the ruins. The eclipse ring sets the player
## down at a ring of standing stones by the forest edge; a dirt road winds two hundred metres
## through firs and old oaks, lit by lanterns on posts and staked torches, to a clearing with
## a bonfire where a spear stands driven through the ashes. Things wait in the trees and leap
## out onto the road as the player passes. Resting at the bonfire restores the hero, makes it
## the place to rise after a death, and brings the forest's foes back.
##
## Runs standalone (forest.tscn) or streamed into the expedition, in which case the host owns
## sky, sun and the player and calls setup(player, true).

signal rested
signal enemy_defeated(enemy: CharacterBody3D)
signal ambushed(at: Vector3)
signal foe_spawned(foe: CharacterBody3D)
## The player moved between the forest and the zones beyond it (crossing, belfry).
signal zone_changed(zone: StringName, title: String)
## A story moment to show the player (a zone's event).
signal story(text: String)

const World = preload("res://scenes/forest/forest_world.gd")
const Compositions = preload("res://scenes/forest/thornwood_compositions.gd")
const Crossing = preload("res://scenes/zones/crossing_area.gd")
const Belfry = preload("res://scenes/zones/belfry_area.gd")
const Barrows = preload("res://scenes/zones/barrows_area.gd")
const Hamlet = preload("res://scenes/zones/hamlet_area.gd")
const Props = preload("res://scenes/forest/forest_props.gd")
const NoirLighting = preload("res://scenes/fx/noir_lighting.gd")
const Combatant = preload("res://scenes/duel/combat/combatant.gd")
const ScreenPrompt = preload("res://scenes/ui/screen_prompt.gd")
const ShaderWarmup = preload("res://scenes/fx/shader_warmup.gd")
const FireDouble = preload("res://scenes/intro/fire_double.gd")
const FireWeapon = preload("res://scenes/intro/fire_weapon.gd")
const Run = preload("res://scenes/game/run.gd")
## Apathy, sitting by the bonfire at the fork (docs/story.md, "Voices"): [emotion, text]. Slow,
## thick, tired; ~отдых~ is drawn out.
const APATHY_LINES := [
	[&"weary", "Ты уже и досюда дошёл..."],
	[&"weary", "Мне кажется, тебе нужен ~отдых~."],
	[&"weary", "Сомневаюсь, что в этом есть хоть какой-то смысл..."],
	[&"weary", "Хотя решать тебе."],
	[&"weary", "Кстати, тебе надо забрать кое-что с кладбища. Дорогу найдёшь по надгробиям. Потом он будет ждать тебя в городе."],
]
## Where Apathy's stone stands from the bonfire: on the side the road comes in from.
const APATHY_SEAT := Vector2(2.4, 1.7)
const Marks = preload("res://scenes/debug/perf_marks.gd")
const KINDS := {
	&"hollow": ["res://scenes/expedition/enemies/husk.tscn", "HOLLOW WOODSMAN", Color(0.28, 0.33, 0.22)],
	&"crawler": ["res://scenes/expedition/enemies/ghoul.tscn", "THORN CRAWLER", Color(0.22, 0.32, 0.2)],
	&"brute": ["res://scenes/expedition/enemies/brute.tscn", "BRAMBLE BRUTE", Color(0.3, 0.28, 0.2)],
}
## Ambushes along the road: trigger distance from the entrance (metres of road) and the foes
## that leap out, each [kind, side (-1 left, 1 right), metres ahead of the trigger].
const AMBUSHES := [
	[34.0, [[&"hollow", -1, 7.0], [&"hollow", 1, 9.0]]],
	[70.0, [[&"crawler", 1, 6.0], [&"crawler", 1, 9.0]]],
	[108.0, [[&"brute", -1, 8.0], [&"hollow", 1, 6.0]]],
	[146.0, [[&"crawler", -1, 6.0], [&"crawler", 1, 7.0], [&"hollow", -1, 10.0]]],
	[184.0, [[&"hollow", 1, 7.0], [&"crawler", -1, 8.0]]],
]
## Foes that keep a post on the road: [kind, metres back from the road's end].
const POSTS := [[&"watchman", 20]]
const POST_KINDS := {&"watchman": ["res://scenes/expedition/enemies/watchman.tscn", "TORCH WATCHMAN"]}
const LANTERN_SPACING := 15.0
const ZONE_FOES := ["res://scenes/expedition/enemies/spearman.tscn", "res://scenes/expedition/enemies/shieldbearer.tscn",
		"res://scenes/expedition/enemies/husk.tscn", "res://scenes/expedition/enemies/ghoul.tscn",
		"res://scenes/expedition/enemies/watchman.tscn", "res://scenes/expedition/enemies/hooker.tscn"]
const REST_DISTANCE := 2.6
const MOON_ENERGY := 1.45

var world: World
var bonfire_lit := false
## Whether the last rest caught a fire for the first time.
var kindled := false
## True once setup has finished building (a streamed forest takes a few seconds).
var built := false
var compositions
## The zones that continue the forest on foot south of the clearing.
var crossing: Crossing
var belfry: Belfry
var barrows: Barrows
var hamlet: Hamlet
## Story flags and per-zone state that outlive the zones (they are freed when far behind):
## "west_done", "boss_done", spent graves...
var progress: Dictionary = {}
## The way into a side zone stays closed until the zone is built: area -> blocking shape.
var _side_gates: Dictionary = {}
## Where the player is: &"forest", &"crossing" or &"belfry".
var zone: StringName = &"forest"
## Where a fallen hero rises: the forest edge, the clearing's bonfire, or the crossing's.
var checkpoint: StringName = &"entrance"
## Breakable props along the road (crates, barrels, the niche grate).
var props: Array = []
## Ambushes and the bonfire only respond while the player is in the forest (a streamed forest
## is built ahead of time while the player is still in the ruins).
var active := true
var _night: AudioStreamPlayer
var player: CharacterBody3D
var _streamed: bool
var _bonfire: Node3D
var _prompt: Label3D
var apathy: FireDouble
## "Сменить оружие" at whichever lit fire the hero stands by.
var fire_weapon: FireWeapon
## Per ambush: triggered, and the foes it spawned.
var _ambush_state: Array = []
var _enemies: Node3D
var _navigation: NavigationRegion3D


## The run read back from the save (scenes/game/run.gd), before setup: the zones' progress,
## the clearing's fire and the place to rise.
func restore(saved: Dictionary) -> void:
	progress = (saved.get("progress", {}) as Dictionary).duplicate(true)
	bonfire_lit = bool(saved.get("clearing_lit", false))
	match StringName(saved.get("bonfire", &"")):
		&"crossing":
			checkpoint = &"crossing"
		&"clearing":
			checkpoint = &"bonfire"


## Streamed, the forest builds a little each frame (await setup); standalone, all at once.
func setup(hero: CharacterBody3D, streamed: bool) -> void:
	player = hero
	_streamed = streamed
	if world == null:
		await _build(get_tree() if streamed else null)
	# The zones have just spawned their own foes; only the forest's ambushes are new.
	await reset_foes(streamed, false)
	Marks.mark(self, &"forest:night_loop")
	_night = AudioStreamPlayer.new()
	_night.name = "NightAmbience"
	var loop := load("res://assets/audio/ambience/forest_night.ogg") as AudioStream
	if loop is AudioStreamOggVorbis:
		(loop as AudioStreamOggVorbis).loop = true
	_night.stream = loop
	_night.bus = &"Ambience"
	_night.volume_db = -3.0
	add_child(_night)
	set_active(active)
	built = true
	if not streamed:
		_make_sky()
	var accents := [to_global(Vector3(world.road_x(-30.0) - 9.0, 3.0, -30.0)), to_global(Vector3(world.road_x(-120.0) + 10.0, 3.5, -120.0))]
	if streamed:
		await get_tree().process_frame
	Marks.mark(self, &"forest:noir")
	NoirLighting.apply(self, accents)
	if streamed:
		await get_tree().process_frame
	Marks.mark(self, &"forest:fires")
	for light in find_children("*", "DirectionalLight3D", true, false):
		tune_moon(light)
	_tune_fires()


func _build(tree: SceneTree) -> void:
	world = World.new()
	compositions = Compositions.new(world, AMBUSHES)
	world.exclusions = compositions.exclusions()
	var ground := Node3D.new()
	ground.name = "Ground"
	add_child(ground)
	Marks.mark(self, &"forest:world")
	await world.build(ground, tree)
	Marks.mark(self, &"forest:compositions")
	props = await compositions.build(self, tree)
	Marks.mark(self, &"forest:lights")
	_register_obstacles()
	_place_lights()
	if tree != null:
		await tree.process_frame
	Marks.mark(self, &"forest:arrival")
	_place_arrival()
	await _build_zones(tree)
	Marks.mark(self, &"forest:bonfire")
	_bonfire = Props.bonfire()
	add_child(_bonfire)
	_attach_bonfire_fire()
	_bonfire.position = world.point(World.CLEARING.x, World.CLEARING.z)
	apathy = FireDouble.new()
	apathy.name = "Apathy"
	add_child(apathy)
	apathy.setup(get_tree().current_scene, player, _bonfire.global_position,
			to_global(world.point(World.CLEARING.x + APATHY_SEAT.x, World.CLEARING.z + APATHY_SEAT.y)),
			&"apathy", &"apathy", APATHY_LINES, &"apathy_spoken")
	# A few fireflies over the clearing, low and slow.
	var flies := preload("res://scenes/zones/zone_detail.gd").fireflies(_bonfire.position + Vector3(0, 1.2, 0), Vector3(9.0, 0.8, 9.0), 9)
	add_child(flies)
	_prompt = Label3D.new()
	_prompt.name = "RestPrompt"
	_prompt.text = "E / A   Rest at the bonfire"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.modulate = Color(1.0, 0.86, 0.62)
	_prompt.visible = false
	add_child(_prompt)
	ScreenPrompt.adopt(_prompt, 22)
	_prompt.position = _bonfire.position + Vector3(0, 1.7, 0)
	fire_weapon = FireWeapon.new()
	fire_weapon.name = "FireWeapon"
	add_child(fire_weapon)
	fire_weapon.position = _bonfire.position
	fire_weapon.setup(player, 2.15, func() -> bool:
		var fire := _near_fire()
		return active and built and fire != null and _fire_lit(fire) and not _threatened(fire) and not _double_busy(fire))
	fire_weapon.changed.connect(func(_weapon: SoulsWeapon) -> void:
		# A change at a fire counts as a stop there: it becomes the place to rise, and is saved.
		var fire := _near_fire()
		if fire != null:
			checkpoint = &"bonfire" if fire == _bonfire else &"crossing"
		_save())
	if bonfire_lit:
		_ignite_clearing(0.0)
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_navigation = NavigationRegion3D.new()
	_navigation.name = "Navigation"
	add_child(_navigation)
	Marks.mark(self, &"forest:navigation_source")
	await _bake_navigation(tree)


## The crossing starts where the corridor leaves the clearing, level with it; the belfry where
## the crossing's stone steps end.
func _build_zones(_tree: SceneTree) -> void:
	crossing = Crossing.new()
	crossing.name = "FloodedCrossing"
	add_child(crossing)
	crossing.position = world.point(World.CLEARING.x, World.MIN.y)
	crossing.story.connect(func(text: String) -> void: story.emit(text))
	belfry = Belfry.new()
	belfry.name = "BelfryUnderRoots"
	add_child(belfry)
	belfry.position = crossing.position + Crossing.EXIT
	belfry.load_distance = crossing.load_distance + Vector2(10.0, 10.0)
	belfry.story.connect(func(text: String) -> void: story.emit(text))
	belfry.boss_fight.connect(func(_on: bool) -> void: _play_score())
	# West: the barrow downs past the edge of the map, facing west (their -Z is the forest's -X).
	barrows = Barrows.new()
	barrows.name = "BarrowDowns"
	add_child(barrows)
	barrows.position = world.point(World.MIN.x + 1.0, World.WEST_Z)
	barrows.rotation.y = PI * 0.5
	barrows.story.connect(func(text: String) -> void: story.emit(text))
	_side_gate(barrows, World.MIN.x + 3.0, World.WEST_Z)
	# East: the Ashen Hamlet, facing east (their -Z is the forest's +X).
	hamlet = Hamlet.new()
	hamlet.name = "AshenHamlet"
	add_child(hamlet)
	hamlet.position = world.point(World.MAX.x - 1.0, World.EAST_Z)
	hamlet.rotation.y = -PI * 0.5
	hamlet.story.connect(func(text: String) -> void: story.emit(text))
	hamlet.boss_fight.connect(func(_on: bool) -> void: _play_score())
	_side_gate(hamlet, World.MAX.x - 3.0, World.EAST_Z)
	for area in zone_areas():
		area.progress = progress
		area.foe_spawned.connect(func(foe: CharacterBody3D) -> void: foe_spawned.emit(foe))
		area.enemy_defeated.connect(func(foe: CharacterBody3D) -> void: enemy_defeated.emit(foe))


## A wall across a side way at the edge of the map, standing until that zone is built: the
## player waits on the forest's side of a slow load instead of stepping into nothing.
func _side_gate(area: Node3D, x: float, z: float) -> void:
	var body := StaticBody3D.new()
	body.name = "SideGate_%s" % area.zone_id
	add_child(body)
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 6.0, World.SIDE_HALF * 2.0 + 2.0)
	holder.shape = shape
	body.add_child(holder)
	body.position = world.point(x, z) + Vector3(0, 3.0, 0)
	_side_gates[area] = holder


func zone_areas() -> Array:
	return [crossing, belfry, barrows, hamlet].filter(func(area: Node3D) -> bool: return area != null)


## The zones are built when the player comes near and freed when they are far behind (with a
## gap between the two distances, so walking to and fro does not rebuild them). A zone the
## player is in, or the belfry while it is the place to rise, always stays.
func _stream_zones() -> void:
	# One zone builds at a time, the nearest that is wanted first.
	var next: Node3D = null
	var nearest := INF
	if not _zone_building():
		for area: Node3D in zone_areas():
			var away: float = area.global_position.distance_to(player.global_position)
			if not area.prepared and away < area.load_distance.x and away < nearest:
				next = area
				nearest = away
	if next != null:
		_prepare_zone(next)
	for area: Node3D in zone_areas():
		var distance: float = area.global_position.distance_to(player.global_position)
		var name := StringName(area.zone_id)
		var keep: bool = zone == name or (area == crossing and checkpoint == &"crossing")
		if area.prepared and distance > area.load_distance.y and not keep:
			Marks.mark(self, StringName(String(name) + ":unload"))
			area.unload()
		if _side_gates.has(area):
			_side_gates[area].disabled = area.prepared


func _prepare_zone(area: Node3D) -> void:
	var music := get_node_or_null(^"/root/Music")
	if music != null:
		music.preload_area(StringName(area.zone_id))
	await area.prepare(player, true)
	if not is_instance_valid(area) or not area.prepared:
		return
	if _side_gates.has(area):
		_side_gates[area].disabled = true
	# Drawn once, unseen, from its way in, while the player is still far off: its shaders are
	# compiled now (by the bonfire) and not the first time it comes into view.
	if not OS.get_cmdline_user_args().has("--no-warmup"):
		Marks.mark(self, StringName(String(area.zone_id) + ":look_around"))
		await ShaderWarmup.look_around(area, area.to_global(area.entry_local), 1)
		if not is_instance_valid(area) or not area.prepared:
			return
	if _side_gates.has(area):
		_side_gates[area].disabled = true
	# The player may already be inside (or the forest asleep): match its state now.
	if active and zone == StringName(area.zone_id):
		area.activate()
	else:
		area.deactivate()


func _zone_building() -> bool:
	for area: Node3D in zone_areas():
		if area.get("_building"):
			return true
	return false


## Every foe scene the forest and its zones spawn, for loading ahead on worker threads.
static func foe_scenes() -> Array:
	var paths := []
	for kind: StringName in KINDS:
		paths.append(KINDS[kind][0])
	for path: String in ZONE_FOES:
		if not paths.has(path):
			paths.append(path)
	return paths


## The moon of the Thornwood: high, cold and strong, so the canopy throws hard shadows and the
## firelight pools read hot against blue.
static func tune_moon(light: DirectionalLight3D) -> void:
	light.light_color = Color(0.5, 0.64, 1.0)
	light.light_energy = MOON_ENERGY
	light.rotation_degrees = Vector3(-58, 24, 0)
	light.shadow_enabled = true
	light.shadow_opacity = 1.0
	light.directional_shadow_max_distance = 42.0


## Fire against moonlight: firelight here burns hotter and reaches further than the noir
## pass's defaults, so each lantern is a warm island in the blue. Only update Flicker base_energy
## on lights tuned here so unlit fires (bonfire, violet grave fires) never get overwritten.
func _tune_fires() -> void:
	for light in find_children("*", "OmniLight3D", true, false):
		var lamp := light as OmniLight3D
		if lamp.name.begins_with("Lamp"):
			lamp.light_color = Color(1.0, 0.58, 0.22)
			lamp.light_energy = 10.5
			lamp.omni_range = 10.0
			lamp.omni_attenuation = 0.95
			if lamp.has_node("Flicker"):
				lamp.get_node("Flicker").set_base_energy(lamp.light_energy)
		elif lamp.name.begins_with("WatchFire"):
			lamp.light_color = Color(1.0, 0.48, 0.16)
			lamp.light_energy = 9.5
			lamp.omni_range = 9.0
			lamp.omni_attenuation = 0.9
			if lamp.has_node("Flicker"):
				lamp.get_node("Flicker").set_base_energy(lamp.light_energy)


static func environment() -> Environment:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.015, 0.02, 0.06)
	sky_material.sky_horizon_color = Color(0.07, 0.12, 0.24)
	sky_material.sky_curve = 0.2
	sky_material.ground_horizon_color = Color(0.05, 0.08, 0.14)
	sky_material.ground_bottom_color = Color(0.01, 0.015, 0.03)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.20, 0.42)
	env.ambient_light_energy = 0.10
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.09, 0.18)
	env.fog_light_energy = 1.0
	env.fog_density = 0.034
	env.fog_sky_affect = 0.9
	env.fog_aerial_perspective = 0.3
	env.fog_height = 0.6
	env.fog_height_density = 0.18
	return env


func _make_sky() -> void:
	var holder := WorldEnvironment.new()
	holder.name = "WorldEnvironment"
	holder.environment = environment()
	add_child(holder)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	add_child(moon)


# ---------------------------------------------------------------- lights and landmarks

## Authored solids join the navigation's obstacle list (the cart, the great oak, the niche,
## props), so foes path around them; breaking a prop does not rebake.
func _register_obstacles() -> void:
	for body in get_node(^"Compositions").find_children("*", "StaticBody3D", true, false):
		var holder := body.get_child(0) as CollisionShape3D if body.get_child_count() > 0 else null
		if holder == null:
			continue
		var at := (body as Node3D).global_position - global_position
		var size := Vector3.ONE * 0.6
		if holder.shape is BoxShape3D:
			size = (holder.shape as BoxShape3D).size
		elif holder.shape is CylinderShape3D:
			size = Vector3.ONE * (holder.shape as CylinderShape3D).radius * 2.0
		world.trunks.append(Vector4(at.x, world.height(at.x, at.z), at.z, maxf(size.x, size.z) * 0.5))
	for prop in props:
		var at: Vector3 = prop.position
		world.trunks.append(Vector4(at.x, world.height(at.x, at.z), at.z, 0.45))


func _place_lights() -> void:
	var lights := Node3D.new()
	lights.name = "Lights"
	add_child(lights)
	var index := 0
	# The first lantern stands ten metres past the arrival stones and shows where the road goes.
	var travelled := 24.0
	var side := 1.0
	while travelled < world.road.size() - 18.0:
		var at: Vector3 = world.road[int(travelled)]
		var ahead: Vector3 = world.road[mini(int(travelled) + 2, world.road.size() - 1)]
		var along := (ahead - at).normalized()
		var across := along.cross(Vector3.UP).normalized() * side
		var lantern := Props.lantern(index)
		lights.add_child(lantern)
		var foot := at + across * 2.6
		lantern.position = world.point(foot.x, foot.z)
		# The arm reaches over the road.
		lantern.look_at(lantern.position - across.cross(Vector3.UP), Vector3.UP)
		index += 1
		side = -side
		travelled += LANTERN_SPACING
	# Torches mark the bends and frame the forest gate and the clearing.
	var torch_points := []
	for k in [3, 5, 7, 9]:
		var bend: Vector3 = World.ROAD_POINTS[k]
		var outward := 1.0 if bend.x < World.ROAD_POINTS[k - 1].x else -1.0
		torch_points.append(Vector3(world.road_x(bend.z) + outward * 2.9, 0, bend.z))
	for side_x in [-2.6, 2.6]:
		torch_points.append(Vector3(world.road_x(-2.0) + side_x, 0, -2.0))
	for k in 6:
		var angle := TAU * k / 6.0 + 0.5
		torch_points.append(World.CLEARING + Vector3(cos(angle), 0, sin(angle)) * (World.CLEARING_RADIUS - 1.5))
	for i in torch_points.size():
		var torch := Props.torch(i)
		lights.add_child(torch)
		torch.position = world.point(torch_points[i].x, torch_points[i].z)
	_dress_west_way(lights)
	_dress_east_way(lights)


## While the hero carries the soul stone (taken in the downs, not yet set by the hamlet's gate) a
## small one turns at his side.
const SoulStone = preload("res://scenes/zones/soul_stone.gd")
var _carried: Node3D


func _carry_soul_stone() -> void:
	var carrying: bool = progress.get("west_done", false) and not progress.get("gate_set", false)
	if carrying and not is_instance_valid(_carried):
		_carried = SoulStone.ring(0.11)
		_carried.name = "CarriedSoulStone"
		(_carried.get_node("SoulLight") as OmniLight3D).light_energy = 0.5
		(_carried.get_node("SoulLight") as OmniLight3D).omni_range = 2.0
		player.add_child(_carried)
	elif not carrying and is_instance_valid(_carried):
		_carried.queue_free()
		_carried = null
	if is_instance_valid(_carried):
		var t := Time.get_ticks_msec() / 1000.0
		_carried.position = Vector3(cos(t * 1.1) * 0.55, 1.25 + sin(t * 1.7) * 0.06, sin(t * 1.1) * 0.55)
		_carried.rotation.y = t * 1.5


## The way west to the Barrow Downs was dark from the clearing to the fence. Now a light every
## 7.5 m, side to side: warm torches by the clearing, candle lanterns on stone posts midway in a
## colder light, violet fire baskets by the fence like the ones in the downs; across from each,
## the downs' signs: wooden crosses with candles at their feet, broken headstones, rubble.
const WEST_WAY_STEP := 7.5
const GRAVE_KIT := "res://assets/environment/graveyard-kit/%s.glb"
const FireFx = preload("res://scenes/fx/fire_fx.gd")


func _dress_west_way(lights: Node3D) -> void:
	var from := World.CLEARING.x - World.CLEARING_RADIUS - 1.0
	var to := World.MIN.x + 4.0
	var z := World.WEST_Z
	var signs := ["cross-wood", "gravestone-broken", "cross-wood", "debris", "gravestone-cross", "cross-wood"]
	var x := from
	var i := 0
	while x > to:
		var side := 1.0 if i % 2 == 0 else -1.0
		var t := inverse_lerp(from, to, x)
		var off := World.SIDE_HALF + 0.7
		var foot: Vector3 = world.point(x, z + side * off)
		if t < 0.34:
			var torch := Props.torch(100 + i)
			lights.add_child(torch)
			torch.position = foot
		elif t < 0.7:
			var post := _grave_kit("pillar-small", lights, foot, 1.6)
			var lantern := _grave_kit("lantern-candle", lights, foot + Vector3(0, 1.05, 0), 1.6)
			var lamp := OmniLight3D.new()
			lamp.name = "LampWest%d" % i
			lamp.light_color = Color(0.82, 0.66, 1.0)
			lamp.light_energy = 1.1
			lamp.omni_range = 5.0
			lights.add_child(lamp)
			lamp.position = foot + Vector3(0, 1.35, 0)
			if post == null or lantern == null:
				lamp.position = foot + Vector3(0, 0.6, 0)
		else:
			_grave_kit("fire-basket", lights, foot, 1.8)
			var fire := FireFx.new()
			fire.palette = &"violet"
			fire.lit = true
			lights.add_child(fire)
			fire.position = foot + Vector3(0, 0.55, 0)
		# Across the way, a sign of what lies ahead.
		var across: Vector3 = world.point(x - 2.0, z - side * (off + 0.2))
		var kind: String = signs[i % signs.size()]
		var sign := _grave_kit(kind, lights, across - Vector3(0, 0.05, 0), 1.7)
		if sign != null:
			sign.rotation.y = side * 0.4 + float(i) * 0.7
		if kind == "cross-wood":
			_grave_kit("candle-multiple", lights, across + Vector3(0.35 * side, 0, 0.3), 0.8)
		x -= WEST_WAY_STEP
		i += 1


## The way east to the Ashen Hamlet reads as the way to a town: a signpost where it leaves the
## clearing, flanked by two torches; then the hamlet's own iron lanterns on posts, side to side
## every 7.5 m, a warm steady light; by the gate a fence along the verge, a cart left by the
## road, barrels and a red banner.
const TOWN_KIT := "res://assets/environment/fantasy-town-kit/%s.glb"
const RETRO_KIT := "res://assets/environment/retro-fantasy-kit/%s.glb"
const FireLight = preload("res://scenes/fx/fire_light.gd")


func _dress_east_way(lights: Node3D) -> void:
	var from := World.CLEARING.x + World.CLEARING_RADIUS + 1.5
	var to := World.MAX.x - 4.0
	var z := World.EAST_Z
	var off := World.SIDE_HALF + 0.8
	# The signpost on the north verge, its arm pointing east, and a torch either side of the way.
	var post_at: Vector3 = world.point(from + 0.5, z - off)
	_signpost(lights, post_at)
	for side: float in [-1.0, 1.0]:
		var torch := Props.torch(200 + int(side + 1.0))
		lights.add_child(torch)
		torch.position = world.point(from - 0.6, z + side * (off + 0.4))
	# Lanterns on posts down the way.
	var x := from + 6.0
	var i := 0
	while x < to - 1.0:
		var side := 1.0 if i % 2 == 0 else -1.0
		var foot: Vector3 = world.point(x, z + side * off)
		var lantern := _kit(TOWN_KIT % "lantern", lights, foot, 1.7, "EastLantern%d" % i)
		if lantern != null:
			lantern.rotation.y = PI * 0.5 * side
		var lamp := OmniLight3D.new()
		lamp.name = "LampEast%d" % i
		lamp.light_color = Color(1.0, 0.66, 0.36)
		lamp.light_energy = 2.6
		lamp.omni_range = 7.5
		lamp.omni_attenuation = 1.1
		lights.add_child(lamp)
		lamp.position = foot + Vector3(0, 2.6, 0)
		var flicker := FireLight.new()
		flicker.name = "Flicker"
		flicker.profile = &"lantern"
		lamp.add_child(flicker)
		x += WEST_WAY_STEP
		i += 1
	# By the gate: a fence along both verges, a cart, barrels, a banner.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var fence := _kit(TOWN_KIT % "fence", lights, world.point(to - 9.0 + k * 2.0, z + side * (off + 0.6)), 1.6, "EastFence")
			if fence != null:
				fence.rotation.y = 0.0
	var cart := _kit(TOWN_KIT % "cart", lights, world.point(to - 14.0, z + off + 1.2), 1.6, "EastCart")
	if cart != null:
		cart.rotation.y = 0.35
	for k in 3:
		_kit(RETRO_KIT % "detail-barrel", lights, world.point(to - 4.5 + k * 0.7, z - off - 1.0 - 0.4 * (k % 2)), 1.4, "EastBarrel")
	var banner := _kit(TOWN_KIT % "banner-red", lights, world.point(to - 2.0, z - off), 1.8, "EastBanner")
	if banner != null:
		banner.rotation.y = PI * 0.5


## A wooden signpost: a post, and an arm shaped as an arrow pointing east with the town's name.
func _signpost(parent: Node3D, at: Vector3) -> void:
	var root := Node3D.new()
	root.name = "HamletSign"
	parent.add_child(root)
	root.position = at
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.25, 0.15)
	wood.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.2, 0.14, 0.09)
	for spec: Array in [[Vector3(0.14, 2.4, 0.14), Vector3(0, 1.2, 0), dark], [Vector3(2.1, 0.42, 0.07), Vector3(1.1, 1.95, 0), wood],
			[Vector3(0.3, 0.3, 0.07), Vector3(2.15, 1.95, 0), wood]]:
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = spec[0]
		view.mesh = mesh
		view.material_override = spec[2]
		view.position = spec[1]
		root.add_child(view)
		if spec[0].x == 0.3:
			# The arrow's head: the square turned on its corner.
			view.rotation.z = PI * 0.25
	for face: float in [1.0, -1.0]:
		var label := Label3D.new()
		label.name = "SignText"
		label.text = "THE ASHEN HAMLET"
		label.set_meta(&"in_world", true)
		label.font_size = 32
		label.pixel_size = 0.0062
		label.modulate = Color(0.95, 0.86, 0.66)
		label.outline_size = 6
		label.outline_modulate = Color(0.12, 0.07, 0.04)
		label.position = Vector3(1.12, 1.95, 0.045 * face)
		label.rotation.y = 0.0 if face > 0.0 else PI
		root.add_child(label)


func _kit(path: String, parent: Node3D, at: Vector3, scale: float, label: String) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var piece := scene.instantiate() as Node3D
	piece.name = label
	parent.add_child(piece)
	piece.position = at
	piece.scale = Vector3.ONE * scale
	return piece


func _grave_kit(kind: String, parent: Node3D, at: Vector3, scale: float) -> Node3D:
	var scene := load(GRAVE_KIT % kind) as PackedScene
	if scene == null:
		return null
	var piece := scene.instantiate() as Node3D
	piece.name = "West_%s" % kind
	parent.add_child(piece)
	piece.position = at
	piece.scale = Vector3.ONE * scale
	return piece


## The far end of the eclipse: a ring of standing stones the player steps out of, dimly alight.
func _place_arrival() -> void:
	var arrival := Node3D.new()
	arrival.name = "ArrivalStones"
	add_child(arrival)
	var center := world.point(world.road_x(6.0), 6.0)
	arrival.position = center
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var stone := Color(0.2, 0.21, 0.23)
	# Stones stand to either side and a little ahead; straight behind stays open for the camera.
	for angle_deg in [-25.0, -60.0, -120.0, -155.0, 35.0, 145.0]:
		var angle := deg_to_rad(angle_deg)
		var at := Vector3(cos(angle) * 3.6, -0.1, sin(angle) * 3.6)
		Props.frustum(tool, at, 0.42, 0.28, rng.randf_range(1.9, 3.0), 5, stone.darkened(0.4), stone, rng.randf() * TAU)
	var ring := MeshInstance3D.new()
	tool.generate_normals()
	ring.mesh = tool.commit()
	ring.material_override = Props.vertex_material()
	arrival.add_child(ring)
	var glow := OmniLight3D.new()
	glow.name = "EclipseGlow"
	glow.light_color = Color(0.70, 0.36, 1.0)
	glow.light_energy = 6.0
	glow.omni_range = 9.5
	glow.omni_attenuation = 0.9
	arrival.add_child(glow)
	glow.position = Vector3(0, 1.6, 0.0)


## Ground, collision, spawn: the player can be placed here.
func entry_ready() -> bool:
	return built


## Navigation baked: foes can land and hunt. Ambushes wait for it.
func combat_ready() -> bool:
	return built and has_meta(&"navigation_ready")


func set_active(on: bool) -> void:
	active = on
	visible = on
	if not on:
		for area in zone_areas():
			if area.prepared:
				area.deactivate()
	if not on and get_node_or_null(^"/root/Weather") != null:
		get_node(^"/root/Weather").local_rain = 0.0
	if _night != null:
		if on and not _night.playing:
			_night.play()
		elif not on:
			_night.stop()


func entrance_transform() -> Transform3D:
	var at := world.point(world.road_x(6.0), 6.0) + Vector3(0, 0.05, 0)
	return global_transform * Transform3D(Basis.IDENTITY, at)


func bonfire_transform() -> Transform3D:
	var at := world.point(World.CLEARING.x, World.CLEARING.z + 2.4) + Vector3(0, 0.05, 0)
	return global_transform * Transform3D(Basis.IDENTITY, at)


func respawn_transform() -> Transform3D:
	if checkpoint == &"crossing" and crossing != null:
		return crossing.rest_transform()
	return bonfire_transform() if bonfire_lit else entrance_transform()


func zone_title() -> String:
	for area in zone_areas():
		if zone == StringName(area.zone_id):
			return area.title
	return "THE THORNWOOD"


# ---------------------------------------------------------------- navigation

func _bake_navigation(tree: SceneTree) -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.5
	mesh.agent_max_climb = 0.5
	mesh.agent_max_slope = 40.0
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	var data: NavigationMeshSourceGeometryData3D = await world.navigation_source(tree)
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, data, _navigation_baked.bind(mesh))


func _navigation_baked(mesh: NavigationMesh) -> void:
	if not is_inside_tree() or mesh.get_polygon_count() == 0:
		return
	Marks.mark(self, &"forest:navigation_settle")
	# Recast floats the mesh a cell or two above uneven ground; snap it back onto the terrain
	# and drop islands on top of trunks, rocks and bounds.
	var vertices := mesh.vertices
	var lifted := PackedByteArray()
	lifted.resize(vertices.size())
	var slice := Time.get_ticks_usec()
	for i in vertices.size():
		var ground := world.height(vertices[i].x, vertices[i].z)
		lifted[i] = 1 if vertices[i].y - ground > 1.2 else 0
		vertices[i].y = ground
		if i % 500 == 0 and Time.get_ticks_usec() - slice > 3500:
			# Spread over frames: this runs on the main thread.
			await get_tree().process_frame
			slice = Time.get_ticks_usec()
			if not is_inside_tree():
				return
	var settled := NavigationMesh.new()
	settled.cell_size = mesh.cell_size
	settled.cell_height = mesh.cell_height
	settled.agent_radius = mesh.agent_radius
	settled.agent_height = mesh.agent_height
	settled.agent_max_climb = mesh.agent_max_climb
	settled.vertices = vertices
	for p in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(p)
		var keep := true
		for index in polygon:
			if lifted[index] == 1:
				keep = false
				break
		if keep:
			settled.add_polygon(polygon)
	_navigation.navigation_mesh = settled
	set_meta(&"navigation_ready", true)


# ---------------------------------------------------------------- foes and ambushes

func enemies() -> Array[Node]:
	return _enemies.get_children()


func engaged() -> bool:
	if not built:
		return false
	for area in zone_areas():
		if area.active and area.engaged():
			return true
	return enemies().any(func(enemy: Node) -> bool: return enemy.visible and enemy.is_engaged())


## Clears every foe and sets all ambushes again, each foe hidden in the trees. Paced: one foe
## per frame (streaming); zones: also reset the crossing's and the belfry's foes.
func reset_foes(paced: bool = false, zones: bool = true) -> void:
	for area in zone_areas():
		if zones and area.prepared:
			await area.reset_foes(paced)
	for prop in props:
		if is_instance_valid(prop):
			prop.reset()
	for foe in _enemies.get_children():
		foe.queue_free()
		_enemies.remove_child(foe)
	_ambush_state.clear()
	for ambush: Array in AMBUSHES:
		var foes := []
		for spec: Array in ambush[1]:
			Marks.mark(self, StringName("foe:" + String(spec[0])))
			foes.append(_spawn_hidden(ambush[0], spec))
			if paced:
				await get_tree().process_frame
		_ambush_state.append([false, foes])
	for post: Array in POSTS:
		_spawn_post(post[0], post[1])


## A foe that keeps a post on the road (not an ambush): the torch watchman at the road's end,
## before the bonfire's clearing. metres_before: how far back from the road's last point.
func _spawn_post(kind: StringName, metres_before: int) -> CharacterBody3D:
	var foe: CharacterBody3D = load(POST_KINDS[kind][0]).instantiate()
	foe.title = POST_KINDS[kind][1]
	foe.player = player
	foe.leash = 16.0
	foe.notice_distance = 10.0
	var index := clampi(world.road.size() - 1 - metres_before, 0, world.road.size() - 1)
	var at: Vector3 = world.road[index]
	var ahead: Vector3 = world.road[mini(index + 3, world.road.size() - 1)] - at
	foe.position = world.point(at.x + 1.2, at.z)
	# It faces back down the road, toward whoever comes up it.
	foe.get_node("Heading").rotation.y = atan2(ahead.x, ahead.z)
	_enemies.add_child(foe)
	foe.get_node("Combat").defeated.connect(func() -> void: enemy_defeated.emit(foe))
	foe_spawned.emit(foe)
	return foe


func _spawn_hidden(trigger: float, spec: Array) -> CharacterBody3D:
	var kind: Array = KINDS[spec[0]]
	var foe: CharacterBody3D = load(kind[0]).instantiate()
	foe.title = kind[1]
	foe.player = player
	foe.ai_enabled = false
	foe.leash = 30.0
	foe.notice_distance = 11.0
	_enemies.add_child(foe)
	var land_index := clampi(int(trigger + spec[2]), 0, world.road.size() - 1)
	var landing: Vector3 = world.road[land_index]
	var along: Vector3 = (world.road[mini(land_index + 2, world.road.size() - 1)] - landing).normalized()
	var across := along.cross(Vector3.UP).normalized() * float(spec[1])
	var hide := _hiding_spot(landing, across)
	foe.position = hide
	foe.get_node("Heading").rotation.y = atan2(across.x, across.z)
	foe.set_meta(&"landing", landing + across * 0.8)
	var rig := foe.get_node("Heading/Rig")
	if rig.has_method(&"tint"):
		rig.tint(kind[2], 0.45)
	foe.get_node("Combat").defeated.connect(func() -> void: enemy_defeated.emit(foe))
	_hide(foe, true)
	foe_spawned.emit(foe)
	return foe


## A spot six to nine metres into the trees with a clear leap onto the road.
func _hiding_spot(landing: Vector3, across: Vector3) -> Vector3:
	for depth in [7.5, 6.5, 8.5, 5.5, 9.5]:
		for slide in [0.0, 1.5, -1.5, 3.0, -3.0]:
			var along := across.cross(Vector3.UP)
			var flat: Vector3 = landing + across * depth + along * slide
			var spot := world.point(flat.x, flat.z)
			if _clear_leap(spot, landing):
				return spot
	var fallback := landing + across * 6.0
	return world.point(fallback.x, fallback.z)


func _clear_leap(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for trunk in world.trunks:
		var c := Vector2(trunk.x, trunk.z)
		if c.distance_to(a) > 12.0:
			continue
		var t := clampf((c - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
		if (a + (b - a) * t).distance_to(c) < trunk.w + 0.7:
			return false
	return true


func _hide(foe: CharacterBody3D, hidden: bool) -> void:
	foe.visible = not hidden
	foe.process_mode = Node.PROCESS_MODE_DISABLED if hidden else Node.PROCESS_MODE_INHERIT
	foe.get_node("LockPoint").visible = not hidden
	if hidden:
		foe.remove_from_group(&"foes")
	else:
		foe.add_to_group(&"foes")


func _physics_process(_delta: float) -> void:
	if not built or player == null or not active:
		return
	if Engine.get_physics_frames() % 15 == 0:
		_stream_zones()
	_carry_soul_stone()
	_track_zone()
	if zone != &"forest":
		_update_prompt()
		return
	# Drizzle reaches the road in the open stretches; under the crowns it barely does.
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null:
		var here := to_local(player.global_position)
		weather.local_rain = 0.16 if compositions.open_at(World.MAX.y - here.z) else 0.03
	var local := to_local(player.global_position)
	var travelled := float(World.MAX.y - local.z)
	if world.road_distance(local.x, local.z) > 14.0:
		travelled -= 6.0
	for i in AMBUSHES.size():
		if not combat_ready():
			break
		var state: Array = _ambush_state[i]
		# Only near the spot: a player resting further on does not set off every ambush behind.
		if state[0] or travelled < AMBUSHES[i][0] or travelled > AMBUSHES[i][0] + 25.0:
			continue
		state[0] = true
		_spring(state[1])
	_update_prompt()


## The foes of an ambush break from the trees and leap onto the road around the player.
func _spring(foes: Array) -> void:
	var delay := 0.0
	for foe: CharacterBody3D in foes:
		if not is_instance_valid(foe):
			continue
		get_tree().create_timer(delay, false, true).timeout.connect(_leap_out.bind(foe))
		delay += 0.35
	if not foes.is_empty() and is_instance_valid(foes[0]):
		ambushed.emit(foes[0].global_position)


func _leap_out(foe: CharacterBody3D) -> void:
	if not is_instance_valid(foe):
		return
	_hide(foe, false)
	foe.reset_physics_interpolation()
	foe.ai_enabled = true
	var landing: Vector3 = to_global(foe.get_meta(&"landing"))
	foe.leap_in(landing, 0.8)
	# Leaves and dirt thrown up where it breaks cover.
	RetroFX.dust(foe.global_position + Vector3.UP * 0.3, 16, 0.8)


# ---------------------------------------------------------------- bonfire

func _update_prompt() -> void:
	var fire := _near_fire()
	if fire == null:
		_prompt.visible = false
		return
	var lit := _fire_lit(fire)
	_prompt.text = "E / A   Rest at the bonfire" if lit else "E / A   Kindle the bonfire"
	_prompt.global_position = fire.global_position + Vector3(0, 1.7, 0)
	fire_weapon.global_position = fire.global_position
	_prompt.visible = not _threatened(fire) and not _double_busy(fire)


func can_rest() -> bool:
	if not active or not built or player == null:
		return false
	var fire := _near_fire()
	return fire != null and not _threatened(fire) and not _double_busy(fire)


func _fire_lit(fire: Node3D) -> bool:
	return bonfire_lit if fire == _bonfire else crossing.fire_lit()


## The fire the hero stands at: the clearing's, or the crossing's once that is built.
func _near_fire() -> Node3D:
	if player == null:
		return null
	if player.global_position.distance_to(_bonfire.global_position) < REST_DISTANCE + 0.6:
		return _bonfire
	if crossing != null and crossing.prepared and is_instance_valid(crossing.bonfire) \
			and player.global_position.distance_to(crossing.bonfire.global_position) < REST_DISTANCE + 0.6:
		return crossing.bonfire
	return null


## The double by a fire has the button while it can be spoken to or sat by.
func _double_busy(fire: Node3D) -> bool:
	var double: Node = apathy if fire == _bonfire else (crossing.fear if crossing != null else null)
	return double != null and is_instance_valid(double) and double.busy()


## As in Souls games: no rest while a hunting foe is close to the fire.
func _threatened(fire: Node3D = null) -> bool:
	var at: Vector3 = (fire if fire != null else _bonfire).global_position
	for foe in enemies():
		if foe.visible and foe.is_engaged() and foe.global_position.distance_to(at) < 18.0:
			return true
	for area in zone_areas():
		if area.prepared and area.active:
			for foe in area.enemies():
				if foe.visible and foe.is_engaged() and foe.global_position.distance_to(at) < 18.0:
					return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and can_rest():
		rest()
		get_viewport().set_input_as_handled()


func _track_zone() -> void:
	var next: StringName = &"forest"
	for area in zone_areas():
		if area.contains(player.global_position):
			next = StringName(area.zone_id)
			break
	if next == zone:
		return
	zone = next
	var preset: StringName = &"forest"
	for area in zone_areas():
		if not area.prepared:
			continue
		if StringName(area.zone_id) == zone:
			area.activate()
			preset = area.weather_preset
		else:
			area.deactivate()
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null:
		weather.local_rain = 0.0
		weather.set_preset(preset)
	_play_score()
	zone_changed.emit(zone, zone_title())


## Each zone plays its own score; the hamlet's boss fight plays the boss's.
func _play_score() -> void:
	var music := get_node_or_null(^"/root/Music")
	# Only while the Thornwood's music plays (not from the ruins, before the portal).
	if music == null or not (music.area in music.ZONE_SCORES.values() or music.area in [&"grown", &"summit"]):
		return
	var bell: bool = belfry != null and belfry.prepared and belfry.fight
	var fight: bool = (hamlet != null and hamlet.prepared and hamlet.fight) or bell
	# The double at the summit has the most hostile theme of all (the summit's, from score_for).
	music.play_area(music.score_for(zone, fight), 1.2 if fight else 3.0)


## Bonfires kindled so far: the clearing's and the crossing's. The flask holds one draught more
## for each (scenes/player/player.gd).
func fires_kindled() -> int:
	return int(bonfire_lit) + int(crossing != null and crossing.fire_lit())


## Kindles the bonfire on first use; every rest brings the forest's foes back.
func rest() -> void:
	var fire := _near_fire()
	if fire != null and fire != _bonfire:
		checkpoint = &"crossing"
		kindled = not crossing.fire_lit()
		crossing.kindle()
	else:
		checkpoint = &"bonfire"
		kindled = not bonfire_lit
		if not bonfire_lit:
			bonfire_lit = true
			kindle()
	reset_foes()
	rested.emit()
	_save()


## Every stop at a fire writes the run (scenes/game/run.gd): a later "Продолжить" wakes the
## hero by this fire, with the zones as he left them.
func _save() -> void:
	Run.save(&"crossing" if checkpoint == &"crossing" else &"clearing", self)


## Embers, the big flames and the sparks share one ignition: the fire component multiplies
## the light by it and lets the flames out once it has caught.
func kindle() -> void:
	_ignite_clearing(1.2)


func _ignite_clearing(seconds: float) -> void:
	var light := _bonfire.get_node("Fire/BonfireLight") as OmniLight3D
	var fire_light := light.get_node("Flicker")
	if seconds <= 0.0:
		fire_light.set(&"ignition", 1.0)
		light.omni_range = 11.5
		return
	var tween := create_tween()
	tween.tween_property(fire_light, ^"ignition", 1.0, seconds).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(light, ^"omni_range", 11.5, seconds)


## An unlit bonfire smoulders: the same fire at a seventh of its strength.
func _attach_bonfire_fire() -> void:
	var light := _bonfire.get_node("Fire/BonfireLight") as OmniLight3D
	# A hot pool around the fire with crisp contrast against the moonlit clearing.
	light.omni_attenuation = 1.15
	var fire_light := preload("res://scenes/fx/fire_light.gd").new()
	fire_light.name = "Flicker"
	fire_light.profile = &"bonfire"
	light.add_child(fire_light)
	fire_light.set_base_energy(11.5)
	fire_light.ignition = 0.14
