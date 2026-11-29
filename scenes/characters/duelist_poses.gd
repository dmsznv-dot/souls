extends RefCounted
## Authored angular poses, in degrees, baked into native skeletal animation tracks.
## Every pose inherits the low guard stance. The gameplay controller supplies phase.

const STANCE := {
	"Chest": Vector3(-5,-9,0), "Head": Vector3(5,6,0), "Cape": Vector3(-7,0,0),
	"ArmR": Vector3(8,0,11), "ArmL": Vector3(8,0,-11),
	"ElbowR": Vector3(28,0,0), "ElbowL": Vector3(19,0,0),
	"ThighR": Vector3(7,0,4), "ThighL": Vector3(7,0,-4),
	"ShinR": Vector3(-12,0,0), "ShinL": Vector3(-12,0,0),
	"FootR": Vector3(5,0,0), "FootL": Vector3(5,0,0)
}
const WIND_SLASH := {
	"Chest": Vector3(-5,-40,-8), "ArmR": Vector3(54,-68,58), "ElbowR": Vector3(42,-15,0),
	"ArmL": Vector3(17,22,-26), "ThighL": Vector3(20,0,-7), "ShinL": Vector3(-29,0,0)
}
const CUT_ACROSS := {
	"Chest": Vector3(-15,39,12), "ArmR": Vector3(75,38,-29), "ElbowR": Vector3(8,0,0),
	"ArmL": Vector3(-18,-28,-22), "Cape": Vector3(-25,-8,-18)
}
const WIND_HIGH := {
	"Chest": Vector3(8,-21,-7), "ArmR": Vector3(142,-24,32), "ElbowR": Vector3(50,0,-8),
	"ArmL": Vector3(111,-14,-2), "ElbowL": Vector3(56,0,13), "Head": Vector3(-9,9,0),
	"ThighR": Vector3(30,0,8), "ShinR": Vector3(-41,0,0)
}
const CUT_DOWN := {
	"Chest": Vector3(-29,17,6), "ArmR": Vector3(56,9,-8), "ElbowR": Vector3(7,0,0),
	"HandR": Vector3(-51,0,0), "ArmL": Vector3(47,-10,3), "ElbowL": Vector3(16,0,0),
	"ThighL": Vector3(32,0,-4), "ShinL": Vector3(-42,0,0), "Cape": Vector3(-36,0,0)
}
## Backhand return cut: the blade crosses from the left shoulder out past the right hip.
const BACKHAND_OUT := {
	"Chest": Vector3(-14,-42,-9), "ArmR": Vector3(68,-74,46), "ElbowR": Vector3(9,-10,0),
	"HandR": Vector3(-24,-26,0), "ArmL": Vector3(22,18,-28), "ElbowL": Vector3(30,0,0),
	"ThighR": Vector3(24,0,6), "ShinR": Vector3(-34,0,0), "Cape": Vector3(-24,8,16)
}
## Hard reversal at a run: lead heel planted ahead, rear knee folded, chest thrown back.
const SKID := {
	"Pelvis": Vector3(6,0,0), "Chest": Vector3(16,0,0), "Head": Vector3(-10,0,0),
	"ThighL": Vector3(40,0,-8), "ShinL": Vector3(-10,0,0), "FootL": Vector3(-18,0,0),
	"ThighR": Vector3(-6,0,8), "ShinR": Vector3(-62,0,0), "FootR": Vector3(24,0,0),
	"ArmL": Vector3(35,0,-42), "ElbowL": Vector3(32,0,0), "ArmR": Vector3(20,0,30)
}
const DRAW_BACK := {
	"Chest": Vector3(1,-44,-6), "ArmR": Vector3(-32,-14,23), "ElbowR": Vector3(73,0,0),
	"HandR": Vector3(-39,41,0), "ArmL": Vector3(48,10,-16), "ElbowL": Vector3(22,0,0)
}
const LUNGE := {
	"Chest": Vector3(-21,27,5), "ArmR": Vector3(102,-29,9), "ElbowR": Vector3(5,0,0),
	"HandR": Vector3(-83,0,0), "ArmL": Vector3(-32,20,-30),
	"ThighL": Vector3(37,0,-5), "ShinL": Vector3(-47,0,0), "ThighR": Vector3(-13,0,6),
	"Cape": Vector3(-30,0,0)
}
const DEFEND := {
	"Chest": Vector3(-9,-20,-3), "ArmR": Vector3(45,14,7), "ElbowR": Vector3(53,-14,-32),
	"HandR": Vector3(-47,27,-21), "ArmL": Vector3(36,-7,-16), "ElbowL": Vector3(83,0,17),
	"Head": Vector3(3,17,0), "ThighL": Vector3(24,0,-5), "ShinL": Vector3(-30,0,0)
}
const PARRY_OUT := {
	"Chest": Vector3(1,28,7), "ArmR": Vector3(70,-59,37), "ElbowR": Vector3(13,-26,7),
	"HandR": Vector3(-16,0,0), "ArmL": Vector3(-7,5,-38), "Cape": Vector3(-12,-10,-9)
}
const TUCK := {
	"Chest": Vector3(-38,6,0), "Head": Vector3(-35,0,0),
	"ThighR": Vector3(95,0,11), "ThighL": Vector3(105,0,-12),
	"ShinL": Vector3(-126,0,0), "ShinR": Vector3(-112,0,0),
	"ArmR": Vector3(69,0,18), "ElbowR": Vector3(98,0,-15), "HandR": Vector3(-76,-65,0),
	"ArmL": Vector3(76,0,-12), "ElbowL": Vector3(109,0,5), "Cape": Vector3(-10,0,0)
}
const RECOIL := {
	"Chest": Vector3(25,-16,-10), "Head": Vector3(23,-3,4),
	"ArmR": Vector3(-12,-14,39), "ArmL": Vector3(-19,11,-35),
	"ThighR": Vector3(22,0,7), "ShinR": Vector3(-33,0,0)
}
const FALLEN := {
	"Pelvis": Vector3(83,0,-9), "Chest": Vector3(-4,9,0), "Head": Vector3(-9,-24,0),
	"ArmR": Vector3(10,9,62), "ArmL": Vector3(-2,0,-40), "ElbowR": Vector3(10,0,0),
	"ThighR": Vector3(12,0,8), "ThighL": Vector3(-5,0,-11), "ShinL": Vector3(-8,0,0)
}

