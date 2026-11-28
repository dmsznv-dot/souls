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

const HALF_WIDTH := 24.0
const DEPTH := 106.0
const STOREY := 2.8
const ROOF_Y := STOREY * 2.0
const FOUNTAIN := Vector3(2.0, 0.0, -88.0)
const FOUNTAIN_RADIUS := 3.0
const GATE_Z := -14.0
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
	bounds = AABB(Vector3(-HALF_WIDTH - 1.0, -4.0, -DEPTH - 2.0), Vector3(HALF_WIDTH * 2.0 + 2.0, 24.0, DEPTH + 4.0))
	entry_local = Vector3(0, 0, -2.0)
	respawn_local = Vector3(0, 0, -2.0)
	load_distance = Vector2(48.0, 85.0)


# ---------------------------------------------------------------- layout (collision, lights)

func _layout() -> void:
	# One floor under the whole town, level with the side way.
	box(Vector3(0, -0.5, -DEPTH * 0.5), Vector3(HALF_WIDTH * 2.0, 1.0, DEPTH + 2.0), null)
	# Outer walls: the backs of the houses and the town's edge.
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * (HALF_WIDTH + 0.5), 4.0, -DEPTH * 0.5), Vector3(1.0, 12.0, DEPTH + 2.0), null)
	box(Vector3(0, 4.0, -DEPTH - 0.5), Vector3(HALF_WIDTH * 2.0, 12.0, 1.0), null)
	# The outskirts yard is closed at its sides; the forest's thicket continues to it.
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * 10.5, 2.0, -7.0), Vector3(1.0, 6.0, 14.0), null)
		box(Vector3(side * 17.0, 2.0, -0.5), Vector3(13.0, 6.0, 1.0), null)
	await pace()
	# The gate wall, and the gate itself (solid until the west's stone is turned).
	for side: float in [-1.0, 1.0]:
		var inner := side * GATE_HALF
		var outer := side * 10.0
		box(Vector3((inner + outer) * 0.5, 1.6, GATE_Z), Vector3(absf(outer - inner), 3.2, 0.5), null)
	_gate_body = movable(Vector3(0, 1.6, GATE_Z), Vector3(GATE_HALF * 2.0, 3.2, 0.4))
	await pace()
	for name: StringName in HOUSES:
		_house_collision(name)
		await pace()
	_fountain_collision()
	# The outside stairs from the roof of h6 down into the forecourt.
	stairs(STAIR_BOTTOM, Vector3(1, 0, 0), STAIR_TOP.x - STAIR_BOTTOM.x, ROOF_Y, 2.0, 16, null)
	# Its rail on the forecourt side.
	box(Vector3((STAIR_TOP.x + STAIR_BOTTOM.x) * 0.5, ROOF_Y * 0.5 + 0.6, STAIR_TOP.z - 1.1), Vector3(STAIR_TOP.x - STAIR_BOTTOM.x, 0.4, 0.15), null)
	# The planks from the roof of h5 to the roof of h6 are their shared edge (both flat at
	# ROOF_Y); parapets close the roofs elsewhere.
	_roof_parapets()
	await pace()
	# Light: a lantern under the outskirts' awning, lamps along the streets, braziers in the square.
	lamp(Vector3(7.5, 2.6, -4.0), 6.0, 8.0, Color(1.0, 0.6, 0.28), &"lantern", "Lamp")
	lamp(Vector3(-2.6, 2.8, -26.0), 4.5, 7.0, Color(1.0, 0.58, 0.26), &"lantern", "Lamp")
	lamp(Vector3(12.6, 2.8, -52.0), 4.5, 7.0, Color(1.0, 0.58, 0.26), &"lantern", "Lamp")
	lamp(Vector3(18.0, 2.4, -24.0), 4.0, 6.5, Color(1.0, 0.56, 0.24), &"torch", "WatchFireYard")
	lamp(Vector3(-10.0, 1.6, -80.0), 6.0, 10.0, Color(1.0, 0.55, 0.22), &"torch", "WatchFireBrazier")
	lamp(Vector3(12.0, 1.6, -98.0), 6.0, 10.0, Color(1.0, 0.55, 0.22), &"torch", "WatchFireBrazier")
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
		var wood := Color(0.2, 0.15, 0.11)
		for k in 5:
			d.block(d.opaque, Vector3(-side * (0.25 + k * 0.5), 1.55, 0), Vector3(0.45, 3.1, 0.12), d._jitter(wood, 0.1))
		for y: float in [0.6, 2.5]:
			d.block(d.opaque, Vector3(-side * GATE_HALF * 0.5, y, 0.08), Vector3(GATE_HALF, 0.16, 0.06), Color(0.12, 0.12, 0.13))
		# The east's mark, answering the west's stone.
		d.block(d.glow, Vector3(-side * GATE_HALF * 0.5, 2.0, 0.1), Vector3(0.1, 0.5, 0.02), Color(0.55, 0.42, 0.95))
		d.attach(leaf, "Leaf")
		_gate_leaves.append(leaf)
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
		d.attach(leaf, "Leaf")
		spec.leaf = leaf
	ambient(Detail.mist(FOUNTAIN + Vector3(0, 0.6, 0), Vector3(12.0, 0.3, 12.0), 10))
	_apply_progress()


