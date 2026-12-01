extends Node3D
## Original jointed court duelist. All action tracks use normalized one-second timelines.
## Combat owns the clock, including pauses, interruptions and recovery.
## The Skeleton body style dresses the same rig as an armoured low-poly skeleton.
@export var guard_variant := false
@export_enum("Sword", "Spear", "Javelin", "SwordShield") var equipment: int = 0
@export_enum("Duelist", "Skeleton", "Husk", "Ghoul", "Brute") var body_style: int = 0
## Held weapon. When empty, the equipment slot picks the matching default.
@export var weapon: SoulsWeapon
## Body plan and gait family: how it stands, walks, runs and which clips its actions use.
@export_enum("Human", "Zombie", "Ghoul", "Brute") var creature: int = 0
## Something carried in the left hand: &"torch" for the torch watchman (its flame and light
## ride on the hand, the torch is what strikes in a torch swing).
@export var offhand: StringName = &""
## A palette over the duelist's: &"double" is the hero's own shape in ash and soot; &"anxiety"
## and &"apathy" are the parts of him that sit by the fires.
@export var shade: StringName = &""

const MOTION: AnimationLibrary = preload("res://assets/animations/quaternius_humanoid.res")
## Retargeted CC0 clips: mocap roll, sprint, hit reactions, death, zombie and crouch gaits.
const EXTRA: AnimationLibrary = preload("res://assets/animations/quaternius_extra.res")
enum { HUMAN, ZOMBIE, GHOUL, BRUTE }
## Portion of a source clip mapped onto an action's 0..1 timeline.
const ClothCape = preload("res://scenes/characters/cloth_cape.gd")
const CLIP_WINDOWS := {
	&"mocap_roll": Vector2(0.0, 0.72), &"death": Vector2(0.0, 1.0), &"hit_knockback": Vector2(0.0, 1.0), &"hit_chest": Vector2(0.0, 1.0),
	&"zombie_scratch": Vector2(0.08, 0.86), &"melee_hook": Vector2(0.0, 1.0), &"punch_cross": Vector2(0.05, 0.9),
	&"sword_dash": Vector2(0.1, 0.85), &"spell_shoot": Vector2(0.0, 1.0), &"shield_dash": Vector2(0.05, 0.9),
}
## Heel strikes measured on each gait clip (left, right).
## Mocap strikes whose furthest reach is not where the combat clock cuts: [clip] = the clip
## phase of that reach (measured on the rig: the claw tip's distance ahead of the body).
const CLAW_PEAK := {&"zombie_scratch": 0.34}
## How far the planted foot travels back per gait cycle in each clip, in rig units (measured on
## the rig at full blend: the foot's speed against the body while it is down, over the cycle rate).
const STRIDES := {
	&"walk": 1.05, &"run": 4.6, &"sprint": 2.9, &"zombie_walk": 1.1, &"crouch_walk": 1.1,
}
## Limits of the stride warp: below, a stride too long for the speed shortens no further and the
## cadence slows; above, a stride too short lengthens no further and the cadence quickens.
const WARP_RANGE := Vector2(0.6, 1.3)
const CONTACTS := {
	&"walk": Vector2(0.04, 0.54), &"run": Vector2(0.15, 0.65), &"sprint": Vector2(0.15, 0.65),
	&"zombie_walk": Vector2(0.04, 0.54), &"crouch_walk": Vector2(0.04, 0.54),
}
## Phase shift aligning each gait clip to the canonical cycle (L mid-stance ~0.28, R ~0.78)
## so walk/run/sprint and crouch_walk/sprint blend in phase without leg cancellation.
const GAIT_PHASE_OFFSETS := {
	&"walk": 0.0, &"run": -0.15, &"sprint": -0.14,
	&"zombie_walk": 0.0, &"crouch_walk": 0.0,
}
const POSES = preload("res://scenes/characters/duelist_poses.gd")
const FireFx = preload("res://scenes/fx/fire_fx.gd")
## The torch held in the left hand: the hand's point along the torch (hand -Z) of the flame,
## and of the part that strikes.
const TORCH_HEAD := Vector3(0, -.035, -.56)
const TORCH_GRIP := Vector3(0, -.035, -.22)
## Where the torch is carried: low and forward on the walk, raised 25 cm when alert.
const TORCH_HOLD := [Vector3(-.3, 1.28, -.25), Vector3(-.1, .8, -.6), Vector3(-.7, -.6, .3)]
## Left-hand swings: the right hand's path mirrored across the body.
const LEFT_SWINGS := {&"torch_swing": &"light"}
const WeaponTrail = preload("res://scenes/combat/weapons/weapon_trail.gd")
const DEFAULT_WEAPONS: Array[SoulsWeapon] = [
	preload("res://scenes/combat/weapons/longsword.tres"),
	preload("res://scenes/combat/weapons/spear.tres"),
	preload("res://scenes/combat/weapons/javelin.tres"),
	preload("res://scenes/combat/weapons/longsword.tres"),
]
## Clips in which the blade cuts. The trail draws over the strike part of their timeline.
const STRIKE_CLIPS: Array[StringName] = [&"light", &"light_b", &"light_c", &"heavy", &"enemy_slash",
		&"diag_cut", &"rising_cut", &"sweep_cut", &"lunge_thrust", &"cleave", &"run_cleave", &"run_thrust",
		&"torch_swing", &"hook_drag", &"hook_flank",
		&"run_sweep", &"roll_thrust", &"roll_rise", &"jump_strike",
		&"enemy_thrust", &"stab", &"dash_slash", &"slam", &"zombie_scratch", &"melee_hook", &"punch_cross",
		&"spin_slash", &"leap_slam", &"keeper_delayed", &"keeper_lunge", &"keeper_leap"]
## Attack clips that borrow another clip's blade path.
const SWING_ALIAS := {
	&"enemy_slash": &"light", &"stab": &"enemy_thrust", &"light_c": &"enemy_thrust", &"cast": &"enemy_thrust",
	&"dash_slash": &"light", &"slam": &"heavy", &"nova": &"heavy", &"spin_slash": &"light", &"leap_slam": &"heavy",
	&"sweep_cut": &"light", &"lunge_thrust": &"enemy_thrust", &"cleave": &"heavy",
	&"run_cleave": &"heavy", &"run_thrust": &"enemy_thrust", &"run_sweep": &"light",
	&"roll_thrust": &"enemy_thrust", &"roll_rise": &"rising_cut", &"jump_strike": &"heavy",
	&"hook_flank": &"light",
	&"keeper_delayed": &"heavy", &"keeper_lunge": &"enemy_thrust", &"keeper_leap": &"heavy",
}
## Attacks that grow out of a run, a roll or a jump: blended in over longer, from the pose the
## body is in, so there is no cut between the movement and the blow.
const FLOWING_CLIPS: Array[StringName] = [&"run_cleave", &"run_thrust", &"run_sweep", &"roll_thrust",
		&"roll_rise", &"jump_strike"]
