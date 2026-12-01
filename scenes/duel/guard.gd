extends CharacterBody3D
## Foes from shambling husks to the Ash Gatekeeper.
##
## Perception: a view cone and line of sight, hearing for a sprinting player, and alarms from
## allies. Once hunting, a foe asks the Director for an attack token. Without one it circles at
## a spacing ring, strafing and keeping clear of its allies; with one it closes to its planned
## attack's reach, hesitates a beat and commits, tracking the player through the early windup.
## It may sidestep the player's swings, punishes openings, backs off after taking hits, and if
## it loses the player it searches their last position before returning to its post.

const StepUp = preload("res://scenes/characters/step_up.gd")
const Combatant = preload("res://scenes/duel/combat/combatant.gd")
const BOSS_WEAPON = preload("res://scenes/combat/weapons/greatsword.tres")
const BOSS := "res://scenes/expedition/enemies/boss/"
const DOUBLE := "res://scenes/expedition/enemies/double/"
const DoubleMind = preload("res://scenes/ai/double_mind.gd")
const DOUBLE_MOVES := ["cut", "cut_late", "back_cut", "rising", "thrust", "thrust_late", "sweep", "cleave", "dash",
		"leap", "feint", "spin", "roll_cut"]
const TacticsProfiles = preload("res://scenes/ai/tactics_profiles.gd")
const Solver = preload("res://scenes/ai/tactics_solver.gd")
const TacticsProfile = preload("res://scenes/ai/tactics_profile.gd")
const ReachData = preload("res://scenes/ai/attack_reach_data.gd")
## After losing sight the foe still acts on where the player is for this long (a branch
## swaying across the line must not break its intent), then on where it last saw them.
const SIGHT_GRACE := 0.25
## A pack keeps the pressure on (docs/enemy-ai.md, "Pack"): an alarm sends allies this close
## straight into the fight toward the hero (further ones go to look), and when one falls those
## this close learn where the hero is and keep at him.
const PACK_JOIN := 12.0
const PACK_FALL := 14.0
## Hunting, it keeps sight of the hero this far at least, and gives up only after this long
## without seeing him.
const HUNT_SIGHT := 14.0
const HUNT_GIVE_UP := 10.0
## Within this many metres, a hero in plain sight holds a foe however far it is from its post.
const NEAR_HERO := 10.0
## Within this many metres a hunting foe tracks the hero even out of sight (by the navmesh).
const TRACK_RADIUS := 16.0

signal phase_changed(phase: int)
signal noticed

enum Mode { IDLE, HUNT, SEARCH, RETURN }

@export var player: CharacterBody3D
@export var ai_enabled: bool = true:
	set(value):
		ai_enabled = value
		if not value:
			_forget_fight()
@export var pursuit_speed: float = 2.85
## Ground speed at which a body of the hero's size plays a full run (the hero's run speed).
const GAIT_REFERENCE := 4.5
## Pause gestures per role (docs/npc-rigs.md): the shieldbearer settles its strap, the spearman
## looks round a corner and re-takes its grip, a husk sinks onto its good leg.
const ACCENTS := {
	&"shield": [&"strap"], &"spearman": [&"look_corner", &"shift_grip"], &"husk": [&"settle"],
	&"watcher": [&"look_corner"], &"brute": [&"settle"], &"watchman": [&"look_corner"], &"hooker": [&"shift_grip"],
}
## With the AI off, a velocity to walk at (recordings and tests drive the body through its own
## motor and rig this way); INF for none.
var scripted_motion := Vector3.INF
## The foe's voice (docs/npc-voices.md), at its head.
var voice: NpcVoice
var _voice_serial := -1
var _voice_effort := -1
var _contacts := 0
var _torch_crackle: AudioStreamPlayer3D
var _hook_scrape: AudioStreamPlayer3D
## When the hunt last ended: a new notice only after a real pause.
var _hunt_ended_at := -100.0
## Roused out of a grave: the rising was its voice; the first hunt starts silent.
var _risen_voice := false
@export var notice_distance: float = 6.2
@export var role: StringName = &"watcher"
## Name on the health bar. Empty falls back to the area's caption for the role.
@export var title: String = ""
@export var boss_enabled: bool
## Body weight in motion: how fast it gets going, how long it slides to a stop, how fast it turns.
@export var acceleration: float = 14.0
@export var deceleration: float = 10.0
@export_range(0.5, 20.0, 0.1, "suffix:rad/s") var turn_rate: float = 8.0
## Seconds spent backing off after each attack (hit-and-run creatures).
@export_range(0.0, 3.0, 0.05, "suffix:s") var retreat_after_attack: float = 0.0
## Pause between attacks.
@export_range(0.0, 3.0, 0.05, "suffix:s") var attack_rest: float = 0.56

@export_group("Tactics")
## Chance to roll away from a swing that will reach it.
@export_range(0.0, 1.0, 0.05) var evade_chance: float = 0.15
## Chance to seize an opening: the player recovering from a swing, winded or reeling.
@export_range(0.0, 1.0, 0.05) var punish_chance: float = 0.6
## Chance to step back out of range after being hit.
@export_range(0.0, 1.0, 0.05) var backoff_chance: float = 0.35
## Share of the Director's attack budget this foe uses while attacking.
@export_range(1, 3) var token_cost: int = 1
## Full width of the view cone. Behind it, the player can approach unseen.
@export_range(30.0, 360.0, 5.0, "degrees") var view_angle: float = 140.0
## Spacing ring while waiting to attack; 0 derives it from the planned attack's reach.
@export_range(0.0, 12.0, 0.1, "suffix:m") var circle_distance: float = 0.0
## How far it follows from its post before giving up.
@export_range(5.0, 60.0, 1.0, "suffix:m") var leash: float = 24.0

var boss_phase: int = 1
## Name of the boss move in progress, for the debug overlay and tests.
var boss_move: StringName
var mode: Mode = Mode.IDLE

var _alerted: bool
var _next_thrust: bool
var _cooldown: float = 0.38
var _visible: bool
var _sight_delay: float
var _has_path: bool
var _plan: Array = []
## Blows thrown in the current string, and the weight of the last one.
var _blows: int = 0
var _leap_in_velocity := Vector3.ZERO
var _leap_in_time: float
var _leap_in_duration: float
var _stuck_time: float
var _evaded_serial := -1
var _tracked_serial := -1
var _track_start_yaw: float
var _unstick_time: float
var _unstick_dir := Vector3.ZERO
var _last_impact: float = 0.0
var _last_move: StringName
## Counts the double's strings as it plans them (a string is one opener and its follow-ups).
var plan_serial := 0
var _retreat: float
var _backstep: float
var _leap_target: Vector3
var _boss_moves: Dictionary = {}
## The last tick the hero was seen rolling (the double reads it).
var _hero_rolled_tick := -100000
var _mind: RefCounted
## How far ahead a foe reads a moving hero: when closing in, and for the blow itself.
const INTERCEPT_LOOKAHEAD := 0.9
const FOE_DAMAGE := 1.7
## Harder foes (docs/enemy-ai.md, "Pressure"), over each one's own numbers: quicker on their
## feet, quicker to read a cue, their blows starting a shade sooner and reaching further by a
## longer step into the swing (the decision to strike keeps its distance: a foe that swings from
## further than its blade reaches only cuts air), less rest between blows. Bosses keep their own.
const FOE_SPEED := 1.12
const FOE_ACCELERATION := 1.15
const FOE_REACTION := 0.72
const FOE_REACH := 0.0
const FOE_LUNGE := 1.4
const FOE_WINDUP := 0.9
const FOE_REST := 0.8
const BOSS_DAMAGE := 1.25
## The double's phases begin below these shares of its health; its blows in the last.
const DOUBLE_PHASES := Vector2(0.66, 0.33)
const DOUBLE_LAST_DAMAGE := 1.6
const LEAD_MAX := 0.45
var _post: Vector3
var _last_seen: Vector3
var _lost_time: float
var _search_time: float
var _strafe_dir: float = 1.0
var _strafe_timer: float
var _hesitate: float = -1.0
var _evade_cooldown: float
var _counter_ready: bool
## Which branch of the decision made the last move (debug overlay, diagnostics).
var debug_branch: StringName

# Tactics (foes with a profile): the intent the motor carries out and the move it is for.
var _profile: TacticsProfile
var _rng := RandomNumberGenerator.new()
var _tick := 0
var _intent: StringName = &"close"
var _intent_since := 0
var _intent_hold := 20
var _decide_at := 0
var _chosen: Dictionary = {}
var _move_target := Vector3.INF
var _move_until := 0
## move id -> tick it may be used again
var _ready_at: Dictionary = {}
## Moves actually started, newest last (for the repeat penalty).
var _history: Array[StringName] = []
## Why each move was refused at the last decision (debug overlay and tests).
var rejections: Dictionary = {}
## Cue records: key -> [tick it was first seen, tick the foe may react, tick it lapses, decided]
var _cues: Dictionary = {}
## What a tier III-IV foe noticed lately: [tick, kind].
var _facts: Array = []
var _known := Vector3.ZERO
var _sighted := Vector3.ZERO
var _was_seeing := false
var _last_decision_distance := -1.0
var _close_band_tick := -1000
var _counter_until := 0
var _sweep_sign := 1.0
var _escaped := false
var _took_off := false
## After a throw the thrower moves to the next firing spot before throwing again.
var _reline := false
var _approach_clear := false
var _approach_check_at := 0
var _prev_known := Vector3.INF
var _observed_vel := Vector3.ZERO
var _hesitate_done := false
var _last_attack_id: StringName = &""
var _last_start_dist := -1.0
var _last_pred_dist := -1.0
var _last_work_range := Vector2.ZERO
var _last_contact_point := Vector3.INF
var _last_contact_outcome: StringName = &"—"

@onready var _combat: Combatant = $Combat
@onready var _heading: Node3D = $Heading
## How far the look still lags below the body after a step up (StepUp).
var _step_lag := 0.0
@onready var _rig: Node3D = $Heading/Rig
@onready var _navigation: NavigationAgent3D = $Navigation


