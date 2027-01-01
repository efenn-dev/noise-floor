extends "res://test/base_test.gd"
## The yard and linked reloads discard whole worlds. Signal listeners must go with them.


func test_solo_and_guest_do_not_keep_themselves_alive() -> void:
	var solo := SimWorld.new()
	var yard: WeakRef = weakref(solo)
	solo = null
	check(yard.get_ref() == null, "closing solo releases the old world")
	var guest := GuestWorld.new()
	var previous: WeakRef = weakref(guest)
	guest = null
	check(previous.get_ref() == null, "leaving the host releases the old guest")


func test_replacing_a_host_link_stops_listening_to_the_old_world() -> void:
	var host := SimWorld.new()
	var link := NetSync.new(host)
	var old_link: WeakRef = weakref(link)
	var old_world: WeakRef = weakref(host)
	link = null
	check(old_link.get_ref() == null, "the old synchronizer stops receiving host changes")
	host = null
	check(old_world.get_ref() == null, "reloading releases the previous host world")