## Blade paths in skeleton space (metres, facing -Z, right hand on +X). Each key is
## [phase, sword-hand position, blade direction, elbow pole]. Phases follow the combat clock:
## windup ends at 0.44 and the cutting interval runs to 0.66, so the edge crosses the space
## in front of the body exactly while hits can land.
const SWINGS := {
	&"light": [
		[0.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
		[0.24, Vector3(0.44, 1.26, 0.04), Vector3(0.55, 0.45, 0.75), Vector3(0.6, -0.5, 0.6)],
		[0.44, Vector3(0.46, 1.12, -0.24), Vector3(0.96, 0.08, -0.3), Vector3(0.5, -0.8, 0.4)],
		[0.55, Vector3(0.14, 1.06, -0.46), Vector3(0.12, -0.04, -1.0), Vector3(0.3, -0.9, 0.3)],
		[0.66, Vector3(-0.22, 1.02, -0.36), Vector3(-0.95, -0.1, -0.3), Vector3(0.1, -0.9, 0.4)],
		[0.8, Vector3(-0.3, 0.98, -0.14), Vector3(-0.72, -0.22, 0.62), Vector3(0.2, -0.9, 0.4)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
	&"light_b": [
		[0.0, Vector3(-0.22, 0.98, -0.2), Vector3(-0.6, -0.2, -0.75), Vector3(0.3, -0.9, 0.4)],
		[0.24, Vector3(-0.2, 1.22, -0.06), Vector3(-0.7, 0.42, 0.56), Vector3(0.4, -0.8, 0.5)],
		[0.44, Vector3(-0.3, 1.1, -0.3), Vector3(-0.95, 0.06, -0.32), Vector3(0.3, -0.9, 0.4)],
		[0.55, Vector3(0.06, 1.04, -0.48), Vector3(0.04, -0.06, -1.0), Vector3(0.4, -0.9, 0.3)],
		[0.66, Vector3(0.42, 1.0, -0.34), Vector3(0.95, -0.12, -0.28), Vector3(0.7, -0.7, 0.3)],
		[0.8, Vector3(0.5, 0.96, -0.08), Vector3(0.68, -0.3, 0.62), Vector3(0.7, -0.6, 0.4)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
	&"heavy": [
		[0.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
		[0.22, Vector3(0.2, 1.5, 0.08), Vector3(0.05, 0.55, 0.83), Vector3(1.0, 0.0, 0.2)],
		[0.44, Vector3(0.16, 1.62, -0.18), Vector3(0.0, 1.0, 0.12), Vector3(1.0, -0.1, 0.1)],
		[0.55, Vector3(0.1, 1.3, -0.48), Vector3(0.0, 0.2, -1.0), Vector3(0.8, -0.5, 0.2)],
		[0.66, Vector3(0.06, 0.86, -0.5), Vector3(0.0, -0.74, -0.67), Vector3(0.6, -0.7, 0.3)],
		[0.82, Vector3(0.08, 0.72, -0.42), Vector3(0.02, -0.9, -0.42), Vector3(0.6, -0.7, 0.3)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
	# Tachi: from high over the right shoulder down across to the left hip.
	&"diag_cut": [
		[0.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
		[0.24, Vector3(0.36, 1.48, 0.02), Vector3(0.4, 0.8, 0.45), Vector3(0.9, -0.2, 0.3)],
		[0.44, Vector3(0.4, 1.42, -0.2), Vector3(0.55, 0.7, -0.45), Vector3(0.8, -0.4, 0.3)],
		[0.55, Vector3(0.12, 1.14, -0.48), Vector3(0.0, 0.05, -1.0), Vector3(0.5, -0.8, 0.3)],
		[0.66, Vector3(-0.22, 0.84, -0.36), Vector3(-0.75, -0.55, -0.35), Vector3(0.2, -0.9, 0.4)],
		[0.8, Vector3(-0.3, 0.8, -0.16), Vector3(-0.6, -0.6, 0.5), Vector3(0.2, -0.9, 0.4)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
	# Tachi: the return, from low on the left rising out past the right shoulder.
	&"rising_cut": [
		[0.0, Vector3(-0.3, 0.8, -0.16), Vector3(-0.6, -0.6, 0.5), Vector3(0.2, -0.9, 0.4)],
		[0.24, Vector3(-0.28, 0.76, -0.08), Vector3(-0.7, -0.5, 0.5), Vector3(0.3, -0.9, 0.4)],
		[0.44, Vector3(-0.3, 0.82, -0.32), Vector3(-0.8, -0.45, -0.4), Vector3(0.3, -0.9, 0.3)],
		[0.55, Vector3(0.06, 1.06, -0.5), Vector3(0.0, 0.1, -1.0), Vector3(0.5, -0.8, 0.3)],
		[0.66, Vector3(0.4, 1.34, -0.32), Vector3(0.7, 0.6, -0.3), Vector3(0.8, -0.5, 0.3)],
		[0.8, Vector3(0.42, 1.42, -0.06), Vector3(0.5, 0.7, 0.5), Vector3(0.9, -0.3, 0.3)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
	# The ash hooker's drag: both hands high on the right, the hook's point up and forward; then
	# the pole drawn down and across to the left, the hook pulled in toward the body.
	&"hook_drag": [
		[0.0, Vector3(0.1, 0.96, -0.32), Vector3(0.05, 0.62, -0.78), Vector3(0.8, -0.6, 0.2)],
		[0.3, Vector3(0.3, 1.45, 0.0), Vector3(0.35, 0.75, -0.55), Vector3(0.9, -0.3, 0.2)],
		[0.44, Vector3(0.32, 1.5, -0.1), Vector3(0.3, 0.7, -0.65), Vector3(0.9, -0.3, 0.2)],
		[0.55, Vector3(0.12, 1.15, -0.42), Vector3(-0.05, 0.05, -1.0), Vector3(0.7, -0.6, 0.2)],
		[0.66, Vector3(-0.1, 0.95, -0.2), Vector3(-0.35, -0.35, -0.85), Vector3(0.5, -0.8, 0.3)],
		[0.82, Vector3(-0.12, 0.92, -0.12), Vector3(-0.3, -0.4, -0.85), Vector3(0.5, -0.8, 0.3)],
		[1.0, Vector3(0.1, 0.96, -0.32), Vector3(0.05, 0.62, -0.78), Vector3(0.8, -0.6, 0.2)],
	],
	&"enemy_thrust": [
		[0.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
		[0.3, Vector3(0.32, 1.1, 0.22), Vector3(0.04, 0.06, -1.0), Vector3(0.6, -0.8, 0.3)],
		[0.44, Vector3(0.34, 1.12, 0.26), Vector3(0.03, 0.05, -1.0), Vector3(0.6, -0.8, 0.3)],
		[0.56, Vector3(0.12, 1.14, -0.5), Vector3(0.0, 0.0, -1.0), Vector3(0.6, -0.8, 0.2)],
		[0.7, Vector3(0.1, 1.12, -0.52), Vector3(0.0, -0.02, -1.0), Vector3(0.6, -0.8, 0.2)],
		[1.0, Vector3(0.22, 0.98, -0.3), Vector3(0.12, 0.5, -1.0), Vector3(0.7, -0.6, 0.3)],
	],
}
## Two-handed guard: both fists stacked on the grip in front of the navel.
const TWO_HAND_STANCE := [Vector3(0.1, 0.96, -0.32), Vector3(0.05, 0.62, -0.78), Vector3(0.8, -0.6, 0.2)]
## Out of a fight a greatsword or a maul rests on the right shoulder: the hand low in front of
## the chest, the blade or haft laid back over the shoulder, the off hand free.
const SHOULDER_CARRY := [Vector3(0.2, 1.2, -0.27), Vector3(0.08, 0.6, 0.8), Vector3(0.85, -0.5, -0.1)]

## Set by the body controller: true while locked on, guarding or fighting. Heavy two-handers
## come off the shoulder into the two-handed stance.
var guard_up := true
## Bend and spread the legs under the normal gait after a boss changes stance.
var wide_stance := 0.0
## Role family identifier (set by guard.gd; &"hero" for the player) and equipped load ratio 0..1+.
var role_name: StringName = &""
var load_weight := 0.4
## True while the owning CharacterBody3D is grounded (set by player.gd / guard.gd).
var on_floor := true
var show_strike_trail := true
var _carry := 0.0
var _pelvis_y_corr := 0.0
var _pelvis_y_ready := false
var _pelvis_x_corr := 0.0
var _pelvis_roll_corr := 0.0
## Slow mean of the chest's and head's side tilt (the held lean, as against the sway).
var _chest_tilt_mean := NAN
var _head_tilt_mean := NAN
var _ik_drop_smooth := 0.0
var _clip_pelvis_roll_deg := 0.0
var _proc_pelvis_roll_deg := 0.0
var _ground_speed := 0.0
var _loco_run_weight := 0.0
var _loco_moving := 0.0
var _loco_speed := 0.0
var _loco_active := false
var _prev_moving := false
var _stop_settle := 0.0
var _stop_settle_dur := 0.1
var _stop_side := 1.0
var _turn_accum := 0.0
var _turn_release_side := ""
var _foot_support := {"L": 1.0, "R": 1.0}
var _foot_phase := {"L": &"stance", "R": &"stance"}

@onready var skeleton: Skeleton3D = $Skeleton3D
@onready var player: AnimationPlayer = $AnimationPlayer

var gait_clock := 0.0
var breath_clock := 0.0
var stride := Vector2.ZERO
## Ground speed (m/s) that a motion of 1 stands for, for a rig of world scale 1. Cadence and stride
## come from the real speed: the planted foot keeps pace with the ground (see _locomote).
var gait_reference := 4.5
static var _THIGH_MEANS := {}
var _last_yaw := NAN
var _turning := 0.0
## 0..1: how hard the body is driving off from a slower pace (forward acceleration, held for the
## first steps): short quick steps, the trunk pitched forward, arms pumping.
var drive := 0.0
var _was_still := true
## Individual traits of a foe (see individualize()); empty for the hero.
var _traits := {}
var _rng := RandomNumberGenerator.new()
## World point the head turns to (the hero, for a foe that sees him); INF for none.
var look_target := Vector3.INF
## 0..1: the off hand raising a flask to the mouth (the hero drinking, scenes/player/player.gd).
var drink := 0.0
## The drinking arm at full lift (Euler offsets on the left shoulder and elbow, picked by eye).
const DRINK_ARM := Vector3(1.2, 0.3, 0.4)
const DRINK_ELBOW := Vector3(1.7, 0.0, 0.9)
var _flask: MeshInstance3D
var _look := Vector2.ZERO
var _glance := Vector2.ZERO
var _glance_timer := 2.0
var _twitch := Vector3.ZERO
var _twitch_bone := &"Head"
var _twitch_timer := 2.0
const SECONDARY_DISTANCE := 28.0
var _secondary_elapsed := 0.0
var _bad_stance := 0.0
var _body_clock := 0.0
var _pose_ik_usec := 0
@onready var _perf := get_node_or_null(^"/root/Perf")
## The last blow taken: the direction it pushed the body (local: x right, y forward), what it
## did, and how long ago. A blow that does not break poise only jolts the chest and the near
## shoulder for 4-8 ticks; a reaction leans the body away from where the blow came from.
var _react_away := Vector2.ZERO
var _react_outcome := &""
var _react_weight := 0.0
var _react_age := 99.0
## Gestures this body makes in a pause (the shieldbearer's strap, a look round a corner, a husk
## settling on its good leg), set by the body's controller from its role.
var accent_kinds: Array[StringName] = []
var _accent: StringName = &""
var _accent_age := 99.0
var _accent_in := 4.0
var _accent_weight := 0.0
var _accent_side := 1.0
## Stride warp last applied to the thighs (1 = the clip's own swing).
var stride_warp := 1.0
var blend_start: Array[Quaternion] = []
var blend_pelvis := Vector3.ZERO
var blend_remaining := 0.0
var blend_duration := 0.09
var last_clip: StringName = &""
var lean := Vector2.ZERO
## 0..1 skid on a hard reversal: heels dig in, chest leans back.
var skid := 0.0
var _dip := 0.0
var _last_velocity := Vector3.ZERO
var cloth: StandardMaterial3D
var trim: StandardMaterial3D
var iron: StandardMaterial3D
var leather: StandardMaterial3D
var linen: StandardMaterial3D
var blade: StandardMaterial3D
var bone: StandardMaterial3D
var void_black: StandardMaterial3D

var _weapon_root: Node3D
var _blade_base: Marker3D
var _blade_tip: Marker3D
var _trail: MeshInstance3D
var _jaw: Node3D
var _weapon_dropped := false
var _club: MeshInstance3D
var _club_rest := Transform3D.IDENTITY
var _body_points: Array = []
var _ground_settled := false
var _ground_drop := 0.0
var _ground_cape := Quaternion.IDENTITY
var _steps: AudioStreamPlayer3D
const STEP_TAKES := ["step_0", "step_1", "step_2", "step_3", "step_4"]
static var _step_streams: Array[AudioStream] = []
static var _shared_library: AnimationLibrary

func _ready() -> void:
	cloth = _material("875339" if guard_variant else "276258")
	trim = _material("ce9c65" if guard_variant else "d0aa68", 0.32)
	iron = _material("94715e" if guard_variant else "71818a", 0.48)
	leather = _material("3d3132")
	linen = _material("a08a72" if guard_variant else "9ab3ab")
	blade = _material("d5ddd6", 0.45)
	bone = _material("d8cfb4")
	bone.roughness = 0.88
	void_black = _material("0b0a0d")
	if shade == &"anxiety":
		# Anxiety: the hero's shape washed pale and cold, a sickly yellow at the edges.
		cloth = _material("b9bcc4")
		trim = _material("d6c169", 0.4)
		iron = _material("8d939c", 0.5)
		linen = _material("e2e0d8")
	if shade == &"apathy":
		# Apathy: the hero's shape gone ashen and dull, grey on grey, nothing catching the light.
		cloth = _material("5f5d5a")
		trim = _material("7a766e", 0.2)
		iron = _material("55585d", 0.3)
		linen = _material("8c8881")
	if shade == &"fear":
		# Fear: the hero's shape gone cold, deep night blue with a pale frost on the metal.
		cloth = _material("27355a")
		trim = _material("7f9bd0", 0.4)
		iron = _material("4b5b7c", 0.5)
		linen = _material("a3b6da")
	if shade == &"double":
		cloth = _material("23212a")
		trim = _material("7d7468", 0.4)
		iron = _material("3e4249", 0.5)
		linen = _material("4c4852")
	match body_style:
		1:
			cloth = _material("5a2a26" if guard_variant else "1f4a4c")
			iron = _material("767b82", 0.5)
			trim = _material("8a6a3c", 0.4)
			_dress_skeleton()
		2:
			_dress_husk()
		3:
			_dress_ghoul()
		4:
			_dress_brute()
		_:
			_dress()
	_steps = AudioStreamPlayer3D.new()
	_steps.name = "Steps"
	if _step_streams.is_empty():
		for take: String in STEP_TAKES:
			_step_streams.append(load("res://assets/audio/sfx/%s.wav" % take))
	var takes := AudioStreamRandomizer.new()
	for stream: AudioStream in _step_streams:
		takes.add_stream(-1, stream)
	takes.random_pitch = 1.08
	takes.random_volume_offset_db = 2.0
	_steps.stream = takes
	_steps.bus = &"SFX"
	_steps.volume_db = -9.0
	_steps.unit_size = 4.0
	_steps.max_distance = 22.0
	_steps.max_polyphony = 3
	add_child(_steps)
	_trail = WeaponTrail.new()
	_trail.name = "BladeTrail"
	add_child(_trail)
	set_weapon(weapon if weapon != null else DEFAULT_WEAPONS[equipment])
	if offhand == &"torch":
		_build_torch()
	if _shared_library == null:
		_shared_library = POSES.create(skeleton)
		for clip in EXTRA.get_animation_list():
			_shared_library.add_animation(clip, EXTRA.get_animation(clip))
	player.add_animation_library(&"", _shared_library)
	apply_motion(&"locomotion", 0.0, Vector2.ZERO, 0.0)

func _material(html: String, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(html)
	mat.metallic = metal
	mat.roughness = clampf(0.64 - metal * 0.65, 0.22, 0.72)
	mat.metallic_specular = clampf(0.68 + metal * 0.30, 0.5, 0.95)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	# Light-coloured Fresnel rim so purple grave fires and orange torches visibly catch
	# character & mob silhouettes (armor, cloaks, blades) in the light's exact hue.
	mat.rim_enabled = true
	mat.rim = 0.45 + metal * 0.25
	mat.rim_tint = 0.15
	return mat

func _part(joint: String, label: String, mesh: Mesh, mat: Material, offset: Vector3,
		angles := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = mat
	(parent if parent != null else skeleton.get_node(joint)).add_child(part)
	part.position = offset
	part.rotation_degrees = angles
	return part

## Faceted loft. Each cross section is (height, half width, half depth, depth offset).
func _loft(joint: String, label: String, mat: Material, sections: Array, sides := 8,
		offset := Vector3.ZERO, angles := Vector3.ZERO, parent: Node3D = null,
		capped := true) -> MeshInstance3D:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_smooth_group(-1)
	var rings: Array[PackedVector3Array] = []
	for section: Vector4 in sections:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * (i + (0.0 if sides == 4 else 0.5)) / sides
			ring.append(Vector3(sin(angle) * section.y, section.x,
					cos(angle) * section.z + section.w))
		rings.append(ring)
	for j in range(rings.size() - 1):
		for i in sides:
			var n := (i + 1) % sides
			for p: Vector3 in [rings[j][i], rings[j + 1][i], rings[j][n],
					rings[j][n], rings[j + 1][i], rings[j + 1][n]]:
				builder.add_vertex(p)
	if capped:
		for i in range(1, sides - 1):
			for p: Vector3 in [rings[0][0], rings[0][i], rings[0][i + 1],
					rings[-1][0], rings[-1][i + 1], rings[-1][i]]:
				builder.add_vertex(p)
	builder.generate_normals()
	return _part(joint, label, builder.commit(), mat, offset, angles, parent)

func _box(joint: String, label: String, size: Vector3, mat: Material, offset: Vector3,
		angles := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(joint, label, mesh, mat, offset, angles, parent)

func _dress() -> void:
	_loft("Pelvis", "SplitTunic", cloth, [Vector4(-.21,.26,.18,.015),
			Vector4(-.02,.22,.15,0), Vector4(.1,.20,.14,0)])
	_loft("Chest", "Cuirass", iron, [Vector4(-.10,.20,.14,0), Vector4(.06,.245,.165,0),
			Vector4(.22,.30,.18,-.015), Vector4(.28,.18,.125,0)])
	_loft("Pelvis","WaistBelt",leather,[Vector4(.017,.222,.157,0),Vector4(.095,.212,.157,0)])
	_box("Pelvis","Clasp",Vector3(.08,.056,.028),trim,Vector3(.025,.057,-.153))
	_box("Chest","Baldric", Vector3(.063,.41,.032),leather,Vector3(0,.11,-.16), Vector3(-5,0,-33))
	_loft("Chest","Gorget",trim,[Vector4(.24,.18,.145,0),Vector4(.30,.16,.14,0)])
	_loft("Cape","FoldedMantle",cloth,[Vector4(-.56,.25,.046,.19),
			Vector4(-.42,.284,.068,.158), Vector4(-.17,.294,.10,.085),
			Vector4(-.02,.323,.145,.02), Vector4(.046,.17,.11,0)])
	for side in [-1,1]:
		var s := "L" if side < 0 else "R"
		_loft("Thigh"+s,"Leggings",leather,[Vector4(-.375,.09,.09,0),
				Vector4(-.09,.13,.125,0),Vector4(.05,.115,.11,0)])
		_loft("Shin"+s,"Greave",iron,[Vector4(-.32,.072,.072,0),
				Vector4(-.13,.096,.109,.014),Vector4(-.025,.09,.107,-.008),
				Vector4(.031,.058,.065,0)])
		_loft("Foot"+s,"Boot",leather,[Vector4(-.076,.105,.179,-.046),
				Vector4(-.036,.103,.176,-.044),Vector4(.085,.077,.082,.012)])
		_loft("Arm"+s,"Sleeve",cloth,[Vector4(-.268,.065,.068,0),
				Vector4(-.058,.104,.095,0), Vector4(.033,.093,.087,0)])
		var broad := 1.22 if side < 0 or guard_variant else 1.0
		_loft("Arm"+s,"Pauldron",iron,[Vector4(-.09,.119*broad,.114,0),
				Vector4(-.03,.125*broad,.129,0),Vector4(.065,.097*broad,.094,0),
				Vector4(.093,.052,.050,0)])
		_loft("Elbow"+s,"Gauntlet",iron,[Vector4(-.22,.060,.058,0),
				Vector4(-.092,.083,.078,0),Vector4(.012,.066,.063,0)])
		_loft("Hand"+s,"Glove",leather,[Vector4(-.083,.051,.050,-.006),
				Vector4(-.021,.068,.068,0),Vector4(.025,.061,.054,0)])
	if guard_variant:
		_loft("Head","Helm",iron,[Vector4(-.03,.154,.145,0),Vector4(.105,.177,.167,0),
				Vector4(.22,.15,.144,.009),Vector4(.29,.044,.065,.016)])
		_loft("Head","HelmetBrim",trim,[Vector4(.112,.185,.182,0),Vector4(.149,.181,.178,0)])
		_box("Head","VisorSlot",Vector3(.216,.032,.018),leather,Vector3(0,.088,-.151))
		_box("Head","Nasal",Vector3(.031,.11,.026),iron,Vector3(0,.07,-.167))
	else:
		_loft("Head","Hood",cloth,[Vector4(-.04,.173,.166,.012),Vector4(.105,.183,.182,.008),
				Vector4(.205,.145,.160,.035),Vector4(.259,.060,.09,.078)])
		_loft("Head","ShadowedFace",leather,[Vector4(-.009,.082,.029,0),
				Vector4(.092,.125,.036,0),Vector4(.162,.096,.031,0)],6,Vector3(0,0,-.145))
		_loft("Head","Scarf",linen,[Vector4(-.043,.151,.149,-.013),
				Vector4(.017,.149,.157,-.016),Vector4(.042,.140,.15,-.015)])
	if equipment == 3:
		_loft("ElbowL","Shield",iron,[Vector4(-.45,.026,.034,0),Vector4(-.28,.185,.056,0),
				Vector4(.085,.221,.063,0),Vector4(.155,.171,.055,0)],6,Vector3(-.065,-.065,-.09))
		_box("ElbowL","ShieldSpine",Vector3(.035,.46,.025),trim,Vector3(-.065,-.17,-.15))

## Low-poly armoured skeleton: bare bone where the armour has rotted away.
## Bones run along -Y from each joint; the character faces -Z.
func _dress_skeleton() -> void:
	var rusted := _material("4a4440", 0.35)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.62, 0.98, 0.92)
	# Pelvis, lumbar spine and a hanging tasset skirt.
	_loft("Pelvis","HipBone",bone,[Vector4(-.07,.07,.06,0),Vector4(-.02,.15,.09,0),
			Vector4(.05,.17,.085,.01),Vector4(.08,.09,.06,0)],6)
	for i in 4:
		_box("Pelvis","Lumbar%d" % i,Vector3(.062,.034,.058),bone,Vector3(0,.10 + i * .045,.035))
	_loft("Pelvis","WarBelt",leather,[Vector4(.0,.185,.115,0),Vector4(.06,.18,.112,0)],8)
	_box("Pelvis","BeltBuckle",Vector3(.07,.06,.025),trim,Vector3(0,.03,-.118))
	for side in [-1.0, 1.0]:
		_box("Pelvis","Tasset",Vector3(.15,.2,.03),rusted,Vector3(side * .1,-.08,-.12),Vector3(-9,0,side * 7))
	_box("Pelvis","Loincloth",Vector3(.13,.32,.02),cloth,Vector3(0,-.13,-.125),Vector3(-4,0,0))
	# Ribcage below a half cuirass; sternum and thoracic spine.
	for i in 4:
		var h := -.06 + i * .055
		var w := .13 + i * .022
		var rib := _loft("Chest","Rib%d" % i,bone,[Vector4(h,w,w * .72,0),
				Vector4(h + .022,w - .004,w * .72 - .004,0)],10,Vector3.ZERO,Vector3.ZERO,null,false)
		rib.material_override = _double_sided(bone)
	_box("Chest","Sternum",Vector3(.04,.2,.03),bone,Vector3(0,.04,-.115))
	for i in 5:
		_box("Chest","Thoracic%d" % i,Vector3(.05,.04,.05),bone,Vector3(0,-.07 + i * .065,.1))
	_loft("Chest","HalfCuirass",iron,[Vector4(.11,.19,.14,-.01),Vector4(.19,.215,.15,-.012),
			Vector4(.26,.16,.12,0)],8)
	_loft("Chest","Gorget",rusted,[Vector4(.26,.15,.12,0),Vector4(.32,.11,.1,0)],8)
	_box("Chest","Strap",Vector3(.05,.4,.025),leather,Vector3(.02,.1,-.13),Vector3(0,0,-38))
	# Torn mantle: simulated cloth hanging from the shoulders.
	var mantle := ClothCape.new()
	mantle.name = "ClothCape"
	mantle.rig_skeleton = skeleton
	mantle.material_override = _double_sided(cloth)
	add_child(mantle)
	_loft("Cape","MantleCollar",cloth,[Vector4(-.02,.2,.07,.07),Vector4(.04,.15,.06,.05)],8)
	for side in [-1, 1]:
		var s := "L" if side < 0 else "R"
		# Femur with hip ball and knee knob, kneecap, shin bones behind a front greave.
		_loft("Thigh"+s,"Femur",bone,[Vector4(-.37,.05,.048,0),Vector4(-.33,.03,.03,0),
				Vector4(-.06,.027,.027,0),Vector4(.0,.048,.048,0)],6)
		_box("Shin"+s,"Kneecap",Vector3(.06,.06,.035),bone,Vector3(0,-.005,-.045))
		_loft("Shin"+s,"Tibia",bone,[Vector4(-.33,.03,.03,0),Vector4(-.04,.026,.026,0),
				Vector4(.0,.042,.04,0)],6)
		_loft("Shin"+s,"FrontGreave",iron,[Vector4(-.31,.06,.035,-.03),
				Vector4(-.16,.075,.05,-.035),Vector4(-.05,.07,.045,-.03)],6)
		_loft("Foot"+s,"Sabaton",iron,[Vector4(-.076,.085,.16,-.046),
				Vector4(-.03,.083,.155,-.044),Vector4(.06,.06,.07,.01)],6)
		# Humerus, paired forearm bones, bony hand.
		_loft("Arm"+s,"Humerus",bone,[Vector4(-.25,.042,.04,0),Vector4(-.22,.024,.024,0),
				Vector4(-.04,.026,.026,0),Vector4(.03,.05,.05,0)],6)
		for k in [-1.0, 1.0]:
			_loft("Elbow"+s,"Forearm",bone,[Vector4(-.2,.017,.017,0),Vector4(-.02,.02,.02,0)],
					5,Vector3(k * .02,0,0))
		_box("Hand"+s,"Palm",Vector3(.07,.06,.035),bone,Vector3(0,-.04,0))
		for f in 3:
			_box("Hand"+s,"Finger%d" % f,Vector3(.017,.05,.017),bone,
					Vector3(-.022 + f * .022,-.085,-.012),Vector3(-35,0,0))
	# Asymmetric armour: heavy left pauldron, right vambrace on the sword arm.
	_loft("ArmL","Pauldron",iron,[Vector4(-.12,.15,.13,0),Vector4(-.04,.16,.15,0),
			Vector4(.06,.125,.12,0),Vector4(.11,.06,.06,0)],7)
	_loft("ArmL","PauldronLame",rusted,[Vector4(-.17,.13,.12,0),Vector4(-.11,.14,.135,0)],7)
	_loft("ArmR","ShoulderCap",rusted,[Vector4(-.06,.08,.075,0),Vector4(.06,.075,.07,0),
			Vector4(.09,.04,.04,0)],6)
	_loft("ElbowR","Vambrace",iron,[Vector4(-.19,.045,.045,0),Vector4(-.06,.058,.056,0),
			Vector4(-.01,.05,.05,0)],6)
	# Skull: cranium, cheekbones, sockets with pale embers, a loose jaw; open kettle helm.
	for i in 2:
		_box("Head","Neck%d" % i,Vector3(.045,.035,.045),bone,Vector3(0,-.07 + i * .045,.02))
	_loft("Head","Cranium",bone,[Vector4(.0,.085,.1,-.005),Vector4(.07,.118,.13,0),
			Vector4(.16,.115,.128,.008),Vector4(.235,.06,.075,.015)],8)
	_box("Head","Maxilla",Vector3(.13,.06,.08),bone,Vector3(0,.035,-.07))
	for side in [-1.0, 1.0]:
		_box("Head","Socket",Vector3(.05,.042,.03),void_black,Vector3(side * .045,.098,-.112))
		_box("Head","Ember",Vector3(.014,.014,.01),glow,Vector3(side * .045,.096,-.13))
		_box("Head","Cheekbone",Vector3(.035,.025,.05),bone,Vector3(side * .07,.06,-.08))
	_box("Head","NasalCavity",Vector3(.022,.03,.02),void_black,Vector3(0,.058,-.118))
	_jaw = Node3D.new()
	_jaw.name = "JawPivot"
	skeleton.get_node("Head").add_child(_jaw)
	_jaw.position = Vector3(0,.03,-.01)
	_box("Head","Jaw",Vector3(.11,.035,.1),bone,Vector3(0,-.03,-.065),Vector3.ZERO,_jaw)
	_box("Head","Teeth",Vector3(.09,.014,.012),bone,Vector3(0,-.01,-.11),Vector3.ZERO,_jaw)
	_loft("Head","KettleHelm",iron,[Vector4(.13,.128,.138,.005),Vector4(.2,.125,.135,.008),
			Vector4(.275,.07,.08,.012),Vector4(.3,.02,.02,.012)],8)
	_loft("Head","HelmBrim",rusted,[Vector4(.125,.2,.21,.01),Vector4(.145,.19,.2,.01)],8)
	if equipment == 3:
		_loft("ElbowL","Shield",rusted,[Vector4(-.45,.026,.034,0),Vector4(-.28,.185,.056,0),
				Vector4(.085,.221,.063,0),Vector4(.155,.171,.055,0)],6,Vector3(-.065,-.065,-.09))
		_box("ElbowL","ShieldBoss",Vector3(.07,.07,.04),iron,Vector3(-.065,-.17,-.16))

## Tapered limb along -Y from a joint: (length, top radius, bottom radius).
func _limb(joint: String, label: String, mat: Material, length: float, top: float, bottom: float,
		sides := 6, offset := Vector3.ZERO) -> MeshInstance3D:
	return _loft(joint, label, mat, [Vector4(-length, bottom, bottom, 0), Vector4(-length * 0.5, (top + bottom) * 0.55, (top + bottom) * 0.5, 0),
			Vector4(0.02, top, top, 0)], sides, offset)

func _ember() -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.48, 0.18)
	return glow

## Ash Husk: a burned corpse walking, ember cracks under grey skin, rags, a hanging jaw.
func _dress_husk() -> void:
	var skin := _material("6b7461")
	var rags := _material("4a3a30")
	var glow := _ember()
	_loft("Pelvis","Hips",skin,[Vector4(-.08,.15,.1,0),Vector4(.08,.16,.1,0)],6)
	_loft("Pelvis","Rags",rags,[Vector4(-.3,.2,.14,.01),Vector4(-.02,.17,.12,0),Vector4(.08,.16,.11,0)],5)
	_loft("Chest","Torso",skin,[Vector4(-.1,.15,.11,0),Vector4(.1,.2,.13,.01),Vector4(.26,.17,.11,.02)],6)
	for i in 3:
		_box("Chest","Rib%d" % i,Vector3(.11,.018,.03),bone,Vector3(-.09,.02 + i * .05,-.12))
	for k in 5:
		_box("Chest","Crack%d" % k,Vector3(.02,.07,.01),glow,Vector3(-.06 + k * .045,.06 + (k % 2) * .06,-.128),Vector3(0,0,20 - k * 9))
	_loft("Head","Skull",skin,[Vector4(-.02,.09,.1,0),Vector4(.1,.11,.12,0),Vector4(.2,.08,.09,.01)],6)
	for side in [-1.0, 1.0]:
		_box("Head","Socket",Vector3(.045,.035,.02),void_black,Vector3(side * .04,.09,-.11))
		_box("Head","Ember",Vector3(.012,.012,.01),glow,Vector3(side * .04,.088,-.122))
	_jaw = Node3D.new()
	skeleton.get_node("Head").add_child(_jaw)
	_jaw.position = Vector3(0,.03,-.02)
	_box("Head","Jaw",Vector3(.1,.03,.09),skin,Vector3(0,-.03,-.06),Vector3.ZERO,_jaw)
	for i in 3:
		_box("Cape","Tatter%d" % i,Vector3(.12,.4 + i * .08,.015),rags,Vector3(-.12 + i * .12,-.2,.14),Vector3(5,0,(i - 1) * 9))
	for side in ["L","R"]:
		_limb("Thigh"+side,"Thigh",skin,.37,.075,.055)
		_limb("Shin"+side,"Shin",skin,.33,.055,.045)
		_loft("Foot"+side,"Foot",skin,[Vector4(-.07,.05,.13,-.04),Vector4(.03,.045,.06,0)],5)
		_limb("Arm"+side,"Upper",skin,.25,.055,.042)
		_limb("Elbow"+side,"Fore",skin,.21,.042,.035)
		_box("Hand"+side,"Hand",Vector3(.06,.09,.03),skin,Vector3(0,-.05,0))
		for f in 3:
			_box("Hand"+side,"Finger%d" % f,Vector3(.012,.07,.012),bone,Vector3(-.02 + f * .02,-.12,-.01),Vector3(-20,0,0))

## Cinder Crawler: thin, charcoal, ridged spine, an eyeless head split by a glowing mouth.
func _dress_ghoul() -> void:
	var skin := _material("2b2528")
	var glow := _ember()
	_loft("Pelvis","Hips",skin,[Vector4(-.06,.12,.09,0),Vector4(.08,.11,.08,0)],5)
	_loft("Chest","Torso",skin,[Vector4(-.1,.11,.09,0),Vector4(.12,.15,.11,0),Vector4(.26,.12,.09,0)],6)
	for i in 5:
		_loft("Chest","Spine%d" % i,bone,[Vector4(0,.025,.025,0),Vector4(.12 - i * .012,.001,.001,0)],4,
				Vector3(0,-.06 + i * .07,.1),Vector3(-55,0,0))
	_loft("Head","Skull",skin,[Vector4(-.02,.075,.09,0),Vector4(.07,.085,.13,-.03),Vector4(.14,.05,.1,-.05)],6)
	_box("Head","Maw",Vector3(.1,.016,.02),glow,Vector3(0,.04,-.15))
	for side in ["L","R"]:
		_limb("Thigh"+side,"Thigh",skin,.37,.05,.035)
		_limb("Shin"+side,"Shin",skin,.33,.035,.03)
		_loft("Foot"+side,"Foot",skin,[Vector4(-.07,.04,.12,-.04),Vector4(.02,.035,.05,0)],4)
		_limb("Arm"+side,"Upper",skin,.26,.04,.03)
		_limb("Elbow"+side,"Fore",skin,.22,.03,.025)
		_box("Hand"+side,"Palm",Vector3(.05,.06,.025),skin,Vector3(0,-.04,0))
		for f in 3:
			_loft("Hand"+side,"Talon%d" % f,bone,[Vector4(-.2,.001,.001,0),Vector4(0,.012,.012,0)],4,
					Vector3(-.018 + f * .018,-.07,-.01),Vector3(-15,0,0))

## Ashbound Brute: a hulking mutant, one arm swallowed by a club of ash rock with ember veins.
func _dress_brute() -> void:
	var hide := _material("7a5f50")
	var rock := _material("3b3436")
	var glow := _ember()
	_loft("Pelvis","Hips",hide,[Vector4(-.1,.24,.17,0),Vector4(.1,.26,.18,0)],7)
	_loft("Pelvis","Belt",iron,[Vector4(.02,.27,.19,0),Vector4(.08,.27,.19,0)],7)
	_loft("Chest","Torso",hide,[Vector4(-.1,.26,.19,0),Vector4(.1,.36,.26,.02),Vector4(.26,.34,.24,.05),Vector4(.36,.2,.16,.06)],7)
	for k in 6:
		_box("Chest","Vein%d" % k,Vector3(.02,.12,.01),glow,Vector3(-.15 + k * .06,.08 + (k % 3) * .04,-.24 - (k % 2) * .01),
				Vector3(0,0,-25 + k * 10))
	_loft("Head","Head",hide,[Vector4(-.04,.085,.09,-.02),Vector4(.06,.09,.1,-.02),Vector4(.14,.06,.07,0)],6)
	for side in [-1.0, 1.0]:
		_box("Head","Eye",Vector3(.02,.015,.01),glow,Vector3(side * .035,.05,-.12))
	for side in ["L","R"]:
		_limb("Thigh"+side,"Thigh",hide,.37,.12,.09,7)
		_limb("Shin"+side,"Shin",hide,.33,.09,.075,7)
		_loft("Foot"+side,"Foot",hide,[Vector4(-.07,.08,.16,-.04),Vector4(.03,.07,.08,0)],5)
	_limb("ArmL","Upper",hide,.26,.11,.08,7)
	_limb("ElbowL","Fore",hide,.22,.08,.07,7)
	_box("HandL","Fist",Vector3(.13,.12,.11),hide,Vector3(0,-.06,0))
	_limb("ArmR","Upper",hide,.26,.14,.11,7)
	_limb("ElbowR","Growth",rock,.22,.13,.16,6)
	_club = _loft("HandR","Club",rock,[Vector4(-.38,.06,.06,0),Vector4(-.2,.2,.18,0),Vector4(.02,.15,.14,0)],6)
	for k in 4:
		_box("HandR","Seam%d" % k,Vector3(.02,.2,.012),glow,Vector3(-.1 + k * .07,-.18,-.17 + (k % 2) * .02),Vector3(0,0,15 - k * 10), _club)
	_club_rest = _club.transform

func _double_sided(source: StandardMaterial3D) -> StandardMaterial3D:
	var mat := source.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## Rebuilds the held weapon. Grip along hand local -Z; the right hand closes below the guard.
## Nothing in the hand (the hero before he picks a weapon): the weapon is built but not shown.
var hand_empty := false:
	set(value):
		hand_empty = value
		if _weapon_root != null:
			_weapon_root.visible = not value


func set_weapon(next: SoulsWeapon) -> void:
	weapon = next
	if _weapon_root != null:
		if _weapon_root.get_parent() != null:
			_weapon_root.get_parent().remove_child(_weapon_root)
		_weapon_root.queue_free()
	_weapon_root = Node3D.new()
	_weapon_root.name = "Weapon"
	skeleton.get_node("HandR").add_child(_weapon_root)
	_weapon_root.position = Vector3(0, -.035, 0)
	_weapon_root.visible = not hand_empty
	var length := weapon.blade_length
	var guard := 0.0
	var along_fingers := false
	match weapon.form:
		SoulsWeapon.Form.CLAW:
			# Claws, fists and bone growths: the "edge" runs along the fingers (hand -Y).
			along_fingers = true
		SoulsWeapon.Form.DAGGER:
			guard = .06
			_box("","Grip",Vector3(.03,.034,weapon.grip_length),leather,Vector3(0,0,weapon.grip_length*.5-.06),Vector3.ZERO,_weapon_root)
			_box("","Knuckle",Vector3(.11,.03,.03),bone,Vector3(0,0,-guard+.01),Vector3.ZERO,_weapon_root)
			_loft("","Shiv",bone,[Vector4(0,.026,.012,0),Vector4(length*.6,.02,.009,0),Vector4(length,.001,.001,0)],
					4,Vector3(0,0,-guard),Vector3(-90,0,0),_weapon_root)
		SoulsWeapon.Form.KATANA:
			guard = .12
			_box("","Wrap",Vector3(.032,.036,weapon.grip_length),leather,Vector3(0,0,-.11+weapon.grip_length*.5),Vector3.ZERO,_weapon_root)
			_loft("","Tsuba",trim,[Vector4(0,.055,.05,0),Vector4(.012,.055,.05,0)],8,Vector3(0,0,-guard+.01),Vector3(-90,0,0),_weapon_root)
			# A shallow curve: each section steps toward the spine as it nears the point.
			_loft("","Blade",blade,[Vector4(0,.026,.012,0),Vector4(length*.35,.025,.011,.012),
					Vector4(length*.7,.023,.01,.03),Vector4(length*.92,.018,.008,.048),Vector4(length,.001,.001,.056)],
					4,Vector3(0,0,-guard),Vector3(-90,0,0),_weapon_root)
		SoulsWeapon.Form.HAMMER:
			# A maul: a stout haft and a head as broad as a man's chest, banded and capped.
			var shaft := length - .16
			_loft("","Haft",leather,[Vector4(-weapon.grip_length,.03,.03,0),Vector4(shaft * .5,.028,.028,0),
					Vector4(shaft,.034,.034,0)],8,Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			_loft("","Langet",trim,[Vector4(shaft - .2,.038,.038,0),Vector4(shaft,.04,.04,0)],4,
					Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			var head := -shaft - .14
			_box("","Head",Vector3(.46,.25,.28),iron,Vector3(0,0,head),Vector3.ZERO,_weapon_root)
			for side in [-1, 1]:
				_box("","Face%d" % side,Vector3(.065,.3,.32),iron,Vector3(side * .245,0,head),Vector3.ZERO,_weapon_root)
			_box("","Band",Vector3(.48,.07,.3),trim,Vector3(0,0,head),Vector3.ZERO,_weapon_root)
			_loft("","Spike",iron,[Vector4(0,.06,.06,0),Vector4(.14,.001,.001,0)],4,
					Vector3(0,0,head - .15),Vector3(-90,0,0),_weapon_root)
		SoulsWeapon.Form.STAFF:
			var shaft := length - .1
			_loft("","Staff",leather,[Vector4(-weapon.grip_length,.022,.022,0),Vector4(shaft,.02,.02,0)],6,
					Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			var ember := StandardMaterial3D.new()
			ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ember.albedo_color = Color(0.68, 0.6, 1.0)
			_loft("","Focus",ember,[Vector4(0,.001,.001,0),Vector4(.06,.06,.06,0),Vector4(.16,.001,.001,0)],4,
					Vector3(0,0,-shaft),Vector3(-90,0,0),_weapon_root)
			for k in 3:
				_box("","Prong%d" % k,Vector3(.016,.016,.14),trim,Vector3(cos(k*TAU/3)*.05,sin(k*TAU/3)*.05,-shaft+.02),
						Vector3.ZERO,_weapon_root)
		SoulsWeapon.Form.HOOK:
			# The ash hooker's tool: a long ash pole and at its end a curved iron hook, the inner
			# edge sharpened. Only the head cuts (dead_length).
			var shaft := length - .1
			_loft("","Pole",leather,[Vector4(-weapon.grip_length,.026,.026,0),Vector4(shaft,.024,.024,0)],8,
					Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			_loft("","Ferrule",trim,[Vector4(shaft-.14,.034,.034,0),Vector4(shaft,.03,.03,0)],6,
					Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			_box("","HookSpine",Vector3(.03,.05,.3),iron,Vector3(0,0,-shaft-.12),Vector3.ZERO,_weapon_root)
			_box("","HookCurve",Vector3(.03,.26,.05),iron,Vector3(0,-.11,-shaft-.26),Vector3(-18,0,0),_weapon_root)
			_box("","HookBarb",Vector3(.028,.05,.16),blade,Vector3(0,-.22,-shaft-.18),Vector3(-25,0,0),_weapon_root)
		SoulsWeapon.Form.SPEAR, SoulsWeapon.Form.JAVELIN:
			var shaft := length - .29
			_loft("","AshShaft",leather,[Vector4(-weapon.grip_length,.024,.024,0),
					Vector4(shaft,.022,.022,0)],8,Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			_loft("","Socket",trim,[Vector4(shaft-.12,.035,.035,0),
					Vector4(shaft+.02,.031,.031,0)],8,Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
			_loft("","LeafPoint",blade,[Vector4(shaft,.032,.018,0),
					Vector4(shaft+.055,.07,.022,0), Vector4(length,.001,.001,0)],4,
					Vector3.ZERO,Vector3(-90,0,0),_weapon_root)
		_:
			var heavy := weapon.form == SoulsWeapon.Form.GREATSWORD
			var w := weapon.blade_half_width
			guard = .15 if heavy else .133
			var grip_center := -.11 + weapon.grip_length * .5
			_box("","Grip",Vector3(.036,.042,weapon.grip_length),leather,
					Vector3(0,0,grip_center),Vector3.ZERO,_weapon_root)
			_box("","Pommel",Vector3(.062,.064,.063) * (1.25 if heavy else 1.0),trim,
					Vector3(0,0,grip_center + weapon.grip_length * .5 + .02),Vector3(0,0,45),_weapon_root)
			_box("","Crossguard",Vector3(.42 if heavy else .267,.05 if heavy else .043,.051),trim,
					Vector3(0,0,-guard + .016),Vector3.ZERO,_weapon_root)
			var sections := [Vector4(0,w * 1.8,w * .62,0),Vector4(.1,w * 1.5,w * .47,0),
					Vector4(length * .83,w,w * .32,0),Vector4(length,.001,.001,0)]
			if heavy:
				# Ricasso, then a broad blade with a chipped shoulder near the point.
				sections = [Vector4(0,w * .8,w * .4,0),Vector4(.12,w * .8,w * .4,0),
						Vector4(.15,w * 1.1,w * .36,0),Vector4(length * .62,w,w * .3,0),
						Vector4(length * .7,w * .82,w * .28,0),Vector4(length * .86,w * .9,w * .26,0),
						Vector4(length,.001,.001,0)]
			_loft("","Blade",blade,sections,4,Vector3(0,0,-guard),Vector3(-90,0,0),_weapon_root)
	_blade_base = Marker3D.new()
	_blade_base.name = "BladeBase"
	_blade_tip = Marker3D.new()
	_blade_tip.name = "BladeTip"
	_weapon_root.add_child(_blade_base)
	_weapon_root.add_child(_blade_tip)
	if along_fingers:
		_weapon_root.position = Vector3.ZERO
		_blade_base.position = Vector3(0, -.03 - length * weapon.dead_length, 0)
		_blade_tip.position = Vector3(0, -.03 - length, 0)
	else:
		_blade_base.position = Vector3(0, 0, -guard - length * weapon.dead_length)
		_blade_tip.position = Vector3(0, 0, -guard - length)
	_trail.color = weapon.trail_color
	_trail.clear()

## Shifts every body material toward a colour (moss and bark for forest kin). Materials are
## copied so other bodies of the same kind keep theirs.
func tint(color: Color, amount: float) -> void:
	var copies := {}
	for part in find_children("*", "MeshInstance3D", true, false):
		var material := part.material_override as StandardMaterial3D
		if material == null or material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or part.name == &"BladeTrail":
			continue
		if not copies.has(material):
			var copy := material.duplicate() as StandardMaterial3D
			copy.albedo_color = material.albedo_color.lerp(color, amount)
			copies[material] = copy
		part.material_override = copies[material]

## Sword arm follows the clip's blade path; a two-handed weapon also pulls the off hand onto
## the grip. Weight ramps at both ends of the clip so the IK pose blends with the authored body.
func _drive_arms(clip: StringName, phase: float) -> void:
	if weapon == null or weapon.form in [SoulsWeapon.Form.JAVELIN, SoulsWeapon.Form.CLAW]:
		return
	var path: Array = SWINGS.get(SWING_ALIAS.get(clip, clip), [])
	var key: Array = []
	var weight := 0.0
	if not path.is_empty():
		key = _sample_swing(path, phase)
		weight = smoothstep(0.0, 0.08, phase) * (1.0 - smoothstep(0.9, 1.0, phase))
		if weapon.two_handed:
			weight = 1.0
	elif weapon.two_handed and clip in [&"locomotion", &"jump"]:
		key = TWO_HAND_STANCE
		weight = 1.0
	var shoulders := weapon.form in [SoulsWeapon.Form.GREATSWORD, SoulsWeapon.Form.HAMMER]
	var carrying := shoulders and path.is_empty() and clip == &"locomotion" and not guard_up
	_carry = move_toward(_carry, 1.0 if carrying else 0.0, get_physics_process_delta_time() * (3.5 if carrying else 7.0))
	if _carry > 0.0 and not key.is_empty() and path.is_empty():
		# The carry follows the chest as it sways with the stride.
		var chest := skeleton.find_bone("Chest")
		var sway := skeleton.get_bone_global_pose(chest) * skeleton.get_bone_global_rest(chest).affine_inverse()
		var blend := smoothstep(0.0, 1.0, _carry)
		key = [key[0].lerp(sway * SHOULDER_CARRY[0], blend),
				(key[1] as Vector3).normalized().slerp((sway.basis * SHOULDER_CARRY[1]).normalized(), blend),
				key[2].lerp(SHOULDER_CARRY[2], blend)]
	if key.is_empty():
		return
	if weapon.two_handed and not path.is_empty():
		# The stance is the start and end of each two-handed swing.
		var settle := 1.0 - smoothstep(0.0, 0.08, phase) * (1.0 - smoothstep(0.9, 1.0, phase))
		key = [key[0].lerp(TWO_HAND_STANCE[0], settle), key[1].slerp(TWO_HAND_STANCE[1].normalized(), settle), key[2]]
	var hand: Vector3 = key[0]
	var direction: Vector3 = (key[1] as Vector3).normalized()
	_solve_arm("R", hand, key[2], direction, weight)
	if weapon.two_handed and _carry < 1.0:
		var hand_global := skeleton.get_bone_global_pose(skeleton.find_bone("HandR"))
		var grip_offset := Vector3(0, -.035, -.11 + weapon.grip_length * .78)
		var grip: Vector3 = hand_global * grip_offset
		_solve_arm("L", grip, Vector3(-0.8, -0.6, 0.2), direction, 1.0 - smoothstep(0.0, 1.0, _carry))

func _sample_swing(path: Array, phase: float) -> Array:
	var i := 0
	while i < path.size() - 2 and phase > path[i + 1][0]:
		i += 1
	var a: Array = path[i]
	var b: Array = path[i + 1]
	var t := smoothstep(0.0, 1.0, clampf(inverse_lerp(a[0], b[0], phase), 0.0, 1.0))
	var before: Vector3 = path[maxi(i - 1, 0)][1]
	var after: Vector3 = path[mini(i + 2, path.size() - 1)][1]
	var hand := (a[1] as Vector3).cubic_interpolate(b[1], before, after, t)
	var direction := (a[2] as Vector3).normalized().slerp((b[2] as Vector3).normalized(), t)
	return [hand, direction, (a[3] as Vector3).lerp(b[3], t)]

## Analytic two-bone IK in skeleton space. Limb bones point along local -Y; the weapon's blade
## lies along the hand's local -Z, so the hand basis is built from the wanted blade direction.
func _solve_arm(side: String, target: Vector3, pole: Vector3, blade_direction: Vector3, weight: float) -> void:
	if weight <= 0.0:
		return
	var upper := skeleton.find_bone("Arm" + side)
	var lower := skeleton.find_bone("Elbow" + side)
	var end := skeleton.find_bone("Hand" + side)
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(upper))
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var a := skeleton.get_bone_rest(lower).origin.length()
	var b := skeleton.get_bone_rest(end).origin.length()
	var reach := target - shoulder
	var distance := clampf(reach.length(), absf(a - b) + 0.01, a + b - 0.002)
	var along := reach.normalized()
	var bend := (pole - along * pole.dot(along))
	if bend.length_squared() < 0.0001:
		bend = Vector3.DOWN - along * Vector3.DOWN.dot(along)
	bend = bend.normalized()
	var cos_shoulder := clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0)
	var elbow := shoulder + along * a * cos_shoulder + bend * a * sqrt(1.0 - cos_shoulder * cos_shoulder)
	var wrist := shoulder + along * distance
	var upper_basis := _bone_basis(elbow - shoulder, wrist - elbow)
	var lower_basis := _bone_basis(wrist - elbow, blade_direction)
	var upper_local := (parent.basis.inverse() * upper_basis).get_rotation_quaternion()
	var lower_local := (upper_basis.inverse() * lower_basis).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(upper, skeleton.get_bone_pose_rotation(upper).slerp(upper_local, weight))
	skeleton.set_bone_pose_rotation(lower, skeleton.get_bone_pose_rotation(lower).slerp(lower_local, weight))
	if side == "R" or (side == "L" and _torch != null):
		var z := -blade_direction
		var y := -(wrist - elbow).normalized()
		y = (y - z * y.dot(z))
		if y.length_squared() < 0.0001:
			y = Vector3.UP - z * z.y
		y = y.normalized()
		var hand_basis := Basis(y.cross(z), y, z)
		var hand_local := (lower_basis.inverse() * hand_basis).get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(end, skeleton.get_bone_pose_rotation(end).slerp(hand_local, weight))

## Basis whose -Y follows the bone and whose -Z faces where the next segment bends.
func _bone_basis(bone_vector: Vector3, toward: Vector3) -> Basis:
	var y := -bone_vector.normalized()
	var z := -(toward - y * toward.dot(y))
	if z.length_squared() < 0.0001:
		z = Vector3.BACK - y * y.z
	z = z.normalized()
	return Basis(y.cross(z), y, z).orthonormalized()

## Where in its clip an action stands. A knockdown falls, lies still, then plays the fall
## backwards to rise; a daze holds the recoil and sways around it.
func _clip_phase(action: StringName, phase: float) -> float:
	match action:
		&"knockdown":
			if phase < 0.28:
				return ease(phase / 0.28, 0.6)
			if phase < 0.72:
				return 1.0
			return 1.0 - smoothstep(0.72, 1.0, phase)
		&"dazed":
			return 0.32 + 0.1 * sin(phase * TAU * 2.5) * (1.0 - smoothstep(0.8, 1.0, phase)) - 0.28 * smoothstep(0.85, 1.0, phase)
	return phase

## Action name -> clip, per body plan. Zombies claw, brutes punch, everyone rolls with mocap.
func _clip_for(action: StringName) -> StringName:
	match action:
		&"roll": return &"mocap_roll"
		&"flinch": return &"hit_head" if creature == BRUTE else &"hit_chest"
		&"dead": return &"death"
		&"knockdown": return &"hit_knockback"
		&"dazed": return &"stagger"
	match creature:
		ZOMBIE:
			if action in [&"enemy_slash", &"enemy_thrust", &"light"]:
				return &"zombie_scratch"
		GHOUL:
			# A crawler rakes with its claws; the sword clip kept them behind its back.
			if action == &"enemy_slash":
				return &"zombie_scratch"
		BRUTE:
			if action == &"enemy_slash": return &"melee_hook"
			if action == &"enemy_thrust": return &"punch_cross"
	return action

## Lying poses rest on the floor whatever the body plan and scale: the lowest vertex of the
## body (cape, held weapon and club aside) is brought to the ground. Once the clip has settled
## the correction is kept instead of measured again every step.
func _ground_body(phase: float, dying: bool) -> void:
	var cape := skeleton.find_bone("Cape")
	if phase >= 1.0 and _ground_settled:
		var pelvis := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, pelvis - Vector3(0, _ground_drop, 0))
		skeleton.set_bone_pose_rotation(cape, _ground_cape)
		return
	if _body_points.is_empty():
		_collect_body_points(not dying)
	var lowest := INF
	for entry: Array in _body_points:
		var pose := skeleton.get_bone_global_pose(entry[0])
		for point in entry[1]:
			lowest = minf(lowest, (pose * point).y)
	if lowest == INF:
		return
	_ground_drop = clampf(lowest - 0.005, -0.5, 0.8)
	var pelvis := skeleton.get_bone_pose_position(0)
	skeleton.set_bone_pose_position(0, pelvis - Vector3(0, _ground_drop, 0))
	_lay_cape()
	_ground_cape = skeleton.get_bone_pose_rotation(cape)
	_ground_settled = phase >= 1.0
	if dying and _club != null and not _club.top_level:
		_drop_club()

## Vertices of every visible body part, in the space of the bone that carries it.
func _collect_body_points(with_club: bool) -> void:
	for attachment in skeleton.get_children():
		if not attachment is BoneAttachment3D or attachment.name == &"Cape":
			continue
		var points := PackedVector3Array()
		for part in attachment.find_children("*", "MeshInstance3D", true, false):
			if part.mesh == null or not part.visible or part.name == &"BladeTrail":
				continue
			if (_weapon_root != null and _weapon_root.is_ancestor_of(part)) or (not with_club and _club != null and (_club == part or _club.is_ancestor_of(part))):
				continue
			var local := Transform3D.IDENTITY
			var node: Node = part
			while node != attachment:
				local = (node as Node3D).transform * local
				node = node.get_parent()
			for surface in part.mesh.get_surface_count():
				for vertex: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					points.append(local * vertex)
		if not points.is_empty():
			_body_points.append([skeleton.find_bone(attachment.bone_name), points])

## A mantle under a body lying on the ground spreads over the floor instead of sinking through:
## the cape bone is swung toward the body until its lowest corner clears the floor.
func _lay_cape() -> void:
	var cape := skeleton.find_bone("Cape")
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(cape))
	var origin := skeleton.get_bone_pose_position(cape)
	var current := skeleton.get_bone_pose_rotation(cape)
	var corners := PackedVector3Array()
	for part in skeleton.get_node("Cape").get_children():
		if part is MeshInstance3D and part.visible and part.mesh != null:
			var box: AABB = part.mesh.get_aabb()
			for i in 8:
				corners.append(part.transform * box.get_endpoint(i))
	if corners.is_empty():
		return
	var best := current
	var best_low := -INF
	for step in 13:
		for sign in [1.0, -1.0]:
			var turn := Quaternion(Vector3.RIGHT, sign * deg_to_rad(step * 10.0)) * current
			var pose := parent * Transform3D(Basis(turn), origin)
			var low := INF
			for corner in corners:
				low = minf(low, (pose * corner).y)
			if low > best_low + 0.005:
				best_low = low
				best = turn
			if low >= 0.0:
				skeleton.set_bone_pose_rotation(cape, turn)
				return
	skeleton.set_bone_pose_rotation(cape, best)

## The brute lets go of its club when it falls; the club lies where the hand let it go.
func _drop_club() -> void:
	var at := _club.global_transform
	_club.top_level = true
	var heading := at.basis.y
	heading.y = 0.0
	var yaw := atan2(heading.x, heading.z) if heading.length_squared() > 0.001 else 0.0
	var scale := at.basis.get_scale()
	_club.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(scale),
			Vector3(at.origin.x, 0.2 * scale.y, at.origin.z))

## Skid and landing crouch layered over whatever the clip produced.
func _apply_weight(delta: float) -> void:
	_dip = move_toward(_dip, 0.0, delta * 3.2)
	if skid > 0.01:
		for bone_name: String in POSES.SKID:
			var bone := skeleton.find_bone(bone_name)
			var goal := Basis.from_euler(POSES.SKID[bone_name] * (PI / 180)).get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(goal, skid))
		var pelvis := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, pelvis + Vector3(0, -0.09, 0.05) * skid)
	if _dip > 0.01:
		var crouch := EXTRA.get_animation(&"crouch_idle")
		var weight := smoothstep(0.0, 1.0, _dip) * 0.75
		skeleton.set_bone_pose_position(0, skeleton.get_bone_pose_position(0).lerp(
				crouch.position_track_interpolate(0, 0.0), weight))
		for bone_name in ["Pelvis", "ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR", "Chest"]:
			var bone := skeleton.find_bone(bone_name)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(
					crouch.rotation_track_interpolate(bone + 1, 0.0), weight))

## The fallen let go: the weapon comes to rest flat on the ground beside the hand.
func _drop_weapon() -> void:
	_weapon_dropped = true
	var hand := _weapon_root.global_position
	var heading := -_weapon_root.global_basis.z
	heading.y = 0.0
	var yaw := atan2(-heading.x, -heading.z) if heading.length_squared() > 0.001 else 0.0
	_weapon_root.top_level = true
	_weapon_root.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(_weapon_root.global_basis.get_scale()),
			Vector3(hand.x, 0.06, hand.z))
	_trail.clear()

var _torch: Node3D
var torch_fire: Node3D
var _torch_raise := 0.0
var _torch_out := false

## The torch in the left hand: a pole with a burning head. The fire is a world-placed node
## following the head every step (from the skeleton's pose, not the hand's attachment), so the
## flame always rises upward and leans with the wind whatever the wrist does.
func _build_torch() -> void:
	_torch = Node3D.new()
	_torch.name = "Torch"
	skeleton.get_node("HandL").add_child(_torch)
	_box("","TorchPole",Vector3(.04,.04,.62),leather,Vector3(0,-.035,-.24),Vector3.ZERO,_torch)
	_box("","TorchWrap",Vector3(.07,.07,.12),void_black,Vector3(0,-.035,-.52),Vector3.ZERO,_torch)
	var embers := MeshInstance3D.new()
	embers.name = "Embers"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(.075,.04,.075)
	embers.mesh = mesh
	embers.material_override = _ember()
	embers.position = Vector3(0,.0,-.57)
	_torch.add_child(embers)
	torch_fire = FireFx.new()
	torch_fire.name = "TorchFire"
	torch_fire.size = 0.55
	torch_fire.light_energy = 5.5
	torch_fire.light_range = 5.0
	torch_fire.profile = &"torch"
	torch_fire.top_level = true
	add_child(torch_fire)
	torch_fire.light.add_to_group(&"mobile_fire_lights")
	# The fire node only moves, never turns: particles held in its space follow a swung torch
	# (no flame left hanging in the air behind it) and still rise straight up.
	for part in torch_fire.find_children("*", "CPUParticles3D", false, false):
		(part as CPUParticles3D).local_coords = part.name != &"Smoke"

## A point on the torch (hand space) where the skeleton has it this step.
func torch_point(local: Vector3) -> Vector3:
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("HandL"))
	return hand * local

## The torch's carry and swing: carried forward and low on the walk, lifted when alert (and
## above the blade's line in a cut of the right hand), swung along the mirrored light path.
func _drive_torch(clip: StringName, phase: float, delta: float) -> void:
	if _torch == null:
		return
	if clip == &"dead" or clip == &"knockdown":
		if not _torch_out and clip == &"dead" and phase > 0.5:
			_torch_out = true
			torch_fire.snuff()
	else:
		if _torch_out:
			_torch_out = false
			torch_fire.kindle()
		var striking := clip in STRIKE_CLIPS and clip != &"torch_swing"
		_torch_raise = move_toward(_torch_raise, 1.0 if guard_up or striking else 0.0, delta * 3.0)
		if LEFT_SWINGS.has(clip):
			var path: Array = []
			for key: Array in SWINGS[LEFT_SWINGS[clip]]:
				path.append([key[0], Vector3(-key[1].x, key[1].y, key[1].z), Vector3(-key[2].x, key[2].y, key[2].z),
						Vector3(-key[3].x, key[3].y, key[3].z)])
			var at := _sample_swing(path, phase)
			var weight := smoothstep(0.0, 0.08, phase) * (1.0 - smoothstep(0.9, 1.0, phase))
			_solve_arm("L", at[0], at[2], at[1], weight)
		elif clip in [&"locomotion", &"block", &"enemy_slash", &"enemy_thrust", &"light", &"flinch", &"winded"]:
			var hold: Vector3 = TORCH_HOLD[0] + Vector3(0, .25 * _torch_raise, -.05 * _torch_raise)
			_solve_arm("L", hold, TORCH_HOLD[2], TORCH_HOLD[1], 1.0)
	torch_fire.global_position = torch_point(TORCH_HEAD)

## World-space striking segment of the held weapon: [edge start, point]. In a torch swing it
## is the torch: the contact comes from what strikes.
func blade_segment() -> PackedVector3Array:
	if _torch != null and LEFT_SWINGS.has(last_clip):
		return PackedVector3Array([torch_point(TORCH_GRIP), torch_point(TORCH_HEAD)])
	if _blade_tip == null or not _blade_tip.is_inside_tree():
		return PackedVector3Array()
	if _weapon_dropped:
		return PackedVector3Array([_blade_base.global_position, _blade_tip.global_position])
	# Read the hand from the skeleton pose set this physics step, not from the BoneAttachment,
	# which only follows the skeleton once per rendered frame.
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("HandR"))
	var grip := hand * _weapon_root.transform
	return PackedVector3Array([grip * _blade_base.position, grip * _blade_tip.position])

func contact_source() -> StringName:
	if _torch != null and LEFT_SWINGS.has(last_clip):
		return &"torch"
	if _blade_tip == null or not _blade_tip.is_inside_tree():
		return &"reach fallback"
	return &"claws" if weapon != null and weapon.form == SoulsWeapon.Form.CLAW else &"weapon"


## Leans the upper body into acceleration. x = sideways, y = forward.
func set_lean(value: Vector2) -> void:
	lean = value

## Feeds the body's real velocity once per physics step. Acceleration in the facing frame tips
## the chest: forward into a sprint, back against a hard stop, sideways into a turn.
func track_velocity(velocity: Vector3, delta: float, busy: bool) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_ground_speed = flat.length()
	var acceleration := (flat - _last_velocity) / maxf(delta, 0.0001)
	_last_velocity = flat
	var local := global_basis.inverse() * acceleration
	var tuning := _family_tuning()
	var inertia_scale: float = tuning["heavy_inertia"]
	var goal := Vector2(local.x, -local.z) * 0.011 * inertia_scale
	if busy:
		goal = Vector2.ZERO
	lean = lean.lerp(goal.limit_length(0.24), 1.0 - exp(-lerpf(9.0, 6.5, clampf(inertia_scale - 1.0, 0.0, 1.0)) * delta))
	# Driving off: rises at once with forward acceleration, then lasts through the first two or
	# three steps (about 0.45 s) as the body comes up to pace.
	var push := 0.0 if busy else clampf((-local.z) / 22.0, 0.0, 1.0)
	drive = maxf(push, move_toward(drive, 0.0, delta * 2.2))
	var pace := flat.length()
	if _was_still and push > 0.5 and not busy:
		absorb(0.28)
	elif not _was_still and pace < 0.35 and local.z > 8.0 and not busy:
		# The settling step of a hard stop (longer for heavy load / brute / hooker).
		_stop_settle = 1.0
		_stop_settle_dur = float(tuning["settle_ticks"]) / 60.0
		_stop_side = 1.0 if _foot_support["R"] >= _foot_support["L"] else -1.0
		absorb(0.18 * inertia_scale)
	_was_still = pace < 0.4

## Trunk steadiness in locomotion (tests/rig_steadiness.gd). Mocap walks roll the chest about
## twice as far as a real walk (thorax about +-2-4 degrees, head steadier still): keep this
## part of the sway, hold a lean within these limits (husks may hang further over).
const CHEST_SWAY_KEEP := 0.5
const HEAD_SWAY_KEEP := 0.4
const CHEST_LEAN_MAX := 0.09
const HUSK_LEAN_MAX := 0.14
const PELVIS_SIDE_KEEP := 0.4
## How far the chest turns against the hips walking behind a held guard (shoulders counter the
## pelvis, as in a walk; braced, so less than the free arms of a walk).
const GUARD_TWIST := 1.5


## Takes the drunken roll out of the trunk on the move and at rest: the chest's side tilt is
## split into its slow mean (a held lean, limited) and the sway about it (partly kept); the
## head is then steadied the same way, harder. Skeleton space, after the posture layers and
## before the head's look and the arms, so hands and weapons follow the steadier chest.
func _steady_trunk(delta: float) -> void:
	var lean_max := HUSK_LEAN_MAX if creature == ZOMBIE else CHEST_LEAN_MAX
	# A run rolls the trunk more than a walk does, though not twice as much as the clips have it.
	var keep := lerpf(CHEST_SWAY_KEEP, CHEST_SWAY_KEEP * 0.8, _loco_run_weight)
	_chest_tilt_mean = _steady_bone(&"Chest", _chest_tilt_mean, keep, lean_max, delta)


## The head after its look and twitches: steadier than the chest (a husk keeps its twitch).
func _steady_head(delta: float) -> void:
	var lean_max := HUSK_LEAN_MAX if creature == ZOMBIE else CHEST_LEAN_MAX
	var keep := HEAD_SWAY_KEEP * (1.6 if creature == ZOMBIE else 1.0)
	_head_tilt_mean = _steady_bone(&"Head", _head_tilt_mean, keep, lean_max + 0.05, delta)


func _steady_bone(bone_name: StringName, mean: float, keep: float, lean_max: float, delta: float) -> float:
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return mean
	var pose := skeleton.get_bone_global_pose(bone)
	var up := pose.basis.y.normalized()
	var tilt := asin(clampf(up.x, -1.0, 1.0))
	if is_nan(mean) or delta <= 0.0:
		mean = tilt
	else:
		mean = lerpf(mean, tilt, 1.0 - exp(-delta / 0.8))
	var wanted := clampf(mean, -lean_max, lean_max) + (tilt - mean) * keep
	if absf(tilt - wanted) < 0.0005:
		return mean
	# Swing the bone's up axis to the wanted side tilt, its pitch (a hunch, a run's lean) kept.
	var sagittal := Vector2(up.y, up.z).normalized() * cos(wanted)
	var target := Vector3(sin(wanted), sagittal.x, sagittal.y)
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var steadied := Basis(Quaternion(up, target.normalized())) * pose.basis
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * steadied).get_rotation_quaternion())
	return mean


## Family-specific weight, stance, settle, and foot-plant tuning.
func _family_tuning() -> Dictionary:
	var heavy_hero := role_name == &"hero" and load_weight >= 0.70
	var is_heavy := creature == BRUTE or role_name in [&"brute", &"hooker"] or heavy_hero
	var is_shield := role_name == &"shield" or equipment == 3
	var is_spear := role_name in [&"spearman", &"thrower"]
	var is_ghoul := creature == GHOUL
	return {
		"roll_max_deg": 5.0 if is_heavy else (2.6 if is_spear or is_shield else 3.0),
		"capture_ticks": 5.0 if is_heavy else (3.0 if is_ghoul else 4.0),
		"release_ticks": 6.5 if is_heavy else (4.0 if is_ghoul else 5.0),
		"settle_ticks": 10.0 if is_heavy else (4.5 if is_ghoul else 6.0),
		"strafe_scale": 0.72 if is_shield else (0.84 if is_spear else 1.0),
		"lateral_shift": 0.024 if is_heavy else (0.015 if is_ghoul else 0.022),
		"stance_spread": 0.06 if (creature == BRUTE or role_name == &"hooker") else 0.0,
		"heavy_inertia": 1.25 if is_heavy else 1.0,
		"torch_steady": offhand == &"torch",
	}

## Brief crouch that absorbs a landing or the end of a roll. Strength 0..1.
func absorb(strength: float) -> void:
	_dip = maxf(_dip, clampf(strength, 0.0, 1.0))

## Start the next pose without carrying momentum or a blend from the previous encounter.
func reset_motion() -> void:
	plant_reset()
	last_clip = &""
	blend_remaining = 0.0
	gait_clock = 0.0
	breath_clock = 0.0
	stride = Vector2.ZERO
	stride_warp = 1.0
	lean = Vector2.ZERO
	drive = 0.0
	skid = 0.0
	_dip = 0.0
	_last_velocity = Vector3.ZERO
	_ground_speed = 0.0
	_was_still = true
	_prev_moving = false
	_last_yaw = NAN
	_turning = 0.0
	_turn_accum = 0.0
	_turn_release_side = ""
	_stop_settle = 0.0
	_chest_tilt_mean = NAN
	_head_tilt_mean = NAN
	_pelvis_y_corr = 0.0
	_pelvis_y_ready = false
	_pelvis_x_corr = 0.0
	_pelvis_roll_corr = 0.0
	_ik_drop_smooth = 0.0
	_clip_pelvis_roll_deg = 0.0
	_proc_pelvis_roll_deg = 0.0
	_foot_support = {"L": 1.0, "R": 1.0}
	_foot_phase = {"L": &"stance", "R": &"stance"}
	_look = Vector2.ZERO
	_twitch = Vector3.ZERO
	_accent = &""
	_accent_age = 99.0
	_accent_weight = 0.0
	_secondary_elapsed = 0.0
	_react_outcome = &""
	_react_age = 99.0
	_body_clock = 0.0
	_ground_settled = false
	_body_points.clear()
	_trail.clear()

## Pose pipeline order:
## 1. Step phase & clip blending -> 2. Cross-fade blend -> 3. Pelvis/torso load, weight, posture,
## pelvis reactions & pelvis accents -> 4. Final grounded leg IK -> 5. Upper-body layers (do not
## shift pelvis) -> 6. Arms, weapon & torch on the final pose of this physics tick.
func apply_motion(clip: StringName, phase: float, local_motion: Vector2, delta: float) -> void:
	if skeleton == null:
		return
	var pose_start := Time.get_ticks_usec() if _perf != null and _perf.pose_sampling else -1
	_pose_ik_usec = 0
	phase = clampf(phase, 0.0, 1.0)
	var action_clip := clip
	clip = _clip_for(clip)
	if clip != &"jump" and clip != &"locomotion" and not player.has_animation(clip):
		clip = &"locomotion"
	if clip != last_clip:
		blend_remaining = 0.0
		if not last_clip.is_empty():
			blend_duration = 0.11 if clip == &"locomotion" else (0.16 if clip in FLOWING_CLIPS else 0.075)
			blend_remaining = blend_duration
			blend_pelvis = skeleton.get_bone_pose_position(0)
			blend_start.clear()
			for i in skeleton.get_bone_count():
				blend_start.append(skeleton.get_bone_pose_rotation(i))
		player.stop()
		if player.has_animation(clip):
			player.play(clip)
		last_clip = clip
		var perf := get_node_or_null(^"/root/Perf")
		if perf != null:
			perf.mark(StringName("clip:" + clip))
	breath_clock = fposmod(breath_clock + delta / 3.4 * float(_traits.get("breath", 1.0)), 1.0)
	# The body's own clock (physics time): the reeling and heaving poses follow it, not the
	# wall clock, so a pose is the same for the same tick whatever the frame rate.
	_body_clock += delta
	_loco_active = false
	match clip:
		&"locomotion":
			_loco_active = true
			_locomote(local_motion + _turn_steps(local_motion, delta), delta)
		&"jump":
			plant_reset()
			_pelvis_y_ready = false
			_jump(phase)
		&"block":
			# Guarding on the move: the legs walk (and plant) as in locomotion, the chest, arms
			# and head hold the guard. A static guard pose used to slide over the ground.
			_loco_active = true
			_locomote(local_motion + _turn_steps(local_motion, delta), delta)
			_overlay_upper(&"block", phase)
			# The held guard still lets the chest turn a little against the hips with the
			# stride, as a body behind a shield walks (not carried like a board).
			var hips_yaw := wrapf(skeleton.get_bone_pose_rotation(0).get_euler().y - skeleton.get_bone_rest(0).basis.get_euler().y, -PI, PI)
			_rotate_bone("Chest", Vector3(0.0, -hips_yaw * GUARD_TWIST, 0.0) * _loco_moving)
		_:
			plant_reset()
			_pelvis_y_ready = false
			var window: Vector2 = CLIP_WINDOWS.get(clip, Vector2(0.0, 1.0))
			var length := player.get_animation(clip).length
			var shaped := _clip_phase(action_clip, phase)
			if CLAW_PEAK.has(clip) and phase > 0.0 and phase < 1.0:
				# The combat clock cuts between 0.44 and 0.66: bring the clip's furthest reach to
				# the middle of that window, so what the claws do on screen is what can hit.
				var peak: float = CLAW_PEAK[clip]
				shaped = remap(phase, 0.0, 0.55, 0.0, peak) if phase < 0.55 else remap(phase, 0.55, 1.0, peak, 1.0)
			player.seek(lerpf(window.x, window.y, shaped) * length, true)
	clip = action_clip
	if clip == &"dead" and phase > 0.7 and not _weapon_dropped:
		_drop_weapon()
	elif clip != &"dead" and _weapon_dropped:
		_weapon_dropped = false
		set_weapon(weapon)
		if _club != null and _club.top_level:
			_club.top_level = false
			_club.transform = _club_rest
	if weapon != null and weapon.form == SoulsWeapon.Form.JAVELIN:
		_weapon_root.visible = clip != &"enemy_throw" or phase < 0.44 or phase > 0.94
	# 2. Clip transition cross-fade (runs BEFORE pelvis load and final leg IK so planted feet never shift).
	if blend_remaining > 0.0:
		blend_remaining = maxf(0.0, blend_remaining - delta)
		var weight := smoothstep(0, 1, 1.0 - blend_remaining / blend_duration)
		skeleton.set_bone_pose_position(0, blend_pelvis.lerp(skeleton.get_bone_pose_position(0), weight))
		for i in skeleton.get_bone_count():
			skeleton.set_bone_pose_rotation(i, blend_start[i].slerp(skeleton.get_bone_pose_rotation(i), weight))
	# 3. Pelvis & lower-body weight/load/posture/reactions/accents (ALL before final leg IK).
	_apply_weight(delta)
	var secondary_delta := _secondary_step(delta)
	_react_age += delta
	_step_accent_clock(clip, secondary_delta)
	if _loco_active:
		_apply_pelvis_load(delta)
	if clip == &"locomotion":
		_posture_pelvis()
	_reactions_pelvis(clip, phase)
	_accents_pelvis(clip)
	# 4. Final grounded leg IK: anchors soles to real floor after every pelvis-moving layer.
	if _loco_active:
		if not on_floor:
			plant_reset()
		else:
			_plant_feet(delta, _loco_speed)
	if clip in [&"dead", &"knockdown"]:
		_ground_body(phase, clip == &"dead")
	elif _ground_settled or not _body_points.is_empty():
		_ground_settled = false
		_body_points.clear()
	# 5. Upper-body layers (do NOT move Pelvis or legs).
	if lean != Vector2.ZERO and clip != &"roll" and clip != &"dead":
		# Upper body tips into acceleration and away from hard stops; capped near 9 degrees.
		var chest := skeleton.find_bone("Chest")
		var tilt := Basis.from_euler(Vector3(-lean.y, 0.0, lean.x).limit_length(0.16))
		skeleton.set_bone_pose_rotation(chest, (tilt * Basis(skeleton.get_bone_pose_rotation(chest))).get_rotation_quaternion())
	if clip == &"locomotion":
		_posture_upper()
		_steady_trunk(delta)
	if clip not in [&"dead", &"knockdown", &"roll"]:
		_head_and_twitch(clip, secondary_delta)
	if clip == &"locomotion":
		_steady_head(delta)
	_reactions_upper(clip, phase)
	_accents_upper(clip)
	_drink_upper()
	if clip == &"winded":
		# Spent after a string: shoulders drop and the chest heaves.
		var heave := 0.5 + 0.5 * sin(_body_clock * 11.0)
		var settle := smoothstep(0.0, 0.25, phase) * (1.0 - smoothstep(0.8, 1.0, phase))
		for entry in [["Chest", 0.3 + 0.08 * heave], ["Head", 0.18]]:
			var bone := skeleton.find_bone(entry[0])
			var slump := Basis(Vector3.RIGHT, -entry[1] * settle)
			skeleton.set_bone_pose_rotation(bone, (slump * Basis(skeleton.get_bone_pose_rotation(bone))).get_rotation_quaternion())
	if clip == &"dazed":
		# Reeling: the head lolls and the chest circles, slower as the daze wears off.
		var t := _body_clock
		var fade := 1.0 - smoothstep(0.8, 1.0, phase)
		for entry in [["Head", 0.32, 0.0], ["Chest", 0.12, 1.3]]:
			var bone := skeleton.find_bone(entry[0])
			var wobble := Basis.from_euler(Vector3(sin(t * 3.1 + entry[2]) * 0.5, sin(t * 2.3 + entry[2]), cos(t * 3.1 + entry[2])) * entry[1] * fade)
			skeleton.set_bone_pose_rotation(bone, (wobble * Basis(skeleton.get_bone_pose_rotation(bone))).get_rotation_quaternion())
	if _jaw != null:
		var open := 0.08 + 0.05 * sin(breath_clock * TAU * 2.0)
		if clip in STRIKE_CLIPS and phase > 0.4 and phase < 0.75:
			open = 0.42
		elif clip in [&"stagger", &"dead", &"dazed", &"knockdown"]:
			open = 0.55
		_jaw.rotation.x = lerpf(_jaw.rotation.x, open, 1.0 - exp(-18.0 * delta))
	# 6. Weapon arms & torch solved from the final upper-body pose on the same physics tick.
	_drive_arms(clip, phase)
	_drive_torch(clip, phase, delta)
	var segment := blade_segment()
	if segment.size() == 2:
		var cutting := show_strike_trail and clip in STRIKE_CLIPS and phase > 0.38 and phase < 0.76
		_trail.sample(segment[0], segment[1], cutting, delta)
	if pose_start >= 0:
		_perf.sample_pose(Time.get_ticks_usec() - pose_start, _pose_ik_usec)

func _jump(phase: float) -> void:
	# Overlap the three source clips so contact and flight meet without a pose cut.
	var launch := MOTION.get_animation(&"jump_start")
	var flight := MOTION.get_animation(&"jump_air")
	var land := MOTION.get_animation(&"jump_land")
	var a := launch if phase < .50 else flight
	var b := flight if phase < .50 else land
	var launch_t := clampf(phase/.25,0,1)
	var flight_t := clampf((phase-.19)/.64,0,1)
	var land_t := clampf((phase-.77)/.23,0,1)
	var t_a := launch_t if phase < .50 else flight_t
	var t_b := flight_t if phase < .50 else land_t
	var blend := smoothstep(.19,.25,phase) if phase < .50 else smoothstep(.77,.83,phase)
	skeleton.set_bone_pose_position(0,a.position_track_interpolate(0,t_a).lerp(
			b.position_track_interpolate(0,t_b),blend))
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose_rotation(i,a.rotation_track_interpolate(i+1,t_a).slerp(
				b.rotation_track_interpolate(i+1,t_b),blend))
	_set_cape(-15.0 - 17.0 * sin(phase * PI), 0)

## Idle, walk, run and sprint clips for this body plan, plus a cadence multiplier.
func _gait() -> Dictionary:
	match creature:
		ZOMBIE:
			return {"idle": EXTRA.get_animation(&"zombie_idle"), "walk": EXTRA.get_animation(&"zombie_walk"),
					"run": EXTRA.get_animation(&"zombie_walk"), "sprint": EXTRA.get_animation(&"zombie_walk"),
					"names": [&"zombie_walk", &"zombie_walk", &"zombie_walk"], "cadence": 0.55}
		GHOUL:
			return {"idle": EXTRA.get_animation(&"crouch_idle"), "walk": EXTRA.get_animation(&"crouch_walk"),
					"run": EXTRA.get_animation(&"sprint"), "sprint": EXTRA.get_animation(&"sprint"),
					"names": [&"crouch_walk", &"sprint", &"sprint"], "cadence": 1.15}
		BRUTE:
			return {"idle": MOTION.get_animation(&"idle"), "walk": MOTION.get_animation(&"walk"),
					"run": MOTION.get_animation(&"run"), "sprint": MOTION.get_animation(&"run"),
					"names": [&"walk", &"run", &"run"], "cadence": 0.7}
	return {"idle": MOTION.get_animation(&"idle"), "walk": MOTION.get_animation(&"walk"),
			"run": MOTION.get_animation(&"run"), "sprint": EXTRA.get_animation(&"sprint"),
			"names": [&"walk", &"run", &"sprint"], "cadence": 1.0}

## Computes each foot's canonical phase (&"contact", &"stance", &"unload", &"swing") and
## continuous support weight (0..1) from the canonical gait clock.
func _update_foot_phases(run_weight: float, speed: float, backward: float) -> void:
	if speed < 0.05:
		_foot_phase["L"] = &"stance"
		_foot_phase["R"] = &"stance"
		_foot_support["L"] = 1.0
		_foot_support["R"] = 1.0
		return
	# Canonical mid-stance centers: L at 0.30, R at 0.80.
	# Walk has double support (half-span 0.28 -> overlap ~0.06); run allows flight (half-span 0.12).
	var half_span := lerpf(0.28, 0.12, run_weight)
	for side: String in ["L", "R"]:
		var center := 0.30 if side == "L" else 0.80
		var signed_d := wrapf(gait_clock - center, -0.5, 0.5) * backward
		var dist := absf(signed_d)
		if dist <= half_span:
			# Normalize u in [-1..1] across stance: -1 = strike, 0 = mid-stance, +1 = toe-off.
			var u := signed_d / maxf(half_span, 0.01)
			if u < -0.60:
				_foot_phase[side] = &"contact"
				_foot_support[side] = smoothstep(-1.0, -0.55, u)
			elif u > 0.60:
				_foot_phase[side] = &"unload"
				_foot_support[side] = 1.0 - smoothstep(0.55, 1.0, u)
			else:
				_foot_phase[side] = &"stance"
				_foot_support[side] = 1.0
		else:
			_foot_phase[side] = &"swing"
			_foot_support[side] = 0.0

func _locomote(motion: Vector2, delta: float) -> void:
	# motion is velocity over walking-to-running speed: 1 is a full run, above 1 a sprint.
	stride = stride.move_toward(motion.limit_length(1.45), delta * 8.0)
	var speed := stride.length()
	var direction := stride.normalized() if speed > 0.001 else Vector2.ZERO
	var backward := -1.0 if direction.y > .35 else 1.0
	var tuning := _family_tuning()
	# Genuine start transition: pick a clean lead foot when stepping off from standstill.
	var now_moving := speed > 0.06
	if now_moving and not _prev_moving and _traits.is_empty():
		if direction.x < -0.25:
			gait_clock = 0.04
		elif direction.x > 0.25:
			gait_clock = 0.54
	elif not now_moving and _prev_moving:
		_stop_settle = maxf(_stop_settle, 0.65)
		_stop_settle_dur = float(tuning["settle_ticks"]) / 60.0
		_stop_side = 1.0 if _foot_support["R"] >= _foot_support["L"] else -1.0
	_prev_moving = now_moving
	if _stop_settle > 0.0 and delta > 0.0:
		_stop_settle = maxf(0.0, _stop_settle - delta / maxf(_stop_settle_dur, 0.05))
	var gait := _gait()
	var previous_clock := gait_clock
	var walk: Animation = gait["walk"]
	var run: Animation = gait["run"]
	var sprint: Animation = gait["sprint"]
	var idle: Animation = gait["idle"]
	var run_weight := smoothstep(.40, .91, speed)
	var sprint_weight := smoothstep(1.03, 1.3, speed) if backward > 0.0 else 0.0
	# Legs take over from the standing pose quickly: blended with idle, a slow step slides.
	var moving := smoothstep(.01, .16, speed)
	_loco_run_weight = run_weight
	_loco_moving = moving
	_loco_speed = speed
	# The clip's own cadence for this speed...
	var rate: float = (0.46 + minf(speed, 1.0) * 1.48 + maxf(0.0, speed - 1.0) * 0.9) * gait["cadence"] * float(_traits.get("cadence", 1.0))
	# ...then the stride is warped (thigh swing scaled) so that, at that cadence, the planted foot
	# moves back exactly as fast as the ground goes by; where the warp would go too far the cadence
	# gives instead. Strides are measured per clip (rig units per cycle, tools: STRIDES).
	var names: Array = gait["names"]
	var world_scale := absf(global_basis.get_scale().z)
	var natural: float = lerpf(lerpf(STRIDES[names[0]], STRIDES[names[1]], run_weight),
			STRIDES[names[2]], sprint_weight) * world_scale * moving
	var ground := speed * gait_reference * world_scale
	var warp := 1.0
	if natural > 0.02 and rate > 0.01:
		warp = clampf(ground / rate / natural, WARP_RANGE.x, WARP_RANGE.y)
		# Driving off, steps are shorter and quicker (sprint starts: short contacts, high step
		# rate, then the stride lengthens as the pace comes up).
		warp = maxf(warp * lerpf(1.0, 0.72, drive), 0.42)
		rate = ground / (natural * warp)
	# Phase-based contact markers before stepping the limp cadence.
	_update_foot_phases(run_weight, speed, backward)
	# A limp: the bad leg's stance is cut short (the body hurries off it), the good leg's is held.
	var limp: float = _traits.get("limp", 0.0)
	if limp > 0.0:
		var bad := String(_traits["limp_side"])
		var good := "R" if bad == "L" else "L"
		var bad_y := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + bad)).origin.y
		var good_y := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + good)).origin.y
		var bad_active := (1.0 if bad_y < good_y else 0.0) * moving
		_bad_stance = move_toward(_bad_stance, bad_active, delta * 14.0)
		rate *= 1.0 + limp * (0.85 * _bad_stance - 0.35 * (1.0 - _bad_stance))
	else:
		_bad_stance = 0.0
	stride_warp = lerpf(stride_warp, warp, 1.0 - exp(-10.0 * delta))
	gait_clock = fposmod(gait_clock + backward * delta * rate * smoothstep(0, .12, speed), 1.0)
	_update_foot_phases(run_weight, speed, backward)
	if speed > 0.18 and _steps != null:
		var contacts: Vector2 = CONTACTS[names[0]].lerp(CONTACTS[names[1]], run_weight).lerp(
				CONTACTS[names[2]], sprint_weight)
		for contact in [contacts.x, contacts.y]:
			if _crossed(previous_clock, gait_clock, contact, backward < 0.0):
				_steps.volume_db = -11.0 + minf(speed, 1.4) * 4.0
				_steps.play()
	# Phase-synchronized clip clocks so L stance always blends with L stance across walk/run/sprint.
	var t_walk := fposmod(gait_clock + float(GAIT_PHASE_OFFSETS.get(names[0], 0.0)), 1.0)
	var t_run := fposmod(gait_clock + float(GAIT_PHASE_OFFSETS.get(names[1], 0.0)), 1.0)
	var t_sprint := fposmod(gait_clock + float(GAIT_PHASE_OFFSETS.get(names[2], 0.0)), 1.0)
	var pelvis := walk.position_track_interpolate(0, t_walk).lerp(
			run.position_track_interpolate(0, t_run), run_weight).lerp(
			sprint.position_track_interpolate(0, t_sprint), sprint_weight)
	skeleton.set_bone_pose_position(0, idle.position_track_interpolate(0, breath_clock).lerp(pelvis, moving))
	var human := creature == HUMAN or creature == BRUTE
	# Arm swing: carried close and heavy at a walk (the arms hang nearly straight and swing as
	# passive weights), working at a run, pumping at a sprint or when driving off.
	var arm_swing := (lerpf(lerpf(0.42, 0.85, run_weight), 1.05, sprint_weight) + 0.35 * drive) * float(_traits.get("arms", 1.0))
	var bad_shin: String = "Shin" + String(_traits.get("limp_side", ""))
	var strafe_scale: float = tuning["strafe_scale"]
	var side_ratio := clampf(direction.x, -1.0, 1.0)
	var side_mag := absf(side_ratio)
	for i in skeleton.get_bone_count():
		var track := i + 1
		var pose_gait := walk.rotation_track_interpolate(track, t_walk).slerp(
				run.rotation_track_interpolate(track, t_run), run_weight).slerp(
				sprint.rotation_track_interpolate(track, t_sprint), sprint_weight)
		var still := idle.rotation_track_interpolate(track, breath_clock)
		var name_string := String(skeleton.get_bone_name(i))
		var pose := still.slerp(pose_gait, moving)
		if name_string.begins_with("Thigh") and not is_equal_approx(stride_warp, 1.0):
			# Stride warp: the thigh's fore-and-aft swing is scaled about its mean over the cycle,
			# so the step shortens or lengthens without leaning the whole stride back or forward.
			var eff_warp := stride_warp * lerpf(1.0, strafe_scale, side_mag * side_mag)
			pose = _swing_about(pose, _gait_mean(walk, run, sprint, still, track, run_weight, sprint_weight, moving), eff_warp)
		elif name_string == bad_shin and limp > 0.0:
			# The bad knee barely bends: the leg swings through stiff and drags.
			pose = _swing_about(pose, _gait_mean(walk, run, sprint, still, track, run_weight, sprint_weight, moving), 1.0 - 0.5 * limp)
		if name_string.begins_with("Thigh") and side_mag > .01:
			# Clean lock-on side-step: shorten fore-aft swing and abduct sideways without knee cross.
			var swing := pose.get_euler()
			var lateral := clampf(swing.x * side_ratio * moving * 0.65 * strafe_scale, -0.42, 0.42)
			swing.z += lateral
			swing.x *= lerpf(1.0, 0.24, side_mag * side_mag)
			pose = Basis.from_euler(swing).get_rotation_quaternion()
		elif human and name_string in ["ArmR", "ElbowR", "ArmL", "ElbowL"]:
			# Weapon arms hold their guard; a sprint lets them pump freely.
			var stance: Vector3 = POSES.STANCE[name_string]
			var ready := Basis.from_euler(stance * (PI / 180)).get_rotation_quaternion()
			var weapon_arm := name_string.ends_with("R") or equipment == 3
			var arm_mult := arm_swing
			if tuning["torch_steady"] and name_string.ends_with("L"):
				arm_mult *= 0.25
			pose = _swing_about(pose, _gait_mean(walk, run, sprint, still, track, run_weight, sprint_weight, moving), arm_mult)
			pose = ready.slerp(pose, minf(1.0, (.25 if weapon_arm else .70) + speed * .23 + sprint_weight * .4 + drive * .25))
		skeleton.set_bone_pose_rotation(i, pose)
	# Counter-hip yaw during strafe keeps shoulders square to the locked target.
	if side_mag > 0.05 and moving > 0.05:
		var hip_yaw := side_ratio * 0.12 * moving * strafe_scale
		_rotate_bone("Pelvis", Vector3(0.0, hip_yaw, 0.0))
		_rotate_bone("Chest", Vector3(0.0, -hip_yaw * 0.85, 0.0))
		_rotate_bone("Head", Vector3(0.0, -hip_yaw * 0.15, 0.0))
	if creature == GHOUL:
		var chest := skeleton.find_bone("Chest")
		skeleton.set_bone_pose_rotation(chest, (Basis(Vector3.RIGHT, -0.45) *
				Basis(skeleton.get_bone_pose_rotation(chest))).get_rotation_quaternion())
		# Low pelvis, springy crouch stance for crawlers.
		var p_ghoul := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, p_ghoul + Vector3(0.0, -0.05 * (1.0 - 0.5 * run_weight), 0.0))
	if drive > 0.01 or _bad_stance > 0.0:
		# Driving off the trunk pitches forward from the hips (the head comes back up to look
		# ahead); on a limp the body lurches over the bad leg as it takes the weight.
		var lurch := _bad_stance * limp * (1.0 if _traits.get("limp_side", "L") == "L" else -1.0)
		var chest_bone := skeleton.find_bone("Chest")
		var pelvis_bone := skeleton.find_bone("Pelvis")
		var head_bone := skeleton.find_bone("Head")
		skeleton.set_bone_pose_rotation(chest_bone, (Basis.from_euler(Vector3(-0.2 * drive * moving, 0.0, 0.11 * lurch)) *
				Basis(skeleton.get_bone_pose_rotation(chest_bone))).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(pelvis_bone, (Basis.from_euler(Vector3(-0.07 * drive * moving, 0.0, 0.04 * lurch)) *
				Basis(skeleton.get_bone_pose_rotation(pelvis_bone))).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(head_bone, (Basis.from_euler(Vector3(0.14 * drive * moving, 0.0, -0.07 * lurch)) *
				Basis(skeleton.get_bone_pose_rotation(head_bone))).get_rotation_quaternion())
	if guard_up and backward < 0.0 and creature in [HUMAN, BRUTE]:
		# Backing off on guard: the weight sits back over the rear foot, the chest upright and
		# drawn back, lower in the knees; not a walk cycle played in reverse.
		var back := smoothstep(0.05, 0.3, speed)
		_rotate_bone("Chest", Vector3(0.12 * back, 0.0, 0.0))
		_rotate_bone("Pelvis", Vector3(0.06 * back, 0.0, 0.0))
		var drop_back := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, drop_back + Vector3(0, -0.04 * back, 0.03 * back))
	var spread := wide_stance + float(tuning["stance_spread"])
	if spread > 0.0:
		# Bend and spread before grounding and IK so the wider steps still carry weight.
		_rotate_bone("ThighL", Vector3(0.28, 0.0, -0.16) * spread)
		_rotate_bone("ThighR", Vector3(0.28, 0.0, 0.16) * spread)
		_rotate_bone("ShinL", Vector3(-0.48, 0.0, 0.0) * spread)
		_rotate_bone("ShinR", Vector3(-0.48, 0.0, 0.0) * spread)
		_rotate_bone("FootL", Vector3(0.20, 0.0, 0.0) * spread)
		_rotate_bone("FootR", Vector3(0.20, 0.0, 0.0) * spread)
	_set_cape(-7 - minf(speed, 1.4) * (15 + 6 * cos(gait_clock * TAU * 2)), stride.x * 7)

## Pelvis carries load over the supporting leg via a continuous curve, height is smoothed across
## support transfers (no single-tick snap when the lower foot switches), and chest/head stabilize.
func _apply_pelvis_load(delta: float) -> void:
	var tuning := _family_tuning()
	var w_l: float = _foot_support["L"]
	var w_r: float = _foot_support["R"]
	var soles := {}
	for side: String in ["L", "R"]:
		var foot_pose := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + side))
		soles[side] = minf((foot_pose * Vector3(0, -.076, -.16)).y, (foot_pose * Vector3(0, -.076, .08)).y)
	# Smooth minimum (polynomial smin) across both soles so lower-foot handover has zero step jump.
	var sl: float = soles["L"]
	var sr: float = soles["R"]
	var k := 0.045
	var h := maxf(k - absf(sl - sr), 0.0) / k
	var ref_sole := minf(sl, sr) - h * h * k * 0.25
	var target_y := -clampf(ref_sole, -0.18, 0.18) * (1.0 - 0.40 * _loco_run_weight)
	# Stop-settling crouch absorbed through pelvis before leg IK (heavier bodies settle deeper/longer).
	if _stop_settle > 0.0:
		var settle_env := sin(PI * clampf(_stop_settle, 0.0, 1.0))
		target_y -= 0.032 * float(tuning["heavy_inertia"]) * settle_env
	if not _pelvis_y_ready or delta <= 0.0:
		_pelvis_y_corr = target_y
		_pelvis_y_ready = true
	else:
		_pelvis_y_corr = move_toward(_pelvis_y_corr, target_y, 1.5 * delta)
	# Record clip pelvis lateral roll before applying bounded procedural roll.
	var pelvis_q := skeleton.get_bone_pose_rotation(0)
	_clip_pelvis_roll_deg = rad_to_deg(pelvis_q.get_euler().z)
	# Continuous lateral weight shift over the loaded foot (+X right, -X left).
	var load_side := clampf(w_r - w_l, -1.0, 1.0) * _loco_moving
	if _stop_settle > 0.0 and _loco_moving < 0.3:
		load_side = lerpf(load_side, _stop_side * 0.45 * _stop_settle, 1.0 - _loco_moving)
	var target_x := load_side * float(tuning["lateral_shift"])
	var max_roll_rad := deg_to_rad(float(tuning["roll_max_deg"]))
	var target_roll := clampf(-load_side * max_roll_rad * 0.72, -max_roll_rad, max_roll_rad)
	if delta <= 0.0:
		_pelvis_x_corr = target_x
		_pelvis_roll_corr = target_roll
	else:
		var alpha := 1.0 - exp(-14.0 * delta)
		_pelvis_x_corr = lerpf(_pelvis_x_corr, target_x, alpha)
		_pelvis_roll_corr = lerpf(_pelvis_roll_corr, target_roll, alpha)
	_proc_pelvis_roll_deg = rad_to_deg(_pelvis_roll_corr)
	var p_pos := skeleton.get_bone_pose_position(0)
	# The clips' own side-to-side hip travel is about twice a real walk's (4-6 cm): keep half
	# of it on the move; the planted legs take up the difference.
	var rest_x := skeleton.get_bone_rest(0).origin.x
	# Only walking ahead: in a strafe that travel is the side step itself.
	var ahead := smoothstep(0.5, 0.9, absf(stride.normalized().y)) if stride.length() > 0.01 else 0.0
	p_pos.x = rest_x + (p_pos.x - rest_x) * lerpf(1.0, PELVIS_SIDE_KEEP, _loco_moving * ahead)
	p_pos.x += _pelvis_x_corr
	p_pos.y += _pelvis_y_corr
	skeleton.set_bone_pose_position(0, p_pos)
	if absf(_pelvis_roll_corr) > 0.0001:
		_rotate_bone("Pelvis", Vector3(0.0, 0.0, _pelvis_roll_corr))
		# Shoulders gently counter-roll and head stays level.
		var chest_counter := -_pelvis_roll_corr * (0.82 if tuning["torch_steady"] else 0.70)
		_rotate_bone("Chest", Vector3(0.0, 0.0, chest_counter))
		_rotate_bone("Head", Vector3(0.0, 0.0, -(_pelvis_roll_corr + chest_counter) * 0.85))
	# Damp excess clip pelvis roll at the head so the head silhouette stays calm.
	if absf(_clip_pelvis_roll_deg) > 1.5 and _loco_moving > 0.05:
		var damp := -deg_to_rad(clampf(_clip_pelvis_roll_deg, -8.0, 8.0)) * 0.45 * _loco_moving
		_rotate_bone("Chest", Vector3(0.0, 0.0, damp * 0.6))
		_rotate_bone("Head", Vector3(0.0, 0.0, damp * 0.4))

## Gives a foe its own body: where its gait and breath are in their cycles (a pack no longer
## steps in unison), its cadence and stride, how it carries its chest, head and arms, how it
## sways standing, and for some a limp (zombies and brutes most often, ghouls never). Husks
## twitch. Deterministic per seed. The hero is never individualised.
func individualize(seed_value: int) -> void:
	_rng.seed = seed_value
	gait_clock = _rng.randf()
	breath_clock = _rng.randf()
	var limp_chance: float = {ZOMBIE: 0.45, BRUTE: 0.3, GHOUL: 0.0}.get(creature, 0.18)
	_traits = {
		"cadence": _rng.randf_range(0.92, 1.08),
		"breath": _rng.randf_range(0.8, 1.25),
		"hunch": _rng.randf_range(-0.04, 0.1) + (0.1 if creature == ZOMBIE else 0.0),
		"roll": _rng.randf_range(-0.07, 0.07),
		"head": Vector2(_rng.randf_range(-0.14, 0.14), _rng.randf_range(-0.1, 0.12)),
		"arms": _rng.randf_range(0.8, 1.2),
		"sway": _rng.randf_range(0.6, 1.4),
		"limp": _rng.randf_range(0.45, 1.0) if _rng.randf() < limp_chance else 0.0,
		"limp_side": "L" if _rng.randf() < 0.5 else "R",
		"twitch": creature == ZOMBIE,
	}
	_glance_timer = _rng.randf_range(0.8, 4.0)
	_twitch_timer = _rng.randf_range(0.6, 3.0)

## Traits read back (tests, the boss's grafts).
func traits() -> Dictionary:
	return _traits

## Pelvis portion of standing posture sway (runs BEFORE final leg IK so feet stay anchored).
func _posture_pelvis() -> void:
	if _traits.is_empty():
		return
	var still := 1.0 - smoothstep(0.05, 0.3, stride.length())
	if still > 0.0:
		var sway := sin(breath_clock * TAU * 0.5) * float(_traits["sway"]) * still
		var pelvis := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, pelvis + Vector3(0.022 * sway, 0.0, 0.0))

## Upper-body carriage (chest hunch/roll, head cock): runs AFTER leg IK without moving pelvis.
func _posture_upper() -> void:
	if _traits.is_empty():
		return
	var still := 1.0 - smoothstep(0.05, 0.3, stride.length())
	var sway := sin(breath_clock * TAU * 0.5) * float(_traits["sway"]) * still
	var head: Vector2 = _traits["head"]
	for entry: Array in [["Chest", Vector3(-float(_traits["hunch"]), 0.0, float(_traits["roll"]) + 0.03 * sway)],
			["Head", Vector3(head.y + 0.5 * float(_traits["hunch"]), 0.0, head.x - 0.02 * sway)]]:
		var bone := skeleton.find_bone(entry[0])
		skeleton.set_bone_pose_rotation(bone, (Basis.from_euler(entry[1]) * Basis(skeleton.get_bone_pose_rotation(bone))).get_rotation_quaternion())

## The far rig samples decorative layers at half the physics rate. The sampled offsets
## are still applied to every fresh pose, so a skipped sample cannot snap a bone to neutral.
func _secondary_step(delta: float) -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if _secondary_elapsed == 0.0 and camera != null and (
			camera.global_position.distance_squared_to(global_position) > SECONDARY_DISTANCE * SECONDARY_DISTANCE):
		_secondary_elapsed = delta
		return 0.0
	var elapsed := delta + _secondary_elapsed
	_secondary_elapsed = 0.0
	return elapsed


## The head follows the hero or glances about; husks also twitch.
func _head_and_twitch(clip: StringName, delta: float) -> void:
	if _traits.is_empty() and look_target == Vector3.INF:
		return
	if delta > 0.0:
		_update_look(delta)
		if _traits.get("twitch", false):
			_twitch_timer -= delta
			if _twitch_timer <= 0.0:
				_twitch_timer = _rng.randf_range(0.7, 3.4)
				_twitch_bone = [&"Head", &"Head", &"Chest", &"ArmL", &"ArmR", &"ElbowL"][_rng.randi() % 6]
				_twitch = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(0.22, 0.5)
			_twitch *= exp(-8.0 * delta)

	if clip == &"locomotion":
		# The chest turns with the head on the move. In a strike it would steer the blade.
		_rotate_bone("Chest", Vector3(0.0, _look.x * 0.25, 0.0))
	var head := skeleton.find_bone("Head")
	skeleton.set_bone_pose_rotation(head, (Basis(Vector3.UP, _look.x * 0.75) * Basis(Vector3.RIGHT, _look.y) *
			Basis(skeleton.get_bone_pose_rotation(head))).get_rotation_quaternion())
	if clip == &"locomotion" and _twitch.length_squared() > 0.000025:
		_rotate_bone(_twitch_bone, _twitch)


func _update_look(delta: float) -> void:
	var goal := Vector2.ZERO
	if look_target != Vector3.INF:
		var head_at := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin)
		var to := global_basis.orthonormalized().inverse() * (look_target - head_at)
		var flat := Vector2(to.x, to.z).length()
		if flat > 0.2:
			goal = Vector2(clampf(atan2(-to.x, -to.z), -1.05, 1.05), clampf(atan2(to.y, flat), -0.5, 0.45))
	elif not _traits.is_empty():
		_glance_timer -= delta
		if _glance_timer <= 0.0:
			_glance_timer = _rng.randf_range(1.2, 4.5)
			_glance = Vector2.ZERO if _rng.randf() < 0.4 else Vector2(_rng.randf_range(-0.75, 0.75), _rng.randf_range(-0.15, 0.1))
		goal = _glance
	_look = _look.lerp(goal, 1.0 - exp(-7.0 * delta))


## ---------------------------------------------------------------- planted feet
## A foot that takes the body's weight stays anchored on the real floor (contact -> stance ->
## unload -> swing): at touchdown heel and toe are probed against floor geometry (mask 1) to
## confirm ground support, height and surface normal (stored in platform-local space when a
## platform collider moves). Capture ramps over 3-5 ticks, unload over 4-7 ticks with a
## heel-first lift arc. Leg IK runs AFTER all pelvis-moving layers with a stable forward knee
## pole and soft extension limit, so planted feet never drift after IK.

const PLANT_RELEASE_TICKS := 5.0
## Sole heights (rig floor = 0) used as ground reachability confirmation alongside contact phase.
const PLANT_DOWN := 0.045
const PLANT_UP := 0.075
const PLANT_RUN := 0.12
## Height of the arc a released foot is carried along.
const PLANT_LIFT := 0.08
## Far bodies do not lock their feet (no one can see a few centimetres of slip at 25 m).
const PLANT_DISTANCE := 25.0
var plant_enabled := true
## Per foot: {"lock": world ankle Vector3 or null, "weight": 0..1, "normal": Vector3,
## "collider_id": int, "local_lock": Vector3, "local_normal": Vector3, "releasing": bool,
## "err": float}
var _plant := {
	"L": {"lock": null, "weight": 0.0, "normal": Vector3.UP, "collider_id": 0, "local_lock": Vector3.ZERO, "local_normal": Vector3.UP, "releasing": false, "err": 0.0},
	"R": {"lock": null, "weight": 0.0, "normal": Vector3.UP, "collider_id": 0, "local_lock": Vector3.ZERO, "local_normal": Vector3.UP, "releasing": false, "err": 0.0},
}
var _plant_origin := Vector3.INF
## Last solve, for tests and the debug view: per foot the error between the held point and the
## ankle after the solve (metres), and whether it is held.
var plant_debug := {}

func plant_reset() -> void:
	plant_debug.clear()
	_ik_drop_smooth = 0.0
	for side: String in _plant:
		_plant[side] = {
			"lock": null, "weight": 0.0, "normal": Vector3.UP,
			"collider_id": 0, "local_lock": Vector3.ZERO, "local_normal": Vector3.UP,
			"releasing": false, "err": 0.0,
		}


func motion_debug_line() -> String:
	var feet := PackedStringArray()
	for side: String in ["L", "R"]:
		var state: Dictionary = _plant[side]
		var phase_tag: StringName = _foot_phase.get(side, &"swing")
		var n: Vector3 = state.get("normal", Vector3.UP)
		if state["lock"] != null:
			var anchor: Vector3 = state["lock"]
			var ankle := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + side)).origin)
			var err := anchor.distance_to(ankle)
			feet.append("%s:%s@(%.2f,%.2f,%.2f) n=(%.2f,%.2f,%.2f) err=%.3fm" % [
				side, String(phase_tag), anchor.x, anchor.y, anchor.z, n.x, n.y, n.z, err])
		else:
			feet.append("%s:%s" % [side, String(phase_tag)])
	var reaction := "%s %.2f s" % [_react_outcome, _react_age] if _react_age < 2.5 else "—"
	return "Feet [%s] | PelvisRoll clip=%.1f° proc=%.1f° | Speed %.2f m/s | React %s" % [
		" ; ".join(feet), _clip_pelvis_roll_deg, _proc_pelvis_roll_deg, _ground_speed, reaction]


