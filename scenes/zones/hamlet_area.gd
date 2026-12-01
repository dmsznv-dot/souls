extends "res://scenes/zones/zone_area.gd"
## The Ashen Hamlet, east of the bonfire. Out of the rainy wood into a tight street: water off
## the eaves, light on wet cobbles, an empty fountain's bowl over the roofs. A gate closes the
## town from its outskirts until the stone in the west is turned; then it opens once and stays
## open.
##
## Two ways to the square, joined in the middle so the player can change their mind:
##   the street: the outskirts gate, the main street, a corner where it widens for a fight,
##               the second street, the courtyard before the square;
##   the houses: through a house off the main street into a back yard, an alley, a tall house
##               with stairs to its roof, across to the next roof, a lookout over the square,
##               and outside stairs down into the courtyard before the square.
## A third, short link runs through the long house between the corner and that courtyard.
##
## Local space: the entry at the forest's edge (y 0, level with the clearing), the town runs
## toward -Z (east in the forest), x across (about +-24 m), the square near z -88.

const Emergence = preload("res://scenes/zones/emergence.gd")
const GrownRig = preload("res://scenes/characters/grown_rig.gd")
const GUARD = preload("res://scenes/duel/guard.tscn")
const FireFx = preload("res://scenes/fx/fire_fx.gd")

const HALF_WIDTH := 24.0
const DEPTH := 106.0
const STOREY := 2.8
const ROOF_Y := STOREY * 2.0
const FOUNTAIN := Vector3(2.0, 0.0, -88.0)
const FOUNTAIN_RADIUS := 3.0
## The town wall stands 2 m in front of the first houses, closing the yard.
const GATE_Z := -12.0
const GATE_HALF := 2.5
## Open ground: [x0, z0 (south edge), x1, z1 (north edge)] in local metres.
const STREETS := {
	&"yard": Rect2(-10, -14, 20, 14),
	&"street_a": Rect2(-3, -36, 6, 22),
	&"corner": Rect2(-3, -46, 16, 10),
	&"street_b": Rect2(7, -66, 6, 20),
	&"back_yard": Rect2(13, -34, 8, 18),
	&"alley": Rect2(13, -46, 3, 12),
	&"forecourt": Rect2(-6, -74, 28, 8),
	&"square": Rect2(-14, -102, 28, 28),
}
## Houses: name -> [Rect2 footprint (x, z south edge, width, depth), storeys, enterable, doors,
## roof]. A door is [face (n/s/w/e), offset from the face's west/south end, open]. North is +Z.
const HOUSES := {
	&"h1": [Rect2(-13, -24, 10, 10), 2, false, [[&"e", 5.0, false]], &"gable"],
	&"h2": [Rect2(-13, -36, 10, 12), 2, false, [[&"e", 6.0, false]], &"gable"],
	&"h3": [Rect2(3, -34, 10, 18), 1, true, [[&"w", 10.0, true], [&"e", 8.0, true]], &"gable"],
	&"h4": [Rect2(-3, -66, 10, 20), 1, true, [[&"n", 5.0, true], [&"s", 5.0, true]], &"gable"],
	&"h5": [Rect2(16, -46, 8, 12), 2, true, [[&"w", 6.0, true]], &"flat"],
	&"h6": [Rect2(13, -66, 8, 20), 2, false, [[&"w", 10.0, false]], &"flat"],
	&"h7": [Rect2(-24, -102, 10, 28), 2, false, [[&"e", 14.0, false]], &"gable"],
	&"h8": [Rect2(14, -102, 10, 28), 2, false, [[&"w", 10.0, false]], &"gable"],
	&"h9": [Rect2(-13, -46, 10, 10), 2, false, [[&"e", 5.0, false]], &"gable"],
	&"h10": [Rect2(-16, -74, 10, 8), 1, false, [[&"e", 4.0, false]], &"gable"],
}
const DOOR_WIDTH := 1.5
const DOOR_HEIGHT := 2.5
const WALL := 0.3
## Outside stairs from the roof of h6 down into the forecourt, along its south side.
const STAIR_TOP := Vector3(20.5, ROOF_Y, -67.0)
const STAIR_BOTTOM := Vector3(11.0, 0.0, -67.0)
## Low walls round the walkable roofs: [centre, size]. h5 and h6 share an edge at z -46
## between x 16 and 21: the way across; elsewhere these keep the player up there.
const PARAPETS := [
	[Vector3(23.85, ROOF_Y + 0.6, -40.0), Vector3(0.3, 0.8, 12.0)],
	[Vector3(20.0, ROOF_Y + 0.6, -34.15), Vector3(8.0, 0.8, 0.3)],
	[Vector3(16.15, ROOF_Y + 0.6, -40.0), Vector3(0.3, 0.8, 12.0)],
	[Vector3(13.15, ROOF_Y + 0.6, -56.0), Vector3(0.3, 0.8, 20.0)],
	[Vector3(20.85, ROOF_Y + 0.6, -56.0), Vector3(0.3, 0.8, 20.0)],
	# The south edge of h6: a lookout over the square; the stairs leave from its east end.
	[Vector3(16.0, ROOF_Y + 0.6, -65.85), Vector3(6.0, 0.8, 0.3)],
]

