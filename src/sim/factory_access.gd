class_name FactoryAccess
extends RefCounted
## A handle to one installed piece. Never edits a replacement built in the
## same cell. Read the live count on each click, even while production runs.

const KINDS := ["machine", "turret", "hopper", "repair_station"]
const ALL := -1

var sim: SimWorld
var key: String
var cell: Vector2i
var id: String
var _piece: Dictionary


func _init(world: SimWorld, target: String) -> void:
	sim = world
	key = target
	_piece = sim.build.pieces.get(key, {})
	id = _piece.get("id", "")
	cell = _piece.get("cell", Vector2i.ZERO)


func valid() -> bool:
	if id == "" or not is_same(_piece, sim.build.pieces.get(key)) or sim.player.dead or sim.player.asleep:
		return false
	var f := sim.factory
	return sim.build.kind_of(id) in KINDS and (f.machines.has(cell) or f.turrets.has(cell) or f.bins.has(cell))


func stock(nearby: bool) -> Inventory:
	return sim.stock_at(sim.build.piece_center(key)) if nearby and valid() else sim.inventory


## Only idle inputs can be recovered. An input being made into something
## already belongs to that craft. A planter returns its seed to the input.
func rows() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if not valid():
		return list
	var f := sim.factory
	if f.turrets.has(cell):
		var t: Factory.Turret = f.turrets[cell]
		list.append(_row("Ammo", t.ammo_item, t.ammo, t.cap))
	elif f.bins.has(cell):
		var bin: Factory.Bin = f.bins[cell]
		for item: String in bin.feeds:
			var row := _row("Stock", item, bin.count if bin.item == item else 0, bin.cap)
			row["load"] = bin.accepts(item)
			list.append(row)
	else:
		var m: Factory.Machine = f.machines[cell]
		for item: String in m.recipe["in"]:
			list.append(_row("Input", item, m.input.get(item, 0), Factory.INPUT_CAP))
		for item: String in m.recipe["out"]:
			if not m.recipe["in"].has(item):
				list.append(_row("Output", item, m.output.get(item, 0), Factory.OUTPUT_CAP))
	return list


func _row(slot: String, item: String, count: int, cap: int) -> Dictionary:
	return {"slot": slot, "item": item, "count": count, "cap": cap, "load": slot != "Output" and count < cap}


## ALL is deliberately explicit. Zero, other negatives, foreign items and
## mismatched ports are no-ops. Deposits alone can draw on connected stock.
func move(slot: String, item: String, loading: bool, requested: int, nearby := false) -> int:
	if requested != ALL and requested <= 0:
		return 0
	for row: Dictionary in rows():
		if row.slot != slot or row.item != item:
			continue
		var n: int = row.count
		if loading:
			if not row.load:
				return 0
			var source := stock(nearby)
			n = mini(source.count(item), row.cap - row.count)
			n = n if requested == ALL else mini(requested, n)
			if n <= 0 or not source.remove(item, n):
				return 0
		else:
			n = n if requested == ALL else mini(requested, n)
			if n <= 0:
				return 0
		var left: int = row.count + (n if loading else -n)
		match slot:
			"Ammo":
				sim.factory.turrets[cell].ammo = left
			"Stock":
				var bin: Factory.Bin = sim.factory.bins[cell]
				bin.count = left
				bin.item = item if left > 0 else ""
			"Input", "Output":
				var m: Factory.Machine = sim.factory.machines[cell]
				var bag := m.input if slot == "Input" else m.output
				if left > 0:
					bag[item] = left
				else:
					bag.erase(item)
				if slot == "Output" and m.id == "planter" and m.output.is_empty():
					sim._practice("farming", "harvest")
		if not loading:
			sim.inventory.add(item, n)
		return n
	return 0


func attachment(slot: String) -> Dictionary:
	if not valid() or not sim.factory.turrets.has(cell) or not slot in sim.data.defense["turret_parts"]:
		return {}
	var t: Factory.Turret = sim.factory.turrets[cell]
	if t.parts.has(slot):
		return t.parts[slot]
	for part: Dictionary in sim.gear.pieces:
		if sim.gear.slot_of(part) == "part" and sim.gear.part_def(part).get("slot", "") == slot:
			return part
	return {}


## Gear IDs are allocated per player. A shared turret can hand back another
## player's part with the same number as a piece already in these pockets.
static func return_part(gear: Gear, part: Dictionary) -> void:
	if not gear.find(int(part.uid)).is_empty():
		part = part.duplicate(true)
		part.uid = gear.next_uid
	gear.next_uid = maxi(gear.next_uid, int(part.uid) + 1)
	gear.pieces.append(part)


func toggle_attachment(slot: String) -> String:
	var part := attachment(slot)
	if part.is_empty():
		return ""
	var t: Factory.Turret = sim.factory.turrets[cell]
	if t.parts.has(slot):
		t.parts.erase(slot)
		return_part(sim.gear, part)
		return "%s returned to pockets" % part.name
	t.parts[slot] = sim.gear.take(int(part.uid))
	return "%s fitted" % part.name