## Probes floor geometry under heel and toe (world mask 1). Returns {hit, height, normal, collider}.
func _probe_foot_floor(foot_world: Transform3D, ankle_sole_offset: float) -> Dictionary:
	var result := {"hit": false, "height": foot_world.origin.y, "normal": Vector3.UP, "collider": null}
	if not is_inside_tree() or get_world_3d() == null:
		return result
	var space := get_world_3d().direct_space_state
	if space == null:
		return result
	var exclude: Array[RID] = []
	var owner_body := get_parent()
	while owner_body != null and not (owner_body is CollisionObject3D):
		owner_body = owner_body.get_parent()
	if owner_body is CollisionObject3D:
		exclude.append((owner_body as CollisionObject3D).get_rid())
	var best_y := -INF
	var normal_sum := Vector3.ZERO
	var hits := 0
	var hit_collider: Object = null
	for z_off: float in [-0.14, 0.07]:
		var probe_pt := foot_world * Vector3(0.0, 0.0, z_off)
		var from := Vector3(probe_pt.x, foot_world.origin.y + 0.45, probe_pt.z)
		var to := Vector3(probe_pt.x, foot_world.origin.y - 0.45, probe_pt.z)
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if n.y >= 0.65:
				hits += 1
				var hy: float = (hit["position"] as Vector3).y
				if hy > best_y:
					best_y = hy
					hit_collider = hit["collider"]
				normal_sum += n
	if hits > 0:
		result["hit"] = true
		result["height"] = best_y + ankle_sole_offset
		result["normal"] = normal_sum.normalized() if normal_sum.length_squared() > 0.0001 else Vector3.UP
		result["collider"] = hit_collider
	return result


