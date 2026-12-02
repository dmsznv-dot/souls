extends RefCounted
## What the double thinks (docs/double.md): which blows to throw, chosen afresh for every string
## from what the hero is doing now and what he has done so far.
##
## Three movesets, one per phase (the hero's own longsword; the greatsword he carried; a knife,
## what is left): each with look-alike pairs (the same opener now or held back), feints that open
## like a real blow, and strings of different lengths with different endings.
##
## Reading the hero now: attacking in reach, the double slips aside and answers; guarding, it
## breaks the guard or goes round it; recovering from a blow, it punishes at once; backing off
## or running, it closes the gap; just rolled, it meets the end of the roll.
##
## Reading him over the fight: for each of its strings it notes how he answered (rolled early,
## held his guard, struck back into its windup) and leans on what beats that: held blows and
## feints for an early roller, guard breakers for a turtle, armoured and quick blows for a
## trader. The choice stays weighted chance, never the same opener twice running.

const DIR := "res://scenes/expedition/enemies/double/%s.tres"
## Phase -> option -> [opener, ...tail choices] (each tail a list of move names). The first
## element is the opener's move name; "tags" in OPTION_TAGS say what an option is good for.
const SETS := {
	1: {
		&"cut": ["cut", [], ["back_cut"], ["back_cut", "thrust"], ["rising", "cleave"], ["back_cut", "cut_late"]],
		&"cut_held": ["cut_late", [], ["back_cut"], ["sweep"]],
		&"feint": ["feint", ["thrust"], ["sweep"], ["cut_late"], ["cleave"]],
		&"sweep": ["sweep", [], ["thrust_late"], ["rising"]],
		&"rising": ["rising", ["cut"], ["cleave"]],
		&"cleave": ["cleave", []],
		&"thrust": ["thrust", [], ["back_cut"]],
		&"thrust_held": ["thrust_late", [], ["rising"]],
		&"dash": ["dash", [], ["back_cut"], ["rising"]],
		&"leap": ["leap", []],
		&"feint_far": ["feint", ["dash"], ["thrust_late"]],
		&"roll_cut": ["roll_cut", ["back_cut"]],
	},
	2: {
		&"overhead": ["p2_overhead", [], ["p2_sweep"], ["p2_spin"]],
		&"overhead_held": ["p2_overhead_late", [], ["p2_slam"]],
		&"feint": ["p2_feint", ["p2_lunge"], ["p2_sweep"], ["p2_overhead_late"], ["p2_slam"]],
		&"sweep": ["p2_sweep", [], ["p2_overhead"], ["p2_spin"]],
		&"spin": ["p2_spin", [], ["p2_slam"]],
		&"slam": ["p2_slam", [], ["p2_sweep"]],
		&"lunge": ["p2_lunge", [], ["p2_sweep"], ["p2_overhead_late"]],
		&"leap": ["p2_leap", [], ["p2_spin"]],
		&"wave": ["p2_wave", [], ["p2_lunge"], ["p2_leap"]],
	},
	3: {
		&"flurry": ["p3_cut_a", ["p3_cut_b"], ["p3_cut_b", "p3_cut_a"], ["p3_cut_b", "p3_cut_a", "p3_rising"], ["p3_cut_b", "p3_stab"], ["p3_cut_b", "p3_cut_a", "p3_cut_b", "p3_spin"]],
		&"stab": ["p3_stab", [], ["p3_cut_a", "p3_cut_b"], ["p3_rising"]],
		&"stab_held": ["p3_stab_late", [], ["p3_spin"]],
		&"feint": ["p3_feint", ["p3_stab_late"], ["p3_cut_a", "p3_cut_b"], ["p3_dash"], ["p3_spin"]],
		&"rising": ["p3_rising", ["p3_cut_a"], ["p3_pounce"]],
		&"spin": ["p3_spin", [], ["p3_stab"]],
		&"dash": ["p3_dash", [], ["p3_cut_a", "p3_cut_b"], ["p3_spin"], ["p3_feint", "p3_stab"]],
		&"pounce": ["p3_pounce", [], ["p3_cut_a", "p3_cut_b"]],
		&"bolt": ["p3_bolt", [], ["p3_dash"], ["p3_bolt", "p3_pounce"]],
	},
}
## Option -> what it is: &"close", &"mid", &"far" (where it is thrown from), &"held" (a held or
## feinted timing, beats an early roll), &"breaker" (heavy on a guard), &"armour" or &"quick"
## (beats a hero who strikes into it), &"closer" (crosses a gap), &"counter" (thrown as he swings).
const TAGS := {
	1: {&"cut": [&"close", &"quick"], &"cut_held": [&"close", &"held"], &"feint": [&"close", &"held"],
		&"sweep": [&"close"], &"rising": [&"close", &"quick"], &"cleave": [&"close", &"breaker"],
		&"thrust": [&"mid", &"quick"], &"thrust_held": [&"mid", &"held"], &"dash": [&"mid", &"far", &"closer"],
		&"leap": [&"far", &"closer", &"breaker"], &"feint_far": [&"mid", &"held"], &"roll_cut": [&"close", &"counter", &"quick"]},
	2: {&"overhead": [&"close", &"breaker", &"armour"], &"overhead_held": [&"close", &"held", &"breaker"],
		&"feint": [&"close", &"mid", &"held"], &"sweep": [&"close"], &"spin": [&"close", &"counter"],
		&"slam": [&"close", &"breaker", &"armour", &"counter"], &"lunge": [&"mid", &"far", &"closer"],
		&"leap": [&"far", &"closer", &"breaker"], &"wave": [&"mid", &"far", &"closer"]},
	3: {&"flurry": [&"close", &"quick", &"breaker"], &"stab": [&"close", &"mid", &"quick"],
		&"stab_held": [&"close", &"mid", &"held"], &"feint": [&"close", &"held"], &"rising": [&"close", &"quick", &"counter"],
		&"spin": [&"close", &"counter"], &"dash": [&"mid", &"far", &"closer"], &"pounce": [&"mid", &"far", &"closer"],
		&"bolt": [&"far", &"mid", &"closer"]},
}
## Ranges (m) that count as close and as mid, per phase (the greatsword reaches further).
const CLOSE := {1: 2.4, 2: 3.0, 3: 1.7}
const MID := {1: 5.0, 2: 6.5, 3: 5.5}

