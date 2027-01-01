extends "res://test/base_test.gd"
## The range uses the same Shooter as the street and gives the hunter a scope.


func test_bolt_and_trigger_hand_follow_the_fired_rifle_only() -> void:
	var yard = load("res://scenes/flight_range.tscn").instantiate()
	tree.root.add_child(yard)
	await tree.process_frame
	await tree.physics_frame
	yard.select_gun(1)
	yard.reset_lane()
	var s: Shooter = yard.shooter
	var sim: SimWorld = yard.sim
	var model: Node3D = s._models.hunting_rifle
	var right := model.get_node("Hand_R") as Node3D
	var left := model.get_node("Hand_L") as Node3D
	var bolt := model.find_child("Bolt", true, false) as Node3D
	check(bolt != null and bolt.has_node("Knob"), "the hunter has an articulated handle")
	if not bolt or not bolt.has_node("Knob"):
		yard.queue_free()
		return
	var closed := bolt.transform
	var stock := right.transform
	var cradle := left.transform
	s.hold_aim = true
	s._process(0.3)
	check(s.scope_weight() > 0.9 and not model.visible, "looking through the scope")
	eq(s.fire(), -1, "fire the hunting rifle")
	var start := sim.guns.cooldown
	var contact := Vector3.ZERO
	var previous := right.position
	for i in range(1, 61):
		sim.guns.tick(start / 60.0, sim.inventory)
		s._process(1.0 / 60.0)
		check(right.position.distance_to(previous) < 0.052, "smooth right hand at frame %d" % i)
		previous = right.position
		check(left.transform.is_equal_approx(cradle), "support hand stays planted at frame %d" % i)
		if i == 15:
			contact = right.to_local(bolt.get_node("Knob").global_position)
		if i >= 15 and i <= 43:
			var grip := right.to_local(bolt.get_node("Knob").global_position)
			check(grip.distance_to(contact) < 0.0001, "hand holds the moving knob at frame %d" % i)
		if i == 20:
			check(bolt.rotation.z > 0.98 and bolt.position.is_equal_approx(closed.origin), "unlock before pulling")
		if i == 29:
			check(model.visible and s.scope_weight() < 0.01, "see the working hand even with the scope held")
			check(bolt.position.z > closed.origin.z + 0.07, "draw back")
			check(right.position.distance_to(stock.origin) > 0.07, "trigger hand clears the wrist of the stock")
			eq(s.fire(), -2, "a second click while cycling cannot spend a round or restart the motion")
		if i == 37:
			check(bolt.position.distance_to(closed.origin) < 0.001 and bolt.rotation.z > 1.0, "push forward before locking")
		if i == 44:
			check(bolt.transform.is_equal_approx(closed), "handle turns down")
	check(stock.is_equal_approx(right.transform), "return to the trigger")
	check(s.scope_weight() > 0.99 and not model.visible, "held aim returns")
	eq(sim.guns.gun().loaded, 4, "exactly one round spent")
	s.hold_aim = false
	yard.reset_lane()
	s.fire()
	sim.guns.tick(0.46, sim.inventory)
	s._process(0.46)
	yard.select_gun(4)
	s._process(0.02)
	check(stock.is_equal_approx(right.transform) and bolt.transform.is_equal_approx(closed), "switch closes the hidden action")
	yard.reset_lane()
	eq(s.fire(), -1, "fire the SKS")
	sim.guns.tick(0.12, sim.inventory)
	s._process(0.12)
	check(s._bolt_uid < 0 and s._bolt.weight == 0.0, "SKS has no manual cycle")
	check((s._models.sks as Node3D).find_child("Bolt", true, false) == null, "SKS keeps its original mesh")
	yard.select_gun(1)
	yard.reset_lane()
	s.fire()
	sim.guns.tick(0.42, sim.inventory)
	s._process(0.42)
	s.start_inspect()
	s._process(0.02)
	check(s._bolt_uid < 0 and stock.is_equal_approx(right.transform) and bolt.transform.is_equal_approx(closed),
			"inspection does not leave an open action")
	yard.queue_free()
	await tree.process_frame
