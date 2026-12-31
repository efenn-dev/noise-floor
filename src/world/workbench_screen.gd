class_name WorkbenchScreen
extends CanvasLayer
## The workshop uses the same repair, part and recipe commands as the field kit and the Press.
## Only loose or equipped pieces have independent condition. Take a fitted part off to service it.

signal message(text: String)

var sim: SimWorld
var bench_key := ""
var _root: Control
var _gun_label: Label
var _slots: VBoxContainer
var _parts: VBoxContainer
var _repairs: VBoxContainer
var _weapons: VBoxContainer
var _supplies: VBoxContainer
var _feedback: Label


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	layer = 5
	_build()
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open(key: String) -> void:
	bench_key = key
	_feedback.text = "Crafting uses your pockets and nearby crates."
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close() -> void:
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed("interact") or event.is_action_pressed("free_mouse")
			or event.is_action_pressed("inventory")):
		close()
		get_viewport().set_input_as_handled()


func bench_pos() -> Vector3:
	return sim.build.piece_center(bench_key) if sim.build.pieces.has(bench_key) else sim.player_pos


func _report(result: String) -> void:
	_feedback.text = result
	message.emit(result)


func repair(uid: int) -> void:
	_report(sim.repair_gear(uid))
	refresh()


func attach(uid: int) -> void:
	_report(sim.attach_part(uid))
	refresh()


func detach(slot: String) -> void:
	_report(sim.detach_part(slot))
	refresh()


func craft(recipe: String) -> void:
	_report(sim.bench_craft(recipe, bench_pos()))
	refresh()


## The button for a part slot ("Slot_muzzle") or a part in your pockets ("Part_<uid>") or a recipe ("Make_<id>").
func button(button_name: String) -> Button:
	return _root.find_child(button_name, true, false) as Button


func gun_text() -> String:
	return _gun_label.text


func refresh() -> void:
	if sim == null:
		return
	for box: VBoxContainer in [_slots, _parts, _repairs, _weapons, _supplies]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_service()
	var gun := sim.gear.gun()
	if gun.is_empty():
		_gun_label.text = "No firearm equipped.\nEquip a primary or sidearm from your pockets (Tab), then come back."
		_gun_label.remove_theme_color_override("font_color")
	else:
		_gun_label.text = "\n".join(PackedStringArray([gun["name"]] + sim.gear.stat_lines(gun).filter(
				func(l: String) -> bool: return not l.contains(": ") or l.begins_with("Loaded"))))
		_gun_label.add_theme_color_override("font_color", sim.gear.color(gun))
		for slot_value: Variant in sim.gear.gun_part_slots(gun):
			var slot := str(slot_value)
			var part: Dictionary = gun["parts"].get(slot, {})
			var b := _button("Slot_" + slot, "%s: %s" % [slot.capitalize(), part.get("name", "-")])
			b.disabled = part.is_empty()
			if not part.is_empty():
				b.add_theme_color_override("font_color", sim.gear.color(part))
				b.tooltip_text = "Click to take it off.  " + sim.gear.part_text(part) + "  " + sim.gear.condition_text(part)
				b.pressed.connect(detach.bind(slot))
			_slots.add_child(b)
	var any := false
	for p: Dictionary in sim.gear.pieces:
		if sim.gear.slot_of(p) != "part":
			continue
		any = true
		var b := _button("Part_%d" % int(p["uid"]), "%s  (%s)" % [p["name"], sim.gear.condition_text(p)])
		b.add_theme_color_override("font_color", sim.gear.color(p))
		var why := sim.gear.can_attach(gun, int(p["uid"]))
		b.tooltip_text = why if why != "" else sim.gear.part_text(p)
		b.disabled = why != ""
		b.pressed.connect(attach.bind(int(p["uid"])))
		_parts.add_child(b)
	if not any:
		_parts.add_child(_small("No firearm parts in your pockets. Factory crates and car trunks have them. See Supplies too.", 15))
	for r: String in sim.bench_recipes():
		if r == "bench_repair_kit":
			continue
		var base: String = sim.data.recipes[r]["gear"]
		var weapon: bool = base != "" and sim.data.gear["bases"][base]["slot"] in ["weapon", "primary", "sidearm"]
		_recipe(_weapons if weapon else _supplies, r)


