extends "res://test/base_test.gd"

const FieldHUD := preload("res://src/world/field_hud.gd")


func test_injury_wins_over_thirst_and_matches_h_in_the_car() -> void:
	var w := SimWorld.new()
	var p := w.player
	p.water = 5
	p.start_bleeding()
	w.inventory.add("bandage", 1)
	var hud := FieldHUD.new()
	hud.refresh(w, 0, false, false)
	check(hud.urgent and "BLEEDING" in hud.alert and "H" == hud.action_key, "bandage before thirst")
	hud.refresh(w, 0, true, false)
	check("BLEEDING" in hud.alert and hud.action_key == "E", "leave the vehicle, H would honk")
	w.inventory.remove("bandage", w.inventory.count("bandage"))
	hud.refresh(w, 0, false, false)
	check(hud.action_key == "" and "No bandages" in hud.advice, "no impossible action")
	p.bleeding = false
	w.inventory.add("clean_water", 1)
	hud.refresh(w, 0, false, false)
	check(hud.alert == "THIRSTY" and hud.action_key == "X", "next need takes over")
	p.water = 75
	p.food = 9
	w.inventory.add("chips", 1)
	hud.refresh(w, 0, false, false)
	check(hud.alert == "HUNGRY" and hud.action_key == "Z", "eat")
	hud.free()


func test_stamina_reserve_health_cap_and_on_demand_values() -> void:
	var w := SimWorld.new()
	var p := w.player
	p.max_health = 125
	p.health = 100
	var hud := FieldHUD.new()
	var previous := Settings.hud_numbers
	Settings.hud_numbers = false
	hud.refresh(w, 0, false, false)
	near(hud.health_fraction, .8, "uses the player's actual maximum")
	check(not hud.numbers and p.is_healing(), "quiet gauges")
	p.stamina = 33.3
	hud.refresh(w, .05, false, true)
	check(hud.numbers and hud.reserve > 33.3, "hold to inspect the drop")
	hud.refresh(w, 3, false, false)
	near(hud.reserve, 33.3, "the pale part catches up")
	p.stamina = 100
	p.energy = 0
	hud.refresh(w, .1, false, false)
	check(hud.alert == "EXHAUSTED" and "sleep" in hud.advice.to_lower(), "stamina alone cannot restore sprint")
	Settings.hud_numbers = true
	hud.refresh(w, .1, false, false)
	check(hud.numbers, "persistent numbers")
	Settings.hud_numbers = previous
	hud.free()


func test_weather_sleep_and_life_transitions() -> void:
	var w := SimWorld.new()
	var p := w.player
	var hud := FieldHUD.new()
	p.cold_cfg = {"cold_at": 38, "freezing_at": 18}
	p.warmth = 36
	hud.refresh(w, 0, false, false)
	check(hud.alert == "COLD" and "stamina" in hud.advice.to_lower(), "uses climate rules")
	p.warmth = 17
	hud.refresh(w, 0, false, false)
	check(hud.urgent and hud.alert == "FREEZING", "losing health")
	p.warmth = 100
	p.asleep = true
	hud.refresh(w, 0, false, false)
	check(hud.alert == "SLEEPING" and "wake" in hud.advice.to_lower(), "wake prompt")
	p.damage(999.0)
	hud.refresh(w, .1, false, false)
	check(not hud.visible and hud.alert.is_empty(), "death screen takes over")
	hud.free()


func test_stacked_needs_scoped_and_unavailable_actions() -> void:
	var w := SimWorld.new()
	var hud := FieldHUD.new()
	var p := w.player
	p.energy = 0
	p.water = 0
	p.food = 3
	p.stamina = 61
	w.inventory.remove("clean_water", w.inventory.count("clean_water"))
	hud.refresh(w, 0, false, false, true)
	check(not hud.visible and hud.urgent and hud.alert == "DEHYDRATED", "scoping keeps the warning without the panel")
	check(hud.action_key.is_empty() and hud.advice == "Find water", "skip an empty drink binding")
	near(hud.reserve, 61, "load a saved sprint reserve without a phantom drain")
	p.water = 75
	p.food = 41
	p.energy = 67
	p.carry_ratio = float(p.cfg["carry_no_sprint"])
	hud.refresh(w, 0, false, false)
	check(hud.visible and hud.alert == "OVERLOADED", "identify the real reason sprint failed")
	p.health = 15
	w.inventory.add("medkit", 1)
	hud.refresh(w, 0, false, false)
	check(hud.urgent and hud.action_key == "H" and hud.advice == "Med kit", "health takes priority over weight")
	hud.refresh(w, 0, true, false)
	check(hud.action_key == "E", "cannot use the kit with the horn key")
	hud.free()