## Kenney's Retro Fantasy, Castle and Furniture kits (CC0): the town is built of their walls,
## roofs, stairs and furniture, darkened from their daylight colours to soot and rain.
const KIT := "res://assets/environment/retro-fantasy-kit/%s.glb"
const BANNER := "res://assets/environment/castle-kit/flag-banner-long.glb"
const STONE_TINT := Color(0.56, 0.54, 0.52)
const PLASTER_TINT := Color(0.62, 0.58, 0.53)
const WOOD_TINT := Color(0.5, 0.45, 0.4)
const FURNITURE_TINT := Color(0.42, 0.35, 0.3)
## Furniture: [model, the footprint's centre from its origin (x, z), size, scale]; kit units,
## the front toward +Z.
const FK := "res://assets/environment/furniture-kit/%s.glb"
const PIECES := {
	&"bed": [FK % "bedSingle", Vector2(0.665, -0.565), Vector3(0.57, 0.38, 1.13), 2.1],
	&"bunk": [FK % "bedBunk", Vector2(0.285, -0.55), Vector3(0.57, 0.85, 1.1), 2.1],
	&"bench": [FK % "bench", Vector2(0.2, -0.1), Vector3(0.4, 0.47, 0.2), 2.1],
	&"shelf": [FK % "bookcaseOpen", Vector2(0.2, -0.125), Vector3(0.4, 0.88, 0.25), 2.1],
	&"low_shelf": [FK % "bookcaseOpenLow", Vector2(0.2, -0.125), Vector3(0.4, 0.4, 0.25), 2.1],
	&"cupboard": [FK % "bookcaseClosed", Vector2(0.2, -0.125), Vector3(0.4, 0.85, 0.25), 2.1],
	&"hutch": [FK % "bookcaseClosedWide", Vector2(0.4, -0.125), Vector3(0.8, 0.79, 0.25), 2.1],
	&"chair": [FK % "chair", Vector2(0.1, -0.1), Vector3(0.2, 0.47, 0.2), 2.1],
	&"table": [FK % "table", Vector2(0.42, -0.225), Vector3(0.84, 0.33, 0.45), 2.1],
	&"cloth_table": [FK % "tableCloth", Vector2(0.42, -0.225), Vector3(0.84, 0.33, 0.45), 2.1],
	&"cross_table": [FK % "tableCrossCloth", Vector2(0.425, -0.225), Vector3(0.85, 0.35, 0.45), 2.1],
	&"chest": [FK % "sideTableDrawers", Vector2(0.255, -0.105), Vector3(0.53, 0.38, 0.22), 2.1],
	&"rack": [FK % "coatRackStanding", Vector2(-0.005, -0.005), Vector3(0.27, 0.77, 0.27), 2.1],
	&"rug": [FK % "rugRectangle", Vector2(0.785, -0.46), Vector3(1.57, 0.01, 0.92), 2.1],
	&"round_rug": [FK % "rugRound", Vector2(0.46, -0.46), Vector3(0.92, 0.01, 0.92), 2.1],
	&"bar": [FK % "kitchenBar", Vector2(0.215, -0.105), Vector3(0.43, 0.42, 0.21), 2.4],
	&"bar_end": [FK % "kitchenBarEnd", Vector2(0.05, -0.105), Vector3(0.1, 0.42, 0.21), 2.4],
	&"stool": [FK % "stoolBar", Vector2(0.135, -0.115), Vector3(0.27, 0.44, 0.23), 1.9],
	&"barrels": ["res://assets/environment/retro-fantasy-kit/barrels.glb", Vector2(0.0, 0.0), Vector3(0.59, 0.49, 0.3), 2.0],
	&"barrel": ["res://assets/environment/retro-fantasy-kit/detail-barrel.glb", Vector2(0.0, 0.0), Vector3(0.25, 0.3, 0.25), 2.6],
	&"crate": ["res://assets/environment/retro-fantasy-kit/detail-crate.glb", Vector2(0.0, 0.0), Vector3(0.3, 0.3, 0.3), 2.4],
	&"rope_crate": ["res://assets/environment/retro-fantasy-kit/detail-crate-ropes.glb", Vector2(0.0, 0.0), Vector3(0.3, 0.3, 0.3), 2.4],
}
## Inside the three houses the player walks through: [piece, x, z, yaw, floor height]. The ways
## between their doors stay clear. Laid out after what is known of such rooms: a hearth on a
## wall, trestle tables with benches, chests that are also seats; in the barracks a sleeping
## row opposite the fire, arms on racks; in the tavern barrels behind a counter.
const FURNISHING := {
	# The barracks: bunks along the north wall, a locker at each foot, the hearth on the south
	# wall with the soldiers' table beside it, racks of spears and an armour stand.
	&"h3": [
		[&"bunk", 4.0, -17.31, PI], [&"bunk", 5.5, -17.31, PI], [&"bunk", 7.0, -17.31, PI], [&"bunk", 8.5, -17.31, PI],
		[&"crate", 4.0, -19.1, 0.1], [&"rope_crate", 5.5, -19.1, -0.1], [&"crate", 7.0, -19.1, 0.05], [&"crate", 8.5, -19.1, 0.2],
		[&"barrels", 12.2, -20.0, -PI * 0.5], [&"table", 5.0, -31.0, PI * 0.5], [&"bench", 3.9, -31.0, PI * 0.5],
		[&"bench", 6.1, -31.0, -PI * 0.5], [&"chest", 11.6, -33.6, 0.0], [&"low_shelf", 12.58, -30.0, -PI * 0.5],
	],
	# The tavern: the hearth on the west wall between two tables, the counter down the east side
	# with stools, barrels and shelves behind it, a table by the north door.
	&"h4": [
		[&"table", -1.5, -60.5, PI * 0.5], [&"cloth_table", -1.5, -51.5, PI * 0.5], [&"bench", -2.45, -60.5, PI * 0.5],
		[&"bench", -2.45, -51.5, PI * 0.5], [&"chair", -0.55, -60.9, -PI * 0.5], [&"chair", -0.55, -60.0, -PI * 0.5],
		[&"chair", -0.55, -51.1, -PI * 0.5], [&"rug", 2.0, -56.0, PI * 0.5],
		[&"bar_end", 4.6, -62.3, -PI * 0.5], [&"bar", 4.6, -61.6, -PI * 0.5], [&"bar", 4.6, -60.57, -PI * 0.5],
		[&"bar", 4.6, -59.54, -PI * 0.5], [&"bar", 4.6, -58.51, -PI * 0.5], [&"bar_end", 4.6, -57.8, -PI * 0.5],
		[&"stool", 3.75, -61.5, PI * 0.5], [&"stool", 3.75, -60.0, PI * 0.5], [&"stool", 3.75, -58.6, PI * 0.5],
		[&"barrels", 6.4, -61.8, -PI * 0.5], [&"barrels", 6.4, -60.4, -PI * 0.5], [&"barrel", 5.6, -59.2, 0.0],
		[&"hutch", 6.58, -58.2, -PI * 0.5], [&"low_shelf", 6.58, -56.8, -PI * 0.5],
		[&"cross_table", 5.5, -49.5, 0.0], [&"chair", 4.8, -48.6, PI], [&"chair", 6.2, -50.4, 0.0],
		[&"barrels", 5.8, -64.9, 0.0], [&"barrel", 6.4, -63.6, 0.0], [&"crate", 4.8, -64.9, 0.3], [&"rope_crate", 4.8, -64.9, 0.0, 0.72],
	],
	# A home: the hearth on the south wall, a hutch for the bowls, the table, the chest; the beds
	# up in the loft.
	&"h5": [
		[&"round_rug", 18.5, -40.5, 0.0], [&"table", 19.0, -36.5, 0.0], [&"chair", 18.4, -37.5, 0.0], [&"chair", 19.6, -35.5, PI],
		[&"chest", 21.2, -45.55, 0.0], [&"hutch", 16.43, -44.0, PI * 0.5], [&"cupboard", 21.0, -34.42, PI],
		[&"bench", 16.5, -36.5, PI * 0.5],
		[&"bed", 17.45, -36.0, PI * 0.5, STOREY], [&"bed", 17.45, -38.6, PI * 0.5, STOREY], [&"chest", 20.4, -34.6, PI, STOREY],
		[&"rack", 21.2, -37.0, 0.0, STOREY],
	],
}
## Hearths: house -> [centre of its back against the wall (x, z), facing (yaw), cauldron].
const HEARTHS := {
	&"h3": [Vector2(8.0, -33.85), 0.0, false],
	&"h4": [Vector2(-2.85, -56.0), PI * 0.5, false],
	&"h5": [Vector2(19.0, -45.85), 0.0, true],
}
## Weapon racks and armour stands in the barracks: [x, z, yaw, kind].
const ARMS := [[11.2, -31.0, -PI * 0.5, &"spears"], [11.2, -29.4, -PI * 0.5, &"armour"], [12.3, -23.0, -PI * 0.5, &"spears"]]
## The streets: [model, x, z, yaw, scale, collider (kit units, zero: none)].
const TK := "res://assets/environment/fantasy-town-kit/%s.glb"
const STREET_PROPS := [
	[TK % "cart", -6.5, -4.0, 0.5, 2.2, Vector3(0.89, 0.54, 1.34)],
	[TK % "wheel", -8.5, -2.5, 1.3, 2.2, Vector3.ZERO],
	[PIECES_PATH_BARRELS, 9.2, -1.8, 0.0, 2.0, Vector3(0.59, 0.49, 0.3)],
	[PIECES_PATH_CRATE, 8.2, -1.5, 0.3, 2.4, Vector3(0.3, 0.3, 0.3)],
	[PIECES_PATH_CRATE, 8.3, -1.6, 0.0, 2.0, Vector3.ZERO, 0.72],
	[PIECES_PATH_BARRELS, -2.3, -19.5, PI * 0.5, 2.0, Vector3(0.59, 0.49, 0.3)],
	[PIECES_PATH_CRATE, 2.4, -33.0, 0.4, 2.4, Vector3(0.3, 0.3, 0.3)],
	[TK % "cart-high", 10.5, -38.0, 1.2, 2.2, Vector3(0.89, 0.86, 1.39)],
	[PIECES_PATH_BARREL, 12.4, -42.0, 0.0, 2.6, Vector3(0.25, 0.3, 0.25)],
	[TK % "stall-red", 1.0, -72.4, 0.0, 2.4, Vector3(1.0, 1.24, 1.0)],
	[TK % "stall-green", 6.5, -72.4, 0.0, 2.4, Vector3(1.0, 1.24, 1.0)],
	[TK % "stall-stool", 3.6, -70.6, 0.0, 2.4, Vector3.ZERO],
	[PIECES_PATH_BARRELS, -5.0, -67.0, 0.0, 2.0, Vector3(0.59, 0.49, 0.3)],
	[TK % "lantern", -2.6, -26.0, 0.0, 1.7, Vector3(0.22, 1.56, 0.22)],
	[TK % "lantern", 12.6, -52.0, 0.0, 1.7, Vector3(0.22, 1.56, 0.22)],
	[TK % "lantern", -12.6, -77.0, 0.0, 1.7, Vector3(0.22, 1.56, 0.22)],
	[TK % "lantern", 12.6, -77.0, 0.0, 1.7, Vector3(0.22, 1.56, 0.22)],
]
const PIECES_PATH_BARRELS := "res://assets/environment/retro-fantasy-kit/barrels.glb"
const PIECES_PATH_BARREL := "res://assets/environment/retro-fantasy-kit/detail-barrel.glb"
const PIECES_PATH_CRATE := "res://assets/environment/retro-fantasy-kit/detail-crate.glb"
## Fires in the streets: the yard's watch fire, the square's braziers. [at, size].
const STREET_FIRES := [[Vector3(18.0, 1.3, -24.0), 1.3], [Vector3(-10.0, 1.25, -80.0), 1.6], [Vector3(12.0, 1.25, -98.0), 1.6]]
## Shut houses the fire has gutted: the gable segments of their roofs that have fallen in.
const RUINED := {&"h2": [1], &"h9": [0, 1], &"h10": [0]}
## The lantern hanging in each of them.
const INNER_LAMPS := {&"h3": Vector3(8.0, 2.1, -24.5), &"h4": Vector3(2.0, 2.1, -56.0), &"h5": Vector3(19.0, 2.2, -43.0)}
## The tall house's loft runs from here to its north wall, at the first storey's height.
const GALLERY_Z := -40.0
signal story(text: String)
## The square's fight began (true) or ended (false: won, left, or the hero fell).
signal boss_fight(on: bool)

## Where the Grown-Together lies in its pile, by the fountain; the square it fights in.
const BOSS_POST := Vector3(-4.0, 0.0, -83.0)
const ARENA := Rect2(-14, -102, 28, 28)
## Seconds outside the square before the fight is called off.
const LEAVE_TIME := 7.0

var emergence: Emergence
var _gate_body: CollisionShape3D
var _gate_leaves: Array[Node3D] = []
var _doors: Dictionary = {}
var boss: CharacterBody3D
var fight := false
var _outside := 0.0
var _waking := 0.0


func _init() -> void:
	zone_id = "hamlet"
	weather_preset = &"hamlet"
	title = "THE ASHEN HAMLET"
	# Down past the cliff's edge too, so a fall is still in the town (and is death there).
	bounds = AABB(Vector3(-HALF_WIDTH - 1.0, -30.0, -DEPTH - 2.0), Vector3(HALF_WIDTH * 2.0 + 2.0, 50.0, DEPTH + 4.0))
	entry_local = Vector3(0, 0, -2.0)
	respawn_local = Vector3(0, 0, -2.0)
	load_distance = Vector2(70.0, 110.0)
	# The town's dead that do not hide: in the yard, the streets, the houses, on a roof.
	var ash := Color(0.33, 0.3, 0.27)
	foes_spec = [
		[&"husk", Vector3(-6.0, 0.0, -8.0), PI * 0.3, ash],
		[&"husk", Vector3(5.5, 0.0, -9.5), -PI * 0.6, ash],
		[&"husk", Vector3(1.5, 0.0, -31.0), PI, ash],
		[&"husk", Vector3(8.0, 0.0, -26.5), PI * 0.5, ash],
		[&"husk", Vector3(2.5, 0.0, -61.0), 0.0, ash],
		[&"ghoul", Vector3(1.5, 0.0, -51.5), PI, Color(0.22, 0.2, 0.2)],
		[&"spearman", Vector3(10.0, 0.0, -59.0), 0.0, ash],
		[&"spearman", Vector3(17.0, ROOF_Y + 0.2, -60.0), PI, ash],
		[&"shieldbearer", Vector3(-3.0, 0.0, -70.5), PI * 0.5, ash],
		# One torch just inside the gate, another round the corner deeper in town.
		[&"watchman", Vector3(1.0, 0.0, GATE_Z - 4.0), PI, ash],
		[&"watchman", Vector3(-6.0, 0.0, -45.0), 0.0, ash],
	]


# ---------------------------------------------------------------- layout (collision, lights)

## Below this the hero (or a foe) has gone over the cliff.
const CLIFF_FALL := -3.0

