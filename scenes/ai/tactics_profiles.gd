extends RefCounted
## The tactics of each kind of foe, from the enemy AI specification (starting values for
## tuning on Ash Court, Outer Ruins and Thornwood). A move's attack is &"light" or &"heavy" (the
## foe's own, set by its scene or weapon) or a DuelAttack. Ranges are start distances in metres
## (capsule centres, XZ), cooldowns in physics ticks from the end of the move. A range's far
## end is what the strike really reaches (its blade or claws ahead of the body in the cutting
## window, measured on the rig) plus the hero's 0.39 m capsule, less a margin: beyond it the
## blow cuts air.
##
## Roles without a profile (the courtyard watcher) and the Gatekeeper keep their own planning.

const Profile = preload("res://scenes/ai/tactics_profile.gd")
const SPEAR_LUNGE = preload("res://scenes/expedition/enemies/spear_lunge.tres")
const BRUTE_SWEEP = preload("res://scenes/expedition/enemies/brute_sweep.tres")
const SHIELD_STEP = preload("res://scenes/expedition/enemies/shield_step.tres")
const THROWER_POKE = preload("res://scenes/expedition/enemies/thrower_poke.tres")
const GROWN := "res://scenes/expedition/enemies/grown/"

static var _cache := {}


static func for_role(role: StringName) -> Profile:
	if _cache.has(role):
		return _cache[role]
	var made := _make(role)
	_cache[role] = made
	return made


