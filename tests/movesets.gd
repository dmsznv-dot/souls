extends SceneTree
## Movesets (docs/movesets.md): every melee weapon has its own light chain, a heavy finisher out
## of a light, a running attack, a jump attack and (but the hammer) a rolling attack. The longsword thrusts and
## the tachi sweeps, so the two swords no longer share a single motion. Each new blow lands.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
## Weapon order on the player: longsword, katana, greatsword, dagger, hammer, staff.
const NAMES := ["longsword", "katana", "greatsword", "dagger", "hammer"]
const RANGE := {0: 1.8, 1: 1.8, 2: 2.0, 3: 1.25, 4: 1.9}

var _player: CharacterBody3D
var _guard: CharacterBody3D
var _hero: Node
var _foe: Node
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_chains()
	await _test_finisher_window()
	await _test_running_and_rolling()
	await _test_whirl()
	await _test_new_blows_land()
	await _test_flow()
	print("Movesets: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## Plays the light chain as fast as it opens; returns the clips in order.
func _chain(weapon_index: int) -> Array:
	await _arena(6.0, weapon_index)
	var clips := []
	_hero.stamina = 100.0
	_hero.start_light()
	clips.append(_hero.action)
	for i in 400:
		await physics_frame
		_hero.stamina = 100.0
		if _hero.action != &"" and _hero.can_cancel_into(&"light_attack"):
			_hero.cancel_recovery()
			_hero.start_light()
			clips.append(_hero.action)
		elif _hero.action == &"":
			break
	return clips


func _test_chains() -> void:
	var longsword := await _chain(0)
	var tachi := await _chain(1)
	_check(longsword == [&"light", &"light_b", &"lunge_thrust"], "the longsword chains slash, return cut, lunging thrust %s" % [longsword])
	_check(tachi == [&"diag_cut", &"rising_cut", &"sweep_cut"], "the tachi chains a diagonal, a rising cut and a sweep %s" % [tachi])
	var shared := longsword.filter(func(c: StringName) -> bool: return c in tachi)
	_check(shared.is_empty(), "the two swords share no motion")
	await _arena(6.0, 0)
	_hero.start_heavy()
	_check(_hero.action == &"lunge_thrust" and _hero.attack.damage_type == DuelAttack.DamageType.PIERCE, "the longsword's heavy is a lunging thrust")
	var hammer := await _chain(4)
	_check(hammer.size() == 2 and hammer[1] == &"light_b", "the hammer has a backhand return %s" % [hammer])


func _test_finisher_window() -> void:
	for index in NAMES.size():
		await _arena(6.0, index)
		_hero.start_light()
		var link: DuelAttack = _hero.attack
		var opened := -1.0
		for i in 200:
			await physics_frame
			if _hero.can_cancel_into(&"heavy_attack"):
				opened = _hero.action_age
				break
		var recovery_start := link.windup + link.active
		var earliest := recovery_start + link.recovery * minf(link.chain_point, 0.4)
		_hero.cancel_recovery()
		_hero.start_heavy()
		var weapon: SoulsWeapon = _hero.weapon
		_check(opened >= earliest - 0.001 and _hero.attack == weapon.combo_heavy,
				"%s: heavy cuts into the finisher (%s) from %.2f s, not in the windup or the cut" % [NAMES[index], _hero.action, opened])
	await _arena(6.0, 0)
	_hero.start_light()
	await _ticks(90)
	_hero.start_heavy()
	_check(_hero.attack == _hero.heavy_attack, "long after a light, heavy is the plain heavy again")


func _test_running_and_rolling() -> void:
	for index in NAMES.size():
		await _arena(6.0, index)
		var weapon: SoulsWeapon = _hero.weapon
		_hero.running = true
		_hero.start_light()
		var ran: bool = _hero.attack == weapon.running_attack and _hero.combo_step == 1
		await _ticks(90)
		_hero.start_roll(Vector3.FORWARD)
		while _hero.action == &"roll":
			await physics_frame
		_hero.start_light()
		var rolled: bool = weapon.rolling_attack == null or _hero.attack == weapon.rolling_attack
		_check(ran and rolled, "%s: a light from a sprint is the running attack, out of a roll the rolling attack" % NAMES[index])
	await _arena(6.0, 0)
	_hero.start_roll(Vector3.FORWARD)
	while _hero.action == &"roll":
		await physics_frame
	await _ticks(30)
	_hero.start_light()
	_check(_hero.action == &"light", "half a second after a roll a light is the chain's first link again")


func _test_whirl() -> void:
	await _arena(6.0, 1)
	_hero.start_light()
	for i in 200:
		await physics_frame
		if _hero.can_cancel_into(&"heavy_attack"):
			break
	_hero.cancel_recovery()
	_hero.start_heavy()
	var heading: Node3D = _player.get_node("Heading")
	var last := heading.rotation.y
	var turned := 0.0
	while _hero.action == &"spin_slash":
		await physics_frame
		turned += absf(angle_difference(last, heading.rotation.y))
		last = heading.rotation.y
	_check(turned > 5.5, "the tachi's finisher whirls the body round (%.1f rad)" % turned)


func _test_new_blows_land() -> void:
	for index in NAMES.size():
		var weapon: SoulsWeapon = (await _weapon_at(RANGE[index], index))
		var landed := []
		for kind in ["finisher", "running", "rolling", "third", "jump"]:
			var definition: DuelAttack = {
				"finisher": weapon.combo_heavy, "running": weapon.running_attack,
				"rolling": weapon.rolling_attack, "third": weapon.light_chain[mini(2, weapon.light_chain.size() - 1)],
				"jump": weapon.jump_attack,
			}[kind]
			if definition == null:
				continue
			await _weapon_at(RANGE[index] + (0.9 if kind == "running" else 0.0), index)
			_foe.health = 100.0
			if kind == "running":
				# A running attack carries a sprint's speed into the blow.
				_player.drive = -_player.get_node("Heading").global_basis.z * 6.3
			_hero.start_attack(definition)
			await _ticks(int((definition.windup + definition.active + definition.recovery) * 60.0) + 12)
			if _foe.health >= 100.0:
				landed.append("%s missed" % kind)
		_check(landed.is_empty(), "%s: finisher, running, rolling, third and jump blows all land %s" % [NAMES[index], landed])


## Through the player's own input: a sprint flows into the running attack (its own leaping
## motion, the speed running down into the blow, no cut in the pose); a light pressed late out
## of a roll is the rolling attack (rising out of the roll); a light in the air the jump attack.
func _test_flow() -> void:
	for index in NAMES.size():
		await _arena(30.0, index)
		var weapon: SoulsWeapon = _hero.weapon
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		await _ticks(45)
		# The head's own motion at a sprint, tick to tick: the hand-over may not exceed it by much.
		var rig: Node3D = _hero.rig
		# A seam is a jolt: the head's velocity changing abruptly between ticks. Compared with the
		# jolts of the sprint itself.
		var running := 0.0
		var last := _chest(rig)
		var step := Vector3.ZERO
		for i in 15:
			await physics_frame
			var now := _chest(rig)
			if i > 0:
				running = maxf(running, (now - last - step).length())
			step = now - last
			last = now
		_tap(&"light_attack")
		var speeds := []
		var jumps := 0.0
		for i in 40:
			await physics_frame
			if _hero.attack == null:
				continue
			speeds.append(Vector2(_player.velocity.x, _player.velocity.z).length())
			var chest := _chest(rig)
			if speeds.size() <= 12:
				# The hand-over from the run's pose into the leap's.
				jumps = maxf(jumps, (chest - last - step).length())
			step = chest - last
			last = chest
			if _hero.action_age >= _hero.attack.windup + _hero.attack.active:
				break
		Input.action_release(&"sprint")
		Input.action_release(&"move_forward")
		var drops := 0
		for i in range(1, speeds.size() - 1):
			if absf(speeds[i] - speeds[i - 1]) > 2.2:
				drops += 1
		var own: bool = _hero.attack == weapon.running_attack and String(_hero.action).begins_with("run_")
		_check(own and speeds.size() > 3 and speeds[0] > 4.0 and drops == 0 and jumps < maxf(running * 1.5, 0.03),
				"%s: the sprint flows into its own running leap (%s; speed %.1f to %.1f m/s over windup and cut, no tick-to-tick jump; the head's sharpest jolt handing over %.3f m/tick², at a sprint %.3f)"
				% [NAMES[index], _hero.action, speeds[0] if speeds.size() > 0 else 0.0, speeds[-1] if speeds.size() > 0 else 0.0, jumps, running])
		await _ticks(100)
		if weapon.rolling_attack != null:
			_tap(&"roll")
			await _ticks(3)
			while _hero.action == &"roll":
				await physics_frame
			await _ticks(22)
			_tap(&"light_attack")
			await _ticks(3)
			_check(_hero.attack == weapon.rolling_attack and String(_hero.action).begins_with("roll_"),
					"%s: a light 0.4 s after a roll is the rolling attack, rising out of the roll (%s)" % [NAMES[index], _hero.action])
			await _ticks(100)
			# Buffered in the roll, the attack grows out of the roll's last pose: its hand-over
			# jolts the head no harder than the roll itself does.
			var rolling := 0.0
			var handover := 0.0
			last = _chest(rig)
			step = Vector3.ZERO
			_tap(&"roll")
			var pressed := false
			var ticks := 0
			for i in 90:
				await physics_frame
				var now := _chest(rig)
				var jolt := (now - last - step).length()
				step = now - last
				last = now
				if _hero.action == &"roll":
					if i > 2:
						rolling = maxf(rolling, jolt)
					if not pressed and _hero.action_age > _hero.roll_duration - 0.12:
						_tap(&"light_attack")
						pressed = true
				elif _hero.attack == weapon.rolling_attack:
					ticks += 1
					if ticks <= 12:
						handover = maxf(handover, jolt)
			_check(ticks > 0 and handover <= rolling * 1.2,
					"%s: out of a roll the rolling attack takes over without a jolt (%.3f against %.3f in the roll)" % [NAMES[index], handover, rolling])
			await _ticks(100)
		_tap(&"jump")
		await _ticks(10)
		_tap(&"light_attack")
		await _ticks(3)
		_check(_hero.attack == weapon.jump_attack and _hero.action == &"jump_strike" and not _player.is_on_floor(),
				"%s: a light in the air is the jump attack (%s)" % [NAMES[index], _hero.action])
		await _ticks(90)


func _chest(rig: Node3D) -> Vector3:
	var sk: Skeleton3D = rig.skeleton
	return rig.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("Head")).origin))


func _tap(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _weapon_at(distance: float, index: int) -> SoulsWeapon:
	await _arena(distance, index)
	return _hero.weapon


func _arena(distance: float, weapon_index: int) -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	_player = current_scene.get_node("Player")
	_guard = current_scene.get_node("Guard")
	_hero = _player.get_node("Combat")
	_foe = _guard.get_node("Combat")
	_guard.ai_enabled = false
	_player.global_position = Vector3(0.0, 0.02, 0.0)
	_guard.global_position = Vector3(0.0, 0.02, -distance)
	_guard.get_node("Heading").rotation.y = PI
	await _ticks(4)
	for i in weapon_index:
		_player.cycle_weapon()
	await _ticks(2)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