var phase := 1
## How the hero answered its strings: counts over the fight (decaying, so he can change).
var habits := {early_roll = 0.0, guard = 0.0, trade = 0.0, strings = 0.0}
## The opener it last actually swung (not merely planned: a plan can be dropped before its
## first blow, when the hero rolls away or the range changes), and the one just planned.
var last_option: StringName = &""
var planned_option: StringName = &""
var _moves := {}
var _rng: RandomNumberGenerator
## The string being watched: its first attack's serial and what was seen during its windup.
var _watch_serial := -1
var _seen := {}


func setup(rng: RandomNumberGenerator) -> void:
	_rng = rng
	for set_phase: int in SETS:
		for option: StringName in SETS[set_phase]:
			var spec: Array = SETS[set_phase][option]
			_load(String(spec[0]))
			for k in range(1, spec.size()):
				for name: String in spec[k]:
					_load(name)


## The planned opener's first blow has begun: it counts as the last one shown.
func opened() -> void:
	last_option = planned_option


func _load(name: String) -> void:
	if not _moves.has(name):
		_moves[name] = load(DIR % name)


func attack(name: String) -> DuelAttack:
	_load(name)
	return _moves[name]


## Each tick: how the hero answers the double's attack in progress.
func observe(own_attack: DuelAttack, own_serial: int, own_age: float, hero: Node) -> void:
	if own_attack == null or hero == null:
		return
	if own_serial != _watch_serial:
		_close_watch()
		_watch_serial = own_serial
		_seen = {}
	if own_age > own_attack.windup + own_attack.delay:
		return
	var action: StringName = hero.get("action")
	if action == &"roll" and own_age < (own_attack.windup + own_attack.delay) * 0.7:
		_seen[&"early_roll"] = true
	if bool(hero.get("blocking")):
		_seen[&"guard"] = true
	if hero.get("attack") != null and action not in [&"", &"roll", &"dead"]:
		_seen[&"trade"] = true


func _close_watch() -> void:
	if _watch_serial < 0:
		return
	for key: String in [&"early_roll", &"guard", &"trade"]:
		habits[key] = habits[key] * 0.85 + (1.0 if _seen.has(StringName(key)) else 0.0)
	habits.strings = habits.strings * 0.85 + 1.0


## The share of its strings he answered this way (0..1), with a little prior.
func habit(key: String) -> float:
	return float(habits[key]) / (float(habits.strings) + 2.0)


## Chooses the next string from the distance and what the hero is doing now.
## hero_state: {attacking, guarding, recovering, retreating, rolled}
func plan(distance: float, hero_state: Dictionary) -> Array:
	var set: Dictionary = SETS[phase]
	var tags: Dictionary = TAGS[phase]
	var band := &"close" if distance < CLOSE[phase] else (&"mid" if distance < MID[phase] else &"far")
	var weights := {}
	for option: StringName in set:
		var t: Array = tags[option]
		if band not in t:
			continue
		var w := 2.0
		# Read him now.
		if hero_state.get("attacking", false) and (&"counter" in t or &"quick" in t):
			w *= 3.0
		if hero_state.get("guarding", false):
			w *= 3.0 if &"breaker" in t else (1.6 if &"held" in t else 0.8)
		if hero_state.get("recovering", false) and &"quick" in t:
			w *= 3.0
		if hero_state.get("retreating", false) and &"closer" in t:
			w *= 3.0
		if hero_state.get("rolled", false) and (&"held" in t or &"closer" in t):
			w *= 2.5
		# And what he has shown it so far.
		if &"held" in t:
			w *= 1.0 + 3.0 * habit("early_roll")
		if &"breaker" in t:
			w *= 1.0 + 3.0 * habit("guard")
		if &"armour" in t or &"quick" in t:
			w *= 1.0 + 2.0 * habit("trade")
		weights[option] = w
	weights.erase(last_option)
	# Only the last opener fitted this range: it reaches for one from another range rather
	# than open the same way twice running.
	if weights.is_empty():
		for option: StringName in set:
			if option != last_option:
				weights[option] = 1.0
	if weights.is_empty():
		weights = {set.keys()[0]: 1.0}
	var total := 0.0
	for w: float in weights.values():
		total += w
	var roll := _rng.randf() * total
	var chosen: StringName = weights.keys()[0]
	for option: StringName in weights:
		roll -= weights[option]
		if roll <= 0.0:
			chosen = option
			break
	planned_option = chosen
	var spec: Array = set[chosen]
	var result: Array = [attack(String(spec[0]))]
	var tails: Array = spec.slice(1)
	var tail: Array = tails[_rng.randi() % tails.size()] if not tails.is_empty() else []
	for name: String in tail:
		result.append(attack(name))
	# In the last phase a string often runs on one blow more.
	if phase == 3 and _rng.randf() < 0.45:
		result.append(attack(["p3_cut_a", "p3_spin", "p3_stab_late", "p3_dash"][_rng.randi() % 4]))
	return result