func _ready() -> void:
	add_to_group(&"foes")
	# Foes live under areas that may be turned in the world (the Barrow Downs and the Ashen
	# Hamlet sit across the forest's axis). The body is levelled with the world and the turn
	# handed to its heading, so a heading's own yaw is its world yaw everywhere: the AI aims
	# with world directions and writes them to the heading.
	var world_yaw := global_basis.get_euler().y
	if absf(world_yaw) > 0.0001:
		var at := global_position
		global_basis = Basis.IDENTITY
		global_position = at
		_heading.rotation.y = wrapf(_heading.rotation.y + world_yaw, -PI, PI)
	_post = global_position
	_strafe_dir = 1.0 if randf() < 0.5 else -1.0
	if not boss_enabled:
		_profile = TacticsProfiles.for_role(role)
	# One generator per foe, seeded by what it is and where it stands: the same fight replays
	# the same decisions.
	_rng.seed = hash([String(role), _post.snappedf(0.1)])
	# Its own body too: gait and breath out of step with the pack, its carriage, maybe a limp.
	if _rig.has_method(&"individualize") and not boss_enabled:
		_rig.individualize(hash([String(role), _post.snappedf(0.1), "body"]))
	# Sight checks of a group spread over different ticks.
	_sight_delay = float(get_instance_id() % 8) / 60.0
	_combat.feedback.connect(_on_own_feedback)
	_combat.deferred_contact = true
	# The final outcome of each contact: the rig answers it (lean away, jolt, guard thrown wide).
	if _rig.has_method(&"react"):
		_combat.struck.connect(func(outcome: StringName, away: Vector3, weight: float) -> void: _rig.react(outcome, away, weight))
	_setup_voice()
	_setup_prop_audio()
	if "accent_kinds" in _rig:
		var kinds: Array[StringName] = []
		kinds.assign(ACCENTS.get(role, []))
		_rig.accent_kinds = kinds
	if "role_name" in _rig:
		_rig.role_name = role
	if boss_enabled:
		# A boss is never bowled over, and only heavy, repeated blows make it flinch.
		_combat.steady = true
		_combat.poise = 100.0
	_combat.defeated.connect(func() -> void:
		_forget_fight()
		_rally_pack())
	# Blows hurt (docs/enemy-ai.md, "Pressure"): ordinary foes half as much again, bosses a
	# quarter; the brutes already hit as hard as they should.
	_combat.damage_scale = 1.0 if role == &"brute" else (BOSS_DAMAGE if boss_enabled else FOE_DAMAGE)
	if not boss_enabled:
		_harden()
	if boss_enabled and role == &"double":
		# The hero's double: his size, his sword, quick; a heavy blow can still stagger it.
		_combat.health = _combat.max_health
		_combat.poise = 60.0
		view_angle = 360.0
		for move: String in DOUBLE_MOVES:
			_boss_moves[StringName(move)] = load(DOUBLE + move + ".tres")
		_mind = DoubleMind.new()
		_mind.setup(_rng)
		# Three health bars: each time one runs out it comes back as its next self.
		_combat.lives = 2
		_combat.life_spent.connect(_double_next_phase)
	elif boss_enabled:
		_combat.max_health = 154.0
		_combat.health = _combat.max_health
		_combat.armor = &"plate"
		_rig.scale *= 1.12
		_rig.set_weapon(BOSS_WEAPON)
		$LockPoint.position.y = 1.57
		view_angle = 360.0
		evade_chance = 0.0
		for move in ["slash", "backhand", "thrust", "cleave", "delayed", "leap", "charge", "spin", "ash_wave"]:
			_boss_moves[StringName(move)] = load(BOSS + move + ".tres")


func _setup_voice() -> void:
	voice = NpcVoice.new()
	voice.name = "VoicePoint"
	var head := $LockPoint as Node3D
	voice.position = Vector3(0, (head.position.y if head != null else 1.2) + 0.3, 0)
	$Heading.add_child(voice)
	var speaking := role
	if boss_enabled:
		speaking = &"watcher" if role == &"double" else &"gatekeeper"
	elif _rig.has_method(&"gait_scale"):
		speaking = &"grown"
	voice.setup(speaking, hash([String(role), _post.snappedf(0.1), "voice"]))
	_combat.struck.connect(_voice_contact)
	phase_changed.connect(func(_phase: int) -> void: voice.say(&"boss_phase", 1000 + boss_phase))


func _setup_prop_audio() -> void:
	if role == &"watchman":
		var fire: Node3D = _rig.get("torch_fire")
		if fire != null:
			_torch_crackle = get_node(^"/root/Music").attach_torch(fire.light, -11.0)
	elif role == &"hooker":
		var tip := _rig.find_child("BladeTip", true, false) as Node3D
		if tip != null:
			_hook_scrape = AudioStreamPlayer3D.new()
			_hook_scrape.name = "HookScrape"
			_hook_scrape.stream = preload("res://assets/audio/sfx/hook_scrape.wav")
			_hook_scrape.bus = &"SFX"
			_hook_scrape.volume_db = -9.0
			_hook_scrape.unit_size = 2.5
			_hook_scrape.max_distance = 14.0
			tip.add_child(_hook_scrape)


## The final outcome of a contact, one voice for it.
func _voice_contact(outcome: StringName, _away: Vector3, weight: float) -> void:
	_contacts += 1
	var cue := &""
	match outcome:
		&"death":
			cue = &"death"
		&"guard_break":
			cue = &"guard_break"
		&"stagger":
			cue = &"hurt_heavy"
		&"hurt":
			cue = &"hurt_heavy" if weight >= 0.7 else &"hurt_light"
		&"block":
			cue = &"block_effort" if weight >= 0.65 else &""
	if not cue.is_empty():
		voice.say(cue, _contacts)


## Each tick: attack cues, breath and idle sounds, and audio from held equipment.
func _voice_tick(delta: float) -> void:
	if voice == null:
		return
	if is_instance_valid(_torch_crackle):
		var lit: bool = _rig.torch_fire.is_lit()
		if lit and not _torch_crackle.playing:
			_torch_crackle.play(float(voice.life_id % 7))
		elif not lit and _torch_crackle.playing:
			_torch_crackle.stop()
	var serial: int = _combat.action_serial
	var blow: DuelAttack = _combat.attack
	var dragging := role == &"hooker" and blow != null and blow.clip == &"hook_drag"
	if blow != null and serial != _voice_serial:
		_voice_serial = serial
		var warning := blow.clip == &"torch_swing" if role == &"watchman" else (
			not dragging and (blow.impact >= 0.55 or blow.windup >= 0.45))
		if warning:
			voice.say(&"warning", serial)
	if blow != null and _voice_effort != serial and _combat.action_age >= blow.windup:
		_voice_effort = serial
		voice.say(&"strain" if dragging else &"effort", serial)
		if dragging and is_instance_valid(_hook_scrape):
			_hook_scrape.play()
	elif not dragging and is_instance_valid(_hook_scrape) and _hook_scrape.playing:
		_hook_scrape.stop()
	var flat := Vector2(velocity.x, velocity.z).length()
	voice.tick(delta, _combat.health > 0.0, mode == Mode.HUNT, flat, _combat.action != &"" and _combat.action != &"winded")


func is_engaged() -> bool:
	return ai_enabled and mode == Mode.HUNT and _combat.health > 0.0


## An ally raised the alarm: go and look where it was.
## Risen for the hero (out of a grave, through a door): it turns to the hero and fights at once,
## where an alarm only sends it to look. Sent to look, risen foes used to walk to where the
## hero had stood and past a hero who had moved.
func rouse() -> void:
	if not ai_enabled or _combat.health <= 0.0 or not is_instance_valid(player):
		return
	var offset := player.global_position - global_position
	_heading.rotation.y = atan2(-offset.x, -offset.z)
	_last_seen = player.global_position
	_sighted = player.global_position
	_known = player.global_position
	_risen_voice = true
	_engage()
	_risen_voice = false


func hear_alarm(at: Vector3) -> void:
	if not ai_enabled or _combat.health <= 0.0 or mode == Mode.HUNT:
		return
	# Close by, the pack joins at once and comes for the hero, not for the spot of the cry.
	if is_instance_valid(player) and global_position.distance_to(at) <= PACK_JOIN and not boss_enabled \
			and global_position.distance_to(_post) < leash:
		_last_seen = player.global_position
		_sighted = player.global_position
		_known = player.global_position
		_risen_voice = true
		_engage()
		_risen_voice = false
		return
	mode = Mode.SEARCH
	_last_seen = at
	_search_time = 0.0
	# An ally's alarm: it goes to look, and says so quietly (no cry of its own).
	if voice != null:
		voice.say(&"search")


func _physics_process(delta: float) -> void:
	_tick += 1
	var previous := _combat.action
	_combat.blocking = (role == &"shield" and previous == &"" and _combat.stamina > 0.0
			and (mode == Mode.HUNT or not ai_enabled))
	_combat.aim_target = player
	if role == &"double" and is_instance_valid(player):
		var hero_combat := player.get_node_or_null(^"Combat")
		if hero_combat != null and hero_combat.action == &"roll":
			_hero_rolled_tick = _tick
		if _mind != null:
			_mind.observe(_combat.attack, _combat.action_serial, _combat.action_age, hero_combat)
	_combat.advance(delta)
	if previous != &"" and _combat.action == &"":
		_after_action(previous)
	var second_at := 0.0 if role == &"double" else 0.5
	if (boss_enabled and boss_phase == 1 and _combat.action == &"" and not _combat.contact_frozen
			and _combat.health > 0.0 and _combat.health < _combat.max_health * second_at):
		boss_phase = 2
		evade_chance = 0.5 if role == &"double" else 0.3
		_next_thrust = false
		_plan.clear()
		_combat.start_boss_phase()
		phase_changed.emit(boss_phase)

	_evade_cooldown = maxf(0.0, _evade_cooldown - delta)
	var lunge := _combat.lunge_speed()
	var motion := -_heading.global_basis.z * lunge
	var direct := lunge > 0.0
	if _combat.action == &"roll":
		var age := _combat.action_age
		motion = _combat.dodge_direction * 7.2 * smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.24, 0.48, age))
		direct = true
	elif ai_enabled and is_instance_valid(player) and _combat.action == &"" and not _combat.contact_frozen:
		motion = _unstick(_think(delta), delta)
	elif ai_enabled and is_instance_valid(player):
		_track_windup(delta)
	elif not ai_enabled and scripted_motion != Vector3.INF and _combat.action == &"" and not _combat.contact_frozen:
		motion = scripted_motion
	var leaping := _leap_motion(delta)
	if _leap_in_time > 0.0:
		_leap_in_time -= delta
		leaping = _leap_in_velocity
		if is_on_floor() and _leap_in_time < _leap_in_duration * 0.6:
			_leap_in_time = 0.0
			_rig.absorb(0.8)
	_spin(delta)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if _combat.contact_frozen:
		horizontal = Vector3.ZERO
	elif leaping != Vector3.INF:
		horizontal = leaping
	elif direct:
		horizontal = motion
	else:
		var braking := motion.length_squared() < horizontal.length_squared() or motion.dot(horizontal) < 0.0
		horizontal = horizontal.move_toward(motion, (deceleration if braking else acceleration) * delta)
	horizontal += _combat.push
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity += get_gravity() * delta * (1.3 if velocity.y > 0.0 else 1.8)
	_step_lag = StepUp.settle(_heading, _step_lag, StepUp.climb(self, delta), delta)
	move_and_slide()
	_watch_landing()
	_watch_progress(motion, delta)
	var local_velocity := _heading.global_basis.inverse() * get_real_velocity()
	# The gait is chosen by real ground speed against the body's size, as for the hero: a slow
	# brute walks with long steps, a spearman closing at 2.6 m/s jogs, a ghoul runs. (Dividing by
	# its own pursuit speed made every foe play a full run at any speed, feet paddling 3-4x faster
	# than the ground.)
	var local_motion := Vector2(local_velocity.x, local_velocity.z) / (GAIT_REFERENCE * _gait_scale())
	_rig.guard_up = mode == Mode.HUNT or not ai_enabled
	if "on_floor" in _rig:
		_rig.on_floor = is_on_floor()
	_rig.track_velocity(get_real_velocity(), delta, _combat.action != &"")
	if "look_target" in _rig:
		# Eyes on the hero while it can see him in a fight; otherwise it glances about.
		var watching := ai_enabled and mode == Mode.HUNT and _visible and is_instance_valid(player) and _combat.health > 0.0
		_rig.look_target = player.global_position + Vector3.UP * 1.5 if watching else Vector3.INF
	var clip := _combat.clip()
	if boss_enabled:
		_rig.wide_stance = float(boss_phase == 2)
		var attack := _combat.attack
		if attack != null:
			if attack.delay > 0.0:
				clip = &"keeper_delayed"
			elif attack.leap > 0.0:
				clip = &"keeper_leap"
			elif clip in [&"enemy_thrust", &"stab"]:
				clip = &"keeper_lunge"
	_rig.apply_motion(clip, _combat.pose_phase(), local_motion, delta)
	_combat.resolve_contact()
	_voice_tick(delta)


