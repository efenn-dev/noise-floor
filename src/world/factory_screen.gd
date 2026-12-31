class_name FactoryScreen
extends CanvasLayer
## E inspects. Only a deliberate button press moves stock. The world and
## the counts keep running while the player is at the panel.

const STEPS := [1, 5, FactoryAccess.ALL]

var access: FactoryAccess
var _root: ColorRect
var _center: CenterContainer
var _panel: PanelContainer
var _summary: Label
var _feedback: Label
var _nearby: Button
var _rows: Array[Dictionary] = []
var _parts := {}
var _elapsed := 0.0
var _pending := {}


func _ready() -> void:
	layer = 5
	_root = ColorRect.new()
	_root.color = Color(0.014, 0.026, 0.031, 0.70)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_center = CenterContainer.new()
	_root.add_child(_center)
	_root.hide()


func is_open() -> bool:
	return _root.visible


func open(sim: SimWorld, key: String) -> void:
	var target := FactoryAccess.new(sim, key)
	if not target.valid():
		return
	access = target
	_pending.clear()
	if _panel != null:
		_center.remove_child(_panel)
		_panel.queue_free()
	_rows.clear()
	_parts.clear()
	_build()
	_root.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	_fit()


func close() -> void:
	_root.hide()
	_pending.clear()
	access = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed("free_mouse") or event.is_action_pressed("interact")
			or event.is_action_pressed("inventory")):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open():
		return
	if not access.valid():
		close()
		return
	_fit()
	_elapsed += delta
	if _elapsed >= 0.10:
		_elapsed = 0.0
		refresh()


func _fit() -> void:
	var view := _root.get_viewport_rect().size
	var base := _panel.get_combined_minimum_size().max(Vector2(920, 560)) + Vector2(38, 44)
	var scale_by := minf(clampf(minf(view.x / 1600.0, view.y / 900.0), 1.0, 1.65),
			minf(view.x / base.x, view.y / base.y))
	_center.scale = Vector2.ONE * scale_by
	_center.size = view / scale_by


func _move(slot: String, item: String, loading: bool, n: int) -> void:
	if not is_open() or not access.valid():
		close()
		return
	var moved := access.sim.move_factory_stock(access.key, access.id, slot, item, loading, n, _nearby.button_pressed)
	var what := "%d %s" % [moved, access.sim.data.item_name(item).to_lower()]
	if moved == 0:
		_feedback.text = "Stock changed. Check the count and try again."
	else:
		_feedback.text = "Loaded %s" % what if loading else "Returned %s to your pockets" % what
	if access.sim is GuestWorld:
		var nearby := loading and _nearby.button_pressed
		_pending = {"item": item, "nearby": nearby, "count": access.stock(nearby).count(item),
				"seq": (access.sim as GuestWorld).seq, "message": _feedback.text}
	refresh()


func _attachment(slot: String) -> void:
	if not is_open() or not access.valid():
		close()
		return
	var button: Button = _parts[slot]
	_feedback.text = access.sim.set_turret_part(access.key, access.id, slot, button.get_meta("uid"), button.get_meta("fit"))
	if access.sim is GuestWorld:
		_pending = {"slot": slot, "part": access.sim.factory.turrets[access.cell].parts.get(slot, {}).get("uid", -1),
				"seq": (access.sim as GuestWorld).seq, "message": _feedback.text}
	refresh()


## Counts are predicted immediately. Confirm a transfer only when the host agrees.
func _confirm(guest: GuestWorld) -> void:
	if guest.acked < _pending.seq:
		_feedback.text = "Checking with host…"
		return
	var confirmed: bool
	if _pending.has("item"):
		confirmed = access.stock(_pending.nearby).count(_pending.item) == _pending.count
	else:
		var t: Factory.Turret = guest.factory.turrets[access.cell]
		confirmed = t.parts.get(_pending.slot, {}).get("uid", -1) == _pending.part
	_feedback.text = _pending.message if confirmed else "Stock changed. Check the count and try again."
	_pending.clear()