# ---------------------------------------------------------------- houses

## Wall pieces of a house: around each door a gap (open doors) or a solid door (closed ones,
## where a foe may push its way out).
func _house_walls(name: StringName) -> Array:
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
			if door[0] == face and door[2]:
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
			stairs(Vector3(r.end.x - 1.0, 0.0, r.position.y + 0.6), Vector3(0, 0, 1), r.size.y - 1.4, height + 0.2, 1.8, 14, null)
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
				spawn = hinge[1] + outward * 1.1, leaf = null, house = name}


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
	# h5 and h6 share an edge at z -46 between x 16 and 21: the way across. Elsewhere a low
	# parapet keeps the player on the roofs (and off the street below).
	var top := ROOF_Y + 0.2
	box(Vector3(24.0 - 0.15, top + 0.4, -40.0), Vector3(0.3, 0.8, 12.0), null)
	box(Vector3(20.0, top + 0.4, -34.0 - 0.15), Vector3(8.0, 0.8, 0.3), null)
	box(Vector3(16.0 + 0.15, top + 0.4, -40.0), Vector3(0.3, 0.8, 12.0), null)
	box(Vector3(13.0 + 0.15, top + 0.4, -56.0), Vector3(0.3, 0.8, 20.0), null)
	box(Vector3(21.0 - 0.15, top + 0.4, -56.0), Vector3(0.3, 0.8, 20.0), null)
	# The south edge of h6: a lookout over the square; the stairs leave from its east end.
	box(Vector3(16.0, top + 0.4, -66.0 + 0.15), Vector3(6.0, 0.8, 0.3), null)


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
	var plaster := Color(0.26, 0.24, 0.22)
	var timber := Color(0.12, 0.09, 0.07)
	var slate := Color(0.13, 0.13, 0.15)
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
				_house_detail(d, key, plaster, timber, slate)
		if region == &"DetailSquare":
			_fountain_detail(d)
			_stairs_detail(d, timber)
		if region == &"DetailOutskirts":
			_outskirts_detail(d, timber)
		regions.append([d, String(region)])
	return regions