## The cliff the town stands on: rock faces dropping away under its sides and far end (seen,
## not walked on), a broken lip of stones along the edge, the drop dark below.
func _cliff() -> void:
	var rock := material("hamlet_cliff", Color(0.2, 0.2, 0.21), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5309
	# Along both sides, in stretches of uneven depth; along the far end the same.
	for side: float in [-1.0, 1.0]:
		var z := 0.0
		while z > -DEPTH:
			var length := rng.randf_range(5.0, 9.0)
			var drop := rng.randf_range(18.0, 34.0)
			var out := rng.randf_range(0.2, 1.4)
			box(Vector3(side * (HALF_WIDTH + 0.6 - out * 0.5), -0.35 - drop * 0.5, z - length * 0.5),
					Vector3(1.2 + out, drop, length + 0.4), rock, rng.randf_range(-0.06, 0.06), false)
			z -= length
	var x := -HALF_WIDTH
	while x < HALF_WIDTH:
		var length := rng.randf_range(5.0, 9.0)
		var drop := rng.randf_range(18.0, 34.0)
		box(Vector3(x + length * 0.5, -0.35 - drop * 0.5, -DEPTH - 0.6), Vector3(length + 0.4, drop, 1.4), rock, rng.randf_range(-0.06, 0.06), false)
		x += length
	# Mist far down in the drop, pale against the dark rock: the eye reads the depth.
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color = Color(0.42, 0.46, 0.55, 0.42)
	mist.cull_mode = BaseMaterial3D.CULL_DISABLED
	for spec: Array in [[Vector3(-HALF_WIDTH - 30.0, -9.0, -DEPTH * 0.5), Vector2(60.0, DEPTH + 60.0)],
			[Vector3(HALF_WIDTH + 30.0, -9.0, -DEPTH * 0.5), Vector2(60.0, DEPTH + 60.0)],
			[Vector3(0.0, -9.0, -DEPTH - 30.0), Vector2(HALF_WIDTH * 2.0, 60.0)]]:
		var sheet := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = spec[1]
		sheet.mesh = plane
		sheet.material_override = mist
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_content.add_child(sheet)
		sheet.position = spec[0]
	# Loose stones on the lip, pale enough to mark the edge.
	rock = material("hamlet_lip", Color(0.36, 0.35, 0.36), 0.9)
	for k in 110:
		var along := rng.randf()
		var at: Vector3
		match k % 3:
			0:
				at = Vector3(-HALF_WIDTH + 0.4, 0.06, -DEPTH * along)
			1:
				at = Vector3(HALF_WIDTH - 0.4, 0.06, -DEPTH * along)
			_:
				at = Vector3(-HALF_WIDTH + HALF_WIDTH * 2.0 * along, 0.06, -DEPTH + 0.4)
		var size := Vector3(rng.randf_range(0.3, 0.8), rng.randf_range(0.15, 0.4), rng.randf_range(0.3, 0.8))
		box(at + Vector3(0, size.y * 0.5 - 0.06, 0), size, rock, rng.randf() * TAU, false)


## Over the edge: whoever falls below the town's floor is lost.
func _watch_cliff() -> void:
	var bodies: Array = enemies()
	if is_instance_valid(player):
		bodies.append(player)
	for body: Node in bodies:
		var combat := body.get_node_or_null(^"Combat")
		if combat == null or combat.health <= 0.0:
			continue
		if to_local((body as Node3D).global_position).y < CLIFF_FALL:
			combat.fall_to_death()

func _layout() -> void:
	# One floor under the whole town, level with the side way.
	box(Vector3(0, -0.5, -DEPTH * 0.5), Vector3(HALF_WIDTH * 2.0, 1.0, DEPTH + 2.0), null)
	# No walls round the town: it stands on a cliff. Its sides and far end break off into the
	# drop (a fall is death, _physics_process), the rock face going down into the mist.
	_cliff()
	# The outskirts yard is closed at its sides; the forest's thicket continues to it.
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * 10.5, 2.0, -7.0), Vector3(1.0, 6.0, 14.0), null)
		box(Vector3(side * 17.0, 2.0, -0.5), Vector3(13.0, 6.0, 1.0), null)
	await pace()
	# The gate wall, and the gate itself (solid until the west's stone is turned).
	for side: float in [-1.0, 1.0]:
		var inner := side * GATE_HALF
		var outer := side * 10.5
		box(Vector3((inner + outer) * 0.5, 1.6, GATE_Z), Vector3(absf(outer - inner), 3.2, 0.5), null)
		# The gate's towers.
		box(Vector3(side * (GATE_HALF + 0.8), 2.2, GATE_Z), Vector3(1.6, 4.4, 1.6), null)
	_gate_body = movable(Vector3(0, 1.6, GATE_Z), Vector3(GATE_HALF * 2.0, 3.2, 0.4))
	await pace()
	for name: StringName in HOUSES:
		_house_collision(name)
		await pace()
	for name: StringName in FURNISHING:
		for item: Array in FURNISHING[name]:
			var piece: Array = PIECES[item[0]]
			var size: Vector3 = piece[2] * float(piece[3])
			if size.y > 0.5:
				var floor_y: float = item[4] if item.size() > 4 else 0.0
				box(Vector3(item[1], floor_y + size.y * 0.5, item[2]), size, null, item[3])
	for house: StringName in HEARTHS:
		var spec: Array = HEARTHS[house]
		var back: Vector2 = spec[0]
		var facing := Vector3(0, 0, 1).rotated(Vector3.UP, spec[1])
		box(Vector3(back.x, 0.7, back.y) + facing * 0.45, Vector3(2.2, 1.4, 0.9), null, spec[1])
	for arm: Array in ARMS:
		box(Vector3(arm[0], 0.9, arm[1]), Vector3(1.3, 1.8, 0.5), null, arm[2])
	for prop: Array in STREET_PROPS:
		var size: Vector3 = prop[5]
		if size != Vector3.ZERO:
			var y0: float = prop[6] if prop.size() > 6 else 0.0
			box(Vector3(prop[1], y0 + size.y * prop[4] * 0.5, prop[2]), size * prop[4], null, prop[3])
	await pace()
	_fountain_collision()
	# The outside stairs from the roof of h6 down into the forecourt.
	stairs(STAIR_BOTTOM, Vector3(1, 0, 0), STAIR_TOP.x - STAIR_BOTTOM.x, ROOF_Y, 2.0, 20, null)
	# Its rail on the forecourt side.
	box(Vector3((STAIR_TOP.x + STAIR_BOTTOM.x) * 0.5, ROOF_Y * 0.5 + 0.6, STAIR_TOP.z - 1.1), Vector3(STAIR_TOP.x - STAIR_BOTTOM.x, 0.4, 0.15), null)
	# The planks from the roof of h5 to the roof of h6 are their shared edge (both flat at
	# ROOF_Y); parapets close the roofs elsewhere.
	_roof_parapets()
	await pace()
	# Light: a lantern under the outskirts' awning, lamps along the streets, braziers in the square.
	lamp(Vector3(7.5, 2.6, -4.0), 8.5, 10.5, Color(1.0, 0.58, 0.24), &"lantern", "Lamp")
	lamp(Vector3(-2.6, 2.8, -26.0), 7.0, 9.5, Color(1.0, 0.56, 0.22), &"lantern", "Lamp")
	lamp(Vector3(12.6, 2.8, -52.0), 7.0, 9.5, Color(1.0, 0.56, 0.22), &"lantern", "Lamp")
	# Inside the open houses: a lantern under the beams.
	for house: StringName in INNER_LAMPS:
		lamp(INNER_LAMPS[house], 4.8, 11.0, Color(1.0, 0.60, 0.28), &"lantern", "Lantern")
	# The square's lantern posts by the courtyard (the braziers and the yard's fire are fires,
	# made with the detail).
	lamp(Vector3(-12.6, 2.6, -77.0), 6.5, 9.0, Color(1.0, 0.56, 0.22), &"lantern", "Lamp")
	lamp(Vector3(12.6, 2.6, -77.0), 6.5, 9.0, Color(1.0, 0.56, 0.22), &"lantern", "Lamp")
	loop_sound("res://assets/audio/ambience/rain.ogg", Vector3(0, 3.0, -30.0), -6.0, 14.0)
	loop_sound("res://assets/audio/ambience/rain.ogg", Vector3(0, 3.0, -88.0), -6.0, 16.0)
	await pace()
	_emergence()
	_apply_progress()


func _detail_nodes() -> void:
	# The gate's two leaves on their hinges.
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "GateLeaf"
		_content.add_child(leaf)
		leaf.position = Vector3(side * GATE_HALF, 0, GATE_Z)
		var d: Detail = Detail.new(700 + int(side))
		# Weathered planks and iron bands that catch the light (they read as one black sheet before).
		var wood := Color(0.46, 0.35, 0.24)
		for k in 5:
			d.block(d.opaque, Vector3(-side * (0.25 + k * 0.5), 1.55, 0), Vector3(0.45, 3.1, 0.12), d._jitter(wood, 0.14))
		for y: float in [0.6, 2.5]:
			d.block(d.opaque, Vector3(-side * GATE_HALF * 0.5, y, 0.08), Vector3(GATE_HALF, 0.16, 0.06), Color(0.36, 0.36, 0.38))
		for k in 4:
			d.block(d.opaque, Vector3(-side * (0.5 + k * 0.55), 1.55, 0.1), Vector3(0.06, 0.06, 0.03), Color(0.5, 0.5, 0.52))
		# The east's mark, answering the west's stone.
		d.block(d.glow, Vector3(-side * GATE_HALF * 0.5, 2.0, 0.1), Vector3(0.1, 0.5, 0.02), Color(0.55, 0.42, 0.95))
		d.attach(leaf, "Leaf")
		_gate_leaves.append(leaf)
	_build_socket()
	# Door leaves for the houses whose doors open from inside (emergence points).
	for key in _doors:
		var spec: Dictionary = _doors[key]
		var leaf := Node3D.new()
		leaf.name = "Door_%s" % key
		_content.add_child(leaf)
		leaf.position = spec.hinge
		leaf.rotation.y = spec.yaw
		var d: Detail = Detail.new(720 + _doors.keys().find(key))
		for k in 3:
			d.block(d.opaque, Vector3(0.25 + k * 0.5, DOOR_HEIGHT * 0.5, 0), Vector3(0.48, DOOR_HEIGHT, 0.08), d._jitter(Color(0.18, 0.13, 0.1), 0.1))
		# Boarded shut from outside: planks nailed across (they go with the door when the dead
		# inside force it).
		for board: Array in [[0.55, 0.5], [1.5, -0.45], [2.1, 0.08]]:
			for side: float in [-1.0, 1.0]:
				d.block(d.opaque, Vector3(DOOR_WIDTH * 0.5, board[0], side * 0.07), Vector3(DOOR_WIDTH + 0.25, 0.16, 0.05),
						d._jitter(Color(0.22, 0.17, 0.12), 0.1), Basis(Vector3(0, 0, 1), board[1]))
		d.attach(leaf, "Leaf")
		spec.leaf = leaf
	ambient(Detail.mist(FOUNTAIN + Vector3(0, 0.6, 0), Vector3(12.0, 0.3, 12.0), 10))
	# Living fires: the braziers, the yard's watch fire, the hearths.
	var fire_count := 0
	for spec: Array in STREET_FIRES:
		_fire(spec[0], spec[1], 8.5, 12.5)
		fire_count += 1
		if fire_count % 4 == 0:
			await pace()
	# The dead town burns: flames out of broken windows, and out of the gutted houses whose
	# roofs have fallen in. Every fire casts light (LightBudget keeps the nearest drawn).
	for at: Vector3 in _burning_windows():
		_fire(at, 1.9, 4.5, 8.5)
		fire_count += 1
		if fire_count % 4 == 0:
			await pace()
	for house: StringName in RUINED:
		var r: Rect2 = HOUSES[house][0]
		_fire(Vector3(r.get_center().x, STOREY * HOUSES[house][1] - 0.4, r.get_center().y), 2.8, 5.5, 12.5)
		fire_count += 1
		if fire_count % 4 == 0:
			await pace()
	for house: StringName in HEARTHS:
		var hearth: Array = HEARTHS[house]
		var back: Vector2 = hearth[0]
		var facing := Vector3(0, 0, 1).rotated(Vector3.UP, hearth[1])
		_fire(Vector3(back.x, 0.22, back.y) + facing * 0.5, 0.95, 5.5, 9.5)
	_apply_progress()


func _fire(at: Vector3, size: float, energy: float, reach: float) -> Node3D:
	var fire := FireFx.new()
	fire.name = "Fire%d" % _content.get_child_count()
	fire.size = size
	fire.light_energy = energy
	fire.light_range = reach
	_content.add_child(fire)
	fire.position = at
	return fire


# ---------------------------------------------------------------- houses

