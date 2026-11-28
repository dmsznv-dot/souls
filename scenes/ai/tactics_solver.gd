extends RefCounted
## Scores the moves a foe may legally make and picks one. Pure: the foe gathers the facts
## (distance, sight, space, cues, history), this only weighs them, so a decision can be replayed
## from a seed. Scale 0-100:
##
##   base + 25 range_fit + 20 cue + 15 space + 10 role - repeat_penalty - risk
##
## The last move used costs 20, the same move twice in the last three another 12. Among moves
## within 8 points of the best, one is drawn (when the profile allows variation); otherwise the
## best wins.

const VARIATION_WINDOW := 8.0


static func score(base: float, range_fit: float, cue: float, space: float, role: float,
		repeats: int, used_last: bool, risk: float) -> float:
	var repeat_penalty := (20.0 if used_last else 0.0) + (12.0 if repeats >= 2 else 0.0)
	return clampf(base + 25.0 * range_fit + 20.0 * cue + 15.0 * space + 10.0 * role - repeat_penalty - risk, 0.0, 100.0)


## How well a distance sits in a move's start range: 1 in the middle third, falling to 0 at the
## edges, 0 outside.
static func range_fit(distance: float, start: Vector2) -> float:
	if distance < start.x or distance > start.y:
		return 0.0
	var span := maxf(start.y - start.x, 0.01)
	var middle := (start.x + start.y) * 0.5
	return clampf(1.0 - absf(distance - middle) / (span * 0.5) + 0.33, 0.0, 1.0)


## candidates: [{id, legal, score}] in a fixed order. Returns the chosen id or &"".
static func pick(candidates: Array, rng: RandomNumberGenerator, allow_variation: bool) -> StringName:
	var best_score := -INF
	var best: StringName = &""
	for candidate: Dictionary in candidates:
		if not bool(candidate.legal):
			continue
		var value := float(candidate.score)
		if value > best_score:
			best_score = value
			best = StringName(candidate.id)
	if best == &"" or not allow_variation:
		return best
	var close: Array[StringName] = []
	for candidate: Dictionary in candidates:
		if bool(candidate.legal) and float(candidate.score) >= best_score - VARIATION_WINDOW:
			close.append(StringName(candidate.id))
	return close[rng.randi_range(0, close.size() - 1)]