const THROW_AIM := {
	"Pelvis":Vector3(0,-17,0), "Chest":Vector3(3,-28,-12), "Head":Vector3(-2,37,4),
	"ArmR":Vector3(110,-59,68), "ElbowR":Vector3(96,-7,-12), "HandR":Vector3(-118,45,5),
	"ArmL":Vector3(72,-9,-12),"ElbowL":Vector3(9,0,0), "ThighR":Vector3(23,0,8),
	"ShinR":Vector3(-45,0,0), "FootR":Vector3(22,0,0)
}
const THROW_RELEASE := {
	"Pelvis":Vector3(-4,16,3), "Chest":Vector3(-21,27,5), "ArmR":Vector3(115,-9,-15),
	"ElbowR":Vector3(3,0,0), "HandR":Vector3(-91,-12,0), "ArmL":Vector3(-28,28,-35),
	"ThighL":Vector3(32,0,-6), "ShinL":Vector3(-48,0,0),"Cape":Vector3(-35,0,-12)
}
const OATH := {
	"Pelvis":Vector3(0,-12,0), "Chest":Vector3(-8,-15,4), "Head":Vector3(-26,8,0),
	"ArmR":Vector3(36,4,1), "ElbowR":Vector3(83,3,-28), "HandR":Vector3(-29,-12,0),
	"ArmL":Vector3(22,4,-16), "ElbowL":Vector3(57,0,21),
	"ThighL":Vector3(29,0,-6), "ShinL":Vector3(-46,0,0)
}
const CHALLENGE := {
	"Chest":Vector3(9,13,-4), "Head":Vector3(8,-9,0),
	"ArmR":Vector3(139,-17,47), "ElbowR":Vector3(20,0,-16),"HandR":Vector3(-63,7,0),
	"ArmL":Vector3(-6,-4,-42), "ElbowL":Vector3(19,0,0), "Cape":Vector3(-17,0,8)
}