## Wall pieces of a house: around each door a gap (open doors) or a solid door (closed ones,
## where a foe may push its way out).
func _house_walls(name: StringName, every_door: bool = false) -> Array:
	var spec: Array = HOUSES[name]
	var r: Rect2 = spec[0]
	var height: float = STOREY * spec[1]
	var pieces := []
	var faces := {
		&"s": [Vector3(r.position.x, 0, r.position.y), Vector3(1, 0, 0), r.size.x],
		&"n": [Vector3(r.position.x, 0, r.end.y), Vector3(1, 0, 0), r.size.x],
		&"w": [Vector3(r.position.x, 0, r.position.y), Vector3(0, 0, 1), r.size.y],
		&"e": [Vector3(r.end.x, 0, r.position.y), Vector3(0, 0, 1), r.size.y],
	}
	for face: StringName in faces:
		var start: Vector3 = faces[face][0]
		var along: Vector3 = faces[face][1]
		var length: float = faces[face][2]
		var gaps := []
		for door: Array in spec[3]:
			if door[0] == face and (door[2] or every_door):
				gaps.append(Vector2(door[1] - DOOR_WIDTH * 0.5, door[1] + DOOR_WIDTH * 0.5))
		var cursor := 0.0
		gaps.sort()
		for gap: Vector2 in gaps + [Vector2(length, length)]:
			if gap.x > cursor + 0.01:
				pieces.append([start + along * ((cursor + gap.x) * 0.5), along, gap.x - cursor, height, 0.0])
			if gap.y < length:
				# Lintel over the door.
				pieces.append([start + along * ((gap.x + gap.y) * 0.5), along, gap.y - gap.x, height - DOOR_HEIGHT, DOOR_HEIGHT])
			cursor = gap.y
	return pieces


func _house_collision(name: StringName) -> void:
	var spec: Array = HOUSES[name]
	var r: Rect2 = spec[0]
	for piece: Array in _house_walls(name):
		var center: Vector3 = piece[0]
		var along: Vector3 = piece[1]
		var size := Vector3(piece[2], piece[3], WALL) if along.x != 0.0 else Vector3(WALL, piece[3], piece[2])
		box(center + Vector3(0, piece[4] + piece[3] * 0.5, 0), size, null)
	var height: float = STOREY * spec[1]
	if spec[4] == &"flat":
		# A walkable roof: its slab is the floor up there (h5 leaves a hatch over its stairs).
		if name == &"h5":
			box(Vector3(r.get_center().x - 1.0, height + 0.1, r.get_center().y), Vector3(r.size.x - 2.0, 0.2, r.size.y), null)
			# Over the low end of the stairs the roof is whole; the hatch is over the top end.
			box(Vector3(r.end.x - 1.0, height + 0.1, (r.position.y + GALLERY_Z) * 0.5), Vector3(2.0, 0.2, GALLERY_Z - r.position.y), null)
			# A loft over the north half of the room, reached from the stairs half way up.
			box(Vector3((r.position.x + r.end.x - 2.0) * 0.5, STOREY - 0.1, (GALLERY_Z + r.end.y) * 0.5), Vector3(r.size.x - 2.0, 0.2, r.end.y - GALLERY_Z), null)
			box(Vector3((r.position.x + r.end.x - 2.0) * 0.5 - 0.5, STOREY + 0.45, GALLERY_Z + 0.06), Vector3(r.size.x - 3.0, 0.9, 0.1), null)
			stairs(Vector3(r.end.x - 1.0, 0.0, r.position.y + 0.6), Vector3(0, 0, 1), r.size.y - 1.4, height + 0.2, 1.8, 19, null)
		else:
			box(Vector3(r.get_center().x, height + 0.1, r.get_center().y), Vector3(r.size.x, 0.2, r.size.y), null)
	elif not spec[2]:
		# A closed house is solid to the eaves: nothing gets in, the camera does not either.
		box(Vector3(r.get_center().x, height * 0.5, r.get_center().y), r.size.x * Vector3(1, 0, 0) + Vector3(0, height, r.size.y), null)
	else:
		# An enterable house: a ceiling over the room.
		box(Vector3(r.get_center().x, height + 0.1, r.get_center().y), Vector3(r.size.x, 0.2, r.size.y), null)
	# A closed door that a foe may push open: a point just outside it.
	for door: Array in spec[3]:
		if door[2]:
			continue
		var hinge := _door_point(r, door)
		var outward := _door_out(door[0])
		var yaw := atan2(outward.x, outward.z)
		_doors["%s_%s" % [name, door[0]]] = {hinge = hinge[0] + outward * 0.05, yaw = yaw - PI * 0.5, out = outward,
				spawn = hinge[1] + outward * 1.1, voice = hinge[1] - outward * 0.75 + Vector3.UP * 1.2, leaf = null, house = name}


func _door_point(r: Rect2, door: Array) -> Array:
	var face: StringName = door[0]
	var offset: float = door[1]
	var middle: Vector3
	match face:
		&"s": middle = Vector3(r.position.x + offset, 0, r.position.y)
		&"n": middle = Vector3(r.position.x + offset, 0, r.end.y)
		&"w": middle = Vector3(r.position.x, 0, r.position.y + offset)
		_: middle = Vector3(r.end.x, 0, r.position.y + offset)
	var along := Vector3(1, 0, 0) if face in [&"s", &"n"] else Vector3(0, 0, 1)
	return [middle - along * DOOR_WIDTH * 0.5, middle]


func _door_out(face: StringName) -> Vector3:
	match face:
		&"s": return Vector3(0, 0, -1)
		&"n": return Vector3(0, 0, 1)
		&"w": return Vector3(-1, 0, 0)
	return Vector3(1, 0, 0)


func _roof_parapets() -> void:
	for parapet: Array in PARAPETS:
		box(parapet[0], parapet[1], null)


func _fountain_collision() -> void:
	# The dry basin: a ring of low wall about a bowl on a pillar; the player can stand behind
	# it, and nothing big fits between it and the houses but the two wide ways round.
	for k in 12:
		var angle := TAU * k / 12.0
		var at := FOUNTAIN + Vector3(cos(angle), 0, sin(angle)) * FOUNTAIN_RADIUS
		box(at + Vector3(0, 0.42, 0), Vector3(1.7, 0.85, 0.5), null, -angle + PI * 0.5)
	box(FOUNTAIN + Vector3(0, 1.0, 0), Vector3(0.9, 2.0, 0.9), null)


# ---------------------------------------------------------------- detail (worker thread)

func _detail_regions() -> Array:
	var regions := []
	# Soot-stained plaster, dark timber, wet slate and cobbles: the town is ash-grey, its warmth
	# only in the windows and the lamps.
	var timber := Color(0.12, 0.09, 0.07)
	var cobble := Color(0.15, 0.15, 0.16)
	var groups := {
		&"DetailOutskirts": [&"yard", &"street_a", &"h1", &"h2", &"h3", &"back_yard"],
		&"DetailCorner": [&"corner", &"street_b", &"alley", &"h4", &"h5", &"h6", &"h9"],
		&"DetailSquare": [&"forecourt", &"square", &"h7", &"h8", &"h10"],
	}
	var seed := 730
	# The bare ground between and behind the houses.
	var ground: Detail = Detail.new(729)
	ground.block(ground.opaque, Vector3(0, -0.02, -DEPTH * 0.5), Vector3(HALF_WIDTH * 2.0, 0.04, DEPTH + 2.0), Color(0.13, 0.12, 0.11))
	regions.append([ground, "DetailGround"])
	for region: StringName in groups:
		var d: Detail = Detail.new(seed)
		seed += 1
		for key: StringName in groups[region]:
			if STREETS.has(key):
				var r: Rect2 = STREETS[key]
				d.flagstones(Vector3(r.get_center().x, 0.0, r.get_center().y), r.size * 0.5, Vector2(0.9, 0.7), cobble, 0.06)
			else:
				_house_detail(d, key, timber)
		if region == &"DetailSquare":
			_fountain_detail(d)
			_stairs_detail(d, timber)
			# Banners on the long houses either side of the square.
			for z: float in [-96.0, -80.0]:
				d.kit(BANNER, Transform3D(Basis.from_scale(Vector3.ONE * 1.3), Vector3(-14.0 + 0.45, 2.0, z)), Color(0.42, 0.24, 0.24))
			for z: float in [-98.0, -84.0]:
				d.kit(BANNER, Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.3), Vector3(14.0 - 0.45, 2.0, z)), Color(0.42, 0.24, 0.24))
		if region == &"DetailOutskirts":
			_outskirts_detail(d, timber)
			d.frustum(d.opaque, Vector3(18.0, 0, -24.0), 0.18, 0.32, 1.15, 6, Color(0.1, 0.1, 0.11), Color(0.16, 0.15, 0.15))
		for prop: Array in STREET_PROPS:
			var z: float = prop[2]
			var band := &"DetailOutskirts" if z > -36.0 else (&"DetailCorner" if z > -66.0 else &"DetailSquare")
			if band != region:
				continue
			var y0: float = prop[6] if prop.size() > 6 else 0.0
			var tint := FURNITURE_TINT if (prop[0] as String).contains("fantasy-town") else WOOD_TINT
			d.kit(prop[0], Transform3D(Basis(Vector3.UP, prop[3]).scaled(Vector3.ONE * prop[4]), Vector3(prop[1], y0, prop[2])), tint)
		regions.append([d, String(region)])
	return regions


func _house_detail(d: Detail, name: StringName, timber: Color) -> void:
	var spec: Array = HOUSES[name]
	var r: Rect2 = spec[0]
	var storeys: int = spec[1]
	var enterable: bool = spec[2]
	var height: float = STOREY * storeys
	for cell: Dictionary in _cells(name):
		_wall_cell(d, cell, enterable)
	var faces := _faces(r)
	for face: StringName in faces:
		var f: Array = faces[face]
		var start: Vector3 = f[0]
		var along: Vector3 = f[1]
		var out: Vector3 = f[2]
		var length: float = f[3]
		for gap: Vector2 in _gaps(spec, face, length):
			_doorway(d, start, along, out, gap, enterable, timber)
		for storey in storeys:
			var y0 := STOREY * storey
	# A beam along each storey, a little proud of the wall.
			var beam_at := start + along * (length * 0.5) + Vector3(0, y0 + STOREY - 0.31, 0) + out * (WALL * 0.5 + 0.12)
			d.kit(KIT % "overhang", Transform3D(_basis(along * (length + 0.5), Vector3.UP, 1.0), beam_at), WOOD_TINT)
	# Timber posts at the corners and a stone plinth.
	for corner: Vector3 in [Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y),
			Vector3(r.position.x, 0, r.end.y), Vector3(r.end.x, 0, r.end.y)]:
		d.kit(KIT % "column-wood", Transform3D(Basis.from_scale(Vector3(1.5, height, 1.5)), corner), WOOD_TINT)
	# The plinth follows the walls (not the doorways, not the floor inside).
	for piece: Array in _house_walls(name, true):
		if piece[4] > 0.0:
			continue
		var along: Vector3 = piece[1]
		var size := Vector3(piece[2] + 0.4, 0.4, WALL + 0.36) if along.x != 0.0 else Vector3(WALL + 0.36, 0.4, piece[2] + 0.4)
		d.block(d.opaque, piece[0] + Vector3(0, 0.2, 0), size, Color(0.2, 0.19, 0.18))
	if not enterable:
		# Nothing to see inside a shut house: a dark, burnt-out shell behind its walls (what
		# shows through a forced door, or down into a house whose roof has fallen in).
		var floor_top := height - (0.8 if RUINED.has(name) else 0.0)
		d.block(d.opaque, Vector3(r.get_center().x, floor_top * 0.5, r.get_center().y), Vector3(r.size.x - 0.7, floor_top, r.size.y - 0.7), Color(0.025, 0.022, 0.02))
		if RUINED.has(name):
			for k in 7:
				var spot := Vector3(r.position.x + 1.0 + fmod(k * 3.7, r.size.x - 2.0), floor_top, r.position.y + 1.0 + fmod(k * 2.3, r.size.y - 2.0))
				d.blob(d.opaque, spot, 0.6, Vector3(1.4, 0.5, 1.1), Color(0.06, 0.05, 0.045))
			d.block(d.glow, Vector3(r.get_center().x, floor_top + 0.03, r.get_center().y), Vector3(r.size.x * 0.4, 0.02, r.size.y * 0.3), Color(0.7, 0.22, 0.06))
	if spec[4] == &"gable":
		_gable(d, r, height, RUINED.get(name, []))
	else:
		_flat_roof(d, name, r, height)
	if enterable:
		_interior(d, name, r, height)