func _plant_feet(delta: float, speed: float) -> void:
	if not plant_enabled or skeleton == null:
		return
	# A teleport, a respawn or a leap breaks every hold.
	var origin := global_position
	if _plant_origin != Vector3.INF and origin.distance_to(_plant_origin) > maxf(1.0, 12.0 * delta):
		plant_reset()
	_plant_origin = origin
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null and camera.global_position.distance_to(origin) > PLANT_DISTANCE:
		plant_reset()
		return
	var ik_start := Time.get_ticks_usec() if _perf != null and _perf.pose_sampling else -1
	var tuning := _family_tuning()
	var capture_rate := (delta * 60.0 / float(tuning["capture_ticks"])) if delta > 0.0 else 1.0
	var release_rate := (delta * 60.0 / float(tuning["release_ticks"])) if delta > 0.0 else 1.0
	var to_world := skeleton.global_transform
	var to_skeleton := to_world.affine_inverse()
	var world_scale := maxf(absf(to_world.basis.get_scale().y), 0.1)
	var ankle_sole_world := 0.076 * world_scale
	var soles := {}
	for side: String in ["L", "R"]:
		var foot_pose := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + side))
		soles[side] = minf((foot_pose * Vector3(0, -.076, -.16)).y, (foot_pose * Vector3(0, -.076, .08)).y)
	var drop := 0.0
	var targets := {}
	var normals := {}
	var unload_pitch := {}
	for side: String in ["L", "R"]:
		var state: Dictionary = _plant[side]
		var foot_idx := skeleton.find_bone("Foot" + side)
		var foot_pose := skeleton.get_bone_global_pose(foot_idx)
		var ankle := foot_pose.origin
		var other: String = "R" if side == "L" else "L"
		# Update world anchor from platform-local coordinates if anchored to a moving platform.
		if state["lock"] != null and int(state["collider_id"]) != 0:
			var col := instance_from_id(int(state["collider_id"]))
			if is_instance_valid(col) and col is Node3D:
				var node := col as Node3D
				state["lock"] = node.to_global(state["local_lock"] as Vector3)
				state["normal"] = (node.global_basis * (state["local_normal"] as Vector3)).normalized()
		# Turn-in-place releases the stepping foot cleanly so the knee never twists over a locked boot.
		if _turn_release_side == side and state["lock"] != null:
			state["releasing"] = true
			_turn_release_side = ""
		# Phase-driven support confirmed by sole height reachability: never release while the
		# boot is still clearly the supporting sole on the floor.
		var phase_tag: StringName = _foot_phase.get(side, &"swing")
		var phase_wants := phase_tag == &"contact" or phase_tag == &"stance"
		var held: bool = state["lock"] != null and not bool(state["releasing"])
		var sole_near: bool = soles[side] < (PLANT_UP if held else PLANT_DOWN)
		sole_near = sole_near or (soles[side] < PLANT_RUN and soles[side] < soles[other] - 0.025)
		var down: bool = sole_near or (phase_wants and speed < 0.08)
		if speed < 0.05:
			down = true
		if down and (state["lock"] == null or bool(state["releasing"])):
			var foot_world := to_world * foot_pose
			var probe := _probe_foot_floor(foot_world, ankle_sole_world)
			var anchor_world := to_world * ankle
			if probe["hit"]:
				var max_step_delta := 0.35 * world_scale
				if absf(float(probe["height"]) - anchor_world.y) <= max_step_delta:
					anchor_world.y = float(probe["height"])
				state["normal"] = probe["normal"]
			else:
				state["normal"] = Vector3.UP
			state["lock"] = anchor_world
			state["releasing"] = false
			if probe["hit"] and probe["collider"] is Node3D:
				var col_node := probe["collider"] as Node3D
				state["collider_id"] = col_node.get_instance_id()
				state["local_lock"] = col_node.to_local(anchor_world)
				state["local_normal"] = (col_node.global_basis.inverse() * (state["normal"] as Vector3)).normalized()
			else:
				state["collider_id"] = 0
			# Instant lock when standing still; smooth 3-5 tick capture while moving.
			state["weight"] = 1.0 if speed < 0.08 else minf(1.0, maxf(float(state["weight"]), 0.35) + capture_rate)
		elif down and state["lock"] != null:
			state["weight"] = move_toward(float(state["weight"]), 1.0, capture_rate)
		elif not down and state["lock"] != null:
			state["releasing"] = true
			state["weight"] = move_toward(float(state["weight"]), 0.0, release_rate)
			if float(state["weight"]) <= 0.0:
				state["lock"] = null
				state["releasing"] = false
				state["collider_id"] = 0
		if state["lock"] == null:
			state["err"] = 0.0
			continue
		var target: Vector3 = to_skeleton * (state["lock"] as Vector3)
		# A hold the leg has walked too far from (a turn, a shove) lets go.
		if target.distance_to(ankle) > 0.45:
			state["lock"] = null
			state["weight"] = 0.0
			state["releasing"] = false
			state["collider_id"] = 0
			continue
		var weight: float = state["weight"]
		var pitch_off := 0.0
		if bool(state["releasing"]) and weight < 1.0:
			# Heel releases before toe along a low arc, never dragging along the floor.
			var t := 1.0 - weight
			target = target.lerp(ankle, t) + Vector3.UP * sin(PI * t) * PLANT_LIFT
			pitch_off = -sin(PI * t) * 0.22
		elif weight < 1.0:
			# Smooth vertical capture over 3-5 ticks while locking XZ immediately (zero skate).
			target = Vector3(target.x, lerpf(ankle.y, target.y, weight), target.z)
		targets[side] = target
		normals[side] = (to_skeleton.basis * (state["normal"] as Vector3)).normalized()
		unload_pitch[side] = pitch_off
		var hip := skeleton.get_bone_global_pose(skeleton.find_bone("Thigh" + side)).origin
		var reach := _leg_length(side) * 0.990
		var dx := target.x - hip.x
		var dz := target.z - hip.z
		var horiz_sq := dx * dx + dz * dz
		var max_vert := sqrt(maxf(0.0, reach * reach - horiz_sq))
		var needed_drop := maxf(0.0, (hip.y - target.y) - max_vert)
		var max_drop := 0.18 if creature == BRUTE else 0.14
		drop = maxf(drop, minf(needed_drop, max_drop))
	var limit := 0.18 if creature == BRUTE else 0.14
	var wanted_drop := minf(drop, limit)
	if delta <= 0.0 or wanted_drop >= _ik_drop_smooth:
		_ik_drop_smooth = wanted_drop
	else:
		_ik_drop_smooth = move_toward(_ik_drop_smooth, wanted_drop, 1.4 * delta)
	if _ik_drop_smooth > 0.0001:
		var pelvis := skeleton.get_bone_pose_position(0)
		pelvis.y -= _ik_drop_smooth
		skeleton.set_bone_pose_position(0, pelvis)
	plant_debug = {}
	for side: String in ["L", "R"]:
		if targets.has(side):
			var state: Dictionary = _plant[side]
			var floor_align := float(state["weight"]) * (0.0 if bool(state["releasing"]) else 1.0)
			_solve_leg(side, targets[side], 1.0, normals[side], floor_align, float(unload_pitch[side]))
			var after := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + side)).origin
			var err := (targets[side] as Vector3).distance_to(after)
			plant_debug[side] = err
			state["err"] = err
		elif _ik_drop_smooth > 0.005:
			# Keep the swinging foot clear of the floor when the pelvis drops for the stance leg.
			var foot_pose := skeleton.get_bone_global_pose(skeleton.find_bone("Foot" + side))
			var sole_y := minf((foot_pose * Vector3(0, -.076, -.16)).y, (foot_pose * Vector3(0, -.076, .08)).y)
			if sole_y < 0.02:
				var lift_target := foot_pose.origin + Vector3(0, 0.025 - sole_y, 0)
				_solve_leg(side, lift_target, 1.0, Vector3.UP, 0.0, 0.0)
	if ik_start >= 0:
		_pose_ik_usec = Time.get_ticks_usec() - ik_start

