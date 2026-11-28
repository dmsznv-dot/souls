extends Node
## Autoload "Director". Shares the fight between foes the way modern action games do: only a
## few may attack at once (attack tokens), their attacks are spaced so they arrive one after
## another rather than together, and a foe that spots the player calls nearby allies.
##
## A foe asks for a token only when it has a legal move and is a short step from starting it.
## The answer is a reservation that lapses after 15 ticks unless the attack actually starts
## (confirm); a confirmed token is held through the blow (or string) and released at the
## response window, on a cancel, or on death. Budget 3: an ordinary attack costs 1, a heavy 2,
## with no exceptions. Starts of different foes are at least 27 ticks apart. A foe that has
## waited 3 s with a legal move goes before newer requests. Times are counted in physics ticks.

const BUDGET := 3
## Minimum gap between two different foes' attack starts (0.45 s).
const STAGGER_TICKS := 27
## An unconfirmed reservation lapses after this (0.25 s).
const RESERVE_TICKS := 15
## Safety net: a confirmed token held longer than this (3 s) is dropped.
const HOLD_TICKS := 180
## A request repeated within this many ticks (1.5 s) keeps the foe's place in the queue: a short
## step aside while waiting does not send it to the back.
const QUEUE_TICKS := 90
## A foe waiting longer than this (3 s) is served before newer requests.
const PRIORITY_TICKS := 180

## id -> {cost, ticks (left), confirmed}
var _holders: Dictionary = {}
## id -> {waited (ticks), since (ticks since its last request)}
var _waiting: Dictionary = {}
var _since_start: int = 1000
## Diagnostics: the tick of every confirmed start, [tick, id, cost].
var starts: Array = []
var _tick := 0


func _physics_process(_delta: float) -> void:
	_tick += 1
	_since_start += 1
	for id in _waiting.keys():
		var waiter: Dictionary = _waiting[id]
		waiter.waited += 1
		waiter.since += 1
		if waiter.since > QUEUE_TICKS or not is_instance_valid(instance_from_id(id)):
			_waiting.erase(id)
	for id in _holders.keys():
		var entry: Dictionary = _holders[id]
		entry.ticks -= 1
		if entry.ticks <= 0 or not is_instance_valid(instance_from_id(id)):
			_holders.erase(id)


## Asks for a reservation to start an attack of the given cost soon. urgent is accepted for
## older callers and ignored: punishes wait their turn like everything else.
func request(foe: Node, cost: int = 1, _urgent: bool = false) -> bool:
	var id := foe.get_instance_id()
	if _holders.has(id):
		return true
	if not _waiting.has(id):
		_waiting[id] = {waited = 0, since = 0}
	_waiting[id].since = 0
	var waited: int = _waiting[id].waited
	# The longest waiter goes first once it has waited long enough.
	for other in _waiting:
		if other != id and _waiting[other].waited > PRIORITY_TICKS and _waiting[other].waited > waited:
			return false
	if _used() + cost > BUDGET or _since_start < STAGGER_TICKS:
		return false
	# One pending reservation at a time: two foes reserving together would start together.
	for entry: Dictionary in _holders.values():
		if not entry.confirmed:
			return false
	_holders[id] = {cost = cost, ticks = RESERVE_TICKS, confirmed = false}
	_waiting.erase(id)
	return true


## The reserved attack has started: the token is held through it.
func confirm(foe: Node) -> void:
	var id := foe.get_instance_id()
	if not _holders.has(id):
		return
	_holders[id].confirmed = true
	_holders[id].ticks = HOLD_TICKS
	_since_start = 0
	starts.append([_tick, id, _holders[id].cost])
	if starts.size() > 64:
		starts.pop_front()


func release(foe: Node) -> void:
	_holders.erase(foe.get_instance_id())


func holds(foe: Node) -> bool:
	return _holders.has(foe.get_instance_id())


## Clears everything a foe holds or waits for (death, unload, return to post).
func forget(foe: Node) -> void:
	var id := foe.get_instance_id()
	_holders.erase(id)
	_waiting.erase(id)


func used() -> int:
	return _used()


func _used() -> int:
	var total := 0
	for entry: Dictionary in _holders.values():
		total += int(entry.cost)
	return total


## A foe that has spotted the player rouses every other foe within the radius: they hear where
## it was, not where the player is.
func alert(from: Node3D, radius: float) -> void:
	for foe in from.get_tree().get_nodes_in_group(&"foes"):
		if foe != from and foe.global_position.distance_to(from.global_position) <= radius:
			foe.call_deferred(&"hear_alarm", from.global_position)


func reset() -> void:
	_holders.clear()
	_waiting.clear()
	_since_start = 1000
	starts.clear()
