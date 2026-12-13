class_name CreatureBehavior
extends RefCounted
## Steering and ecological state transitions shared by individual animals and schools.

enum State { CRUISE, FEED, FLEE, REST, SOCIAL }


## Keep species speed ordering without using a sprint as the default viewing speed.
static func cruise_speed(max_speed: float) -> float:
	return clampf(0.2 + 0.25 * sqrt(maxf(0.0, max_speed)), 0.22, 1.0)


## 1.0 right next to the observer, 0.0 at `max_distance`. Non-linear so nearby
## threats dominate, which keeps shoals from fleeing distant shadows.
static func stimulus(distance: float, max_distance: float) -> float:
	if max_distance <= 0.001:
		return 0.0
	var ratio := clampf(distance / max_distance, 0.0, 1.0)
	return (1.0 - ratio) * (1.0 - ratio)


## How long a sociable animal stays in a SOCIAL bout before breaking off to cruise
## again (and the minimum cruise time before rejoining). Keeps the state machine
## from flip-flopping while still making SOCIAL a real, observable state.
const SOCIAL_MIN_SECONDS := 18.0
const SOCIAL_MAX_SECONDS := 26.0


## Simple utility pick. `threat` 0..1, `hunger` 0..1, `is_night` from the weather system.
## `social_urge` lets herding/schooling species spend time grouping with conspecifics
## (the SOCIAL state used to be unreachable dead code — S-03).
static func choose_state(threat: float, hunger: float, is_night: bool,
		current: int, state_timer: float, social_urge: bool = false) -> int:
	if threat > 0.55:
		return State.FLEE
	if state_timer < 2.0:
		return current   # hysteresis: do not flip-flop every frame
	if hunger > 0.7:
		return State.FEED
	if is_night:
		return State.REST
	if social_urge:
		if current == State.SOCIAL:
			return State.SOCIAL if state_timer < SOCIAL_MAX_SECONDS else State.CRUISE
		if current == State.CRUISE and state_timer < SOCIAL_MIN_SECONDS:
			return State.CRUISE
		return State.SOCIAL
	return State.CRUISE


## Steering helper: seek a point with a max turn rate, returning a new velocity.
static func steer_towards(current_velocity: Vector3, desired_direction: Vector3,
		max_speed: float, turn_rate: float, delta: float) -> Vector3:
	var desired := desired_direction.normalized() * max_speed
	var steer := (desired - current_velocity) * clampf(turn_rate * delta, 0.0, 1.0)
	return (current_velocity + steer).limit_length(max_speed)