func _leg_length(side: String) -> float:
	var shin := skeleton.find_bone("Shin" + side)
	var foot := skeleton.find_bone("Foot" + side)
	return skeleton.get_bone_rest(shin).origin.length() + skeleton.get_bone_rest(foot).origin.length()

## Two-bone leg IK in skeleton space: thigh and shin swing with a stable forward knee pole and
## soft extension limit so knees never pop or twist backward; foot aligns to floor normal while planted.
func _solve_leg(side: String, target: Vector3, weight: float, floor_normal: Vector3 = Vector3.UP,
		normal_weight: float = 0.0, toe_pitch: float = 0.0) -> void:
	if weight <= 0.0:
		return
	var thigh := skeleton.find_bone("Thigh" + side)
	var shin := skeleton.find_bone("Shin" + side)
	var foot := skeleton.find_bone("Foot" + side)
	var g_thigh := skeleton.get_bone_global_pose(thigh)
	var g_shin := skeleton.get_bone_global_pose(shin)
	var g_foot := skeleton.get_bone_global_pose(foot)
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(thigh))
	var hip := g_thigh.origin
	var knee := g_shin.origin
	var ankle := g_foot.origin
	var a := hip.distance_to(knee)
	var b := knee.distance_to(ankle)
	var to := target - hip
	var d := clampf(to.length(), absf(a - b) + 0.01, (a + b) * 0.992)
	var along := to.normalized()
	# Stable anatomical knee pole: blend clip knee plane with forward-facing thigh direction
	# so the knee bends forward consistently even on slow turns or straight legs.
	var clip_bend := (knee - hip) - along * (knee - hip).dot(along)
	var forward_pole := (-g_thigh.basis.z * 0.65 + Vector3.FORWARD * 0.35)
	var anat_bend := forward_pole - along * forward_pole.dot(along)
	if anat_bend.length_squared() < 0.0001:
		anat_bend = Vector3.FORWARD - along * Vector3.FORWARD.dot(along)
	anat_bend = anat_bend.normalized()
	var bend := anat_bend
	if clip_bend.length_squared() > 0.0001:
		var cb := clip_bend.normalized()
		if cb.dot(anat_bend) > 0.15:
			bend = (cb * 0.65 + anat_bend * 0.35).normalized()
	var cos_hip := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var new_knee := hip + along * a * cos_hip + bend * a * sqrt(maxf(0.0, 1.0 - cos_hip * cos_hip))
	var new_ankle := hip + along * d
	var swing_thigh := Quaternion((knee - hip).normalized(), (new_knee - hip).normalized())
	var thigh_basis := Basis(swing_thigh) * g_thigh.basis
	var shin_now := Basis(swing_thigh) * g_shin.basis
	var shin_dir := (Basis(swing_thigh) * (ankle - knee)).normalized()
	var swing_shin := Quaternion(shin_dir, (new_ankle - new_knee).normalized())
	var shin_basis := Basis(swing_shin) * shin_now
	var foot_basis := g_foot.basis
	if normal_weight > 0.01 and floor_normal.length_squared() > 0.5:
		var n := floor_normal.normalized()
		var align_q := Quaternion(Vector3.UP, n)
		# Clamp slope alignment to 30 degrees for clean ankle anatomy.
		var ang := align_q.get_angle()
		if ang > deg_to_rad(30.0):
			align_q = Quaternion(align_q.get_axis(), deg_to_rad(30.0))
		foot_basis = Basis(Quaternion.IDENTITY.slerp(align_q, normal_weight)) * foot_basis
	if absf(toe_pitch) > 0.001:
		foot_basis = foot_basis * Basis(Vector3.RIGHT, toe_pitch)
	var thigh_local := (parent.basis.inverse() * thigh_basis).get_rotation_quaternion()
	var shin_local := (thigh_basis.inverse() * shin_basis).get_rotation_quaternion()
	var foot_local := (shin_basis.inverse() * foot_basis).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(thigh, skeleton.get_bone_pose_rotation(thigh).slerp(thigh_local, weight))
	skeleton.set_bone_pose_rotation(shin, skeleton.get_bone_pose_rotation(shin).slerp(shin_local, weight))
	skeleton.set_bone_pose_rotation(foot, skeleton.get_bone_pose_rotation(foot).slerp(foot_local, weight))

