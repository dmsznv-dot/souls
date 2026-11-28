class_name EnemyTacticsProfile
extends Resource
## How a kind of foe fights: its tier, the distances it works at, what it may do and how quickly
## it reacts. Shared between every foe of the kind; the per-foe state (cooldowns, history,
## memory) lives on the foe. Ticks are physics ticks at 60 Hz.

enum Tier { INSTINCT = 1, TRAINED = 2, SPECIALIST = 3, BOSS = 4 }

@export var role: StringName = &"watcher"
@export var tier: Tier = Tier.TRAINED
## Working distance (metres between capsule centres on XZ) it moves to hold.
@export var band := Vector2(1.6, 2.6)
## Distance past the band's edge before the foe changes its mind about closing or backing off.
@export var hysteresis: float = 0.3
## Reaction to a seen cue, first tick to last (one draw per cue).
@export var reaction_ticks := Vector2i(12, 17)
## Movements it may choose besides closing in and holding.
@export var can_reposition: bool = true
@export var can_retreat: bool = true
## Remembers what the player did lately (tiers III and IV).
@export var memory: bool = false
## Picks among near-equal options (8 points) instead of always the best; husks do not.
@export var variation: bool = true
## The moves: dictionaries {id, attack (DuelAttack), range (Vector2 start distance), cooldown
## (ticks), cost (token), base (score), tags (Array of StringName), yaw (degrees of aim error
## allowed at the start)}.
@export var moves: Array[Dictionary] = []


func move(id: StringName) -> Dictionary:
	for entry in moves:
		if entry.id == id:
			return entry
	return {}