## Wanting to walk but barely moving (a body or prop in the way the path did not foresee) for
## a moment sends the foe sideways around it for a second.
## Breaks cover: a ballistic leap onto target (an ambush from the trees), then the hunt.
func leap_in(target: Vector3, duration: float = 0.8) -> void:
	var offset := target - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	_leap_in_velocity = flat / duration
	_leap_in_duration = duration
	_leap_in_time = duration
	# Gravity runs at 1.3 g rising and 1.8 g falling; 1.55 g lands close enough.
	var g := get_gravity().length() * 1.55
	velocity = _leap_in_velocity
	velocity.y = (offset.y + 0.5 * g * duration * duration) / duration
	if flat.length_squared() > 0.01:
		_heading.rotation.y = atan2(-flat.x, -flat.z)
	_combat.start_jump(duration)
	_post = target
	_engage()
	_last_seen = player.global_position if is_instance_valid(player) else target


## A combat leap hurts only once it has really landed: off the floor after the take-off, then
## on it again inside the active window. A leap that falls short or never lands does nothing.
func _watch_landing() -> void:
	var attack := _combat.attack
	if attack == null or not attack.landing_strike or _combat.leap_landed:
		return
	if not is_on_floor():
		_took_off = true
	elif _took_off and _combat.action_age >= attack.windup * 0.55:
		_combat.leap_landed = true
		_rig.absorb(0.6)


func _watch_progress(wanted: Vector3, delta: float) -> void:
	var real := get_real_velocity()
	real.y = 0.0
	var trying := ai_enabled and _combat.action == &"" and wanted.length() > pursuit_speed * 0.4
	if trying and real.length() < wanted.length() * 0.25:
		_stuck_time += delta
	else:
		_stuck_time = maxf(0.0, _stuck_time - delta * 2.0)
	if _stuck_time > 0.6 and _unstick_time <= 0.0:
		_stuck_time = 0.0
		_unstick_time = 1.0
		var side := wanted.normalized().cross(Vector3.UP)
		if not _clear(side):
			side = -side
		elif randf() < 0.5 and _clear(-side):
			side = -side
		_unstick_dir = side


func _unstick(motion: Vector3, delta: float) -> Vector3:
	if _unstick_time <= 0.0 or motion.length_squared() < 0.01:
		return motion
	_unstick_time -= delta
	if _unstick_time <= 0.0:
		# Plan afresh from where the detour ended rather than walking back to a stale waypoint.
		_has_path = false
	return (_unstick_dir * 0.85 + motion.normalized() * 0.35).normalized() * motion.length()


func _after_action(previous: StringName) -> void:
	var hurt := previous in [&"stagger", &"flinch", &"dazed", &"knockdown"]
	_cooldown = 0.36 if hurt else attack_rest * randf_range(0.8, 1.5)
	var attacked := previous not in [&"roll", &"flinch", &"stagger", &"dazed", &"knockdown", &"winded", &"boss_phase", &"dead", &"parry"]
	if attacked:
		_last_contact_outcome = &"hit" if _combat.last_attack_hit else &"miss"
		_last_contact_point = _combat.last_contact_point
	_hesitate = -1.0
	_hesitate_done = false
	if hurt or previous == &"boss_phase":
		_plan.clear()
		_blows = 0
		if hurt and randf() < backoff_chance:
			_retreat = randf_range(0.35, 0.6)
	elif not _plan.is_empty() and _profile != null and not _string_goes_on():
		# The player left the sector or the reach: the string ends at the first blow.
		_plan.clear()
	elif not _plan.is_empty():
		# The next blow of a combo follows straight on, re-aimed at the player.
		_cooldown = 0.0
		if is_instance_valid(player):
			var offset := player.global_position - global_position
			_heading.rotation.y = lerp_angle(_heading.rotation.y, atan2(-offset.x, -offset.z), 0.65)
		var next: DuelAttack = _plan.pop_front()
		if _combat.start_attack(next):
			_blows += 1
			_last_impact = next.impact
		return
	else:
		boss_move = &""
	if attacked and previous != &"" and _combat.health > 0.0:
		# A string or a heavy blow leaves the attacker winded: the player's window to answer.
		var window := _response_window(_blows, _last_impact)
		_blows = 0
		if window > 0.0:
			_combat.start_rest(window)
			_director_release()
			return
	if previous not in [&"roll", &"flinch", &"stagger"]:
		_director_release()
	if retreat_after_attack > 0.0 and not hurt and previous != &"dead":
		_retreat = retreat_after_attack


## From its eyes to the player's head or chest: low cover (headstones, a parapet, a rise of the
## ground) hides a crouching body, not a standing one. The ray from the hips used to stop at
## every gravestone, and foes walked past a player in plain view.
func _line_of_sight() -> bool:
	var space := get_world_3d().direct_space_state
	var eye := global_position + Vector3.UP * 1.55
	for height: float in [1.5, 1.05]:
		var sight := PhysicsRayQueryParameters3D.create(eye, player.global_position + Vector3.UP * height, 1)
		sight.exclude = [get_rid()]
		if space.intersect_ray(sight).is_empty():
			return true
	return false


