class_name PlayerStats
extends RefCounted
## The player's body: health, food, water, energy, stamina, bleeding, sleep, and the swing timer.
## All the rates live in data/survival.json (cfg). Every meter runs 0..100, and 100 is good.
##   food and water drain over time; at 0 you lose health until you eat or drink
##   energy drains while awake and refills while asleep in a bed; at 0 you can't sprint
##   stamina: sprinting and swinging use it; it refills after stamina_regen_delay seconds of rest
##   bleeding (from zombie hits) drains health for bleed_time seconds, or until you use a bandage
##   carry_ratio (carried kg / limit, set by SimWorld): over 1 you're slower and tire faster;
##   at carry_no_sprint you can't sprint at all
##   M16 warmth: moves by warmth_rate (per second, set by SimWorld from Climate each tick); below cold_at
##   stamina comes back at cold_stamina_regen speed, below freezing_at you lose freeze_damage health every
##   freeze_every seconds (cold_cfg is data/seasons.json "warmth"; empty = no cold effects)
##   healing: health slowly comes back (heal_rate per second, heal_sleep_rate asleep, times heal_mult) while
##   food and water are both at least heal_min, you aren't bleeding or cold, and nothing hurt you this tick

signal died
signal respawned
signal woke

const RESPAWN_TIME := 3.0
const AIM_SPEED_MULT := 0.7  # V15: careful sight footwork, independent of carry and exhaustion
const BLOCK_SPEED_MULT := 0.6

var cfg: Dictionary = {}
var difficulty: Difficulty

var max_health := 100.0
var health := 100.0
var food := 100.0
var water := 100.0
var energy := 100.0
var stamina := 100.0
var warmth := 100.0       # M16
var warmth_rate := 0.0    # M16: per second, + or - (written by SimWorld each tick)
var cold_cfg: Dictionary = {}  # M16: data/seasons.json "warmth"
var _freeze_timer := 0.0
var bleeding := false
## Q5: seconds of bleeding left; a cut stops on its own after bleed_time. 0 while not bleeding, and a
## bleeding with 0 left (set directly, or from a save, which doesn't keep this) gets the full bleed_time.
var bleed_left := 0.0
var asleep := false
var sprinting := false   # written by the world each frame
var aiming := false      # V15: transient combat stance, written by the world
var blocking := false
var block_time := 0.0    # seconds since this guard came up; the first 0.25 s can parry
## V28: a crawler's ankle grab temporarily cuts walking speed. The duration and factor come from its data.
var stumble_left := 0.0
var stumble_factor := 1.0
## V28: pending shove velocity from a hard zombie hit. Main hands it to Player, then clears it.
var knockback := Vector3.ZERO
var carry_ratio := 0.0   # written by SimWorld each tick
## Stamina regen multiplier from Fitness and Second Wind (written by SimWorld each tick).
var stamina_regen_mult := 1.0
## Healing multiplier from First Aid (written by SimWorld each tick).
var heal_mult := 1.0
var dead := false
var respawn_timer := 0.0
var deaths := 0
## What hurt you last: a zombie type ("shambler"), "starvation", "dehydration", "bleeding", "cold" or "unknown".
## When health hits 0 this is what killed you.
var last_cause := "unknown"
## Causes that wear you down tick by tick, as opposed to a blow (a zombie, glass, a pipe bomb).
const SLOW_CAUSES: Array[String] = ["bleeding", "starvation", "dehydration", "cold"]
## Blows taken so far, SLOW_CAUSES not counted. The loot screen closes when this changes.
var hits_taken := 0

var swing_cooldown := 0.0
var _rested := 0.0  # seconds since stamina was last used


func _c(key: String, fallback: float = 0.0) -> float:
	return float(cfg.get(key, fallback))


func _drain(key: String) -> float:
	return difficulty.scale("needs_drain", _c(key)) if difficulty != null else _c(key)


## Q5: a new cut; restarts the clock if you were already bleeding.
func start_bleeding() -> void:
	bleeding = true
	bleed_left = _c("bleed_time")


func damage(amount: float, cause: String = "unknown") -> void:
	if dead or amount <= 0.0:
		return
	last_cause = cause
	if not cause in SLOW_CAUSES:
		hits_taken += 1
	if asleep:
		wake()
	health = maxf(0.0, health - amount)
	if health == 0.0:
		dead = true
		aiming = false
		set_blocking(false)
		stumble_left = 0.0
		stumble_factor = 1.0
		knockback = Vector3.ZERO
		bleeding = false
		respawn_timer = RESPAWN_TIME
		deaths += 1
		died.emit()


## Starts a swing if the weapon is ready and there's stamina for it.
func try_swing(cooldown: float) -> bool:
	var cost := _c("swing_cost")
	if dead or asleep or blocking or swing_cooldown > 0.0 or stamina < cost:
		return false
	swing_cooldown = cooldown
	stamina -= cost
	_rested = 0.0
	return true


## V17: pays the up-front effort for a window vault. SimWorld checks all contextual restrictions first.
func try_vault(cost: float) -> bool:
	if dead or asleep or stamina < cost:
		return false
	stamina -= cost
	_rested = 0.0
	return true


## V15: the world reports the held guard. Only a new rising edge restarts the parry window.
func set_blocking(value: bool) -> void:
	if value and not blocking:
		block_time = 0.0
	blocking = value and not dead and not asleep
	if not blocking:
		block_time = 0.0