func _service() -> void:
	var kits := sim.inventory.count("repair_kit")
	_repairs.add_child(_title("Repair kits in pockets    %d" % kits, 18, WorkshopStyle.MINT))
	_repairs.add_child(_small("One kit restores one item to 100%. You can also use a kit from Tab.", 15))
	_recipe(_repairs, "bench_repair_kit")
	_repairs.add_child(_small("A Press makes a kit for less with 1 metal plate and 4 nails.", 14))
	var shown := false
	for p: Variant in sim.gear.equipped.values() + sim.gear.pieces:
		if not p is Dictionary or p.is_empty():
			continue
		var uid := int(p["uid"])
		var worn := sim.gear.is_equipped(uid)
		var damaged := float(p["condition"]) < 1.0
		if not damaged and sim.gear.slot_of(p) not in ["weapon", "primary", "sidearm"]:
			continue
		if not shown:
			_repairs.add_child(_title("Condition", 18))
			shown = true
		var name_line := _small(("%s   /   " % ("Equipped" if worn else "Carried")) + str(p["name"]), 15)
		name_line.add_theme_color_override("font_color", WorkshopStyle.PALE)
		_repairs.add_child(name_line)
		var meter := ProgressBar.new()
		meter.show_percentage = false
		meter.custom_minimum_size.y = 6
		meter.value = float(p["condition"]) * 100
		meter.add_theme_stylebox_override("background", WorkshopStyle.panel(WorkshopStyle.CASE, WorkshopStyle.RIM, 0, 2))
		var tint := WorkshopStyle.MINT if meter.value >= 60 else WorkshopStyle.BRASS if meter.value > 0 else Color("f48870")
		meter.add_theme_stylebox_override("fill", WorkshopStyle.panel(tint, tint, 0, 2))
		_repairs.add_child(meter)
		var action := "Repair (1 kit)" if kits else "Need 1 kit"
		var b := _button("Repair_%d" % uid, "%s    /    %s" % [
				sim.gear.condition_text(p), action if damaged else "Fully repaired"])
		b.disabled = not damaged or kits == 0
		b.pressed.connect(repair.bind(uid))
		_repairs.add_child(b)
	if not shown:
		_repairs.add_child(_small("Bring a weapon or any damaged gear to repair it here.", 15))
	_repairs.add_child(_small("Remove a fitted part to repair it separately.", 14))


func _recipe(box: VBoxContainer, recipe: String) -> void:
	var r: Dictionary = sim.data.recipes[recipe]
	var why := sim.can_bench_craft(recipe, bench_pos())
	var stock := sim.stock_at(bench_pos())
	var costs := PackedStringArray()
	for item: String in r["in"]:
		costs.append("%s %d/%d" % [sim.data.item_name(item), stock.count(item), r["in"][item]])
	var label := str(r["name"])
	if not r["out"].is_empty():
		var amount := int(r["out"].values()[0])
		if amount > 1:
			label += "  ×%d" % amount
	var b := _button("Make_" + recipe, ("Make   " + label) if why == "" else label)
	b.disabled = why != ""
	b.tooltip_text = why if why != "" else "Make and put in your pockets"
	b.pressed.connect(craft.bind(recipe))
	box.add_child(b)
	if why.begins_with("Needs the"):
		box.add_child(_small(why, 14))
	box.add_child(_small("   ·   ".join(costs), 14))


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.027, 0.032, 0.97)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 64 if side in ["top", "bottom"] else 30)
	_root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(_title("Workbench"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	_repairs = _scroll(_column(row, "Repair"))
	var centre := _scroll(_column(row, "Fit parts"))
	_gun_label = _small("", 16)
	centre.add_child(_gun_label)
	centre.add_child(_title("Fitted   /   click to remove", 16))
	_slots = VBoxContainer.new()
	centre.add_child(_slots)
	centre.add_child(_title("Pockets   /   click to fit", 16))
	_parts = VBoxContainer.new()
	centre.add_child(_parts)
	var right := _column(row, "Craft")
	right.add_child(_small("Materials shown as available / required", 14))
	var tabs := HBoxContainer.new()
	right.add_child(tabs)
	_weapons = _scroll(right)
	_supplies = _scroll(right)
	var group := ButtonGroup.new()
	for title: String in ["Weapons", "Supplies"]:
		var tab := _button("Tab_" + title, title)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = title == "Weapons"
		tab.pressed.connect(_select.bind(title))
		tabs.add_child(tab)
	_select("Weapons")
	var foot := HBoxContainer.new()
	column.add_child(foot)
	_feedback = _small("", 16)
	_feedback.add_theme_color_override("font_color", WorkshopStyle.MINT)
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_feedback)
	foot.add_child(_title("E or Esc to close    /    Time keeps moving", 15, WorkshopStyle.DIM))


func _select(title: String) -> void:
	_weapons.get_parent().visible = title == "Weapons"
	_supplies.get_parent().visible = title == "Supplies"


func _column(row: HBoxContainer, heading: String) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.name = "Bench" + heading.replace(" ", "")
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := WorkshopStyle.case_style()
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 14)
	frame.add_theme_stylebox_override("panel", style)
	row.add_child(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	column.add_child(_title(heading, 22))
	return column


func _scroll(parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 9)
	scroll.add_child(content)
	return content


func _button(button_name: String, text: String) -> Button:
	var b := Button.new()
	b.name = button_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.y = 36
	b.add_theme_font_size_override("font_size", 16)
	WorkshopStyle.button(b)
	b.add_theme_color_override("font_disabled_color", WorkshopStyle.DIM)
	return b


func _title(text: String, size: int = 28, tint := WorkshopStyle.BRASS) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", tint)
	return l


func _small(text: String, size: int) -> Label:
	var l := _title(text, size, WorkshopStyle.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
