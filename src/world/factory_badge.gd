class_name FactoryBadge
extends RefCounted
## Catalogue marks from the county's interchangeable 1989 safety equipment.
## Keep the survival names, recipes, unlocks and existing model IDs unchanged.

const COLORS := {
	"WAYLINE": Color("ffad68"), "IRONVALE": Color("ffd686"), "SENTINEL": Color("ff9280"),
	"MORROW ROBOTICS": Color("8ad8ef"), "HOMEWARD": Color("91f4cf"),
}


static func maker(id: String) -> String:
	match id:
		"motion_sensor", "noise_sensor", "dusk_timer", "noisemaker":
			return "WAYLINE"
		"smelter", "salvager", "press", "sawmill", "generator", "coal_generator", "coal_drill", "refinery", \
				"workbench", "pumpjack", "fuel_pump", "water_pump", "belt", "belt_lift", "belt_slope":
			return "IRONVALE"
		"nail_turret", "rifle_turret", "crossbow_turret", "electric_fence", "floodlight", "tripwire":
			return "SENTINEL"
		"repair_station", "cart_stop", "rail_station", "assembler", "splitter", "merger":
			return "MORROW ROBOTICS"
		"radio_mast", "hub", "purifier", "canner":
			return "HOMEWARD"
	return ""