## Gatekeeper silhouettes read before the sword leaves its guard.
const KEEPER_DELAY := {
	"Chest": Vector3(24,-28,-9), "Head": Vector3(-23,19,0), "Pelvis": Vector3(7,-12,0),
	"ThighR": Vector3(4,0,4), "ShinR": Vector3(-11,0,0), "Cape": Vector3(-18,0,10),
}
const KEEPER_LUNGE := {
	"Chest": Vector3(-9,-53,6), "Head": Vector3(-2,41,0), "Pelvis": Vector3(-6,-36,3),
	"ThighR": Vector3(29,0,8), "ShinR": Vector3(-39,0,0), "FootR": Vector3(13,0,0),
	"ThighL": Vector3(3,0,-5), "ShinL": Vector3(-12,0,0),
}
const KEEPER_CROUCH := {
	"Chest": Vector3(-27,-7,0), "Head": Vector3(19,7,0), "Pelvis": Vector3(-15,0,0),
	"ThighR": Vector3(54,0,11), "ThighL": Vector3(52,0,-11),
	"ShinR": Vector3(-82,0,0), "ShinL": Vector3(-82,0,0),
	"FootR": Vector3(24,0,0), "FootL": Vector3(24,0,0),
}
const KEEPER_BRACE := {
	"ThighR": Vector3(23,0,13), "ThighL": Vector3(23,0,-13),
	"ShinR": Vector3(-39,0,0), "ShinL": Vector3(-39,0,0),
	"FootR": Vector3(16,0,0), "FootL": Vector3(16,0,0),
}
## The Grown-Together's hanging arms stay folded while their mounts sway with the core.
const GRAFT_ARMS := {
	"ArmR": Vector3(17,0,4), "ArmL": Vector3(14,0,-6),
	"ElbowR": Vector3(67,-11,0), "ElbowL": Vector3(74,9,0),
	"HandR": Vector3(-34,5,0), "HandL": Vector3(-27,-8,0),
}

## Legs of the running, rolling and jumping attacks (merged over the upper body of a cut).
## Driving off the back foot out of a run: trunk forward, the rear leg pushing.
const LEG_PUSH := {
	"Pelvis":Vector3(-10,0,0), "Chest":Vector3(-20,-8,0), "Head":Vector3(12,4,0),
	"ThighL":Vector3(40,0,-5), "ShinL":Vector3(-55,0,0), "ThighR":Vector3(-28,0,5), "ShinR":Vector3(-25,0,0),
	"FootR":Vector3(25,0,0), "ArmL":Vector3(35,0,-15), "ElbowL":Vector3(60,0,0)
}
## In the air: both knees drawn up.
const LEG_AIR := {
	"Pelvis":Vector3(-5,0,0), "ThighL":Vector3(70,0,-6), "ShinL":Vector3(-95,0,0),
	"ThighR":Vector3(25,0,6), "ShinR":Vector3(-85,0,0), "FootR":Vector3(0,0,0)
}
## Reaching for the ground with the lead foot.
const LEG_REACH := {
	"ThighL":Vector3(55,0,-6), "ShinL":Vector3(-35,0,0), "ThighR":Vector3(-5,0,6), "ShinR":Vector3(-60,0,0)
}
## Landed deep in a lunge, the weight taken on the lead knee.
const LEG_LAND := {
	"Pelvis":Vector3(-10,0,0), "ThighL":Vector3(62,0,-5), "ShinL":Vector3(-75,0,0),
	"ThighR":Vector3(-22,0,6), "ShinR":Vector3(-25,0,0), "FootR":Vector3(22,0,0)
}
## Coming out of a roll: low on both knees, the weapon drawn back along the hip.
const ROLL_OUT := {
	"Pelvis":Vector3(-14,-12,0), "Chest":Vector3(-30,-22,-4), "Head":Vector3(20,10,0),
	"ThighL":Vector3(85,0,-8), "ShinL":Vector3(-110,0,0), "ThighR":Vector3(40,0,8), "ShinR":Vector3(-120,0,0),
	"FootR":Vector3(30,0,0), "ArmL":Vector3(40,0,-25), "ElbowL":Vector3(70,0,0)
}

