extends RefCounted
## Walking up steps (the hero and every foe). A body moving on the floor into a riser no
## taller than MAX_STEP is lifted onto the tread before it moves, so stairs are walked, not
## jumped. The lift is instant for collision; the body's look (its Heading node) starts that
## much lower and catches up over about a tenth of a second, so the climb reads as steps.
##
## Only an edge met above the feet counts as a riser (a slope is left to move_and_slide), and
## there must be head room over the tread.

const MAX_STEP := 0.32
## The probe reaches this far ahead of the tick's own motion, so a slow walk still finds a step.
const REACH := 0.08
## A contact lower than this above the feet is the ground itself (a slope, a bump), not a riser.
const MIN_EDGE := 0.04
## Room needed over the tread ahead (the shallowest flight's tread is 0.42 m).
const MIN_CLEAR := 0.3
## How far past the riser the tread is measured (about a body's radius).
const TREAD_REACH := 0.42
## How fast the look catches up with a lift (per second, exponential).
const CATCH_UP := 22.0

## Why the last climb() did or did not lift (diagnostics, tests).
static var last := &""


## Lifts `body` onto a step in its way this tick; returns the height lifted (0 when none).
static func climb(body: CharacterBody3D, delta: float) -> float:
	if not body.is_on_floor() or body.velocity.y > 0.5:
		last = &"air"
		return 0.0
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if flat.length_squared() < 0.01:
		last = &"still"
		return 0.0
	var probe := flat * delta + flat.normalized() * REACH
	var from := body.global_transform
	var hit := KinematicCollision3D.new()
	if not body.test_move(from, probe, hit):
		last = &"free"
		return 0.0
	# A riser is met above the feet; a slope or a bump in the ground is met at them.
	if hit.get_position().y - from.origin.y < MIN_EDGE:
		last = &"ground"
		return 0.0
	var up := Vector3(0.0, MAX_STEP, 0.0)
	if body.test_move(from, up):
		last = &"head"
		return 0.0
	var raised := from.translated(up)
	# Measure the tread with the body's centre carried past the riser's edge: a sweep from
	# nearer would stop on the nosing with the rounded bottom and find it too low.
	var ahead := flat.normalized() * TREAD_REACH
	var forward := KinematicCollision3D.new()
	var reach := ahead
	if body.test_move(raised, ahead, forward):
		reach = forward.get_travel()
		# A step leads somewhere: a plinth with a post on it, a crate against a wall, is not one.
		if reach.length() < maxf(probe.length(), MIN_CLEAR):
			last = &"wall"
			return 0.0
	var tread := KinematicCollision3D.new()
	if not body.test_move(raised.translated(reach), -up, tread):
		last = &"gap"
		return 0.0
	var rise := MAX_STEP + tread.get_travel().y
	if rise < 0.03:
		last = &"low"
		return 0.0
	last = &"lift"
	body.global_position.y += rise + 0.002
	return rise


## The look's lag after lifts: call every tick with the height lifted and the current lag.
static func settle(heading: Node3D, lag: float, lifted: float, delta: float) -> float:
	lag = (lag + lifted) * exp(-CATCH_UP * delta)
	if lag < 0.002:
		lag = 0.0
	heading.position.y = -lag
	return lag