func _think(delta: float) -> Vector3:
	var offset := player.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	_sight_delay -= delta
	if _sight_delay <= 0.0:
		# Every 6-10 ticks within fighting distance, every 15-24 further out.
		_sight_delay = (0.1 + 0.067 * _rng.randf()) if distance < 12.0 else (0.25 + 0.15 * _rng.randf())
		_visible = _line_of_sight()
		if _visible:
			# The last trustworthy sighting: where the ray actually reached the player.
			_sighted = player.global_position
	var facing := -_heading.global_basis.z
	var in_cone := distance < 2.0 or facing.angle_to(offset.normalized()) <= deg_to_rad(view_angle * 0.5)
	var heard := distance < 5.0 and bool(player.get(&"sprinting"))
	# Alert (searching after an alarm or a lost sight) it looks all round within its notice
	# distance: a hero beside or behind an alert foe is found, not walked past.
	var alert := mode == Mode.SEARCH and distance <= notice_distance * 0.85
	var reach := maxf(notice_distance * 1.6, HUNT_SIGHT) if mode == Mode.HUNT else notice_distance
	var sees := _visible and distance <= reach and (in_cone or mode == Mode.HUNT or alert)
	var player_from_post := player.global_position.distance_to(_post)
	# The hero in plain sight and close: no foe walks home past him, whatever its post. (Going
	# home on the leash alone sent foes off to their posts by the gate while the hero stood a
	# metre away, and they would not turn back until he came near their post.)
	var near_hero := _visible and distance < maxf(notice_distance, NEAR_HERO)
	match mode:
		Mode.IDLE, Mode.RETURN, Mode.SEARCH:
			# Hysteresis: a foe heading home only turns back once the player is inside its leash,
			# or right in front of it.
			if (sees or heard) and (boss_enabled or mode != Mode.RETURN or player_from_post < leash * 0.85 or near_hero):
				_engage()
			else:
				debug_branch = &"wander"
				return _wander(delta)
	if mode == Mode.HUNT and not sees and distance < TRACK_RADIUS and pursuit_speed > 0.1:
		# Close by, a hunting foe keeps track of the hero by ear round a corner, a cart or a
		# grave: it goes round to him by the navmesh instead of standing where it last saw him
		# and giving up. Blows still need him in plain sight.
		_sighted = player.global_position
		_last_seen = player.global_position
		_lost_time = 0.0
	elif sees:
		_last_seen = _sighted
		_lost_time = 0.0
	else:
		_lost_time += delta
		# Out of sight it goes to where it last saw the player; once there (or after a long
		# while) it searches, then gives up.
		var arrived := global_position.distance_to(_last_seen) < 1.2
		# A foe that cannot go there (a sentry told to stand) searches from where it is.
		var stuck := pursuit_speed <= 0.1 and _lost_time > 2.5
		# Arrived where it last saw him and still nothing: it keeps looking there a while (the
		# hero ducked out of sight, he did not vanish) before it goes over to searching.
		if not boss_enabled and _lost_time > SIGHT_GRACE and ((arrived and _lost_time > 3.0) or stuck or _lost_time > HUNT_GIVE_UP):
			mode = Mode.SEARCH
			_search_time = 0.0
			_hunt_ended_at = _tick / 60.0
			if voice != null:
				voice.say(&"search")
			_forget_fight()
			return Vector3.ZERO
	if not boss_enabled and global_position.distance_to(_post) > leash and player_from_post > leash * 0.9 and not near_hero:
		mode = Mode.RETURN
		_hunt_ended_at = _tick / 60.0
		_forget_fight()
		return Vector3.ZERO
	# What it acts on: the player while seen and for a short grace, then the last seen spot.
	# Where the player went behind the wall is not known.
	# Between sight checks the live position is used only while it stays near the last sighting:
	# a player who vanished behind a wall is not followed through it.
	var near_sighting := player.global_position.distance_to(_last_seen) < 1.5
	_known = player.global_position if ((sees or _lost_time < SIGHT_GRACE) and near_sighting) or boss_enabled else _last_seen
	if sees and _prev_known != Vector3.INF and delta > 0.0:
		var raw_vel := (_known - _prev_known) / delta
		raw_vel.y = 0.0
		_observed_vel = _observed_vel.lerp(raw_vel.limit_length(7.5), 1.0 - exp(-10.0 * delta))
	elif not sees:
		_observed_vel = _observed_vel.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
	_prev_known = _known
	offset = _known - global_position
	offset.y = 0.0
	distance = offset.length()

	var aim := atan2(-offset.x, -offset.z)
	_heading.rotation.y = rotate_toward(_heading.rotation.y, aim, turn_rate * delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	var away := -offset.normalized()
	if _retreat > 0.0:
		_retreat -= delta
		debug_branch = &"retreat"
		return away * pursuit_speed * 0.9 if _clear(away) else Vector3.ZERO
	if _backstep > 0.0:
		_backstep -= delta
		if _backstep <= 0.0:
			# The lunge is its own decision: only if the player is still across an open gap.
			var gap_ok := _visible and distance > 2.6 and distance < 6.5 and _probe(offset.normalized(), minf(distance - 1.2, 3.0))
			if gap_ok:
				_attack_now()
			else:
				_plan.clear()
				boss_move = &""
		return away * pursuit_speed * 1.6 if _probe(away, 0.6) else Vector3.ZERO
	if _try_evade(distance, away):
		return Vector3.ZERO
	if _profile != null:
		return _tactics(delta, distance, offset)
	if _plan.is_empty():
		_plan = _choose_plan(distance)
	var definition: DuelAttack = _plan[0]
	if role == &"thrower" and _visible and distance < 3.1 and _clear(away):
		return away * (pursuit_speed * 0.72)
	var opening := _player_opening()
	var may_attack := _cooldown == 0.0 or (_counter_ready and distance < definition.reach)
	if may_attack and not _has_token():
		may_attack = Director.request(self, token_cost, opening or _counter_ready)
	if not may_attack:
		debug_branch = &"circle"
		return _circle(distance, definition, delta)
	var stop_distance := definition.reach - 0.55
	if distance > stop_distance or not _visible:
		# The last few metres in plain sight are walked straight: a navmesh path can end short of
		# a player standing at its edge, which used to leave foes waiting just out of reach.
		if _visible and distance < 6.0 and _clear(offset.normalized()):
			debug_branch = &"close_in"
			return offset.normalized() * pursuit_speed
		debug_branch = &"path"
		return _navigate_to(_known)
	_has_path = false
	debug_branch = &"in_range"
	if _hesitate < 0.0:
		# A beat of reaction time before committing; openings and counters skip it.
		_hesitate = 0.0 if opening or _counter_ready or boss_enabled else randf_range(0.0, 0.3)
	_hesitate -= delta
	if _hesitate <= 0.0 and absf(angle_difference(_heading.rotation.y, aim)) < 0.25:
		_counter_ready = false
		if boss_move == &"charge" and distance < 4.2:
			if _probe(away, 1.0):
				# Give ground first, then decide again whether to drive the thrust across the gap.
				_backstep = 0.42
				return away * pursuit_speed
			# Nowhere to step back to: the close cuts instead.
			_plan = _boss_plan(1.0)
		_attack_now()
	return Vector3.ZERO


func _engage() -> void:
	if mode != Mode.HUNT:
		mode = Mode.HUNT
		_lost_time = 0.0
		if not _alerted:
			_alerted = true
			noticed.emit()
		# One cry per hunt: again only after the last hunt has been over for 5 s. A body
		# risen from a grave already spoke as it came up; a boss announces itself.
		if voice != null and not _risen_voice and _tick / 60.0 - _hunt_ended_at >= 5.0:
			voice.say(&"boss_intro" if boss_enabled or voice.profile.family == &"grown" else &"notice", 5000 + _tick)
		Director.alert(self, 9.0)


func _wander(delta: float) -> Vector3:
	match mode:
		Mode.SEARCH:
			_search_time += delta
			if _search_time > 5.0 or global_position.distance_to(_last_seen) < 1.0:
				if _search_time > 5.0:
					mode = Mode.RETURN
					# Giving up the search, it looks round the last corner before it goes.
					if _rig.has_method(&"accent"):
						_rig.accent(&"look_corner")
				return Vector3.ZERO
			_face(_last_seen, delta)
			return _navigate_to(_last_seen) * 0.75
		Mode.RETURN:
			if global_position.distance_to(_post) < 0.8:
				mode = Mode.IDLE
				return Vector3.ZERO
			_face(_post, delta)
			return _navigate_to(_post) * 0.6
	return Vector3.ZERO


## Keeps a ring around the player while another foe has the attack: strafing sideways,
## easing in and out to hold the spacing, pausing now and then, never stacking on allies.
func _circle(distance: float, definition: DuelAttack, delta: float) -> Vector3:
	var ring := circle_distance
	if ring <= 0.0:
		ring = clampf(definition.reach + 1.3, 3.0, 5.5)
		if role == &"thrower":
			ring = 7.0
	if distance > ring + 3.0 or not _visible:
		return _navigate_to(_known)
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		var roll := randf()
		_strafe_dir = 0.0 if roll < 0.1 else (1.0 if roll < 0.55 else -1.0)
		_strafe_timer = randf_range(0.4, 0.8) if _strafe_dir == 0.0 else randf_range(1.2, 2.6)
	var toward := (player.global_position - global_position)
	toward.y = 0.0
	toward = toward.normalized()
	var tangent := toward.cross(Vector3.UP) * _strafe_dir
	var steer := tangent * 0.85 + toward * clampf((distance - ring) * 0.9, -1.0, 1.0)
	for other in get_tree().get_nodes_in_group(&"foes"):
		if other == self or not other.is_inside_tree():
			continue
		var gap: Vector3 = global_position - other.global_position
		gap.y = 0.0
		if gap.length() < 1.6 and gap.length() > 0.01:
			steer += gap.normalized() * (1.6 - gap.length()) * 1.5
	if steer.length_squared() < 0.01:
		return Vector3.ZERO
	if not _clear(steer.normalized()):
		_strafe_dir = -_strafe_dir
	return steer.limit_length(1.0) * pursuit_speed * 0.55


## Rolls away from a swing about to land, if it will reach and the foe is quick enough.
## One decision per seen swing (its action serial), made once the foe's reaction time has passed
## since it first saw the windup: a long windup does not mean more chances to dodge.
func _try_evade(distance: float, away: Vector3) -> bool:
	if evade_chance <= 0.0 or _evade_cooldown > 0.0 or not _visible:
		return false
	var threat: Node = player.get_node_or_null("Combat")
	# Too late once the blow is about to land (a roll needs a few ticks to clear the arc).
	if threat == null or threat.attack == null or threat.action_age > threat.attack.windup - 0.07:
		return false
	var key := "swing:%d" % threat.action_serial
	if not _cue_ready(key) or threat.action_serial == _evaded_serial:
		return false
	_evaded_serial = threat.action_serial
	if distance > threat.attack.reach + 0.6:
		return false
	if _rng.randf() >= evade_chance:
		return false
	var side := away.cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var direction := (away + side * 0.8).normalized()
	# The way out is checked before the roll: a wall or a drop behind means no roll.
	if not _probe(direction, 1.4):
		direction = away
		if not _probe(direction, 1.4):
			return false
	_evade_cooldown = 1.5 + _rng.randf()
	return _combat.start_roll(direction)


## Ordinary foes over their own numbers (see FOE_SPEED and the rest). Each foe gets its own copy
## of its attacks, so the shared resources stay as authored.
func _harden() -> void:
	# The husk's pace is its lurch: quicker, it overruns the hero instead of reaching him.
	if role != &"husk":
		pursuit_speed *= FOE_SPEED
		acceleration *= FOE_ACCELERATION
	attack_rest *= FOE_REST
	# One copy per attack: a foe whose light and heavy are the same move keeps them the same
	# (the AI tells a distinct heavy by identity).
	var copies := {}
	for key: StringName in [&"light_attack", &"heavy_attack"]:
		var attack: Resource = _combat.get(key)
		if attack == null:
			continue
		if copies.has(attack):
			_combat.set(key, copies[attack])
			continue
		var sharper: Resource = attack.duplicate()
		copies[attack] = sharper
		if sharper.get(&"leap") <= 0.0:
			sharper.set(&"reach", float(sharper.get(&"reach")) + FOE_REACH)
		sharper.set(&"lunge_speed", float(sharper.get(&"lunge_speed")) * FOE_LUNGE)
		sharper.set(&"windup", float(sharper.get(&"windup")) * FOE_WINDUP)
		_combat.set(key, sharper)


## A cue the foe sees (a windup, a stumble, a recovery) is recorded the first time it is seen;
## the foe may act on it only after its reaction time, drawn once per cue.
func _cue_ready(key: String) -> bool:
	if not _cues.has(key):
		var span := _profile.reaction_ticks if _profile != null else (Vector2i(9, 13) if pursuit_speed >= 4.0 or evade_chance >= 0.5 else Vector2i(12, 17))
		if not boss_enabled:
			span = Vector2i(roundi(span.x * FOE_REACTION), roundi(span.y * FOE_REACTION))
		_cues[key] = [_tick, _tick + _rng.randi_range(span.x, span.y), _tick + 120, -1]
	return _tick >= _cues[key][1]


func _prune_cues() -> void:
	for key in _cues.keys():
		if _tick > _cues[key][2]:
			_cues.erase(key)


## Only what can be seen: a reeling hero or a swing in recovery, judged once per such moment.
## The hero's stamina and queued commands are not read.
func _player_opening() -> bool:
	if not _visible:
		return false
	var threat: Node = player.get_node_or_null("Combat")
	if threat == null:
		return false
	var key := ""
	if threat.action in [&"flinch", &"stagger", &"dazed", &"knockdown"]:
		key = "reel:%d" % threat.action_serial
	elif threat.attack != null and threat.action_age > threat.attack.windup + threat.attack.active:
		key = "open:%d" % threat.action_serial
	if key.is_empty() or not _cue_ready(key):
		return false
	if _cues[key][3] < 0:
		_cues[key][3] = 1 if _rng.randf() <= punish_chance else 0
	return _cues[key][3] == 1


## Swings track the player through the early windup, then commit (30-45% windup, 20-35° frontal).
func _track_windup(delta: float) -> void:
	var attack := _combat.attack
	if attack == null or attack.spin:
		return
	if _combat.action_serial != _tracked_serial:
		_tracked_serial = _combat.action_serial
		_track_start_yaw = _heading.rotation.y
	var is_wide := attack.sweep_turn > 0.0 or token_cost >= 2 or boss_enabled
	var track_share := 0.6 if is_wide else 0.55
	if _combat.action_age > attack.windup * track_share:
		return
	var limit := deg_to_rad(65.0 if boss_enabled else (55.0 if is_wide else 45.0))
	# Toward where the hero will be when the blade comes through, not where he stands now.
	var until_cut := clampf(attack.windup + attack.delay - _combat.action_age + attack.active * 0.5, 0.0, LEAD_MAX)
	var offset := player.global_position + _observed_vel * until_cut - global_position
	var wanted := clampf(angle_difference(_track_start_yaw, atan2(-offset.x, -offset.z)), -limit, limit)
	_heading.rotation.y = rotate_toward(_heading.rotation.y, _track_start_yaw + wanted, turn_rate * 0.9 * delta)


func _on_own_feedback(cue: StringName, _at: Vector3, _strength: float) -> void:
	# Being struck always starts a fight, even from behind or mid-search.
	if cue in [&"hit", &"block", &"guard_break"] and ai_enabled and is_instance_valid(player) and _combat.health > 0.0:
		_engage()
		_last_seen = player.global_position
	if cue == &"block" and role == &"shield" and _rng.randf() < 0.6:
		_counter_ready = true
		_cooldown = 0.0
		# A blocked blow opens a short window for the shield's answer (if the player is in front).
		_counter_until = _tick + 60
		_decide_at = _tick


func _face(target: Vector3, delta: float) -> void:
	var offset := target - global_position
	offset.y = 0.0
	if offset.length_squared() > 0.01:
		_heading.rotation.y = rotate_toward(_heading.rotation.y, atan2(-offset.x, -offset.z), turn_rate * 0.6 * delta)


func _navigate_to(target: Vector3) -> Vector3:
	if not _has_path or _navigation.target_position.distance_squared_to(target) > 0.16:
		_navigation.target_position = target
		_has_path = true
	var step := _navigation.get_next_path_position() - global_position
	step.y = 0.0
	return step.normalized() * pursuit_speed


func _has_token() -> bool:
	return boss_enabled or Director.holds(self)


func _director_release() -> void:
	if not boss_enabled:
		Director.release(self)


## Seconds a foe stands winded after a string of blows or one heavy swing. Bosses and heavies
## give one or two blows' worth; ordinary foes only after a combo.
func _response_window(blows: int, impact: float) -> float:
	if boss_enabled and role == &"double":
		# Quick, but a string or a heavy blow still leaves it open for a moment (a shorter one
		# in the last phase, and only after its longer strings).
		if boss_phase == 3:
			return 0.4 if blows >= 4 else (0.25 if blows >= 2 else 0.0)
		if boss_phase == 2:
			# The greatsword's weight: a heavy blow or a string leaves it open longer.
			return 0.75 if blows >= 2 else (0.55 if impact >= 0.8 else 0.0)
		return (0.6 if blows >= 3 else 0.45) if blows >= 2 or impact >= 0.75 else 0.0
	if boss_enabled:
		return (0.95 if blows >= 3 else 0.7) if blows >= 2 or impact >= 0.75 else 0.0
	if token_cost >= 2:
		return 0.85 if impact >= 0.6 or blows >= 2 else 0.4
	return 0.55 if blows >= 2 else 0.0


func _attack_now() -> void:
	if _plan.is_empty():
		return
	var definition: DuelAttack = _plan.pop_front()
	if _combat.start_attack(definition):
		if not boss_enabled:
			Director.confirm(self)
		_blows = 1
		_last_impact = definition.impact
		_next_thrust = not _next_thrust
		if definition.leap > 0.0 and is_instance_valid(player):
			_leap_target = player.global_position
	else:
		_plan.clear()
		_director_release()


func _clear(direction: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP,
		global_position + Vector3.UP + direction * 1.1, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## One attack for ordinary foes; a gap closer when the heavy reaches much further.
func _choose_plan(distance: float) -> Array:
	if boss_enabled:
		return _double_plan(distance) if role == &"double" else _boss_plan(distance)
	var light := _combat.light_attack
	var heavy := _combat.heavy_attack
	if heavy != light and (heavy.leap > 0.0 or heavy.reach > light.reach + 0.7):
		if distance > light.reach - 0.2 and distance < heavy.reach + 1.5:
			return [heavy]
		return [heavy] if randf() < 0.25 else [light]
	if heavy != light and randf() < 0.3:
		# Ordinary foes string two blows together now and then.
		return [light, heavy]
	return [heavy if _next_thrust else light]


## The Ash Gatekeeper reads range and phase, never repeats a move back to back, and chains
## combos. Close: cuts, a three-blow string, a delayed overhead, a spin in phase two. Middle:
## thrusts, a charging lunge after a backstep. Far: a leaping slam, ash waves in phase two.
func _boss_plan(distance: float) -> Array:
	var two := boss_phase == 2
	var options := {}
	if distance < 3.0:
		options = {&"slash": 3, &"trio": 3 if two else 2, &"thrust": 1, &"delayed": 2, &"spin": 3 if two else 0}
	elif distance < 6.0:
		options = {&"thrust": 2, &"charge": 2, &"delayed": 1, &"leap": 1, &"ash_wave": 2 if two else 0}
	else:
		options = {&"leap": 3, &"charge": 2, &"ash_wave": 3 if two else 0}
	options.erase(_last_move)
	var total := 0
	for weight in options.values():
		total += weight
	var roll := randi() % maxi(total, 1)
	var move: StringName = &"slash"
	for key in options:
		roll -= options[key]
		if roll < 0:
			move = key
			break
	_last_move = move
	boss_move = move
	match move:
		&"trio":
			return [_boss_moves[&"slash"], _boss_moves[&"backhand"], _boss_moves[&"cleave"]]
		&"slash":
			return [_boss_moves[&"slash"], _boss_moves[&"spin"]] if two and randf() < 0.4 else [_boss_moves[&"slash"]]
		&"thrust":
			return [_boss_moves[&"thrust"], _boss_moves[&"cleave"]] if two else [_boss_moves[&"thrust"]]
	return [_boss_moves[move]]


## The double (docs/double.md): the hero's own shape, quick and hard to read. Openers that
## look alike end differently: the same cut comes at once or held back; a heavy windup may be a
## feint that turns into a thrust, a sweep, a held cut or the real cleave; strings run one to
## four blows and end on different finishers; a hero who has just rolled meets a held thrust or
## a dash. Never the same opener twice running; the second phase adds spins and longer strings.
func _double_plan(distance: float) -> Array:
	var state := {}
	var hero_combat := player.get_node_or_null(^"Combat") if is_instance_valid(player) else null
	if hero_combat != null:
		var hero_attack: DuelAttack = hero_combat.attack
		var age: float = hero_combat.action_age
		var swinging: bool = hero_attack != null and hero_combat.action not in [&"", &"roll", &"dead"]
		state.attacking = swinging and age < hero_attack.windup + hero_attack.active
		state.recovering = swinging and age >= hero_attack.windup + hero_attack.active
		state.guarding = bool(hero_combat.blocking)
		var away := player.global_position - global_position
		away.y = 0.0
		var hero_velocity: Vector3 = (player as CharacterBody3D).velocity
		state.retreating = away.length() > 0.1 and hero_velocity.dot(away.normalized()) > 1.5
	state.rolled = _tick - _hero_rolled_tick < 40
	var plan: Array = _mind.plan(distance, state)
	plan_serial += 1
	_last_move = _mind.last_option
	boss_move = _mind.last_option
	return plan


## The double's next self, when a health bar runs out (it comes back full): the greatsword
## it carried (slow, huge, shockwaves and ash), then a knife, what is left (frantic). Each its
## own moveset (scenes/ai/double_mind.gd), pace, guard and weight.
func _double_next_phase() -> void:
	boss_phase += 1
	_mind.phase = boss_phase
	_plan.clear()
	var fx := get_node_or_null(^"/root/RetroFX")
	if fx != null:
		fx.shockwave(global_position + Vector3.UP * 0.1, 1.0)
		fx.dust(global_position, 24)
	if boss_phase == 2:
		_rig.set_weapon(load("res://scenes/combat/weapons/greatsword.tres"))
		pursuit_speed = 3.4
		evade_chance = 0.3
		attack_rest = 0.45
		_combat.damage_scale = 1.4
		_combat.steady = true
	else:
		_rig.set_weapon(load("res://scenes/combat/weapons/dagger.tres"))
		pursuit_speed = 5.2
		evade_chance = 0.7
		attack_rest = 0.1
		turn_rate *= 1.35
		_combat.damage_scale = DOUBLE_LAST_DAMAGE
		_combat.steady = false
	_combat.start_boss_phase()
	phase_changed.emit(boss_phase)


## Horizontal velocity for the airborne part of a leaping attack, or INF when not leaping.
func _leap_motion(_delta: float) -> Vector3:
	var attack := _combat.attack
	if attack == null or attack.leap <= 0.0 or _combat.contact_frozen:
		return Vector3.INF
	var start := attack.windup * 0.55
	var land := attack.windup + attack.active * 0.5
	if _combat.action_age < start or _combat.action_age > land:
		return Vector3.INF
	if is_on_floor() and _combat.action_age < start + 0.05:
		# A hop timed to come down at the middle of the cutting window: up at 1.3 g, down at
		# 1.8 g (as _physics_process falls), so the airtime is vy / g x 1.423. A fixed 4.2 m/s
		# kept a ghoul in the air past its window and every pounce landed harmless.
		velocity.y = (land - start) * get_gravity().length() / 1.423
	var to_target := _leap_target - global_position
	to_target.y = 0.0
	# A profiled leap aims at a checked landing spot; the old kind aims at the player.
	var span: float = minf(to_target.length() - (0.0 if attack.landing_strike else 1.0), attack.leap)
	if span <= 0.0:
		return Vector3.ZERO
	# What is left of the way over what is left of the time: dividing by the whole flight
	# slowed the leap as it closed, and pounces came down a metre short of their mark.
	return to_target.normalized() * span / maxf(land - _combat.action_age, 0.05)


func _spin(delta: float) -> void:
	var attack := _combat.attack
	if attack == null or _combat.contact_frozen:
		return
	if attack.sweep_turn > 0.0:
		# The sweep turns the body through its arc while it cuts, toward the side chosen at the
		# start: the arc follows the swing, not the player.
		if _combat.action_age >= attack.windup and _combat.action_age < attack.windup + attack.active:
			_heading.rotation.y = wrapf(_heading.rotation.y + deg_to_rad(attack.sweep_turn) * _sweep_sign * delta / attack.active, -PI, PI)
		return
	if not attack.spin:
		return
	if _combat.action_age >= attack.windup and _combat.action_age < attack.windup + attack.active:
		_heading.rotation.y = wrapf(_heading.rotation.y + TAU * delta / attack.active, -PI, PI)


# ---------------------------------------------------------------- tactics (profiled foes)

## The hunt for a foe with a tactics profile: an intent (close, hold, reposition, retreat,
## attack) chosen every 6-10 ticks or when something changes, carried out by the motor below.
func _tactics(delta: float, distance: float, offset: Vector3) -> Vector3:
	if _profile.tier == TacticsProfile.Tier.BOSS and boss_phase == 1 and _combat.health < _combat.max_health * 0.55:
		# The second phase starts after the blow in hand, with its own stance first.
		boss_phase = 2
		_plan.clear()
		_combat.start_boss_phase()
		phase_changed.emit(boss_phase)
		return Vector3.ZERO
	var seeing := _visible
	var band: Vector2 = _profile.band
	var outside := distance > band.y + _profile.hysteresis or distance < band.x - _profile.hysteresis
	var event := seeing != _was_seeing
	_was_seeing = seeing
	if distance < band.x + 0.1:
		_close_band_tick = _tick
	if _intent == &"attack" and not _chosen.is_empty() and not _legal(_chosen, distance, true):
		event = true
	if (_intent in [&"hold", &"close"] and outside and _tick - _intent_since > 6):
		event = true
	var travelling := _intent in [&"reposition", &"retreat"] and _tick < _move_until and _move_target != Vector3.INF
	if not travelling and (_tick >= _decide_at or event):
		_decide(distance, offset)
	match _intent:
		&"attack":
			return _commit(delta, distance, offset)
		&"reposition", &"retreat":
			return _travel(distance, offset)
		&"hold":
			debug_branch = &"hold"
			_face(_known, delta)
			return Vector3.ZERO
	debug_branch = &"close"
	# Without a turn to attack it closes only to the edge of its band; the last step is the
	# attack's own (with a token). Exception: if the opener is blocked by an obstacle (e.g. a
	# headstone blocking a leap) and a shorter melee move is ready, close toward that move so
	# navigation routes around the obstacle instead of stalling at band.y.
	var stop_dist: float = band.y - 0.2 if _has_token() else band.y + 0.4
	var close_fallback := _blocked_opener_fallback_range()
	if close_fallback > 0.0:
		stop_dist = minf(stop_dist, close_fallback)
	return _approach(distance, offset, stop_dist)


func _blocked_opener_fallback_range() -> float:
	if _profile == null or rejections.is_empty():
		return -1.0
	var opener_blocked := false
	for id: StringName in rejections:
		var reason: String = String(rejections[id])
		if reason in ["no safe landing", "no open line for the lunge"]:
			opener_blocked = true
			break
	if not opener_blocked:
		return -1.0
	var best := -1.0
	for entry: Dictionary in _profile.moves:
		if String(rejections.get(entry.id, "")) == "too far" and not (&"projectile" in entry.tags):
			var w := _working_range(entry, _attack_of(entry))
			best = maxf(best, w.y)
	return best


func _decide(distance: float, offset: Vector3) -> void:
	_decide_at = _tick + 6 + int(get_instance_id() % 5)
	_prune_cues()
	_remember(distance, offset)
	_last_decision_distance = distance
	var choice := _choose_move(distance, offset)
	var previous := _intent
	if choice != &"":
		_chosen = _profile.move(choice)
		_set_intent(&"attack")
		return
	_chosen = {}
	var band: Vector2 = _profile.band
	if _reline and _plan_side(offset):
		_reline = false
		_set_intent(&"reposition")
		return
	# Tight quarters for a thrower: one step out of reach, then it stands its ground.
	if _profile.role == &"thrower" and distance < 3.1 and not _escaped:
		if _plan_retreat(offset):
			_escaped = true
			_set_intent(&"retreat")
			return
	if distance > band.y + (_profile.hysteresis if previous == &"close" else 0.0) or _blocked_opener_fallback_range() > 0.0:
		_set_intent(&"close")
	elif distance < band.x - _profile.hysteresis and _profile.can_retreat and _plan_retreat(offset):
		_set_intent(&"retreat")
	elif _profile.can_reposition and _rng.randf() < 0.55 and _plan_side(offset):
		_set_intent(&"reposition")
	elif _profile.tier == TacticsProfile.Tier.INSTINCT:
		# A husk keeps pressing in.
		_set_intent(&"close")
	else:
		_set_intent(&"hold")
	if distance >= band.x - _profile.hysteresis:
		_escaped = false


func _set_intent(intent: StringName) -> void:
	if intent != _intent:
		_intent = intent
		_intent_since = _tick
		_intent_hold = _rng.randi_range(14, 27)
		if intent != &"attack":
			_hesitate = -1.0
			_hesitate_done = false
	if intent != &"attack" and Director.holds(self) and _combat.action == &"":
		# A reservation for a move no longer wanted goes back at once.
		Director.release(self)


## Measured working start interval for a move: intersects calibrated hit geometry with the role's
## tactical start range so an AI never commits outside its actual calibrated contact envelope.
func _working_range(entry: Dictionary, attack: DuelAttack) -> Vector2:
	var tactical: Vector2 = entry.range
	var cal := ReachData.lookup(self, entry.id)
	if cal.is_empty() or float(cal.get("work_max", 0.0)) <= 0.0:
		return tactical
	var cal_min := float(cal["work_min"])
	var cal_max := float(cal["work_max"])
	var lo := maxf(tactical.x, cal_min)
	var hi := minf(tactical.y, cal_max)
	if hi < lo:
		return Vector2(cal_min, cal_max)
	return Vector2(lo, hi)


## Short-horizon target prediction from observed velocity only (capped to 0.20-0.30 s, damped on
## long windups so uncertainty grows naturally with telegraph duration).
func _predicted_offset(entry: Dictionary, attack: DuelAttack, raw_offset: Vector3) -> Vector3:
	if _observed_vel.length_squared() < 0.01 or attack == null:
		return raw_offset
	var t_hit := ReachData.first_contact_time(self, entry, attack)
	var lead := clampf(t_hit * 0.8, 0.0, LEAD_MAX)
	if attack.windup > 0.6:
		lead *= 0.85
	var predicted := _known + _observed_vel * lead
	var off := predicted - global_position
	off.y = 0.0
	return off


func _can_retreat_any(offset: Vector3) -> bool:
	var away := -offset.normalized()
	for turn in [0.0, 0.6, -0.6]:
		if _probe(away.rotated(Vector3.UP, turn), 0.7):
			return true
	return false


## Scores every move the foe may make now; returns the chosen move's id or &"".
## Prioritizes moves already inside their calibrated working range so foes threaten immediately
## from their working distance instead of walking into close range first.
func _choose_move(distance: float, offset: Vector3) -> StringName:
	var candidates := []
	rejections.clear()
	var opening := _player_opening()
	var space := _space_score(offset)
	var any_in_work := false
	var evals := []
	for entry: Dictionary in _profile.moves:
		var reason := _rejection(entry, distance, offset)
		if not reason.is_empty():
			rejections[entry.id] = reason
			candidates.append({id = entry.id, legal = false, score = 0.0})
			continue
		var attack := _attack_of(entry)
		var work := _working_range(entry, attack)
		var pred_off := _predicted_offset(entry, attack, offset)
		var pred_dist := pred_off.length()
		var in_work := pred_dist >= work.x - 0.1 and pred_dist <= work.y + 0.05
		if in_work:
			any_in_work = true
		evals.append({entry = entry, work = work, pred_dist = pred_dist, in_work = in_work})
	for ev: Dictionary in evals:
		var entry: Dictionary = ev.entry
		var work: Vector2 = ev.work
		var pred_dist: float = ev.pred_dist
		var in_work: bool = ev.in_work
		var tags: Array = entry.tags
		var cue := 1.0 if opening else 0.0
		var role_bonus := 0.0
		if &"counter" in tags:
			cue = 1.0
		if &"sweep" in tags and _flank_side(offset) != 0.0:
			role_bonus = 1.0
		if &"opener" in tags and in_work:
			role_bonus = maxf(role_bonus, 0.9)
		if &"reach" in tags or &"lunge" in tags:
			role_bonus = maxf(role_bonus, 1.0 if _tick - _close_band_tick < 40 else 0.5)
		var bonus := 0.0
		if in_work:
			bonus += 14.0
		elif any_in_work:
			# Another attack can already threaten right now; don't walk past it for a closer move.
			bonus -= 18.0
		if _profile.memory:
			if (&"lunge" in tags or &"leap" in tags) and _count_facts(&"retreat") >= 2:
				bonus += 8.0
			if &"sweep" in tags and (_count_facts(&"flank_l") >= 2 or _count_facts(&"flank_r") >= 2):
				bonus += 10.0
		var recent := _history.slice(maxi(0, _history.size() - 3))
		var repeats := recent.count(entry.id)
		var used_last: bool = not _history.is_empty() and _history[-1] == entry.id
		var fit := Solver.range_fit(pred_dist, work)
		var value := Solver.score(float(entry.base), fit, cue, space, role_bonus,
				repeats, used_last, 0.0) + bonus
		candidates.append({id = entry.id, legal = true, score = value})
	return Solver.pick(candidates, _rng, _profile.variation)


## Empty when the move may be started (now or after a short step to its working edge), else why not.
func _rejection(entry: Dictionary, distance: float, offset: Vector3) -> String:
	var attack := _attack_of(entry)
	if attack == null:
		return "no attack"
	if _tick < int(_ready_at.get(entry.id, 0)):
		return "cooldown"
	if not _visible:
		return "no sight"
	var tags: Array = entry.tags
	if &"shield_only" in tags and ReachData.scene_key_for(self) != &"shieldbearer":
		return "shieldbearer only"
	if &"distinct" in tags and _combat.heavy_attack == _combat.light_attack:
		return "same as the strike"
	if &"cornered" in tags and (distance > 1.9 or _can_retreat_any(offset)):
		return "not cornered"
	var work := _working_range(entry, attack)
	var pred_off := _predicted_offset(entry, attack, offset)
	var pred_dist := pred_off.length()
	var eval_dist := pred_dist if pred_dist > 0.01 else distance
	var cal := ReachData.lookup(self, entry.id)
	if not cal.is_empty() and is_instance_valid(player) and not (&"leap" in tags) and not (&"projectile" in tags):
		var dy := player.global_position.y - global_position.y
		if dy < float(cal.get("height_min", -0.85)) - 0.25 or dy > float(cal.get("height_max", 0.85)) + 0.25:
			return "height mismatch"
	if eval_dist < work.x - 0.2:
		return "too close"
	# Candidate window extends modestly past working max so the foe can brake cleanly into range.
	var approach_slack := 0.85 if _profile.tier != TacticsProfile.Tier.BOSS else 1.2
	if eval_dist > work.y + approach_slack and distance > work.y + approach_slack:
		return "too far"
	var direction := pred_off.normalized() if pred_off.length_squared() > 0.001 else offset.normalized()
	if &"counter" in tags and (_tick > _counter_until or absf(_bearing(offset)) > deg_to_rad(50.0)):
		return "no blocked blow to answer"
	if &"phase2" in tags and boss_phase < 2:
		return "second phase only"
	if &"spin" in tags and _flank_side(offset) == 0.0 and distance > 2.2:
		return "the player is not at its side"
	if &"lunge" in tags and not _probe(direction, minf(maxf(eval_dist - 1.0, 0.4), maxf(float(cal.get("body_travel", 1.2)), 0.8))):
		return "no open line for the lunge"
	if &"projectile" in tags and not _line_clear(player.global_position + Vector3.UP * 1.1):
		return "line of fire blocked"
	if &"leap" in tags:
		var landing := _landing_for(_known + _observed_vel * clampf(0.22, 0.0, 0.25))
		if landing == Vector3.INF:
			landing = _landing_for(_known)
		if landing == Vector3.INF:
			return "no safe landing"
	if &"sweep" in tags:
		if _flank_side(offset) == 0.0 and not (_count_facts(&"flank_l") >= 2 or _count_facts(&"flank_r") >= 2):
			return "no flank to answer"
		if not _probe(-_heading.global_basis.z, 1.0) or not _sides_clear():
			return "wall in the arc"
	if attack.stamina_cost > 0.0 and _combat.stamina < attack.stamina_cost:
		return "out of stamina"
	return ""


func _legal(entry: Dictionary, distance: float, committed: bool) -> bool:
	if entry.is_empty():
		return false
	var attack := _attack_of(entry)
	var work := _working_range(entry, attack)
	# Hysteresis on a move already chosen: small changes in distance do not make it waver.
	var slack := _profile.hysteresis if committed else 0.0
	var approach_slack := 0.85 if _profile.tier != TacticsProfile.Tier.BOSS else 1.2
	return _visible and distance >= work.x - 0.25 - slack and distance <= work.y + approach_slack + slack \
			and _tick >= int(_ready_at.get(entry.id, 0))


func _attack_of(entry: Dictionary) -> DuelAttack:
	var attack = entry.attack
	if attack is DuelAttack:
		return attack
	if attack == &"heavy":
		return _combat.heavy_attack
	return _combat.light_attack


## Carries out an attack intent: starts immediately on the first valid working position (braking
## cleanly with stopping-distance margin instead of walking inside close range). One reaction
## window per decision, re-checked for direction, distance, path and token right before start.
func _commit(delta: float, distance: float, offset: Vector3) -> Vector3:
	var entry := _chosen
	var attack := _attack_of(entry)
	var work := _working_range(entry, attack)
	var pred_off := _predicted_offset(entry, attack, offset)
	var pred_dist := pred_off.length() if pred_off.length_squared() > 0.001 else distance
	_last_work_range = work
	_last_pred_dist = pred_dist
	# Waiting its turn it keeps a short step outside its working reach and holds its place in queue.
	var ring: float = work.y + 0.55
	var have := _has_token()
	if not have and distance <= ring + 0.35:
		have = Director.request(self, int(entry.cost))
	if not have and distance <= ring + 0.35:
		debug_branch = &"wait_token"
		_face(_known, delta)
		# Waiting, it stands its ground and only gives way when right on top of the hero:
		# backing off at every step he took walked the queue off to the walls.
		if distance < 1.6:
			var away := -offset.normalized()
			return away * pursuit_speed * 0.5 if _probe(away, 0.5) else Vector3.ZERO
		if int(entry.cost) < 2 and _profile.can_reposition and _tick - _intent_since > 30 and _plan_side(offset):
			_set_intent(&"reposition")
			return _travel(distance, offset)
		return Vector3.ZERO
	# Braking distance margin: v^2 / (2 * deceleration) so the foe stops right inside work.y.
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	var brake_margin := clampf((flat_speed * flat_speed) / maxf(2.0 * deceleration, 1.0), 0.04, 0.28)
	if pred_dist > work.y and distance > work.y:
		debug_branch = &"step_in"
		return _approach(distance, offset, maxf(work.x, work.y - brake_margin))
	if distance < work.x - 0.15 and not (&"leap" in entry.tags):
		# Inside dead zone (e.g. long hook pole): re-decide instead of whiffing.
		_decide_at = _tick
		_set_intent(&"hold")
		return Vector3.ZERO
	# Inside valid working range: brake immediately and prepare to start from this position.
	debug_branch = &"commit"
	var aim_off := pred_off if pred_off.length_squared() > 0.01 else offset
	var aim := atan2(-aim_off.x, -aim_off.z)
	if not _hesitate_done:
		if _hesitate < 0.0:
			# Single reaction window per decision.
			_hesitate = (_rng.randi_range(_profile.reaction_ticks.x, _profile.reaction_ticks.y) / 60.0) * 0.45
		_hesitate -= delta
		if _hesitate > 0.0:
			return Vector3.ZERO
		_hesitate_done = true
	var max_aim_err := deg_to_rad(30.0) if not (&"sweep" in entry.tags) else deg_to_rad(135.0)
	if absf(angle_difference(_heading.rotation.y, aim)) > max_aim_err:
		return Vector3.ZERO
	_hesitate = -1.0
	_hesitate_done = false
	_start_move(entry, offset)
	return Vector3.ZERO


func _start_move(entry: Dictionary, offset: Vector3) -> void:
	# Fresh pre-start verification: direction, distance, path/landing, and token.
	var distance := offset.length()
	var attack := _attack_of(entry)
	var work := _working_range(entry, attack)
	var pred_off := _predicted_offset(entry, attack, offset)
	var pred_dist := pred_off.length() if pred_off.length_squared() > 0.001 else distance
	if not _has_token() or (pred_dist > work.y + 0.15 and distance > work.y + 0.15) or not _rejection(entry, distance, offset).is_empty():
		_decide_at = _tick
		Director.release(self)
		_chosen = {}
		_intent = &"hold"
		return
	var tags: Array = entry.tags
	if &"leap" in tags:
		# Land where the hero will be: the windup and the flight ahead, not where he stood.
		var attack_for_leap := _attack_of(entry)
		var lead_t := clampf((attack_for_leap.windup if attack_for_leap != null else 0.3) + 0.25, 0.2, 0.6)
		var target_pt := _known + _observed_vel * lead_t
		_leap_target = _landing_for(target_pt)
		if _leap_target == Vector3.INF:
			_leap_target = _landing_for(_known)
		if _leap_target == Vector3.INF:
			_decide_at = _tick
			Director.release(self)
			_chosen = {}
			_intent = &"hold"
			return
	if &"sweep" in tags:
		var side := _flank_side(offset)
		_sweep_sign = side if side != 0.0 else (1.0 if _rng.randf() < 0.5 else -1.0)
	if _combat.start_attack(attack):
		Director.confirm(self)
		_took_off = false
		_last_attack_id = entry.id
		_last_start_dist = distance
		_last_pred_dist = pred_dist
		_last_work_range = work
		_history.append(entry.id)
		if _history.size() > 6:
			_history.pop_front()
		var duration := attack.windup + attack.active + attack.recovery
		_ready_at[entry.id] = _tick + int(duration * 60.0) + int(entry.cooldown)
		if entry.has("follow"):
			_plan = [entry.follow]
		_blows = 1
		_last_impact = attack.impact
		if &"counter" in tags:
			_counter_until = 0
		if &"projectile" in tags:
			_reline = true
	else:
		Director.release(self)
	_chosen = {}
	_intent = &"hold"
	_decide_at = _tick + int((attack.windup + attack.active + attack.recovery) * 60.0)


## Walks toward the known position: a straight step in plain sight when the way is free,
## the navigation path otherwise; eases off before the stop distance.
func _approach(distance: float, offset: Vector3, stop: float) -> Vector3:
	if distance <= stop:
		return Vector3.ZERO
	var ease_off := clampf((distance - stop) / 0.85, 0.35, 1.0)
	if _tick >= _approach_check_at:
		# The straight way is checked every 6 ticks, not every tick.
		_approach_check_at = _tick + 6
		_approach_clear = distance < 6.0 and _probe(offset.normalized(), minf(distance - stop + 0.3, 1.2))
	if _visible and distance < 6.0 and _approach_clear:
		return _intercept(offset, distance) * pursuit_speed * ease_off
	return _navigate_to(_known) * ease_off


## Where to run to meet a moving hero: not where he is but where he will be by the time the
## foe gets there (his seen velocity times the time to close, at most 0.9 s), so a hero who
## runs round a foe is cut off instead of chased.
func _intercept(offset: Vector3, distance: float) -> Vector3:
	if _observed_vel.length_squared() < 0.04:
		return offset.normalized()
	var t := clampf(distance / maxf(pursuit_speed, 0.5), 0.0, INTERCEPT_LOOKAHEAD)
	var ahead := offset + _observed_vel * t
	ahead.y = 0.0
	return ahead.normalized() if ahead.length_squared() > 0.01 else offset.normalized()


## Moves to the planned point; when it gets there (or the time is up, or the way closes) it
## decides afresh: a step back is not followed by an automatic lunge.
func _travel(distance: float, offset: Vector3) -> Vector3:
	debug_branch = _intent
	if _move_target == Vector3.INF:
		_decide_at = _tick
		_set_intent(&"hold")
		return Vector3.ZERO
	var to := _move_target - global_position
	to.y = 0.0
	if to.length() < 0.15 or _tick >= _move_until:
		_move_target = Vector3.INF
		_decide_at = _tick
		_set_intent(&"hold")
		return Vector3.ZERO
	if not _probe(to.normalized(), minf(to.length(), 0.5)):
		# Cut short by a wall, an ally or the edge: hold and think again, no back-and-forth.
		_move_target = Vector3.INF
		_decide_at = _tick + 10
		_set_intent(&"hold")
		return Vector3.ZERO
	var speed := pursuit_speed * (0.85 if _intent == &"retreat" else 0.6)
	return to.normalized() * speed


## A safe spot 0.6-1.1 m behind, else on a back diagonal; false if all are closed.
func _plan_retreat(offset: Vector3) -> bool:
	var away := -offset.normalized()
	var step := _rng.randf_range(0.6, 1.1)
	for turn in [0.0, 0.6, -0.6]:
		var direction := away.rotated(Vector3.UP, turn)
		if _probe(direction, step):
			_move_target = global_position + direction * step
			_move_until = _tick + _rng.randi_range(15, 25)
			return true
	return false


## A side spot: 2-4 samples ahead-side, side and behind-side (25-65 degrees off the line),
## 0.7-1.5 m away, the current side first. False if none is open.
func _plan_side(offset: Vector3) -> bool:
	var toward := offset.normalized()
	for sign in [_strafe_dir if _strafe_dir != 0.0 else 1.0, -_strafe_dir if _strafe_dir != 0.0 else -1.0]:
		for angle in [65.0, 90.0, 115.0]:
			var direction := toward.rotated(Vector3.UP, deg_to_rad(angle) * sign)
			var step := _rng.randf_range(0.7, 1.5)
			if _probe(direction, step) and not _ally_near(global_position + direction * step):
				_move_target = global_position + direction * step
				_move_until = _tick + _rng.randi_range(18, 36)
				_strafe_dir = sign
				return true
	return false


## Free room to the sides, 0..1 (for the score's space term).
func _space_score(offset: Vector3) -> float:
	var side := offset.normalized().cross(Vector3.UP)
	return (0.5 if _probe(side, 0.9) else 0.0) + (0.5 if _probe(-side, 0.9) else 0.0)


func _sides_clear() -> bool:
	var side := -_heading.global_basis.x
	return _probe(side, 0.9) and _probe(-side, 0.9)


func _ally_near(point: Vector3) -> bool:
	for other in get_tree().get_nodes_in_group(&"foes"):
		if other != self and other is Node3D and (other as Node3D).global_position.distance_to(point) < 1.0:
			return true
	return false


## Signed angle of the player from where the foe faces (radians, + to its left).
func _bearing(offset: Vector3) -> float:
	var facing := -_heading.global_basis.z
	return facing.signed_angle_to(offset.normalized(), Vector3.UP)


## -1 or 1 when the player stands well off to a side (flanking), 0 in front.
func _flank_side(offset: Vector3) -> float:
	var angle := _bearing(offset)
	if absf(angle) < deg_to_rad(55.0):
		return 0.0
	return signf(angle)


## What a tier III-IV foe notices: the player backing off, the player working one flank.
func _remember(distance: float, offset: Vector3) -> void:
	if not _profile.memory or not _visible:
		return
	for i in range(_facts.size() - 1, -1, -1):
		if _tick - int(_facts[i][0]) > 300:
			_facts.remove_at(i)
	if _last_decision_distance > 0.0 and distance - _last_decision_distance > 0.6 and distance < _profile.band.y + 2.0:
		_note(&"retreat")
	var side := _flank_side(offset)
	if side != 0.0:
		_note(&"flank_l" if side > 0.0 else &"flank_r")


func _note(kind: StringName) -> void:
	_facts.append([_tick, kind])
	while _facts.size() > 4:
		_facts.pop_front()


func _count_facts(kind: StringName) -> int:
	var count := 0
	for fact: Array in _facts:
		if fact[1] == kind:
			count += 1
	return count


## A profiled string's next link goes on only if the player is still in front and in reach.
func _string_goes_on() -> bool:
	if not is_instance_valid(player) or not _visible:
		return false
	var next: DuelAttack = _plan[0]
	var offset := player.global_position - global_position
	offset.y = 0.0
	return offset.length() <= next.reach + 0.25 and absf(_bearing(offset)) < deg_to_rad(60.0)


## Keeps the foe from starting attacks for a while (tests, scripted moments).
func hold_attacks(seconds: float) -> void:
	_cooldown = seconds
	if _profile != null:
		for entry: Dictionary in _profile.moves:
			_ready_at[entry.id] = _tick + int(seconds * 60.0)


## Everything the foe holds for a fight is dropped: tokens, intent, cues, memory.
## Fallen: the foes about learn where the hero is: the hunting ones keep at him, the idle and
## searching ones nearby join. A kill in front of a pack does not turn the pack away.
func _rally_pack() -> void:
	if boss_enabled or not is_inside_tree() or not is_instance_valid(player):
		return
	for foe in get_tree().get_nodes_in_group(&"foes"):
		if foe == self or not is_instance_valid(foe) or foe.global_position.distance_to(global_position) > PACK_FALL:
			continue
		if foe.has_method(&"keep_at"):
			foe.call_deferred(&"keep_at", player.global_position)


## Told where the hero is (an ally fell): keep hunting him, or join if near enough.
func keep_at(where: Vector3) -> void:
	if not ai_enabled or _combat.health <= 0.0 or boss_enabled:
		return
	_last_seen = where
	_sighted = where
	_lost_time = 0.0
	if mode != Mode.HUNT and global_position.distance_to(_post) < leash:
		_known = where
		_risen_voice = true
		_engage()
		_risen_voice = false


func _forget_fight() -> void:
	if is_inside_tree():
		Director.forget(self)
	_intent = &"close"
	_chosen = {}
	_move_target = Vector3.INF
	_cues.clear()
	_facts.clear()
	_hesitate = -1.0
	_hesitate_done = false
	_prev_known = Vector3.INF
	_observed_vel = Vector3.ZERO


# ---------------------------------------------------------------- probes

var _probe_shape: Shape3D


## The capsule can move this far in this direction on the level, and there is ground under the
## way (no drop of more than 0.3 m or step up of more than 0.3 m). Allies are checked apart.
func _probe(direction: Vector3, distance: float) -> bool:
	if direction.length_squared() < 0.0001 or distance <= 0.0:
		return true
	direction.y = 0.0
	direction = direction.normalized()
	var space := get_world_3d().direct_space_state
	if _probe_shape == null:
		var holder := get_node_or_null(^"Collision") as CollisionShape3D
		_probe_shape = holder.shape if holder != null else CapsuleShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe_shape
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var lift := Vector3.UP * 0.35
	var holder_offset := (get_node(^"Collision") as Node3D).position if has_node(^"Collision") else Vector3.UP * 0.9
	query.transform = Transform3D(Basis.IDENTITY, global_position + holder_offset + lift)
	# Initial overlap check before cast_motion (cast_motion does not report start penetration cleanly).
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.motion = direction * distance
	var fraction := space.cast_motion(query)
	if fraction.size() == 2 and fraction[0] < 1.0:
		return false
	for t in [0.5, 1.0]:
		var at: Vector3 = global_position + direction * distance * t
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.6, 1, [get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf((hit.position as Vector3).y - global_position.y) > 0.3:
			return false
	return true


## Nothing solid (walls, allies) on the line from the chest to the point.
func _line_clear(point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.1, point, 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == player


## Where a leap at the target would land: a metre short of the player (never on the body),
## on floor no higher or lower than 0.6 m, under no ceiling, with the arc clear of walls.
## INF if there is no such spot.
func _landing_for(target: Vector3) -> Vector3:
	var flat := target - global_position
	flat.y = 0.0
	# Down 0.85 m before the target: bodies all but touching, the claws (0.77 m ahead of the
	# body, the hero's capsule 0.39 m wide) well inside reach.
	var span := flat.length() - 0.85
	if span < 0.8:
		return Vector3.INF
	var direction := flat.normalized()
	var landing := global_position + direction * minf(span, 4.0)
	var space := get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(landing + Vector3.UP * 1.0, landing + Vector3.DOWN * 1.2, 1, [get_rid()])
	var ground := space.intersect_ray(floor_ray)
	if ground.is_empty() or absf((ground.position as Vector3).y - global_position.y) > 0.6:
		return Vector3.INF
	landing = ground.position
	var peak := global_position.lerp(landing, 0.5) + Vector3.UP * 1.3
	var ceiling := PhysicsRayQueryParameters3D.create(peak, peak + Vector3.UP * 1.4, 1, [get_rid()])
	if not space.intersect_ray(ceiling).is_empty():
		return Vector3.INF
	# The arc, sampled at both chest height and low-hop clearance so headstones/low walls that
	# would stop the leaping capsule mid-air rule the leap out cleanly.
	var prev_hi := global_position + Vector3.UP * 1.0
	var prev_lo := global_position + Vector3.UP * 0.42
	for i in range(1, 6):
		var t := i / 5.0
		var base_pt := global_position.lerp(landing, t)
		var pt_hi := base_pt + Vector3.UP * (1.0 + 1.2 * 4.0 * t * (1.0 - t))
		var pt_lo := base_pt + Vector3.UP * (0.42 + 0.22 * 4.0 * t * (1.0 - t))
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(prev_hi, pt_hi, 1, [get_rid()])).is_empty():
			return Vector3.INF
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(prev_lo, pt_lo, 1, [get_rid()])).is_empty():
			return Vector3.INF
		prev_hi = pt_hi
		prev_lo = pt_lo
	return landing


## The nearest foe's tactical intent, calibrated reach, contact/miss & pose diagnostics for F2.
func debug_line() -> String:
	var refused := []
	for id in rejections:
		refused.append("%s: %s" % [id, rejections[id]])
	var chosen_id: StringName = _chosen.get("id", _last_attack_id)
	var hit_str := "%s" % _last_contact_outcome
	if _last_contact_outcome == &"hit" and _last_contact_point != Vector3.INF:
		hit_str = "hit@(%.1f,%.1f,%.1f)" % [_last_contact_point.x, _last_contact_point.y, _last_contact_point.z]
	var line := "%s  #%d   %s  %s (%d)  sees %s  token %s  move=%s start=%.2fm pred=%.2fm work=[%.2f..%.2f] res=%s  %s" % [
			title if not title.is_empty() else String(role), get_instance_id(), Mode.keys()[mode],
			_intent, _tick - _intent_since, "yes" if _visible else "no",
			"yes" if Director.holds(self) else "no",
			String(chosen_id) if not chosen_id.is_empty() else "—",
			_last_start_dist, _last_pred_dist, _last_work_range.x, _last_work_range.y,
			hit_str, " · ".join(refused)]
	line += "\n%s   |   Contact %s" % [_combat.phase_name(), _combat.debug_contact_source()]
	if _rig.has_method(&"motion_debug_line"):
		line += "   |   " + _rig.motion_debug_line()
	return line


## World scale of the body that walks (a grown body's core), for choosing the gait.
func _gait_scale() -> float:
	if _rig.has_method(&"gait_scale"):
		return _rig.gait_scale()
	return maxf(absf(_rig.global_basis.get_scale().z), 0.1)