static func create(skeleton: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	# The weight settles onto the back leg before each active interval, then passes
	# to the lead foot while the weapon follows through.
	var load_slash := WIND_SLASH.merged({"Pelvis":Vector3(0,-19,-3),"Head":Vector3(2,28,2)},true)
	var follow_slash := CUT_ACROSS.merged({"Pelvis":Vector3(-5,20,5),
			"Chest":Vector3(-17,51,10),"HandR":Vector3(-14,12,6)},true)
	var load_high := WIND_HIGH.merged({"Pelvis":Vector3(4,-7,-5),"Cape":Vector3(-10,0,8)},true)
	var follow_down := CUT_DOWN.merged({"Pelvis":Vector3(-9,8,3),"HandR":Vector3(-71,8,0)},true)
	_add(lib,skeleton,&"light",[[0,{}],[.26,WIND_SLASH,Vector3(.038,-.035,.024)],
			[.44,load_slash,Vector3(.052,-.056,.028)],[.60,CUT_ACROSS,Vector3(-.023,-.033,-.066)],
			[.72,follow_slash,Vector3(-.040,-.064,-.080)],[.88,CUT_ACROSS,-.024],[1,{}]])
	var load_back := CUT_ACROSS.merged({"Pelvis":Vector3(-4,24,4),"Chest":Vector3(-13,50,9),
			"HandR":Vector3(-10,22,4),"Head":Vector3(3,-20,0)},true)
	var follow_back := BACKHAND_OUT.merged({"Pelvis":Vector3(-6,-20,-4),"Chest":Vector3(-16,-52,-10),
			"HandR":Vector3(-30,-34,0)},true)
	_add(lib,skeleton,&"light_b",[[0,CUT_ACROSS,-.024],[.26,load_back,Vector3(.03,-.04,.02)],
			[.44,load_back,Vector3(.045,-.055,.028)],[.60,BACKHAND_OUT,Vector3(-.02,-.04,-.06)],
			[.72,follow_back,Vector3(-.035,-.06,-.075)],[.88,BACKHAND_OUT,-.024],[1,{}]])
	_add(lib,skeleton,&"enemy_slash",[[0,{}],[.29,WIND_SLASH,-.04],[.44,load_slash,Vector3(.048,-.07,.035)],
			[.59,CUT_ACROSS,Vector3(-.022,-.048,-.067)],[.74,follow_slash,Vector3(-.055,-.082,-.073)],[1,{}]])
	var overhead := [[0,{}],[.22,WIND_HIGH,Vector3(.03,-.046,.015)],
			[.44,load_high,Vector3(.055,-.015,.042)],[.61,CUT_DOWN,Vector3(-.04,-.105,-.08)],
			[.73,follow_down,Vector3(-.049,-.133,-.084)],[.86,CUT_DOWN,-.075],[1,{}]]
	_add(lib,skeleton,&"heavy",overhead)
	var thrust := [[0,{}],[.30,DRAW_BACK,-.037],[.44,DRAW_BACK,Vector3(.043,-.075,.07)],
			[.56,LUNGE,Vector3(-.028,-.11,-.12)],[.66,LUNGE,Vector3(-.045,-.126,-.14)],
			[.78,LUNGE,-.072],[1,{}]]
	_add(lib,skeleton,&"enemy_thrust",thrust)
	# The windup occupies 0.00–0.44, so each cue reaches its key in the first 30%.
	_add(lib,skeleton,&"keeper_delayed",[[0,{}],[.12,KEEPER_DELAY,.008]] + overhead.slice(1))
	_add(lib,skeleton,&"keeper_lunge",[[0,{}],[.12,KEEPER_LUNGE,Vector3(.045,-.055,.025)]] + thrust.slice(1))
	_add(lib,skeleton,&"keeper_leap",[[0,{}],[.12,KEEPER_CROUCH,-.19]] + overhead.slice(1))
	var graft_rest := GRAFT_ARMS.merged({"Chest":Vector3(-14,5,9),"Head":Vector3(16,-11,-12),
			"ThighR":Vector3(11,0,7),"ThighL":Vector3(21,0,-7),"ShinR":Vector3(-37,0,0),"ShinL":Vector3(-26,0,0)})
	_add(lib,skeleton,&"graft_rest",[[0,graft_rest],[1,graft_rest]])
	_add(lib,skeleton,&"enemy_throw",[[0,{}],[.29,THROW_AIM,-.03],
			[.44,THROW_AIM,Vector3(.046,-.052,.059)],[.53,THROW_RELEASE,Vector3(-.028,-.035,-.079)],
			[.68,follow_slash,Vector3(-.045,-.092,-.081)],[1,{}]])
	_add(lib,skeleton,&"boss_phase",[[0,{}],[.22,OATH,-.102],[.41,OATH,-.125],
			[.65,CHALLENGE,.025],[.79,CHALLENGE,.012],[.93,DEFEND.merged(KEEPER_BRACE,true),-.075],[1,KEEPER_BRACE,-.075]])
	# Body timelines shared by attacks whose blade paths are aliased in the rig.
	for alias: Array in [[&"stab", &"enemy_thrust"], [&"light_c", &"enemy_thrust"], [&"cast", &"enemy_thrust"],
			[&"dash_slash", &"light"], [&"slam", &"heavy"], [&"nova", &"heavy"], [&"spin_slash", &"light"],
			[&"leap_slam", &"heavy"], [&"diag_cut", &"heavy"], [&"rising_cut", &"light_b"], [&"sweep_cut", &"light"],
			[&"lunge_thrust", &"enemy_thrust"], [&"cleave", &"heavy"]]:
		lib.add_animation(alias[0], lib.get_animation(alias[1]))
	# Running attacks: the first key is the push off the back foot out of the run, so the run
	# flows into the leap; a visible hop (the pelvis keys), then the landing takes the blow.
	var push := LEG_PUSH
	_add(lib,skeleton,&"run_cleave",[[0,push,-.05],[.22,WIND_HIGH.merged(LEG_AIR,true),.16],
			[.44,load_high.merged(LEG_REACH,true),.1],[.56,CUT_DOWN.merged(LEG_LAND,true),-.1],
			[.7,follow_down.merged(LEG_LAND,true),-.14],[.86,CUT_DOWN,-.075],[1,{}]])
	# The thrust draws back gradually: its full twist only at the top of the hop.
	var draw_air := DRAW_BACK.merged(LEG_AIR,true).merged({"Chest":Vector3(-12,-26,-4),"Head":Vector3(6,16,0)},true)
	_add(lib,skeleton,&"run_thrust",[[0,push,-.05],[.24,draw_air,.14],
			[.44,DRAW_BACK.merged(LEG_REACH,true),.1],[.56,LUNGE.merged(LEG_LAND,true),-.12],
			[.68,LUNGE.merged(LEG_LAND,true),-.14],[.8,LUNGE,-.07],[1,{}]])
	_add(lib,skeleton,&"run_sweep",[[0,push,-.05],[.24,WIND_SLASH.merged(LEG_AIR,true),.14],
			[.44,load_slash.merged(LEG_REACH,true),.1],[.58,CUT_ACROSS.merged(LEG_LAND,true),-.1],
			[.72,follow_slash.merged(LEG_LAND,true),-.12],[.88,CUT_ACROSS,-.05],[1,{}]])
	# Rolling attacks start where the roll ends, low on both knees, and spring up into the blow.
	_add(lib,skeleton,&"roll_thrust",[[0,ROLL_OUT,-.3],[.28,ROLL_OUT.merged(DRAW_BACK,true),-.24],
			[.44,DRAW_BACK.merged(LEG_LAND,true),-.14],[.56,LUNGE.merged(LEG_LAND,true),-.13],
			[.7,LUNGE.merged(LEG_LAND,true),-.14],[.84,LUNGE,-.07],[1,{}]])
	_add(lib,skeleton,&"roll_rise",[[0,ROLL_OUT,-.3],[.28,ROLL_OUT.merged(load_back,true),-.24],
			[.44,load_back.merged(LEG_LAND,true),-.15],[.6,BACKHAND_OUT.merged(LEG_REACH,true),-.04],
			[.72,follow_back,.0],[.88,BACKHAND_OUT,-.024],[1,{}]])
	# A blow from the air: knees up, the weapon high, brought down as the body drops.
	_add(lib,skeleton,&"jump_strike",[[0,WIND_HIGH.merged(LEG_AIR,true),.06],[.44,load_high.merged(LEG_AIR,true),.06],
			[.58,CUT_DOWN.merged(LEG_REACH,true),-.02],[.7,follow_down.merged(LEG_LAND,true),-.12],
			[.86,CUT_DOWN,-.075],[1,{}]])
	# The torch swing: the light cut mirrored, the left arm leading, the body behind the open arm.
	_add(lib,skeleton,&"torch_swing",[[0,{}],[.26,_mirror(WIND_SLASH),Vector3(-.038,-.035,.024)],
			[.44,_mirror(load_slash),Vector3(-.052,-.056,.028)],[.60,_mirror(CUT_ACROSS),Vector3(.023,-.033,-.066)],
			[.72,_mirror(follow_slash),Vector3(.040,-.064,-.080)],[.88,_mirror(CUT_ACROSS),-.024],[1,{}]])
	for alias: Array in [[&"hook_drag", &"heavy"], [&"hook_flank", &"light"]]:
		lib.add_animation(alias[0], lib.get_animation(alias[1]))
	_add(lib,skeleton,&"block",[[0,{}],[.4,DEFEND,-.035],[1,DEFEND,-.035]])
	_add(lib,skeleton,&"parry",[[0,{}],[.22,DEFEND],[.51,PARRY_OUT],[.66,PARRY_OUT],[1,{}]])
	_add(lib,skeleton,&"stagger",[[0,{}],[.20,RECOIL,-.065],[.48,RECOIL,-.065],[1,{}]])
	_add(lib,skeleton,&"dead",[[0,{}],[.24,RECOIL,-.12],[.76,FALLEN,-.635],[1,FALLEN,-.64]])
	var rolling: Array = [[0,{}]]
	for point: Vector3 in [Vector3(.16,-36,-.25),Vector3(.37,-115,-.32),
			Vector3(.59,-214,-.32),Vector3(.80,-306,-.27)]:
		var pose := TUCK.duplicate()
		pose["Pelvis"] = Vector3(point.y,0,0)
		rolling.append([point.x,pose,point.z])
	rolling.append([1,{}])
	_add(lib,skeleton,&"roll",rolling)
	return lib

## A pose mirrored across the body: left and right swapped, turns and leans reversed.
static func _mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for joint: String in pose:
		var other := joint
		if joint.ends_with("L"):
			other = joint.left(joint.length() - 1) + "R"
		elif joint.ends_with("R"):
			other = joint.left(joint.length() - 1) + "L"
		var a: Vector3 = pose[joint]
		out[other] = Vector3(a.x, -a.y, -a.z)
	return out


static func _add(lib: AnimationLibrary, skeleton: Skeleton3D, clip: StringName, keys: Array) -> void:
	var anim := Animation.new()
	anim.resource_name = clip
	anim.length = 1.0
	var height := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(height,^"Skeleton3D:Pelvis")
	var base := skeleton.get_bone_rest(skeleton.find_bone("Pelvis")).origin
	for key: Array in keys:
		var offset := Vector3.ZERO
		if key.size() > 2:
			offset = key[2] if key[2] is Vector3 else Vector3.UP * key[2]
		anim.position_track_insert_key(height,key[0],base + offset)
	for idx in skeleton.get_bone_count():
		var joint := skeleton.get_bone_name(idx)
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track,NodePath("Skeleton3D:"+joint))
		for key: Array in keys:
			var angles: Vector3 = key[1].get(String(joint),STANCE.get(String(joint),Vector3.ZERO))
			anim.rotation_track_insert_key(track,key[0],Basis.from_euler(angles * (PI/180)).get_rotation_quaternion())
	lib.add_animation(clip,anim)