## A contact's outcome on this body (from Combatant.struck): the world direction it was pushed.
func react(outcome: StringName, away: Vector3, weight: float) -> void:
	var local := global_basis.orthonormalized().inverse() * away
	_react_away = Vector2(local.x, -local.z).normalized() if Vector2(local.x, local.z).length() > 0.01 else Vector2(0, -1)
	_react_outcome = outcome
	_react_weight = clampf(weight, 0.2, 1.2)
	_react_age = 0.0


## Starts an accent gesture now (or the body's own pick when kind is empty).
func accent(kind: StringName = &"") -> void:
	if kind.is_empty():
		if accent_kinds.is_empty():
			return
		kind = accent_kinds[_rng.randi() % accent_kinds.size()]
	_accent = kind
	_accent_age = 0.0
	_accent_weight = 0.0


func _rotate_bone(bone_name: String, euler: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0 and euler != Vector3.ZERO:
		skeleton.set_bone_pose_rotation(bone, (Basis.from_euler(euler) * Basis(skeleton.get_bone_pose_rotation(bone))).get_rotation_quaternion())


## Pelvis part of combat reactions (runs BEFORE final leg IK so planted feet absorb knee give).
func _reactions_pelvis(clip: StringName, phase: float) -> void:
	var r_lean := Vector3(-_react_away.y, 0.0, -_react_away.x)
	if clip in [&"flinch", &"stagger", &"dazed"] and _react_age < 2.5:
		var envelope := pow(sin(PI * clampf(phase, 0.0, 1.0)), 0.7)
		var amount := (0.34 if clip == &"stagger" else 0.26) * _react_weight * envelope
		_rotate_bone("Pelvis", r_lean * amount * 0.35)
	elif _react_age < 0.2 and _react_outcome == &"block" and clip != &"dead":
		var envelope := _react_age / 0.033 if _react_age < 0.033 else exp(-(_react_age - 0.033) / 0.045)
		var pelvis := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, pelvis + Vector3(0, -0.035 * envelope * _react_weight, 0))