## The faces of a house: [start corner, along, outward, length]. along x up = outward, so a kit
## pane (its face toward +Z) turns to face out without a mirror.
func _faces(r: Rect2) -> Dictionary:
	return {
		&"s": [Vector3(r.end.x, 0, r.position.y), Vector3(-1, 0, 0), Vector3(0, 0, -1), r.size.x],
		&"n": [Vector3(r.position.x, 0, r.end.y), Vector3(1, 0, 0), Vector3(0, 0, 1), r.size.x],
		&"w": [Vector3(r.position.x, 0, r.position.y), Vector3(0, 0, 1), Vector3(-1, 0, 0), r.size.y],
		&"e": [Vector3(r.end.x, 0, r.end.y), Vector3(0, 0, -1), Vector3(1, 0, 0), r.size.y],
	}


## A right-handed basis: x along (with its length), y up (with its length), z their normal.
static func _basis(along: Vector3, up: Vector3, depth: float) -> Basis:
	return Basis(along, up, along.cross(up).normalized() * depth)


func _gaps(spec: Array, face: StringName, length: float) -> Array:
	var gaps := []
	for door: Array in spec[3]:
		if door[0] == face:
			var u: float = door[1] if face in [&"n", &"w"] else length - float(door[1])
			gaps.append(Vector2(u - DOOR_WIDTH * 0.5, u + DOOR_WIDTH * 0.5))
	gaps.sort()
	return gaps


## Every wall pane of a house, storey by storey, cut round its doors into panes about 2 m wide:
## {base (bottom middle, on the wall line), along, out, width, storey, window}. Pure and
## deterministic: the detail (on a worker thread) draws them, the main thread finds the burning
## windows among them.
func _cells(name: StringName) -> Array:
	var spec: Array = HOUSES[name]
	var r: Rect2 = spec[0]
	var cells := []
	var faces := _faces(r)
	for face: StringName in faces:
		var f: Array = faces[face]
		var start: Vector3 = f[0]
		var along: Vector3 = f[1]
		var out: Vector3 = f[2]
		var length: float = f[3]
		var gaps := _gaps(spec, face, length)
		for storey in int(spec[1]):
			var cursor := 0.0
			var index := 0
			for gap: Vector2 in (gaps if storey == 0 else []) + [Vector2(length, length)]:
				if gap.x > cursor + 0.05:
					var count := maxi(1, roundi((gap.x - cursor) / 2.0))
					var width := (gap.x - cursor) / count
					for k in count:
						var u := cursor + width * (k + 0.5)
						cells.append({base = start + along * u + Vector3(0, STOREY * storey, 0), along = along, out = out,
								width = width, storey = storey, window = _window_kind(name, face, storey, index, width)})
						index += 1
				cursor = gap.y
	return cells


## A cell's window, from a hash of where it is (the same every build). Open houses glow from
## inside; the dead town's shut houses are boarded, their glass broken, a few burning.
func _window_kind(name: StringName, face: StringName, storey: int, index: int, width: float) -> StringName:
	var roll := float(hash([String(name), String(face), storey, index]) % 1000) / 1000.0
	var chance := 0.45 if storey == 0 else 0.65
	if width <= 1.2 or roll >= chance:
		return &""
	var kind := float(hash([String(name), String(face), storey, index, 7]) % 1000) / 1000.0
	if HOUSES[name][2]:
		return &"lit" if kind < 0.35 else &"inner"
	if storey > 0 and kind < 0.16:
		return &"fire"
	if kind < 0.55:
		return &"boarded"
	if kind < 0.85:
		return &"broken"
	return &"dark"