func _house_detail(d: Detail, name: StringName, plaster: Color, timber: Color, slate: Color) -> void:
	var spec: Array = HOUSES[name]
	var r: Rect2 = spec[0]
	var height: float = STOREY * spec[1]
	var tone := d._jitter(plaster, 0.12)
	for piece: Array in _house_walls(name):
		var center: Vector3 = piece[0]
		var along: Vector3 = piece[1]
		var size := Vector3(piece[2], piece[3], WALL) if along.x != 0.0 else Vector3(WALL, piece[3], piece[2])
		d.block(d.opaque, center + Vector3(0, piece[4] + piece[3] * 0.5, 0), size, tone)
	# A stone plinth, timber posts at the corners and a beam at each storey.
	for corner: Vector3 in [Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y),
			Vector3(r.position.x, 0, r.end.y), Vector3(r.end.x, 0, r.end.y)]:
		d.block(d.opaque, corner + Vector3(0, height * 0.5, 0), Vector3(0.36, height, 0.36), timber)
	for storey in spec[1]:
		var y: float = STOREY * (storey + 1) - 0.1
		d.block(d.opaque, Vector3(r.get_center().x, y, r.position.y - 0.02), Vector3(r.size.x + 0.2, 0.2, 0.36), timber)
		d.block(d.opaque, Vector3(r.get_center().x, y, r.end.y + 0.02), Vector3(r.size.x + 0.2, 0.2, 0.36), timber)
		d.block(d.opaque, Vector3(r.position.x - 0.02, y, r.get_center().y), Vector3(0.36, 0.2, r.size.y + 0.2), timber)
		d.block(d.opaque, Vector3(r.end.x + 0.02, y, r.get_center().y), Vector3(0.36, 0.2, r.size.y + 0.2), timber)
	d.block(d.opaque, Vector3(r.get_center().x, 0.25, r.get_center().y), Vector3(r.size.x + 0.12, 0.5, r.size.y + 0.12), Color(0.24, 0.23, 0.22))
	# Windows: dark panes, a few boarded, one in three faintly lit from inside.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	for storey in spec[1]:
		var y: float = STOREY * storey + 1.6
		for face in [[Vector3(r.position.x, y, r.position.y - 0.17), Vector3(1, 0, 0), r.size.x], [Vector3(r.position.x, y, r.end.y + 0.17), Vector3(1, 0, 0), r.size.x],
				[Vector3(r.position.x - 0.17, y, r.position.y), Vector3(0, 0, 1), r.size.y], [Vector3(r.end.x + 0.17, y, r.position.y), Vector3(0, 0, 1), r.size.y]]:
			var length: float = face[2]
			var along: Vector3 = face[1]
			var count := int(length / 3.2)
			for k in count:
				var at: Vector3 = face[0] + along * (length * (k + 0.5) / count)
				var size := Vector3(0.8, 0.9, 0.04) if along.x != 0.0 else Vector3(0.04, 0.9, 0.8)
				var roll := rng.randf()
				if roll < 0.15:
					d.block(d.glow, at, size, Color(0.85, 0.55, 0.25))
				elif roll < 0.45:
					d.block(d.opaque, at, size * Vector3(1.1, 1.1, 1.5) if along.x != 0.0 else size * Vector3(1.5, 1.1, 1.1), timber.lightened(0.1))
				else:
					d.block(d.opaque, at, size, Color(0.05, 0.05, 0.07))
	# Closed doors: dark planks in the frame (those a foe may open get their own leaf).
	for door: Array in spec[3]:
		if not door[2]:
			var middle: Vector3 = _door_point(r, door)[1]
			var size := Vector3(DOOR_WIDTH, DOOR_HEIGHT, 0.06) if door[0] in [&"s", &"n"] else Vector3(0.06, DOOR_HEIGHT, DOOR_WIDTH)
			d.block(d.opaque, middle + Vector3(0, DOOR_HEIGHT * 0.5, 0), size * 1.02, Color(0.08, 0.07, 0.06))
	# Roofs: gables of slate strips with an overhang, or flat roofs with plank decks.
	if spec[4] == &"gable":
		var ridge_along_z := r.size.y >= r.size.x
		var span := (r.size.x if ridge_along_z else r.size.y) * 0.5 + 0.6
		var run := r.size.y + 1.0 if ridge_along_z else r.size.x + 1.0
		for side: float in [-1.0, 1.0]:
			for strip in 4:
				var t := (strip + 0.5) / 4.0
				var offset := side * span * t
				var y: float = height + span * tan(0.62) * (1.0 - t) * 0.5 + 0.25
				var center := Vector3(r.get_center().x + (offset if ridge_along_z else 0.0), y, r.get_center().y + (0.0 if ridge_along_z else offset))
				# Each strip runs up the slope a third past its neighbour: no sky between them.
				var slope_len := span / 4.0 / cos(0.62) * 1.35
				var size := Vector3(slope_len, 0.12, run) if ridge_along_z else Vector3(run, 0.12, slope_len)
				var tilt := Basis(Vector3(0, 0, 1), -side * 0.62) if ridge_along_z else Basis(Vector3(1, 0, 0), side * 0.62)
				d.block(d.opaque, center, size, d._jitter(slate, 0.08), tilt)
		for end: float in [-1.0, 1.0]:
			# Gable ends.
			if ridge_along_z:
				var z := r.get_center().y + end * r.size.y * 0.5
				d.triangle(d.opaque, Vector3(r.position.x, height, z), Vector3(r.end.x, height, z), Vector3(r.get_center().x, height + span * tan(0.62) * 0.5 + 0.2, z), tone.darkened(0.08))
			else:
				var x := r.get_center().x + end * r.size.x * 0.5
				d.triangle(d.opaque, Vector3(x, height, r.position.y), Vector3(x, height, r.end.y), Vector3(x, height + span * tan(0.62) * 0.5 + 0.2, r.get_center().y), tone.darkened(0.08))
	else:
		d.block(d.opaque, Vector3(r.get_center().x, height + 0.1, r.get_center().y), Vector3(r.size.x, 0.2, r.size.y), timber.darkened(0.1))
		for k in int(r.size.y / 0.6):
			d.block(d.opaque, Vector3(r.get_center().x, height + 0.22, r.position.y + 0.3 + k * 0.6), Vector3(r.size.x - 0.6, 0.04, 0.5), d._jitter(timber, 0.12))
		d.block(d.opaque, Vector3(r.get_center().x, height + 0.6, r.position.y - 0.0), Vector3(r.size.x, 0.8, 0.3), tone)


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
		d.block(d.glow, brazier + Vector3(0, 1.3, 0), Vector3(0.45, 0.2, 0.45), Color(1.0, 0.55, 0.22))


