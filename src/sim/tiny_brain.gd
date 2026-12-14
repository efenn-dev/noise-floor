class_name TinyBrain
extends RefCounted
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): one zombie's tiny brain. The same recipe as
## the tiny-minds toy in Emmitt's playground: every sense is wired to every inner neuron, every inner neuron to every
## action, and those wires (one number each) are the whole genome. Nothing is learned inside a life. A brain gets
## better only by being copied, with small random changes, from the zombies that did best (HordeMind, at dawn).
## A brain only decides; the zombie's state machine (ZombieBrain) and its body's navmesh still do the walking:
##   follow  which heard sound is worth walking to (the loudest first, then the next; none is fine too)
##   pace    how fast it walks (HordeMind clamps it to the data's range)
##   flank   how wide it swings round a survivor it's after, and to which side (-1..1)
##   groan   whether to groan for the others (a sound they can hear and follow)
## Senses (all 0..1 unless said): what it hears (how far over its threshold, steady like a machine or sudden, how much
## life (people's sounds) has been near it lately (-1 nobody .. 1 busy, so "nobody near" is a signal too), another
## zombie's groan, how far away), whether it sees a survivor and how close, night, walking into something, other
## zombies near it, whether it's already on its way somewhere and how much life is there (-1..1 again), how hurt it
## is, and a constant 1.

const SENSES := ["level", "steady", "life", "groan", "far", "sees", "near", "night", "blocked", "crowd", "going",
		"going_life", "hurt", "bias"]
const ACTIONS := ["follow", "pace", "flank", "groan"]
const NI := 14
const NH := 6
const NO := 4
const SIZE := NI * NH + NH * NO  # 108 wires
const S_LEVEL := 0
const S_STEADY := 1
const S_LIFE := 2
const S_GROAN := 3
const S_FAR := 4
const S_SEES := 5
const S_NEAR := 6
const S_NIGHT := 7
const S_BLOCKED := 8
const S_CROWD := 9
const S_GOING := 10
const S_GOING_LIFE := 11
const S_HURT := 12
const S_BIAS := 13
const A_FOLLOW := 0
const A_PACE := 1
const A_FLANK := 2
const A_GROAN := 3
## A brand-new wire is a bell curve this wide round 0 (tiny-minds uses 0.9).
const SPREAD := 0.9


## A brand-new random brain (its wires drawn from `rng`).
static func random(rng: RandomNumberGenerator, spread: float = SPREAD) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(SIZE)
	for i in SIZE:
		g[i] = rng.randfn(0.0, spread)
	return g


## A child: a copy where each wire, with chance `rate`, moves by a bell curve `size` wide (tiny-minds: 0.12, 0.35).
## `shrink` below 1 first pulls every wire that much toward 0 (the trainer uses it so no habit gets too strong to
## unlearn).
static func mutate(g: PackedFloat32Array, rng: RandomNumberGenerator, rate: float, size: float,
		shrink: float = 1.0) -> PackedFloat32Array:
	var c := g.duplicate()
	for i in c.size():
		c[i] *= shrink
		if rng.randf() < rate:
			c[i] += rng.randfn(0.0, size)
	return c


## Runs brain `g` on `inp` (NI senses) and writes `out` (NO actions): follow, pace and groan 0..1, flank -1..1.
## Wire i * NH + h joins sense i to inner neuron h; wire NI * NH + h * NO + k joins neuron h to action k. Written out
## by hand for speed (GDScript locals are far quicker than array slots); test_horde_brains checks it against the plain
## loops in run_slow().
static func run(g: PackedFloat32Array, inp: PackedFloat32Array, out: PackedFloat32Array) -> void:
	var h0 := 0.0
	var h1 := 0.0
	var h2 := 0.0
	var h3 := 0.0
	var h4 := 0.0
	var h5 := 0.0
	for i in NI:
		var x: float = inp[i]
		if x == 0.0:
			continue  # most senses are 0 most of the time (nothing heard, nobody seen)
		var b := i * NH
		h0 += x * g[b]
		h1 += x * g[b + 1]
		h2 += x * g[b + 2]
		h3 += x * g[b + 3]
		h4 += x * g[b + 4]
		h5 += x * g[b + 5]
	h0 = tanh(h0)
	h1 = tanh(h1)
	h2 = tanh(h2)
	h3 = tanh(h3)
	h4 = tanh(h4)
	h5 = tanh(h5)
	var o := NI * NH
	var a0 := h0 * g[o] + h1 * g[o + 4] + h2 * g[o + 8] + h3 * g[o + 12] + h4 * g[o + 16] + h5 * g[o + 20]
	var a1 := h0 * g[o + 1] + h1 * g[o + 5] + h2 * g[o + 9] + h3 * g[o + 13] + h4 * g[o + 17] + h5 * g[o + 21]
	var a2 := h0 * g[o + 2] + h1 * g[o + 6] + h2 * g[o + 10] + h3 * g[o + 14] + h4 * g[o + 18] + h5 * g[o + 22]
	var a3 := h0 * g[o + 3] + h1 * g[o + 7] + h2 * g[o + 11] + h3 * g[o + 15] + h4 * g[o + 19] + h5 * g[o + 23]
	out[A_FOLLOW] = 1.0 / (1.0 + exp(-a0))
	out[A_PACE] = 1.0 / (1.0 + exp(-a1))
	out[A_FLANK] = tanh(a2)
	out[A_GROAN] = 1.0 / (1.0 + exp(-a3))


## The same sums as run() as plain loops (the reference the test compares run() with).
static func run_slow(g: PackedFloat32Array, inp: PackedFloat32Array, out: PackedFloat32Array) -> void:
	var hid := PackedFloat32Array()
	hid.resize(NH)
	for h in NH:
		var s := 0.0
		for i in NI:
			s += inp[i] * g[i * NH + h]
		hid[h] = tanh(s)
	for k in NO:
		var s := 0.0
		for h in NH:
			s += hid[h] * g[NI * NH + h * NO + k]
		out[k] = tanh(s) if k == A_FLANK else 1.0 / (1.0 + exp(-s))


## For saves and data files: the wires rounded to 4 places.
static func to_array(g: PackedFloat32Array) -> Array:
	var a := []
	for w in g:
		a.append(snappedf(w, 0.0001))
	return a


## Back from to_array; an empty brain if `a` isn't SIZE numbers.
static func from_array(a: Variant) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	if not (a is Array) or (a as Array).size() != SIZE:
		return g
	for w: Variant in a:
		g.append(float(w))
	return g


## A fresh senses buffer (NI zeros, the constant 1 set).
static func senses() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(NI)
	s[S_BIAS] = 1.0
	return s


## A fresh actions buffer.
static func actions() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(NO)
	return a