func _wall_cell(d: Detail, cell: Dictionary, inside: bool) -> void:
	var lower: bool = cell.storey == 0
	var window: StringName = cell.window
	var along: Vector3 = cell.along
	var out: Vector3 = cell.out
	var width: float = cell.width
	var base: Vector3 = cell.base
	var kind := ("wall-pane-wood" if lower else "wall-pane-painted-wood") + ("-window" if window != &"" else "")
	var tint := STONE_TINT if lower else PLASTER_TINT
	d.kit(KIT % kind, Transform3D(_basis(along * width, Vector3.UP * STOREY, 1.0), base + out * (WALL * 0.5 + 0.01)), tint)
	if inside:
		d.kit(KIT % kind, Transform3D(_basis(-along * width, Vector3.UP * STOREY, 1.0), base - out * (WALL * 0.5 + 0.01)), tint)
	if window == &"":
		return
	var glass := base + Vector3(0, STOREY * 0.505, 0) + out * (WALL * 0.5 + 0.07)
	var face := _basis(along, Vector3.UP, 1.0)
	var pane := Vector3(width * 0.27, STOREY * 0.25, 0.02)
	var frame := Color(0.12, 0.09, 0.07)
	match window:
		&"lit", &"inner":
			d.block(d.glow, glass, pane, Color(0.85, 0.55, 0.25) * (1.0 if window == &"lit" else 0.6), face)
			# The window throws its warmth out onto the street.
			d.light_point(glass + out * 0.6, Color(1.0, 0.62, 0.3), 0.9 if window == &"lit" else 0.5, 4.5)
			# The window's cross in front of the light.
			d.block(d.opaque, glass + out * 0.02, Vector3(0.06, pane.y, 0.03), frame, face)
			d.block(d.opaque, glass + out * 0.02, Vector3(pane.x, 0.06, 0.03), frame, face)
		&"boarded":
			# Nailed shut: three planks across, one askew.
			d.block(d.opaque, glass + out * 0.01, pane + Vector3(0, 0, 0.01), Color(0.02, 0.02, 0.025), face)
			for tilt: float in [-0.35, 0.05, 0.3]:
				d.block(d.opaque, glass + out * 0.05 + Vector3(0, tilt * 0.25, 0), Vector3(width * 0.44, 0.13, 0.05), d._jitter(Color(0.17, 0.13, 0.1), 0.1),
						face * Basis(Vector3(0, 0, 1), tilt))
		&"broken", &"fire":
			# The glass gone: a black hole, shards left in the frame, soot above.
			d.block(d.opaque, glass + out * 0.01, pane + Vector3(0, 0, 0.01), Color(0.01, 0.01, 0.012), face)
			var half := Vector2(pane.x, pane.y) * 0.5
			for corner: Vector2 in [Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
				var c := glass + out * 0.035 + along * corner.x * half.x + Vector3(0, corner.y * half.y, 0)
				d.triangle(d.opaque, c, c - along * corner.x * half.x * 0.55, c - Vector3(0, corner.y * half.y * 0.7, 0), Color(0.42, 0.46, 0.5))
			var soot := 0.9 if window == &"fire" else 0.45
			d.block(d.opaque, glass + Vector3(0, pane.y * 0.5 + soot * 0.5, 0) + out * 0.015, Vector3(pane.x * 1.3, soot, 0.01), Color(0.035, 0.03, 0.03), face)
			if window == &"fire":
				d.block(d.glow, glass + out * 0.02 + Vector3(0, -pane.y * 0.25, 0), Vector3(pane.x * 0.9, pane.y * 0.5, 0.01), Color(1.0, 0.45, 0.12), face)


## The windows that burn: the main thread puts a living fire in each, a few with their light.
func _burning_windows() -> Array:
	var spots := []
	for name: StringName in HOUSES:
		for cell: Dictionary in _cells(name):
			if cell.window == &"fire":
				var at: Vector3 = cell.base + Vector3(0, STOREY * 0.505 - 0.25, 0) + (cell.out as Vector3) * (WALL * 0.5 + 0.12)
				spots.append(at)
	return spots


## A doorway: the wall over it, timber jambs and a lintel.
func _doorway(d: Detail, start: Vector3, along: Vector3, out: Vector3, gap: Vector2, inside: bool, timber: Color) -> void:
	var middle := start + along * ((gap.x + gap.y) * 0.5)
	var over := Transform3D(_basis(along * (gap.y - gap.x), Vector3.UP * (STOREY - DOOR_HEIGHT), 1.0), middle + Vector3(0, DOOR_HEIGHT, 0) + out * (WALL * 0.5 + 0.01))
	d.kit(KIT % "wall-pane", over, STONE_TINT)
	if inside:
		d.kit(KIT % "wall-pane", Transform3D(_basis(-along * (gap.y - gap.x), Vector3.UP * (STOREY - DOOR_HEIGHT), 1.0),
				middle + Vector3(0, DOOR_HEIGHT, 0) - out * (WALL * 0.5 + 0.01)), STONE_TINT)
	for u: float in [gap.x, gap.y]:
		d.kit(KIT % "column-wood", Transform3D(Basis.from_scale(Vector3(0.8, DOOR_HEIGHT, 1.25)).rotated(Vector3.UP, atan2(out.x, out.z)),
				start + along * u), WOOD_TINT)
	d.block(d.opaque, middle + Vector3(0, DOOR_HEIGHT + 0.1, 0) + out * 0.05, Vector3(gap.y - gap.x + 0.5, 0.22, WALL + 0.16) if along.x != 0.0 else Vector3(WALL + 0.16, 0.22, gap.y - gap.x + 0.5), timber)


## A gable of the kit's slate roof: one piece across the house (eaves 0.5 m past the walls),
## repeated along the ridge so the slates keep their proportions.
func _gable(d: Detail, r: Rect2, height: float, fallen: Array = []) -> void:
	var ridge_along_z := r.size.y >= r.size.x
	var span := (r.size.x if ridge_along_z else r.size.y) + 1.0
	var run := (r.size.y if ridge_along_z else r.size.x) + 0.3
	var rise := span * 0.4
	var count := maxi(1, roundi(run / (span * 0.55)))
	var segment := run / count
	var ridge := Vector3(0, 0, 1) if ridge_along_z else Vector3(1, 0, 0)
	var across := Vector3(1, 0, 0) if ridge_along_z else Vector3(0, 0, -1)
	var center := Vector3(r.get_center().x, height - 0.05, r.get_center().y)
	for k in count:
		var at := center + ridge * (-run * 0.5 + segment * (k + 0.5))
		if k in fallen:
			# Fallen in: charred rafters left standing against the sky, one snapped.
			for j in 3:
				var along := at + ridge * segment * (-0.35 + 0.35 * j)
				for side: float in [-1.0, 1.0]:
					var foot := along + across * side * span * 0.5
					var top := along + Vector3.UP * rise * (0.55 if (j + int(side > 0)) % 3 == 0 else 1.0) + across * side * (0.0 if (j + int(side > 0)) % 3 else span * 0.22)
					d.rod(d.opaque, foot, top, 0.09, 0.07, Color(0.05, 0.04, 0.035))
			d.rod(d.opaque, at - ridge * segment * 0.5 + Vector3.UP * rise, at + ridge * segment * 0.2 + Vector3.UP * rise * 0.7, 0.1, 0.1, Color(0.05, 0.04, 0.035))
			continue
		d.kit(KIT % "roof", Transform3D(Basis(across * span, Vector3.UP * rise, ridge * segment), at), STONE_TINT)


## A walkable roof: a plank deck, low stone walls where the parapets stand.
func _flat_roof(d: Detail, name: StringName, r: Rect2, height: float) -> void:
	var nx := maxi(1, roundi(r.size.x / 2.0))
	var nz := maxi(1, roundi(r.size.y / 2.0))
	var tile := Vector2(r.size.x / nx, r.size.y / nz)
	for i in nx:
		for j in nz:
			var x := r.position.x + tile.x * (i + 0.5)
			var z := r.position.y + tile.y * (j + 0.5)
			if name == &"h5" and x > r.end.x - 2.0 and z > GALLERY_Z:
				continue
			var at := Vector3(x, height + 0.07, z)
			d.kit(KIT % "wood-floor", Transform3D(Basis.from_scale(Vector3(tile.x, 1.0, tile.y)), at), WOOD_TINT)
	for parapet: Array in PARAPETS:
		var center: Vector3 = parapet[0]
		var size: Vector3 = parapet[1]
		if not r.grow(0.5).has_point(Vector2(center.x, center.z)):
			continue
		var long_x := size.x > size.z
		var length := size.x if long_x else size.z
		var axis := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
		var count := maxi(1, roundi(length / 1.6))
		for k in count:
			var at := center + axis * (-length * 0.5 + length / count * (k + 0.5)) - Vector3(0, size.y * 0.5, 0)
			d.kit(KIT % "wall-low", Transform3D(_basis(axis * (length / count), Vector3.UP * (size.y / 0.5), minf(size.x, size.z)), at), STONE_TINT)


## A hearth against a wall: a stone fireback and jambs, a timber mantel, the chimney breast up
## to the ceiling, logs and embers on the hearthstone; a cauldron hung over it in a home.
func _hearth(d: Detail, spec: Array) -> void:
	var back: Vector2 = spec[0]
	var yaw: float = spec[1]
	var turn := Basis(Vector3.UP, yaw)
	var origin := Vector3(back.x, 0, back.y)
	for part: Array in [[Vector3(0, 0, 0.2), Vector3(2.2, 1.6, 0.4)], [Vector3(-0.9, 0, 0.6), Vector3(0.4, 1.25, 0.6)],
			[Vector3(0.9, 0, 0.6), Vector3(0.4, 1.25, 0.6)], [Vector3(0, 1.6, 0.25), Vector3(1.6, STOREY - 1.6, 0.5)]]:
		d.kit(KIT % "wall", Transform3D(turn * Basis.from_scale(part[1]), origin + turn * (part[0] as Vector3)), STONE_TINT)
	d.kit(KIT % "column-wood", Transform3D(turn * _basis(Vector3(-1.0, 0, 0), Vector3(2.4, 0, 0), 1.0), origin + turn * Vector3(1.2, 1.32, 0.75)), WOOD_TINT)
	d.block(d.opaque, origin + turn * Vector3(0, 0.03, 0.65), Vector3(1.8, 0.06, 1.0), Color(0.16, 0.15, 0.15), turn)
	for k in 3:
		d.block(d.opaque, origin + turn * Vector3(-0.25 + k * 0.25, 0.12, 0.55), Vector3(0.12, 0.12, 0.6), Color(0.12, 0.08, 0.06), turn * Basis(Vector3.UP, (k - 1) * 0.5))
	d.block(d.glow, origin + turn * Vector3(0, 0.07, 0.55), Vector3(0.7, 0.04, 0.45), Color(1.0, 0.36, 0.1), turn)
	if spec[2]:
		var pot := origin + turn * Vector3(0, 0.5, 0.55)
		d.frustum(d.opaque, pot, 0.22, 0.3, 0.4, 8, Color(0.08, 0.08, 0.09), Color(0.14, 0.14, 0.15))
		d.rod(d.opaque, pot + Vector3(0, 0.4, 0), origin + turn * Vector3(0, 1.25, 0.55), 0.015, 0.015, Color(0.1, 0.1, 0.1))


## Arms in the barracks: a rack of spears, or a stand with a mail coat and a helm.
func _arms(d: Detail, at: Vector3, yaw: float, kind: StringName) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var wood := Color(0.2, 0.14, 0.1)
	var iron := Color(0.3, 0.31, 0.33)
	if kind == &"spears":
		for x: float in [-0.6, 0.6]:
			d.block(d.opaque, at + turn * Vector3(x, 0.8, 0), Vector3(0.08, 1.6, 0.08), wood, turn)
		d.block(d.opaque, at + turn * Vector3(0, 1.3, 0), Vector3(1.3, 0.08, 0.12), wood, turn)
		d.block(d.opaque, at + turn * Vector3(0, 0.25, 0), Vector3(1.3, 0.08, 0.3), wood, turn)
		for k in 5:
			var foot := at + turn * Vector3(-0.48 + k * 0.24, 0.25, 0.06)
			var tip := at + turn * Vector3(-0.48 + k * 0.24 + 0.03, 2.25, -0.05)
			d.rod(d.opaque, foot, tip, 0.02, 0.02, wood.lightened(0.1))
			d.frustum(d.opaque, tip, 0.035, 0.0, 0.22, 4, iron, iron.lightened(0.2))
		d.block(d.opaque, at + turn * Vector3(0.9, 0.45, 0.1), Vector3(0.6, 0.6, 0.06), Color(0.26, 0.12, 0.1), turn * Basis(Vector3.RIGHT, -0.3))
	else:
		d.block(d.opaque, at + Vector3(0, 0.85, 0), Vector3(0.08, 1.7, 0.08), wood)
		d.block(d.opaque, at + Vector3(0, 0.04, 0), Vector3(0.5, 0.08, 0.5), wood)
		d.block(d.opaque, at + turn * Vector3(0, 1.3, 0), Vector3(0.62, 0.7, 0.32), iron, turn)
		d.block(d.opaque, at + turn * Vector3(0, 1.62, 0), Vector3(0.75, 0.1, 0.3), iron.darkened(0.2), turn)
		d.frustum(d.opaque, at + Vector3(0, 1.72, 0), 0.16, 0.12, 0.26, 6, iron.darkened(0.1), iron.lightened(0.1))


## The tall house's loft: a plank floor on beams, a rail along its edge, and the hatch in the
## roof over the top of the stairs, its lid thrown back.
func _loft(d: Detail, r: Rect2) -> void:
	var span := Rect2(r.position.x, GALLERY_Z, r.size.x - 2.0, r.end.y - GALLERY_Z)
	var nx := 3
	var nz := 3
	for i in nx:
		for j in nz:
			var at := Vector3(span.position.x + span.size.x / nx * (i + 0.5), STOREY - 0.13, span.position.y + span.size.y / nz * (j + 0.5))
			d.kit(KIT % "wood-floor", Transform3D(Basis.from_scale(Vector3(span.size.x / nx, 1.0, span.size.y / nz)), at), WOOD_TINT)
	for x: float in [span.position.x + 1.5, span.position.x + 3.5, span.end.x - 0.5]:
		d.kit(KIT % "column-wood", Transform3D(Basis.from_scale(Vector3(0.8, STOREY - 0.13, 0.8)), Vector3(x, 0, GALLERY_Z + 0.2)), WOOD_TINT)
	d.kit(KIT % "column-wood", Transform3D(_basis(Vector3(0, 0, 1.0), Vector3(span.size.x, 0, 0), 1.2), Vector3(span.position.x, STOREY - 0.3, GALLERY_Z + 0.2)), WOOD_TINT)
	d.kit(KIT % "fence-wood", Transform3D(_basis(Vector3(span.size.x - 1.0, 0, 0), Vector3(0, 3.0, 0), 1.0), Vector3(span.position.x + (span.size.x - 1.0) * 0.5, STOREY, GALLERY_Z + 0.06)), WOOD_TINT)
	# The hatch: a frame of planks round the opening, the lid open against the parapet.
	var top := STOREY * 2.0 + 0.2
	var hole := Rect2(r.end.x - 2.0, GALLERY_Z, 2.0, r.end.y - GALLERY_Z)
	for edge: Array in [[Vector3(hole.get_center().x, top, hole.position.y), Vector3(2.2, 0.16, 0.2)], [Vector3(hole.position.x, top, hole.get_center().y), Vector3(0.2, 0.16, hole.size.y)]]:
		d.block(d.opaque, edge[0], edge[1], Color(0.16, 0.12, 0.09))
	d.block(d.opaque, Vector3(hole.position.x - 0.55, top + 0.6, hole.get_center().y), Vector3(0.08, 1.2, 1.6), Color(0.18, 0.13, 0.1), Basis(Vector3(0, 0, 1), 0.35))


## Inside a house the player walks through: a plank floor, beams under the roof, furniture.
func _interior(d: Detail, name: StringName, r: Rect2, height: float) -> void:
	var nx := maxi(1, roundi(r.size.x / 2.0))
	var nz := maxi(1, roundi(r.size.y / 2.0))
	for i in nx:
		for j in nz:
			var at := Vector3(r.position.x + r.size.x / nx * (i + 0.5), 0.0, r.position.y + r.size.y / nz * (j + 0.5))
			d.kit(KIT % "wood-floor", Transform3D(Basis.from_scale(Vector3(r.size.x / nx, 0.3, r.size.y / nz)), at), WOOD_TINT)
	if HOUSES[name][4] == &"gable":
		# A plank ceiling under the roof.
		for i in nx:
			for j in nz:
				var at := Vector3(r.position.x + r.size.x / nx * (i + 0.5), height - 0.3, r.position.y + r.size.y / nz * (j + 0.5))
				d.kit(KIT % "wood-floor", Transform3D(Basis.from_scale(Vector3(r.size.x / nx, 0.3, r.size.y / nz)), at), WOOD_TINT)
	# The lantern on its chain.
	var lantern: Vector3 = INNER_LAMPS[name]
	d.rod(d.opaque, lantern + Vector3(0, 0.2, 0), Vector3(lantern.x, height - (0.3 if HOUSES[name][4] == &"gable" else 0.0), lantern.z), 0.02, 0.02, Color(0.1, 0.1, 0.1))
	if name == &"h5":
		_loft(d, r)
	if HEARTHS.has(name):
		_hearth(d, HEARTHS[name])
	if name == &"h3":
		for arm: Array in ARMS:
			_arms(d, Vector3(arm[0], 0, arm[1]), arm[2], arm[3])
	d.block(d.opaque, lantern + Vector3(0, 0.2, 0), Vector3(0.3, 0.06, 0.3), Color(0.1, 0.09, 0.08))
	d.block(d.glow, lantern, Vector3(0.2, 0.32, 0.2), Color(1.0, 0.68, 0.32))
	d.light_point(lantern - Vector3(0, 0.3, 0), Color(1.0, 0.64, 0.3), 1.4, 6.0)
	var beams := int(r.size.y / 2.5)
	for k in beams:
		var z := r.position.y + r.size.y * (k + 0.5) / beams
		d.kit(KIT % "column-wood", Transform3D(_basis(Vector3(0, 0, -1.0), Vector3(r.size.x, 0, 0), 1.0), Vector3(r.position.x, height - 0.45, z)), WOOD_TINT)
	for item: Array in FURNISHING.get(name, []):
		var piece: Array = PIECES[item[0]]
		var scale: float = piece[3]
		var offset: Vector2 = piece[1]
		var turn := Basis(Vector3.UP, item[3]).scaled(Vector3.ONE * scale)
		var floor_y: float = item[4] if item.size() > 4 else 0.0
		var at := Vector3(item[1], floor_y, item[2]) - turn * Vector3(offset.x, 0, offset.y)
		var tint := FURNITURE_TINT if (piece[0] as String).contains("furniture-kit") else WOOD_TINT
		d.kit(piece[0], Transform3D(turn, at), tint)
		if item[0] in [&"table", &"cloth_table"]:
			d.candles(Vector3(item[1], floor_y + (piece[2] as Vector3).y * scale, item[2]), 3)


func _fountain_detail(d: Detail) -> void:
	var stone := Color(0.3, 0.3, 0.31)
	for k in 24:
		var angle := TAU * k / 24.0
		var at := FOUNTAIN + Vector3(cos(angle), 0, sin(angle)) * FOUNTAIN_RADIUS
		d.block(d.opaque, at + Vector3(0, 0.42, 0), Vector3(0.85, 0.85, 0.5), d._jitter(stone, 0.06), Basis(Vector3.UP, -angle + PI * 0.5))
	d.frustum(d.opaque, FOUNTAIN, 0.45, 0.35, 2.0, 8, stone.darkened(0.1), stone)
	d.frustum(d.opaque, FOUNTAIN + Vector3(0, 2.0, 0), 0.4, 1.4, 0.5, 10, stone, stone.lightened(0.05))
	d.flagstones(FOUNTAIN + Vector3(0, -0.01, 0), Vector2(FOUNTAIN_RADIUS - 0.4, FOUNTAIN_RADIUS - 0.4), Vector2(0.6, 0.6), Color(0.12, 0.12, 0.13), 0.2)
	for brazier: Vector3 in [Vector3(-10.0, 0, -80.0), Vector3(12.0, 0, -98.0)]:
		d.frustum(d.opaque, brazier, 0.2, 0.35, 1.2, 6, Color(0.1, 0.1, 0.11), Color(0.16, 0.15, 0.15))
		d.block(d.opaque, brazier + Vector3(0, 1.2, 0), Vector3(0.6, 0.12, 0.6), Color(0.08, 0.07, 0.07))


func _stairs_detail(d: Detail, timber: Color) -> void:
	# The kit's wooden flight, four lengths down from the roof of h6 to the forecourt.
	var run := (STAIR_TOP.x - STAIR_BOTTOM.x) / 4.0
	for i in 4:
		var at := Vector3(STAIR_BOTTOM.x + run * (i + 0.5), ROOF_Y * i / 4.0, STAIR_BOTTOM.z)
		d.kit(KIT % "stairs-wood", Transform3D(Basis(Vector3(0, 0, -4.0), Vector3(0, ROOF_Y / 4.0, 0), Vector3(run, 0, 0)), at), WOOD_TINT)
	# And inside h5, along its east wall up to the hatch in its roof.
	var inner := (12.0 - 1.4) / 4.0
	for i in 4:
		var at := Vector3(23.0, (STOREY * 2.0 + 0.2) * i / 4.0, -45.4 + inner * (i + 0.5))
		d.kit(KIT % "stairs-wood", Transform3D(Basis(Vector3(3.6, 0, 0), Vector3(0, (STOREY * 2.0 + 0.2) / 4.0, 0), Vector3(0, 0, inner)), at), WOOD_TINT)
	for k in 5:
		var at := STAIR_BOTTOM.lerp(STAIR_TOP, k / 4.0)
		var y := ROOF_Y * k / 4.0
		d.kit(KIT % "column-wood", Transform3D(Basis.from_scale(Vector3(0.6, y + 1.0, 0.6)), Vector3(at.x, 0, at.z - 1.1)), WOOD_TINT)
	d.rod(d.opaque, STAIR_BOTTOM + Vector3(0, 1.0, -1.1), STAIR_TOP + Vector3(0, 1.0, -1.1), 0.05, 0.05, timber)
	# The landing at the top, against the roof's edge, on two posts.
	d.kit(KIT % "wood-floor", Transform3D(Basis.from_scale(Vector3(1.6, 1.0, 2.0)), Vector3(STAIR_TOP.x + 0.3, ROOF_Y + 0.07, STAIR_TOP.z)), WOOD_TINT)
	for z: float in [STAIR_TOP.z - 0.9, STAIR_TOP.z + 0.9]:
		d.kit(KIT % "column-wood", Transform3D(Basis.from_scale(Vector3(0.8, ROOF_Y + 0.07, 0.8)), Vector3(STAIR_TOP.x + 0.9, 0, z)), WOOD_TINT)


func _outskirts_detail(d: Detail, timber: Color) -> void:
	# The awning over the outskirts' lantern, and the gate wall's stones.
	d.block(d.opaque, Vector3(7.5, 3.0, -4.0), Vector3(4.5, 0.12, 3.5), Color(0.18, 0.15, 0.12), Basis(Vector3.RIGHT, 0.18))
	for post: Vector3 in [Vector3(5.6, 0, -2.6), Vector3(9.4, 0, -2.6)]:
		d.block(d.opaque, post + Vector3(0, 1.45, 0), Vector3(0.18, 2.9, 0.18), timber)
	# The town wall: stone with battlements both sides, from the gate's towers to the yard's
	# walls, which run back to the forest; two stubby towers flank the gate.
	for side: float in [-1.0, 1.0]:
		var inner := side * (GATE_HALF + 1.6)
		var outer := side * 10.5
		_town_wall(d, Vector3(inner, 0, GATE_Z), Vector3(outer, 0, GATE_Z))
		_town_wall(d, Vector3(outer, 0, GATE_Z - 0.25), Vector3(outer, 0, -0.5))
		var tower := Vector3(side * (GATE_HALF + 0.8), 0, GATE_Z)
		d.kit(KIT % "tower-base", Transform3D(Basis.from_scale(Vector3(1.5, 1.4, 1.5)), tower), STONE_TINT)
		for k in 2:
			d.kit(KIT % "tower", Transform3D(Basis.from_scale(Vector3(1.45, 1.4, 1.45)), tower + Vector3(0, 1.4 * (k + 1), 0)), STONE_TINT)
		d.kit(KIT % "tower-edge", Transform3D(Basis.from_scale(Vector3(1.5, 1.2, 1.5)), tower + Vector3(0, 4.2, 0)), STONE_TINT)
		# The town's banners on the towers, toward the forest.
		d.kit(BANNER, Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * 1.3), tower + Vector3(0, 0.9, 0.82)), Color(0.42, 0.24, 0.24))
	# The arch over the gate.
	d.kit(KIT % "overhang", Transform3D(Basis.from_scale(Vector3(GATE_HALF * 2.0 + 0.6, 1.6, 2.0)), Vector3(0, 3.6, GATE_Z)), WOOD_TINT)


