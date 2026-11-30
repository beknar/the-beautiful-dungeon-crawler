class_name GameClock
extends RefCounted
## Fixed-step game time (GDD §6). Real time is turned into whole ticks of TICK_S; while paused no
## ticks run, so cooldowns, durations, hunger, fatigue and monster AI all stop (TIM-01, TIM-03).
## Time is kept as a tick count so it never drifts.

var tick_s: float
var max_ticks_per_update: int
var turn_s: float
var paused := false
var ticks := 0
var _acc := 0.0


func _init(p_tick_s: float, p_turn_s: float, p_max_ticks: int = 10) -> void:
	tick_s = p_tick_s
	turn_s = p_turn_s
	max_ticks_per_update = p_max_ticks


## Adds real_delta seconds of real time. Returns how many ticks to run now (0 while paused).
## A long frame runs at most max_ticks_per_update ticks and drops the rest, so a stall can't
## snowball.
func advance(real_delta: float) -> int:
	if paused:
		return 0
	_acc += real_delta
	var n := floori(_acc / tick_s + 1e-6)
	_acc = maxf(0.0, _acc - n * tick_s)
	if n > max_ticks_per_update:
		n = max_ticks_per_update
		_acc = 0.0
	ticks += n
	return n


## How far real time has run into the next tick, from 0 to 1, for smooth animation between ticks.
func alpha() -> float:
	return clampf(_acc / tick_s, 0.0, 1.0)


## Unpaused game time in seconds.
func time() -> float:
	return ticks * tick_s


## Game time in turns, 1 turn = TURN_S seconds (TIM-05).
func turns() -> float:
	return time() / turn_s


## The part of a tick already run is kept, so animations hold still through a pause instead of
## jumping back.
func set_paused(p: bool) -> void:
	paused = p