func _stairs_detail(d: Detail, timber: Color) -> void:
	var steps := 16
	for i in steps:
		var t := (i + 0.5) / steps
		var at := STAIR_BOTTOM.lerp(STAIR_TOP, t)
		d.block(d.opaque, Vector3(at.x, ROOF_Y * (i + 1) / steps - 0.06, at.z), Vector3((STAIR_TOP.x - STAIR_BOTTOM.x) / steps + 0.05, 0.12, 2.0), d._jitter(timber, 0.1))
	for k in 5:
		var at := STAIR_BOTTOM.lerp(STAIR_TOP, k / 4.0)
		var y := ROOF_Y * k / 4.0
		d.block(d.opaque, Vector3(at.x, y * 0.5 + 0.5, at.z - 1.1), Vector3(0.14, y + 1.0, 0.14), timber)
	d.rod(d.opaque, STAIR_BOTTOM + Vector3(0, 1.0, -1.1), STAIR_TOP + Vector3(0, 1.0, -1.1), 0.05, 0.05, timber)


func _outskirts_detail(d: Detail, timber: Color) -> void:
	# The awning over the outskirts' lantern, and the gate wall's stones.
	d.block(d.opaque, Vector3(7.5, 3.0, -4.0), Vector3(4.5, 0.12, 3.5), Color(0.18, 0.15, 0.12), Basis(Vector3.RIGHT, 0.18))
	for post: Vector3 in [Vector3(5.6, 0, -2.6), Vector3(9.4, 0, -2.6)]:
		d.block(d.opaque, post + Vector3(0, 1.45, 0), Vector3(0.18, 2.9, 0.18), timber)
	for side: float in [-1.0, 1.0]:
		var inner := side * GATE_HALF
		var outer := side * 10.0
		d.block(d.opaque, Vector3((inner + outer) * 0.5, 1.6, GATE_Z), Vector3(absf(outer - inner), 3.2, 0.5), Color(0.27, 0.26, 0.25))
		d.block(d.opaque, Vector3(inner + side * 0.3, 1.9, GATE_Z), Vector3(0.7, 3.8, 0.7), Color(0.3, 0.29, 0.28))


# ---------------------------------------------------------------- foes from doors and corners

func _emergence() -> void:
	emergence = Emergence.new()
	emergence.name = "Emergence"
	_content.add_child(emergence)
	if not progress.has("doors_hamlet"):
		progress["doors_hamlet"] = {}
	emergence.setup(self, progress["doors_hamlet"], 5101)
	emergence.cap = 6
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
		emergence.add_point("door_%s" % key, door_groups[spec.house], spec.spawn, atan2(spec.out.x, spec.out.z) + PI, &"door", kind, tint)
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
	_watch_fight(delta)
	if emergence == null:
		return
	# A door a foe is about to push open swings as the warning; a door stays open once used.
	for point: Dictionary in emergence.points:
		if point.kind != &"door":
			continue
		var key: String = String(point.id).trim_prefix("door_")
		if not _doors.has(key):
			continue
		var leaf = _doors[key].leaf
		if not is_instance_valid(leaf):
			continue
		var open: bool = point.state != Emergence.State.DORMANT
		var target: float = _doors[key].yaw + (1.6 if open else 0.0)
		leaf.rotation.y = lerp_angle(leaf.rotation.y, target, 0.12)


## The gate: shut until the west's stone has been turned, then open for good.
func _apply_progress() -> void:
	var open: bool = progress.get("west_done", false)
	if is_instance_valid(_gate_body):
		_gate_body.disabled = open
	for i in _gate_leaves.size():
		var leaf := _gate_leaves[i]
		if is_instance_valid(leaf):
			var side := -1.0 if i == 0 else 1.0
			var target := side * -1.7 if open else 0.0
			leaf.rotation.y = lerp_angle(leaf.rotation.y, target, 0.08) if prepared else target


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
	story.emit("THE GROWN-TOGETHER FALLS")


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