## Upper-body part of combat reactions (runs AFTER final leg IK, never shifts Pelvis).
func _reactions_upper(clip: StringName, phase: float) -> void:
	var r_lean := Vector3(-_react_away.y, 0.0, -_react_away.x)
	if clip in [&"flinch", &"stagger", &"dazed"] and _react_age < 2.5:
		var envelope := pow(sin(PI * clampf(phase, 0.0, 1.0)), 0.7)
		var amount := (0.34 if clip == &"stagger" else 0.26) * _react_weight * envelope
		_rotate_bone("Chest", r_lean * amount)
		_rotate_bone("Head", r_lean * amount * 0.5)
	elif _react_age < 0.2 and _react_outcome in [&"hurt", &"block"] and clip != &"dead":
		var envelope := _react_age / 0.033 if _react_age < 0.033 else exp(-(_react_age - 0.033) / 0.045)
		var amount := (0.2 if _react_outcome == &"hurt" else 0.12) * _react_weight * envelope
		_rotate_bone("Chest", r_lean * amount)
		_rotate_bone("Head", r_lean * amount * 0.6)
		var striking := clip in STRIKE_CLIPS
		var near := "ArmL" if _react_away.x > 0.0 else "ArmR"
		if _react_outcome == &"block":
			near = "ArmL"
		if not (striking and near == "ArmR"):
			_rotate_bone(near, Vector3(r_lean.x * 0.8, 0.0, r_lean.z) * amount * 2.0)
	if clip == &"stagger" and _react_outcome == &"guard_break" and _react_age < 1.0:
		var open := sin(PI * clampf(_react_age / 0.75, 0.0, 1.0))
		_rotate_bone("ArmL", Vector3(-0.5, 0.0, -0.9) * open)
		_rotate_bone("Chest", Vector3(0.25, 0.3, 0.0) * open)