func refresh() -> void:
	if not is_open() or not access.valid():
		close()
		return
	var sim := access.sim
	if not _pending.is_empty():
		_confirm(sim as GuestWorld)
	var f := sim.factory
	var cell := access.cell
	var source := access.stock(_nearby.button_pressed)
	_nearby.text = "Nearby crates     /     ON" if _nearby.button_pressed else "Nearby crates     /     OFF"
	if f.turrets.has(cell):
		var t: Factory.Turret = f.turrets[cell]
		var power: bool = sim.data.buildables[t.id]["watts"] > 0.0 and not sim.power.is_powered(access.key)
		var state := "No power" if power else ("Empty" if t.ammo == 0 else ("Watching" if t.target == -1 else "Engaged"))
		_summary.text = "%s    /    %d m range    /    %d shots fired" % [state, sim.defense.turret_stats(t)["range"], t.shots]
		for slot: String in _parts:
			var part := access.attachment(slot)
			var b: Button = _parts[slot]
			b.disabled = part.is_empty()
			b.set_meta("uid", int(part.get("uid", -1)))
			b.set_meta("fit", not t.parts.has(slot))
			b.text = "%s empty" % slot.capitalize() if part.is_empty() else "%s %s  ·  %d%%" % [
					"Remove" if t.parts.has(slot) else "Fit", part.name, roundi(part.condition * 100.0)]
	elif f.bins.has(cell):
		_summary.text = "Feeds the turret in front" if access.id == "hopper" else "Supplies wall repairs"
	else:
		var m: Factory.Machine = f.machines[cell]
		_summary.text = "%s    /    %s    /    %d W" % [m.recipe.name, m.status().capitalize(), m.watts]
	var live := access.rows()
	if live.size() != _rows.size():
		close()
		return
	for i in live.size():
		var row: Dictionary = live[i]
		var ui: Dictionary = _rows[i]
		if row.item != ui.item or row.slot != ui.slot:
			close()
			return
		var have := source.count(row.item)
		ui.stock.text = str(have)
		ui.count.text = "%d / %d" % [row.count, row.cap]
		ui.bar.value = float(row.count) / row.cap
		for button: Button in ui.loaders:
			button.disabled = not row.load or have == 0
		for button: Button in ui.takers:
			button.disabled = row.count == 0
		ui.source.text = "POCKETS + CRATES" if _nearby.button_pressed else "POCKETS"


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", WorkshopStyle.case_style())
	_center.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	margin.add_child(column)
	var head := _line(column)
	head.add_child(_pic("piece_" + access.id, 99))
	var title := _stack(head, 482)
	_text(title, "FACTORY     /     " + access.sim.build.kind_of(access.id).to_upper().replace("_", " "), 14, WorkshopStyle.BRASS)
	_text(title, access.sim.data.buildables[access.id].name, 32, WorkshopStyle.PALE)
	_summary = _text(title, "", 16, WorkshopStyle.DIM)
	_spacer(head)
	_button(head, "ClosePanel", "Close   [E]", close, WorkshopStyle.DIM, 112)
	var tools := _line(column)
	_nearby = Button.new()
	_nearby.toggle_mode = true
	_nearby.custom_minimum_size = Vector2(286, 37)
	WorkshopStyle.button(_nearby)
	_nearby.name = "IncludeCrates"
	_nearby.tooltip_text = "Use your pockets first, then nearby crates. Taking always returns to pockets."
	_nearby.add_theme_font_size_override("font_size", 16)
	_nearby.add_theme_color_override("font_color", WorkshopStyle.DIM)
	_nearby.toggled.connect(func(_on: bool) -> void: refresh())
	tools.add_child(_nearby)
	_spacer(tools)
	_text(tools, "Take sends items to your pockets", 15, WorkshopStyle.MINT)
	for row: Dictionary in access.rows():
		_build_row(column, row)
	if access.sim.factory.turrets.has(access.cell):
		var parts := _line(column)
		_text(parts, "ATTACHMENTS", 14, WorkshopStyle.DIM)
		_spacer(parts)
		for slot: String in access.sim.data.defense["turret_parts"]:
			_parts[slot] = _button(parts, "Slot_" + slot, "", _attachment.bind(slot), WorkshopStyle.PALE, 242)
	var foot := _line(column)
	_feedback = _text(foot, "Choose an amount to transfer.", 16, WorkshopStyle.PALE)
	_spacer(foot)
	_text(foot, "Belts and machines keep running", 14, WorkshopStyle.DIM)


func _build_row(parent: Control, row: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", WorkshopStyle.panel(WorkshopStyle.TILE, WorkshopStyle.RIM, 13))
	parent.add_child(card)
	var line := _line(card)
	line.add_child(_pic(row.item, 52))
	var desc := _stack(line, 155)
	_text(desc, row.slot.to_upper(), 13, WorkshopStyle.BRASS)
	_text(desc, access.sim.data.item_name(row.item), 18, WorkshopStyle.PALE)
	var stored := _stack(line, 125)
	var count := _text(stored, "", 21, WorkshopStyle.PALE)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1
	bar.step = 0.001
	bar.custom_minimum_size = Vector2(118, 8)
	bar.add_theme_stylebox_override("background", WorkshopStyle.panel(WorkshopStyle.CASE, WorkshopStyle.CASE, 0, 2))
	bar.add_theme_stylebox_override("fill", WorkshopStyle.panel(WorkshopStyle.BRASS, WorkshopStyle.BRASS, 0, 2))
	stored.add_child(bar)
	var stock := _stack(line, 132)
	var label := _text(stock, "POCKETS", 12, WorkshopStyle.DIM)
	var have := _text(stock, "", 20, WorkshopStyle.PALE)
	_spacer(line)
	var actions := _stack(line, 248)
	var ui := {"count": count, "bar": bar, "stock": have, "loaders": [], "takers": [],
			"item": row.item, "slot": row.slot, "source": label}
	for load_in: bool in [true, false]:
		if load_in and row.slot == "Output":
			continue
		var commands := _line(actions, 6)
		var verb := "Load" if load_in else "Take"
		var tint := WorkshopStyle.BRASS if load_in else WorkshopStyle.MINT
		for n: int in STEPS:
			var amount := "all" if n == FactoryAccess.ALL else str(n)
			var name_id := "%s_%s_%s_%s" % [row.slot, row.item, verb, amount]
			var b := _button(commands, name_id, "%s %s" % [verb, amount],
					_move.bind(row.slot, row.item, load_in, n), tint, 87)
			b.tooltip_text = ("Load up to capacity" if load_in else "Empty into your pockets") if n == FactoryAccess.ALL else "Up to %d at a time" % n
			ui["loaders" if load_in else "takers"].append(b)
	_rows.append(ui)


func _line(parent: Control, gap := 17) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line


func _stack(parent: Control, min_width: float) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = min_width
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stack.add_theme_constant_override("separation", 5)
	parent.add_child(stack)
	return stack


func _spacer(parent: Control) -> void:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


func _pic(item: String, px: int) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = InventoryScreen.icon_for(item)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2.ONE * px
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pic


func _text(parent: Control, value: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, id: String, label: String, action: Callable, accent: Color, width: float) -> Button:
	var b := Button.new()
	b.name = id
	b.text = label
	b.custom_minimum_size = Vector2(width, 39)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(action)
	WorkshopStyle.button(b, accent)
	parent.add_child(b)
	return b