## A stretch of the town wall from a to b (on the ground): stone 3.2 m high, 0.5 m thick, with
## battlements along both edges of its top.
func _town_wall(d: Detail, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var along := (b - a).normalized()
	var count := maxi(1, roundi(length / 1.6))
	var width := length / count
	for k in count:
		var at := a + along * width * (k + 0.5)
		for row in 2:
			d.kit(KIT % "wall", Transform3D(_basis(along * width, Vector3.UP * 1.6, 0.5), at + Vector3(0, 1.6 * row, 0)), STONE_TINT)
		for side: float in [-1.0, 1.0]:
			var normal := along.cross(Vector3.UP) * side
			d.kit(KIT % "battlement", Transform3D(_basis(along * width * side, Vector3.UP * 1.5, 1.0), at + Vector3(0, 3.2, 0) + normal * 0.35), STONE_TINT)


# ---------------------------------------------------------------- foes from doors and corners

func _emergence() -> void:
	emergence = Emergence.new()
	emergence.name = "Emergence"
	_content.add_child(emergence)
	if not progress.has("doors_hamlet"):
		progress["doors_hamlet"] = {}
	emergence.setup(self, progress["doors_hamlet"], 5101)
	emergence.cap = 8
	emergence.add_group(&"street_a", Vector3(0, 1.0, -26.0), 10.0, Vector2i(2, 3))
	emergence.add_group(&"corner", Vector3(5, 1.0, -41.0), 9.0, Vector2i(2, 3))
	emergence.add_group(&"back_yard", Vector3(17, 1.0, -25.0), 9.0, Vector2i(1, 2))
	emergence.add_group(&"forecourt", Vector3(6, 1.0, -70.0), 10.0, Vector2i(2, 3))
	var tint := Color(0.33, 0.3, 0.27)
	emergence.add_group(&"street_b", Vector3(10, 1.0, -56.0), 9.0, Vector2i(1, 2))
	# Doors by house; the square's houses stay shut (the square is the boss's).
	var door_groups := {&"h1": &"street_a", &"h2": &"street_a", &"h9": &"corner", &"h6": &"street_b", &"h10": &"forecourt"}
	for key in _doors:
		var spec: Dictionary = _doors[key]
		if not door_groups.has(spec.house):
			continue
		var kind: StringName = &"husk" if spec.house != &"h2" else &"shieldbearer"
		emergence.add_point("door_%s" % key, door_groups[spec.house], spec.spawn,
				atan2(spec.out.x, spec.out.z) + PI, &"door", kind, tint, spec.voice)
	# Corners: a spearman steps out from behind the corner by the long house, a crawler from
	# the alley's end, a husk from the back yard's shed.
	emergence.add_point("corner_long_house", &"corner", Vector3(-1.5, 0, -45.0), PI * 0.5, &"corner", &"spearman", tint)
	emergence.add_point("corner_alley", &"corner", Vector3(14.5, 0, -45.0), -PI * 0.5, &"corner", &"ghoul", tint)
	emergence.add_point("corner_shed", &"back_yard", Vector3(20.0, 0, -32.5), PI, &"corner", &"husk", tint)
	emergence.add_point("corner_forecourt", &"forecourt", Vector3(-4.5, 0, -72.5), PI * 0.5, &"corner", &"spearman", tint)


func _physics_process(delta: float) -> void:
	if not prepared:
		return
	_apply_progress()
	if is_instance_valid(_socket_prompt):
		_socket_prompt.visible = active and can_set_stone()
	_watch_fight(delta)
	if active:
		_watch_cliff()
	if emergence == null:
		return
	# The warning comes through the shut door. It swings open as the foe steps out.
	for point: Dictionary in emergence.points:
		if point.kind != &"door":
			continue
		var key: String = String(point.id).trim_prefix("door_")
		if not _doors.has(key):
			continue
		var leaf = _doors[key].leaf
		if not is_instance_valid(leaf):
			continue
		var open: bool = point.state in [Emergence.State.EMERGING, Emergence.State.ACTIVE, Emergence.State.SPENT]
		var target: float = _doors[key].yaw + (1.6 if open else 0.0)
		leaf.rotation.y = lerp_angle(leaf.rotation.y, target, 0.12)


## The gate: shut until the soul stone is set in its socket, then it swings open, slowly (about
## four seconds), and stays open.
func _apply_progress() -> void:
	var open: bool = progress.get("gate_set", false)
	if is_instance_valid(_gate_body):
		_gate_body.disabled = open
	var step := 1.0 - exp(-0.9 * get_physics_process_delta_time())
	for i in _gate_leaves.size():
		var leaf := _gate_leaves[i]
		if is_instance_valid(leaf):
			var side := -1.0 if i == 0 else 1.0
			var target := side * -1.7 if open else 0.0
			leaf.rotation.y = lerp_angle(leaf.rotation.y, target, step) if prepared and _opening else target
	if is_instance_valid(_socket_stone):
		_socket_stone.visible = open


# ---------------------------------------------------------------- the socket

## Outside the gate, on a stone post by its right tower: a round hollow, faintly lit violet.
## The hero who carries the soul stone sets it there and the gate opens.
const SOCKET := Vector3(GATE_HALF + 1.5, 0.0, GATE_Z + 1.5)
const SOCKET_REACH := 2.2
const SoulStone = preload("res://scenes/zones/soul_stone.gd")
var _socket_stone: Node3D
var _socket_prompt: Label3D
var _opening := false


func _build_socket() -> void:
	var post := Node3D.new()
	post.name = "Socket"
	_content.add_child(post)
	post.position = SOCKET
	var d: Detail = Detail.new(733)
	d.block(d.opaque, Vector3(0, 0.6, 0), Vector3(0.8, 1.2, 0.6), Color(0.33, 0.32, 0.33))
	d.block(d.opaque, Vector3(0, 1.26, 0), Vector3(0.9, 0.12, 0.7), Color(0.28, 0.27, 0.29))
	d.attach(post, "Post")
	box(SOCKET + Vector3(0, 0.6, 0), Vector3(0.8, 1.2, 0.6), null)
	# The hollow on its front face: a dark disc in a faint violet rim.
	var hollow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.24
	disc.bottom_radius = 0.24
	disc.height = 0.04
	hollow.mesh = disc
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.04, 0.07)
	hollow.material_override = dark
	post.add_child(hollow)
	hollow.position = Vector3(0, 0.78, 0.31)
	hollow.rotation.x = PI * 0.5
	var rim := SoulStone.ring(0.3)
	rim.name = "Rim"
	post.add_child(rim)
	rim.position = Vector3(0, 0.78, 0.3)
	rim.rotation.x = PI * 0.5
	(rim.get_node("SoulLight") as OmniLight3D).light_energy = 0.35
	(rim.get_node("SoulLight") as OmniLight3D).omni_range = 2.2
	((rim.get_node("Band") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(SoulStone.VIOLET, 1.0).darkened(0.55)
	rim.get_node("Halo").visible = false
	# The stone once set: a full ring, bright.
	_socket_stone = SoulStone.ring(0.24)
	_socket_stone.name = "SetStone"
	post.add_child(_socket_stone)
	_socket_stone.position = Vector3(0, 0.78, 0.33)
	_socket_stone.rotation.x = PI * 0.5
	_socket_stone.visible = progress.get("gate_set", false)
	_socket_prompt = Label3D.new()
	_socket_prompt.name = "SocketPrompt"
	_socket_prompt.text = "E / A   Вставить камень душ"
	_socket_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_socket_prompt.no_depth_test = true
	_socket_prompt.visible = false
	_content.add_child(_socket_prompt)
	_socket_prompt.position = SOCKET + Vector3(0, 1.8, 0)


func can_set_stone() -> bool:
	if not prepared or not is_instance_valid(player) or progress.get("gate_set", false) or not progress.get("west_done", false):
		return false
	return player.global_position.distance_to(to_global(SOCKET)) < SOCKET_REACH


func set_stone() -> void:
	if not can_set_stone():
		return
	progress["gate_set"] = true
	_opening = true
	if is_instance_valid(_socket_stone):
		_socket_stone.visible = true
		_socket_stone.scale = Vector3.ONE * 0.2
		create_tween().tween_property(_socket_stone, ^"scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = load("res://assets/audio/sfx/gate_open.wav")
	voice.bus = &"SFX"
	voice.unit_size = 10.0
	_content.add_child(voice)
	voice.position = Vector3(0, 1.6, GATE_Z)
	voice.play()


func _unhandled_input(event: InputEvent) -> void:
	if active and event.is_action_pressed(&"interact") and can_set_stone():
		get_viewport().set_input_as_handled()
		set_stone()


func reset_foes(paced: bool = false) -> void:
	if emergence != null and prepared:
		emergence.reset(false)
	if fight:
		fight = false
		boss_fight.emit(false)
	await super(paced)
	if is_inside_tree() and _enemies != null:
		_spawn_boss()


# ---------------------------------------------------------------- the square's boss

## The Grown-Together: one body, one health pool, one lock point on the main torso, a rig of
## several grown-together bodies. It lies in a pile by the fountain until the player steps into
## the square. Not raised again once beaten.
func _spawn_boss() -> void:
	if progress.get("boss_done", false) or is_instance_valid(boss):
		return
	var body := GUARD.instantiate() as CharacterBody3D
	body.role = &"grown"
	body.title = "THE GROWN-TOGETHER"
	body.set_meta(&"top_bar", true)
	body.player = player
	body.ai_enabled = false
	body.pursuit_speed = 2.1
	body.acceleration = 7.0
	body.deceleration = 6.0
	body.turn_rate = 2.4
	body.notice_distance = 30.0
	body.view_angle = 360.0
	body.leash = 20.0
	body.token_cost = 2
	body.evade_chance = 0.0
	body.backoff_chance = 0.0
	body.punish_chance = 0.5
	var heading := body.get_node("Heading")
	var old := heading.get_node("Rig")
	heading.remove_child(old)
	old.free()
	var rig := GrownRig.new()
	rig.name = "Rig"
	heading.add_child(rig)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.0
	capsule.height = 3.6
	var collision := body.get_node("Collision") as CollisionShape3D
	collision.shape = capsule
	collision.position.y = 1.8
	(body.get_node("LockPoint") as Node3D).position.y = 2.7
	body.position = BOSS_POST
	_enemies.add_child(body)
	var combat := body.get_node("Combat")
	combat.max_health = 300.0
	combat.health = 300.0
	combat.steady = true
	combat.poise = 100.0
	combat.armor = &"plate"
	combat.defeated.connect(_on_boss_down)
	rig.lie_down()
	boss = body
	fight = false
	_outside = 0.0


func _watch_fight(delta: float) -> void:
	if not is_instance_valid(boss) or not is_instance_valid(player) or not active:
		return
	var here := to_local(player.global_position)
	var inside := ARENA.has_point(Vector2(here.x, here.z))
	if not fight:
		if inside and boss.get_node("Combat").health > 0.0:
			fight = true
			_outside = 0.0
			_waking = 1.6
			boss.get_node("Heading/Rig").wake()
			boss_fight.emit(true)
		return
	if _waking > 0.0:
		_waking -= delta
		if _waking <= 0.0:
			boss.ai_enabled = true
	var near := ARENA.grow(1.0).has_point(Vector2(here.x, here.z))
	_outside = 0.0 if near else _outside + delta
	if _outside > LEAVE_TIME:
		_call_off()


## The player left the square for good: the boss goes back to its pile, whole again.
func _call_off() -> void:
	fight = false
	_outside = 0.0
	if is_instance_valid(boss):
		boss.ai_enabled = false
		var combat := boss.get_node("Combat")
		combat.revive()
		boss.global_position = to_global(BOSS_POST)
		boss.velocity = Vector3.ZERO
		boss.boss_phase = 1
		boss.mode = boss.Mode.IDLE
		boss.get_node("Heading/Rig").lie_down()
	boss_fight.emit(false)


func _on_boss_down() -> void:
	if progress.get("boss_done", false):
		return
	progress["boss_done"] = true
	fight = false
	boss_fight.emit(false)


## The zone wakes its foes; the boss stays in its pile until the square's fight begins.
func activate() -> void:
	super()
	if is_instance_valid(boss) and (not fight or _waking > 0.0):
		boss.ai_enabled = false


## The boss in its fight, for the health bar at the top of the screen; null otherwise.
func boss_in_fight() -> CharacterBody3D:
	return boss if fight and is_instance_valid(boss) and boss.get_node("Combat").health > 0.0 else null


func _warmup_samples(holder: Node3D) -> void:
	holder.add_child(Detail.mist(Vector3.ZERO, Vector3.ONE, 2))
	# One of each kind of kit material: textured, two-sided panes, plain-coloured furniture.
	var d: Detail = Detail.new(2)
	var small := Transform3D(Basis.from_scale(Vector3.ONE * 0.1), Vector3.ZERO)
	for kind: String in ["wall-pane-wood-window", "wall-pane-painted-wood-window", "roof", "overhang", "column-wood", "wood-floor", "wall-low", "wall", "column", "stairs-wood", "barrels", "detail-crate", "wall-pane"]:
		d.kit(KIT % kind, small, STONE_TINT)
	d.kit(BANNER, small, Color(0.42, 0.24, 0.24))
	for piece: StringName in PIECES:
		d.kit(PIECES[piece][0], small, FURNITURE_TINT)
	d.kit(TK % "cart", small, FURNITURE_TINT)
	d.attach(holder, "Kit")
	var fire := FireFx.new()
	holder.add_child(fire)