## One successful block or parry. A tired player cannot catch the hit at all.
func try_block(cost: float) -> bool:
	if dead or asleep or not blocking or cost <= 0.0 or stamina < cost:
		return false
	stamina -= cost
	_rested = 0.0
	return true


## V28: repeated ankle grabs restart the longer stumble and keep the strongest slow.
func stumble(seconds: float, speed_factor: float) -> void:
	if dead or seconds <= 0.0:
		return
	stumble_left = maxf(stumble_left, seconds)
	stumble_factor = minf(stumble_factor, clampf(speed_factor, 0.0, 1.0))


func can_sprint() -> bool:
	return not dead and not asleep and stamina > 1.0 and energy > 0.0 and carry_ratio < _c("carry_no_sprint", 1.5)


## Walking speed factor: slowed by carrying too much (never below carry_min_speed) and by exhaustion.
func speed_multiplier() -> float:
	var m := 1.0
	if carry_ratio > 1.0:
		m = maxf(_c("carry_min_speed", 0.5), 1.0 - (carry_ratio - 1.0) * _c("carry_slow_per_overload"))
	if energy <= 0.0:
		m *= 0.8
	if stumble_left > 0.0:
		m *= stumble_factor
	if aiming:
		m *= AIM_SPEED_MULT
	elif blocking:
		m *= BLOCK_SPEED_MULT
	return m


## Eat or drink something with these effects ({"food": 40, "water": 0}). Meters stop at 100.
func consume(item_food: float, item_water: float) -> void:
	food = minf(100.0, food + item_food)
	water = minf(100.0, water + item_water)


## M16: below cold_at (stamina comes back slower).
func is_cold() -> bool:
	return not cold_cfg.is_empty() and warmth < float(cold_cfg["cold_at"])


## Whether health is coming back right now (fed, watered, not bleeding, not cold, not full).
func is_healing() -> bool:
	return not dead and not bleeding and not is_cold() and health < max_health \
			and food >= _c("heal_min", 30.0) and water >= _c("heal_min", 30.0) \
			and food > 0.0 and water > 0.0


## M16: below freezing_at (losing health).
func is_freezing() -> bool:
	return not cold_cfg.is_empty() and warmth < float(cold_cfg["freezing_at"])


func sleep() -> void:
	if not dead:
		asleep = true


func wake() -> void:
	if asleep:
		asleep = false
		woke.emit()


func tick(dt: float) -> void:
	swing_cooldown = maxf(0.0, swing_cooldown - dt)
	stumble_left = maxf(0.0, stumble_left - dt)
	if stumble_left <= 0.0:
		stumble_factor = 1.0
	if blocking:
		block_time += dt
	if dead:
		respawn_timer -= dt
		if respawn_timer <= 0.0:
			_respawn()
		return
	food = maxf(0.0, food - _drain("food_drain") * dt)
	water = maxf(0.0, water - _drain("water_drain") * dt)
	if asleep:
		energy = minf(100.0, energy + _c("energy_sleep_gain") * dt)
		if energy >= 100.0:
			wake()
	else:
		energy = maxf(0.0, energy - _drain("energy_drain") * dt)
	if sprinting and not asleep and can_sprint():
		stamina = maxf(0.0, stamina - _c("sprint_cost") * dt * maxf(1.0, carry_ratio))
		_rested = 0.0
	else:
		_rested += dt
		if _rested >= _c("stamina_regen_delay"):
			var cold_mult := float(cold_cfg["cold_stamina_regen"]) if is_cold() else 1.0  # M16
			stamina = minf(100.0, stamina + _c("stamina_regen") * stamina_regen_mult * cold_mult * dt)
	warmth = clampf(warmth + warmth_rate * dt, 0.0, 100.0)  # M16
	var hurt := 0.0
	var cause := ""
	if is_freezing():
		_freeze_timer += dt
		if _freeze_timer >= float(cold_cfg["freeze_every"]):
			_freeze_timer -= float(cold_cfg["freeze_every"])
			hurt += float(cold_cfg["freeze_damage"])
			cause = "cold"
	else:
		_freeze_timer = 0.0
	if food <= 0.0 or water <= 0.0:
		hurt += _c("starve_damage") * dt
		cause = "starvation" if food <= 0.0 else "dehydration"
	if bleeding:
		if bleed_left <= 0.0:
			bleed_left = _c("bleed_time")
		hurt += _c("bleed_damage") * dt
		cause = "bleeding"
		bleed_left -= dt
		if bleed_left <= 0.0:
			bleeding = false  # Q5: it stops on its own (the wound is still counted as hurt this tick)
	if not bleeding:
		bleed_left = 0.0
	if hurt > 0.0:
		var was_asleep := asleep
		damage(hurt, cause)
		if was_asleep and not dead and not bleeding:
			asleep = true  # hunger alone doesn't wake you; a zombie or bleeding does
	elif is_healing():
		var rate := _c("heal_sleep_rate") if asleep else _c("heal_rate")
		health = minf(max_health, health + rate * heal_mult * dt)


func _respawn() -> void:
	dead = false
	health = max_health
	var floor_value := _c("respawn_minimum", 50.0)
	food = maxf(food, floor_value)
	water = maxf(water, floor_value)
	energy = maxf(energy, floor_value)
	warmth = maxf(warmth, floor_value)  # M16
	stamina = 100.0
	bleeding = false
	asleep = false
	stumble_left = 0.0
	stumble_factor = 1.0
	knockback = Vector3.ZERO
	respawned.emit()