static func _make(role: StringName) -> Profile:
	var p := Profile.new()
	p.role = role
	match role:
		&"husk":
			# I: threatens on approach with its stepping reach, rakes up close.
			p.tier = Profile.Tier.INSTINCT
			p.band = Vector2(0.9, 1.65)
			p.can_reposition = false
			p.can_retreat = false
			p.variation = false
			p.moves = [
				{id = &"claw", attack = &"light", range = Vector2(0.7, 1.43), cooldown = 45, cost = 1, base = 40.0, tags = []},
				{id = &"reach", attack = &"heavy", range = Vector2(1.35, 1.82), cooldown = 85, cost = 1, base = 42.0, tags = [&"opener"]},
			]
		&"spearman":
			# II: holds its distance, lunges along an open line, thrusts from place when crowded.
			p.band = Vector2(2.1, 3.0)
			p.moves = [
				{id = &"thrust", attack = &"light", range = Vector2(1.1, 2.75), cooldown = 55, cost = 1, base = 44.0, tags = []},
				{id = &"lunge", attack = SPEAR_LUNGE, range = Vector2(2.4, 3.68), cooldown = 140, cost = 1, base = 38.0, tags = [&"lunge", &"opener"]},
			]
		&"shield":
			# II: shield up, stepping opener for shieldbearer, thrusting heavy for bone sentry,
			# plus a readable counter after a blocked blow.
			p.band = Vector2(1.3, 2.1)
			p.moves = [
				{id = &"strike", attack = &"light", range = Vector2(0.9, 1.73), cooldown = 50, cost = 1, base = 42.0, tags = []},
				{id = &"step", attack = SHIELD_STEP, range = Vector2(1.55, 2.18), cooldown = 90, cost = 1, base = 42.0, tags = [&"shield_only", &"opener"]},
				{id = &"heavy", attack = &"heavy", range = Vector2(1.5, 2.33), cooldown = 90, cost = 1, base = 42.0, tags = [&"distinct", &"opener"]},
				{id = &"counter", attack = &"light", range = Vector2(0.9, 1.85), cooldown = 120, cost = 1, base = 44.0, tags = [&"counter"]},
			]
		&"thrower":
			# II: throws along a clear line, then moves to the next firing spot; short defensive
			# poke only if cornered with no retreat path.
			p.band = Vector2(5.0, 8.0)
			p.moves = [
				{id = &"throw", attack = &"light", range = Vector2(4.0, 8.5), cooldown = 95, cost = 1, base = 48.0, tags = [&"projectile", &"opener"]},
				{id = &"poke", attack = THROWER_POKE, range = Vector2(1.1, 1.88), cooldown = 85, cost = 1, base = 34.0, tags = [&"cornered"]},
			]
		&"ghoul":
			# III: low side darts, claws, and a crouched pounce that only lands where it can.
			p.tier = Profile.Tier.SPECIALIST
			p.band = Vector2(2.5, 4.5)
			p.reaction_ticks = Vector2i(9, 13)
			p.memory = true
			p.moves = [
				{id = &"claws", attack = &"light", range = Vector2(0.6, 1.28), cooldown = 55, cost = 1, base = 40.0, tags = []},
				# Landing in reach, it rakes at once: a pounce that lands used to be followed by
				# seconds of standing a metre from the hero and backing off.
				{id = &"pounce", attack = &"heavy", follow = load("res://scenes/expedition/enemies/ghoul_swipe.tres"),
						range = Vector2(2.3, 4.15), cooldown = 175, cost = 1, base = 44.0, tags = [&"leap", &"opener"]},
			]
		&"brute":
			# III: presses with its bulk, a stepping blow, a wide sweep against a flank, a slam.
			p.tier = Profile.Tier.SPECIALIST
			p.band = Vector2(2.1, 3.2)
			p.memory = true
			p.can_retreat = false
			p.moves = [
				{id = &"strike", attack = &"light", range = Vector2(1.35, 2.78), cooldown = 75, cost = 2, base = 44.0, tags = [&"opener"]},
				{id = &"sweep", attack = BRUTE_SWEEP, range = Vector2(1.2, 2.63), cooldown = 210, cost = 2, base = 28.0, tags = [&"sweep"]},
				{id = &"slam", attack = &"heavy", range = Vector2(1.9, 3.2), cooldown = 220, cost = 2, base = 36.0, tags = [&"opener"]},
			]
		&"watchman":
			# II: a patrol with a torch. A stepping torch sweep threatens on approach, a cut of the
			# short blade up close; the torch comes back up after.
			p.band = Vector2(1.4, 2.2)
			p.moves = [
				{id = &"torch", attack = &"heavy", range = Vector2(1.25, 1.95), cooldown = 70, cost = 1, base = 44.0, tags = [&"opener"]},
				{id = &"blade", attack = &"light", range = Vector2(0.9, 1.73), cooldown = 60, cost = 1, base = 38.0, tags = []},
			]
		&"hooker":
			# III: works the end of a long pole. The diagonal drag with a step; at a hero on its
			# flank, the wide return. It changes its line slowly and does not back off.
			p.tier = Profile.Tier.SPECIALIST
			p.band = Vector2(2.3, 3.1)
			p.memory = true
			p.can_retreat = false
			p.moves = [
				{id = &"drag", attack = &"light", range = Vector2(2.35, 3.23), cooldown = 80, cost = 2, base = 44.0, tags = [&"opener"]},
				{id = &"flank", attack = load("res://scenes/expedition/enemies/hook_flank.tres"), range = Vector2(2.05, 2.93),
						cooldown = 150, cost = 2, base = 32.0, tags = [&"sweep"]},
			]
		&"grown":
			# IV: the boss in the hamlet's square. Its second phase (at 55% health, after the
			# blow in hand, with a change of stance) adds the turn and the long step.
			p.tier = Profile.Tier.BOSS
			# Distances from its capsule centre (1 m wide) to the hero's: its claws reach about
			# 2.3 m from its centre, so it closes in before it strikes.
			p.band = Vector2(1.6, 2.4)
			p.memory = true
			p.can_retreat = false
			p.can_reposition = false
			p.reaction_ticks = Vector2i(12, 16)
			p.moves = [
				{id = &"sweep", attack = load(GROWN + "sweep.tres"), range = Vector2(1.3, 2.5), cooldown = 60, cost = 2, base = 40.0, tags = []},
				{id = &"double", attack = load(GROWN + "double_a.tres"), follow = load(GROWN + "double_b.tres"), range = Vector2(1.2, 2.3),
						cooldown = 110, cost = 2, base = 38.0, tags = []},
				{id = &"slam", attack = load(GROWN + "slam.tres"), range = Vector2(1.3, 2.8), cooldown = 200, cost = 2, base = 32.0, tags = []},
				{id = &"spin", attack = load(GROWN + "spin.tres"), range = Vector2(1.2, 2.5), cooldown = 240, cost = 2, base = 30.0, tags = [&"phase2", &"spin"]},
				{id = &"step", attack = load(GROWN + "step.tres"), range = Vector2(2.6, 4.2), cooldown = 180, cost = 2, base = 36.0, tags = [&"phase2", &"lunge"]},
			]
		_:
			return null
	return p