func _step_accent_clock(clip: StringName, delta: float) -> void:
	if accent_kinds.is_empty():
		return
	if delta > 0.0:
		_accent_age += delta
		var standing := clip == &"locomotion" and stride.length() < 0.08 and look_target == Vector3.INF
		if standing and _accent_age > 1.6:
			_accent_in -= delta
			if _accent_in <= 0.0:
				_accent_in = _rng.randf_range(2.5, 6.0)
				accent()
		_accent_weight = sin(PI * _accent_age / 1.4) if _accent_age < 1.4 else 0.0
		_accent_side = 1.0 if int(_body_clock) % 2 == 0 else -1.0


## Pelvis part of pause gestures (runs BEFORE final leg IK so feet remain grounded).
func _accents_pelvis(clip: StringName) -> void:
	if accent_kinds.is_empty() or _accent_weight <= 0.0 or clip != &"locomotion":
		return
	if _accent == &"settle":
		var w := _accent_weight
		var good := -1.0 if String(_traits.get("limp_side", "L")) == "R" else 1.0
		_rotate_bone("Pelvis", Vector3(0.0, 0.0, 0.08 * good) * w)
		var pelvis := skeleton.get_bone_pose_position(0)
		skeleton.set_bone_pose_position(0, pelvis + Vector3(0, -0.04 * w, 0))


## Upper-body part of pause gestures (runs AFTER final leg IK).
func _accents_upper(clip: StringName) -> void:
	if accent_kinds.is_empty() or _accent_weight <= 0.0 or clip != &"locomotion":
		return
	var w := _accent_weight
	match _accent:
		&"strap":
			_rotate_bone("ArmL", Vector3(0.5, 0.3, 0.2) * w)
			_rotate_bone("ElbowL", Vector3(0.6, 0.0, 0.0) * w)
			_rotate_bone("Head", Vector3(0.3, -0.25, 0.0) * w)
		&"look_corner":
			var side := 1.0 if int(_body_clock) % 2 == 0 else -1.0
			_rotate_bone("Head", Vector3(0.0, 0.8 * side, 0.0) * w)
			_rotate_bone("Chest", Vector3(0.0, 0.25 * side, 0.0) * w * w)
		&"settle":
			var good := -1.0 if String(_traits.get("limp_side", "L")) == "R" else 1.0
			_rotate_bone("Chest", Vector3(0.05, 0.0, -0.1 * good) * w)
		&"shift_grip":
			_rotate_bone("ArmR", Vector3(0.25, 0.0, -0.15) * w)
			_rotate_bone("Chest", Vector3(0.0, -0.15, 0.0) * w)


## The upper body (chest, head, arms, cape) from an authored clip over the legs' own pose.
const UPPER_BONES: Array[String] = ["Chest", "Head", "Cape", "ArmL", "ElbowL", "HandL", "ArmR", "ElbowR", "HandR"]
func _overlay_upper(clip: StringName, phase: float) -> void:
	if not player.has_animation(clip):
		return
	var anim := player.get_animation(clip)
	var t := clampf(phase, 0.0, 1.0) * anim.length
	for bone_name in UPPER_BONES:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(bone + 1, t))

## A body turning on the spot steps round instead of spinning on planted feet: yaw accumulation
## releases the outer foot at ~25 deg increments (45/90/180 deg turns) and drives a clean step.
func _turn_steps(motion: Vector2, delta: float) -> Vector2:
	var yaw := global_basis.get_euler().y
	if delta <= 0.0 or is_nan(_last_yaw):
		_last_yaw = yaw
		return Vector2.ZERO
	var dyaw := wrapf(yaw - _last_yaw, -PI, PI)
	var rate := dyaw / delta
	_last_yaw = yaw
	_turning = lerpf(_turning, clampf(rate / 5.0, -1.0, 1.0), 1.0 - exp(-12.0 * delta))
	var still := 1.0 - smoothstep(0.12, 0.3, motion.length())
	if still > 0.3:
		_turn_accum += dyaw
		if absf(_turn_accum) >= deg_to_rad(25.0):
			# Turning left (+yaw) lifts the right (outer) foot first, then alternates.
			_turn_release_side = "R" if _turn_accum > 0.0 else "L"
			_turn_accum = 0.0
	else:
		_turn_accum = 0.0
	return Vector2(-_turning * 0.32 * still, 0.0)

## Scales a bone's swing about a mean pose: < 1 smaller, > 1 larger (quaternions, so a large
## swing cannot flip as an Euler decomposition does).
func _swing_about(pose: Quaternion, mean: Quaternion, amount: float) -> Quaternion:
	if is_equal_approx(amount, 1.0):
		return pose
	var swing := (mean.inverse() * pose).normalized()
	if swing.w < 0.0:
		swing = -swing
	var angle := swing.get_angle()
	if angle < 0.0001:
		return pose
	return mean * Quaternion(swing.get_axis().normalized(), angle * amount)

## The blended gait's mean pose for a track, eased in from the standing pose.
func _gait_mean(walk: Animation, run: Animation, sprint: Animation, still: Quaternion, track: int,
		run_weight: float, sprint_weight: float, moving: float) -> Quaternion:
	return still.slerp(_thigh_mean(walk, track).slerp(_thigh_mean(run, track), run_weight).slerp(
			_thigh_mean(sprint, track), sprint_weight), moving)

## A bone's mean rotation over a gait clip's cycle (cached per clip and track).
func _thigh_mean(clip: Animation, track: int) -> Quaternion:
	var key := "%d:%d" % [clip.get_instance_id(), track]
	if _THIGH_MEANS.has(key):
		return _THIGH_MEANS[key]
	var first := clip.rotation_track_interpolate(track, 0.0)
	var total := Quaternion(0, 0, 0, 0)
	for i in 24:
		var q := clip.rotation_track_interpolate(track, i / 24.0)
		total += q if q.dot(first) >= 0.0 else -q
	_THIGH_MEANS[key] = total.normalized()
	return _THIGH_MEANS[key]

func _crossed(previous: float, current: float, mark: float, reverse: bool) -> bool:
	if reverse:
		var swap := previous
		previous = current
		current = swap
	if previous <= current:
		return previous < mark and mark <= current
	return mark > previous or mark <= current

func _set_cape(pitch: float, bank: float) -> void:
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null:
		# Wind lifts the cape; gusts make it snap.
		var side := global_basis.x.dot(weather.wind_direction)
		pitch -= weather.wind * 14.0 + weather.gust * 10.0 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.019))
		bank += side * weather.wind * 12.0
	skeleton.set_bone_pose_rotation(skeleton.find_bone("Cape"),
			Basis.from_euler(Vector3(pitch,0,bank) * (PI/180)).get_rotation_quaternion())


## The off arm brings the flask up, the head tips back to drink; a small glowing flask rides in
## the hand while it is up.
func _drink_upper() -> void:
	if drink <= 0.001:
		if is_instance_valid(_flask):
			_flask.visible = false
		return
	var w := drink
	_rotate_bone("ArmL", DRINK_ARM * w)
	_rotate_bone("ElbowL", DRINK_ELBOW * w)
	_rotate_bone("Head", Vector3(-0.25, 0.0, 0.0) * w * w)
	if not is_instance_valid(_flask):
		var hand := skeleton.find_bone("HandL")
		if hand < 0:
			return
		var holder := BoneAttachment3D.new()
		holder.name = "FlaskHold"
		holder.bone_idx = hand
		skeleton.add_child(holder)
		_flask = MeshInstance3D.new()
		_flask.name = "Flask"
		var body := CylinderMesh.new()
		body.top_radius = 0.025
		body.bottom_radius = 0.045
		body.height = 0.13
		body.radial_segments = 6
		body.rings = 1
		_flask.mesh = body
		var glass := StandardMaterial3D.new()
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.albedo_color = Color(1.0, 0.66, 0.28)
		_flask.material_override = glass
		holder.add_child(_flask)
		_flask.position = Vector3(0, 0.07, 0.02)
	_flask.visible = w > 0.15
