extends Node3D
## Greybox town (road, houses, cars, the factory) under a day/night sun, walked by a first-person Player.
## Game rules live in SimWorld (src/sim), stepped on a fixed tick; this node only draws them.
## Game flags go after `--`:
##   --screenshot[=PATH]   freeze time, save one frame as PNG, quit (tools/shot.sh wraps this)
##   --time=HOURS          start at this hour, e.g. --time=22 for night
##   --day=N               start on day N (M16: days 1-7 summer, 8-14 autumn, 15-21 winter, 22-28 spring)
##   --cam=X,Y,Z[,YAW[,PITCH]]  put the player's feet at X,Y,Z looking YAW/PITCH degrees
##   --hub[=N]             F2: a Hub built a few metres ahead (N milestones already done) with its screen open
##   --mast                F2: a radio mast built ahead (the final milestone done) with a fuelled generator beside it
##                         (F4: it needs power); after 18:00 it starts broadcasting
##   --demo-outpost        F1: an extractor on the first node of each kind (salvager, water pump, fuel pump, sawmill), power free
##   --demo-floors         upper floors: a two-storey factory ahead: ramp, belt lift, a smelter down and a press up
##   --demo-belts          every kind of belt ahead: a loop up a sloped belt and down another, a splitter, a belt lift
##   --slab=N              with --build=foundation: lay N x N squares at a time (1, 2 or 4)
##   --demo-logistics      F3: a loaded belt line on bare ground ahead, through a splitter into three crates
##   --demo-rails          a short railway ahead: a loading station with a full crate, a corner, an unloading station
##   --demo-coal           a coal plant at the coal hills with you in front of it: a drill, belts, a generator they feed, a pole
##   --demo-power[=wire]   power lines ahead: a generator, a pole, two machines on it and one without power, towers off to
##                         the north; =wire: you hold the next line from the pole
##   --demo-carts          F5: a home cart stop ahead-left and a pickup 30 m up the road with a crate of scrap
##   --zoop=N              F3: with --build, hold a drag preview: a run of N pieces ending where you aim
##   --at=PLACE            W3a: stand at a named spot on the bigger map (AT_PLACES: market, south, highway, woods, farms, west, junkyard, timber; W3b downtown, police, gas; W3c east; W3d farm, cabin; the far land coal, oil, coalroad, railyard, farfarm, forest)
##                        (0,0 = north, level; +yaw turns left, +pitch looks up)
##   --flashlight          start with the flashlight on
##   --graphics=Q          V1: low, medium or high for this run only (not saved), for screenshots
##   --blood=off|on        V32: blood sprays and stains off (or on) for this run only (not saved)
##   --hitboxes            V33: draw the zombies' bone hit zones (head red, body yellow, arms blue, legs green)
##   --weapon=BASE         V11: hold a mint melee weapon (pipe, bat, axe, machete, knife)
##   --gun=BASE            V30: hold pistol, rifle, shotgun or crossbow (pete is the unique rifle)
##   --throw=ITEM          V30: ready pipe_bomb or bottle with its predicted arc visible
##   --drop=A,B,...        V34: lay these items or gear bases (rifle, jacket, axe...) in a row in front of you
##   --place=ITEM          V34: start placing ITEM (an item or a gear base) with its see-through ghost showing
##   --truck[=quiet]       R1b: a supply truck off the road 12 m ahead, horn stuck on (quiet: already searched)
##   --piles               R1b: a scrap pile and a log pile a few metres ahead
##   --guardian=TYPE       R1b: stand before that named guardian at their post (sheriff, pharmacist, farmer, lineman)
##   --host[=PORT]         Co-op B: host this game on the house network (port 40611 unless given)
##   --join=ADDR[:PORT]    Co-op B: join the game at that address; the scene reloads into the host's world when it arrives
##   --name=NAME           Co-op B: your name over your head in the other player's game
##   --join-screen         Co-op B: open the title's Join a game screen, for screenshots
##   --peers               Co-op: both survivors stand 3 m ahead of you, facing you, for screenshots
##   --swing-at=T          V11: freeze the melee swing at fraction T (0-1), for screenshots
##   --reload-at=T         V13: freeze a held gun's reload at fraction T (0-1), for screenshots
##   --inspect-at=T        V13: freeze the held gun, melee weapon or fists inspecting at T (0-1)
##   --block               V15: hold the melee/fists guard pose, for screenshots
##   --break-windows[=R]   W2: break every window within R m (default 12) at the start, for screenshots
##   --vault-at=T          V17: face the nearest broken window and freeze its climb at fraction T (0-1)
##   --fists               V12: start bare-handed (your weapon goes to your pockets)
##   --build=PIECE         start in build mode holding PIECE (foundation or wall)
##   --demo-homeward       start on foot facing the scrap heap and Gate 04 with a Wayline 88
##   --demo-base           pre-build a small base in front of the spawn point
##   --demo-factory        pre-build a smelter -> belts -> press line in front of spawn, loaded with scrap
##   --demo-farm           pre-build rain collector -> purifier and planter -> canner north of spawn
##   --demo-defense        pre-build a walled square north of spawn: door, barricades, nail turret, spikes
##   --advance=SECONDS     run the sim this long before starting (e.g. so a screenshot shows items moving)
##   --zombies=N           how many zombies roam the street at start (default 8; 0 for none, house zombies included)
##   --zombie=X,Z[,X,Z...] add a zombie at each point, facing the player (for framing screenshots)
##   --hurt=N              start with N damage taken (--hurt=100 shows the death screen)
##   --noise-overlay       start with the noise overlay (N) on
##   --heat=N              start the Director's heat at N
##   --title / --pause / --settings   open that menu (for screenshots)
##   --slots                         open the title screen's save-slot picker (for screenshots)
##   --inventory                     open the inventory screen (Tab in game)
##   --loot[=KIND]                   start beside searched loot of KIND (fridge by default), with it open
##   --skills                        open the skills and perks screen (K in game)
##   --gear[=RARITY]                 a rolled gear piece (white, blue, yellow (default), gold, set) in your pockets,
##                                   shown in the inventory screen (M13)
##   --mod-screen[=pistol|rifle]     that gun plus every part in pockets, with its modding panel open (V23)
##   --zombie-type=TYPE              what --zombie spawns (shambler, runner, crawler, screamer, brute)
##   --zombie-body=A,B,...           the bodies --zombie's zombies wear, in order (default, heavy, slim, short, woman; V36)
##   --drive[=car_N]                 start in a car (car_0, a sedan, by default; wrecks can't be driven)
##   --no-hints                      no first-game hints (they only show in a new game without --demo-*/--cam)
##   --hints                         show the first-game hints anyway (for screenshots)
##   --objectives                    show the first-night objectives midway through (for screenshots)
##   --defend[=N]                    F4: show the "Defend your base" goals with the first N done (1+: a nail turret ahead)
##   --feed[=N]                      F6: show the "Live off your base" goals with the first N done
##   --perk-pick                     F4: the dawn perk pick (three cards), with at least three perk points
##   --inside[=N]                    start inside house N (0-11, default 0), looking at its fridge
## With no flags at all you get the title screen first (Continue / New game / Settings / Quit).

const SHOT_DELAY_FRAMES := 30
const SPAWN := Vector3(0, 0, 6)
const DEFAULT_ZOMBIES := 8
const STASH_CELL := Vector2i(1, 3)  # just east of the spawn point
const ROADSIDE_ZOMBIES := 8  # W3e: wandering the roads between the places (a new game)
const PERK_PICK_CLOSE := 12.0  # F4: a zombie this close (m) closes the perk pick (P13: the prompted skill tree)
## The area the zombie navmesh covers. W3a: the whole bigger map (WorldMap.EXTENT), in NavBaker tiles.
const NAV_BOUNDS := AABB(Vector3(-1088, -1, -1280), Vector3(2176, 13, 2368))
const GROUND_SIZE := Vector2(3200, 3320)  # past the map's edge by as far as you can see (centred at GROUND_Z)
const GROUND_Z := -100.0
const FAR_ROADSIDE := 10  # zombies wandering the far land's roads
## W3a: --at=PLACE spots: [feet position, yaw, pitch] (yaw 0 = north, +90 = west).
const AT_PLACES := {
	"market": [Vector3(4, 0, 66), -70.0, 0.0],        # Market Street, looking east toward downtown
	"south": [Vector3(3, 0, 130), 0.0, 0.0],          # the south road, looking back north at the town
	"highway": [Vector3(262, 0, 120), 0.0, 0.0],      # on the highway looking north at a jam
	"woods": [Vector3(-120, 0, -192), 60.0, 0.0],     # on the woods track, looking north-west into the trees
	"farms": [Vector3(-170, 0, 100), 0.0, 0.0],       # the farm lane by the county road
	"west": [Vector3(-60, 0, 0), 0.0, 0.0],           # West Street, looking north
	"east": [Vector3(60, 0, 10), 0.0, 0.0],           # W3c: East Street, looking north
	"farm": [Vector3(-256, 0, 84), 180.0, -4.0],      # W3d: the west farm's drive: farmhouse right, barn left
	"cabin": [Vector3(-207, 0, -310), 90.0, -4.0],    # W3d: by the hunting cabin, looking west at its door
	"junkyard": [Vector3(150, 0, -46), 15.0, -12.0],  # F1: the junkyard's scrap heaps, from the lane
	"timber": [Vector3(-114, 0, -170), 75.0, -14.0],  # F1: a timber stand in the woods, from the track
	"downtown": [Vector3(20, 0, 58), 12.0, -4.0],     # W3b: on Market Street, the grocery ahead and to the right
	"police": [Vector3(20, 0, 63), 180.0, -4.0],      # W3b: on Market Street, looking south at the police station
	"gas": [Vector3(69, 0, 62), 180.0, -8.0],         # W3b: at the gas station's pumps
	"coal": [Vector3(-548, 0, -826), 20.0, 3.0],      # the far land: the coal hills, the mine's headframe ahead
	"oil": [Vector3(768, 0, -226), -45.0, 3.0],       # the oil field, a rich seep ahead and the derrick behind it
	"coalroad": [Vector3(-300, 0, -737), 90.0, 0.0],  # on the coal road, on the way to the mine
	"railyard": [Vector3(108, 0, -124), 0.0, -4.0],   # where the old railway's two lines end
	"farfarm": [Vector3(-300, 0, 596), 180.0, -4.0],  # the far farm's drive
	"forest": [Vector3(-620, 0, -300), 90.0, 0.0],    # the pine forest, from the west road
}

var sim: SimWorld
var player: Player
var build_view: BuildView
var builder: BuildController
var factory_view: FactoryView
var wire_view: WireView
var sound_view: SoundView
var inventory_screen: InventoryScreen
var skills_screen: SkillsScreen
var interactor: Interactor
var factory_screen: FactoryScreen
var nav: NavBaker
var zombie_view: ZombieView
var melee: Melee
var shooter: Shooter  # M14: the gun in your hands
var thrower: Thrower  # V30: throwable input, arc and projectile presentation
var placer: Placer  # V34: Place from the inventory: put a thing down where you aim
var workbench_screen: WorkbenchScreen  # M14: E on a workbench
var sensor_screen: SensorScreen  # M15: E on a sensor
var project_screen: ProjectScreen  # M17a: E on the water tower
var hub_screen: HubScreen  # F2: E on the Hub
var _victory: CanvasLayer  # F2: shown once when rescue comes
var _rescue_was := ""  # F2: the rescue state last frame (the victory shows when broadcasting turns rescued)
var park: Dictionary = {}  # M17a: ParkPlan.generate(seed): warehouses, crates, zombies, wrecks, fences, the tower
var park_view: ParkView
var downtown: Dictionary = {}  # W3b: DowntownPlan.generate(seed): shops, props, zombies, wrecks, the canopy
var downtown_view: DowntownView
var suburbs: Dictionary = {}  # W3c: SuburbPlan (West and East Street) less any houses an older save had built over
var suburb_view: TownView     # W3c: their roofs
var suburb_street_view: StreetView  # W3c: their mailboxes, trash cans and trees
var rural: Dictionary = {}  # W3d: RuralPlan (the farms and the hunting cabin) less any buildings an older save had built over
var rural_town_view: TownView  # W3d: the farmhouses' and cabin's roofs
var rural_view: RuralView  # W3d: the barns' roofs and the fixtures
var rural_scatter: CountryView  # W3d: corn, field fences, yard hay
var road_view: RoadView  # W3a: the bigger map's new roads
var far: Dictionary = {}  # FarPlan.places (the far land's farm, huts, wrecks and old railway) less any buildings a save had built over
var far_view: FarView
var far_town_view: TownView  # its farmhouse's and huts' roofs
var far_rural_view: RuralView  # its barn's roof and the fixtures
var country_view: CountryView  # W3a: woods, field trees, highway wrecks, the map's edge
var country: Dictionary = {}
var node_view: NodeView  # F1: resource nodes (their models and yellow spots)
var park_pieces := 0  # M17a: warehouse pieces the park plan laid this run (0 when the save holds them)
var downtown_pieces := 0  # W3b: shop pieces the downtown plan laid this run (0 when the save holds them)
var base_log_screen: BaseLogScreen  # M15: L (or the pause menu)
var map_screen: MapScreen  # W3e: M
var help_screen: HelpScreen  # P3: F1 (or Controls on the title screen and in the pause menu)
var build_menu: BuildMenu  # S3: B; click a piece to build it, 1-9/0 puts it on the hotbar
var hotbar_view: HotbarView  # S3: the ten slots along the bottom of the HUD
var defense_view: DefenseView
var bag_view: BagView
var noise_overlay: NoiseOverlay
var session_log: SessionLog
var hints: Hints  # first-game hints; null after a load, with --demo-*/--cam/--no-hints, or in screenshots
var objectives_panel: ObjectivesPanel  # V25: saved first-night loop, under the clock
var cars: Dictionary = {}  # car id -> CarBody
var town: Dictionary = {}  # TownPlan.generate(seed): the houses, their pieces, containers and beds (W1a)
var town_view: TownView
var street: Dictionary = {}  # A1: StreetPlan.generate (lamp posts, mailboxes, fences, trash cans, trees)
var street_view: StreetView
var town_pieces := 0  # pieces the town plan laid this run (0 when a save brought its own houses)
var first_bake_ms := 0.0  # how long the first navmesh bake took
var driving: CarBody = null  # the car you're in, or null when walking

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _env: Environment
var _first_light: FirstLight
var locator: Wayline
var _main_road: MeshInstance3D
var _sky_mat: ProceduralSkyMaterial  # V1: its colours follow the sun (Atmosphere.sky_colors)
var _ground_mesh: MeshInstance3D
var season_shown := ""  # M16: the season whose look is applied (ground, trees, roofs, fog)
## Q2: under a roof the fog thins to INDOOR_FOG of outside's, eased over FOG_EASE seconds (Old Pete was
## grey at 7 m in the factory hall). _apply_time sets the outdoor densities; _apply_fog scales them.
const INDOOR_FOG := 0.2
const MATERIALS_WIDTH := 380.0  # Q2: the top-right pockets block wraps at this width
const MESSAGE_ROOM := 640.0  # the messages need this much between the two corner blocks, or they go under them
const FOG_EASE := 0.5
var indoor_fog := 0.0  # 0 = outside's fog, 1 = fully thinned
var _fog_density := 0.008
var _vol_fog_density := 0.0
var _fog_started := false
var _title_camera: Camera3D  # set while the title screen shows its dusk view
var _hud: Label
var _build_label: Label
var heard_map: HeardMap  # F5
var _materials_hud: Label
var view_feel: ViewFeel  # V3: bob, sway, shake, hit marker, red edge, impact puffs
var crosshair: Crosshair  # P2: shown with a gun in hand; the gap is the spread
var scope_overlay: ScopeOverlay  # V39: the eyepiece and reticle while looking through a scope
var _dot: ColorRect      # the centre dot, shown otherwise
var _hold_ring: BuildController.HoldRing  # P12: fills round the dot while right-click is held on a piece
const FieldHUD := preload("res://src/world/field_hud.gd")
const FieldPrompts := preload("res://src/world/field_prompts.gd")
var _prompts: FieldPrompts
var _vitals: FieldHUD
## P3: the key hint line never gets longer than this (it drops its least useful keys first).
const KEY_HINT_MAX := 110
## Two four-pixel gutters between the slots, the gauges and the action keys.
const HOTBAR_BOTTOM := FieldPrompts.HEIGHT + FieldHUD.HEIGHT + 8.0
var _interact_label: Label
var _hurt_flash: ColorRect
var _death_label: Label
var _last_health := 100.0
var _message_label: Label
var _perk_badge: PanelContainer
var _perk_badge_label: Label
var _gear_toast_label: Label
var _heat_label: Label
var _step_timer := 0.0
var menus: Menus
var _loaded := false  # this scene was rebuilt from a save
var _horde_flag := false  # horde brains (an experiment): --horde-brains, --horde-learned or --horde-mind turned it on
var _autosave := 0.0

const CAR_TYPES := ["sedan", "pickup", "van", "sedan"]  # town cars in order; car_0 (a sedan near the start) always drives
const WALK_STEP := 0.5    # seconds between walking footstep sounds
const SPRINT_STEP := 0.35
var _shot_path := ""
var _frames := 0


func _ready() -> void:
	InputSetup.register()
	Settings.load_settings()
	var args := _parse_user_args()
	if args.has("demo-homeward"):
		args["cam"] = "11,0,14,-89,-2"
		args["zombies"] = "0"
	if _from_flags(args):
		GameSession.keep_off_slots()
	if not GameSession.skip_menu:
		var migration_error := GameSession.migrate_legacy_save()
		if migration_error != "":
			push_warning(migration_error)
	if args.has("graphics"):
		Settings.graphics = Atmosphere.valid_quality(str(args["graphics"]))  # V1: this run only, not saved
	if args.has("blood"):
		Settings.blood = str(args["blood"]) != "off"  # V32: this run only, not saved
	ZombieHitboxes.show = args.has("hitboxes")  # V33
	_horde_flag = args.has("horde-brains") or args.has("horde-learned") or args.has("horde-mind")  # this run only
	ZombieBody.puppet_all = NetSession.is_joiner()  # Co-op B: a joiner's zombies follow the host's refreshes
	var save := {}
	if GameSession.pending_load != "":
		save = SaveGame.read(GameSession.pending_load)
		GameSession.pending_load = ""
		_loaded = not save.is_empty()
	var world: GDScript = GuestWorld if NetSession.is_joiner() else SimWorld  # Co-op C: a joiner's copy sends what it does
	sim = world.new(float(args.get("time", "8.0")), null, int(save.get("seed", 1)), GameSession.current_difficulty)
	sim.clock.seconds_per_day = Settings.day_minutes * 60.0
	if not _demo_run(args):
		sim.milestones.done.clear()  # F2: a real game starts with every Hub milestone ahead (a save brings its own)
		sim.learning.start_new_game()  # P10: and knowing only the first few pieces
	if args.has("day"):
		sim.clock.day = maxi(1, int(args["day"]))  # M16: --day=16 starts in winter (a save sets its own day)
	if args.has("screenshot"):
		_shot_path = args["screenshot"] if args["screenshot"] != "" else "user://shot.png"
		sim.paused = true
	if args.has("join") and not NetSession.is_joiner():
		_shot_path = ""  # Co-op B: a shot waits for the joined world (the scene reloads once it arrives)
	if not _loaded and not args.has("no-hints") and (_wants_hints(args) or args.has("objectives")):
		sim.guidance.start(sim.clock.day, int(sim.tally["deaths"]))
	session_log = SessionLog.new()
	session_log.enabled = _shot_path == "" and DisplayServer.get_name() != "headless"
	SessionLog.prepare_slot()
	if session_log.enabled and SessionLog.carried != null:
		sim.stats = SessionLog.carried  # loading a save or quitting to the title is still the same sitting
	sim.stats.muted = true  # building the town, a save or a demo base isn't the player's doing
	add_child(session_log)
	session_log.setup(sim)
	if session_log.enabled and not GameSession.build_printed:
		GameSession.build_printed = true  # once per run, not on every scene reload
		print("Noise Floor build: " + GameSession.version_line())
	_build_environment()
	_build_ground()
	# A W1a+ save brings the houses back itself, and a W1b+ save the factory hall.
	# W1c: a new game lays the furniture with the town; a pre-W1c save gets it after the save is applied.
	_build_town(not (_loaded and SaveGame.holds_town(save)), not (_loaded and SaveGame.holds_factory(save)), not _loaded)
	_build_park(not (_loaded and SaveGame.holds_park(save)))  # M17a: a pre-park save gets the park laid fresh
	_build_downtown(not (_loaded and SaveGame.holds_downtown(save)))  # W3b: likewise downtown
	_build_suburbs(_loaded and SaveGame.holds_suburbs(save), save)  # W3c: and West and East Street
	_build_rural(_loaded and SaveGame.holds_rural(save), save)  # W3d: and the farms and the hunting cabin
	_build_far(_loaded and SaveGame.holds_far(save), save)
	_build_country()  # W3a: the bigger map round the town (nothing in it is saved: the same land every game)
	_build_player(args)
	_build_building(args)
	_dress_world()
	sim.homeward.site(sim.build, save)
	if sim.homeward.installed:
		var gate := HomewardGate.new()
		gate.setup(sim.homeward)
		add_child(gate)
	_build_zombies(args)
	_build_hud()
	locator = Wayline.new()
	_hud.get_parent().add_child(locator)
	locator.setup(sim, args.has("demo-homeward"))
	inventory_screen = InventoryScreen.new()
	add_child(inventory_screen)
	inventory_screen.setup(sim)
	inventory_screen.message.connect(func(text: String) -> void: sim.add_message(text, 2.5))
	inventory_screen.place_requested.connect(func(item: String, uid: int) -> void:
		builder.set_active(false)
		thrower.cancel()
		placer.start(item, uid)
		if placer.active():
			sim.add_message(placer.last_message, 4.0))
	sim.container_searched.connect(_open_loot_container)
	build_menu = BuildMenu.new()
	add_child(build_menu)
	build_menu.setup(sim, builder)
	build_menu.message.connect(func(text: String) -> void: sim.add_message(text, 2.5))
	skills_screen = SkillsScreen.new()
	add_child(skills_screen)
	skills_screen.setup(sim)
	skills_screen.message.connect(func(text: String) -> void: sim.add_message(text, 2.5))
	workbench_screen = WorkbenchScreen.new()
	add_child(workbench_screen)
	workbench_screen.setup(sim)
	workbench_screen.message.connect(func(text: String) -> void: sim.add_message(text, 2.5))
	sensor_screen = SensorScreen.new()
	add_child(sensor_screen)
	sensor_screen.setup(sim)
	sensor_screen.message.connect(func(text: String) -> void: sim.add_message(text, 2.5))
	project_screen = ProjectScreen.new()
	add_child(project_screen)
	project_screen.setup(sim)
	project_screen.message.connect(func(text: String) -> void: sim.add_message(text, 4.0))
	hub_screen = HubScreen.new()
	add_child(hub_screen)
	hub_screen.setup(sim)
	hub_screen.message.connect(func(text: String) -> void: sim.add_message(text, 5.0))
	base_log_screen = BaseLogScreen.new()
	add_child(base_log_screen)
	base_log_screen.setup(sim)
	map_screen = MapScreen.new()
	add_child(map_screen)
	map_screen.setup(sim)
	help_screen = HelpScreen.new()
	add_child(help_screen)
	help_screen.setup()
	if _wants_hints(args):
		hints = Hints.new()
		hints.setup(sim, inventory_screen, noise_overlay)
		hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hints.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
		hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
		hints.position.y -= HOTBAR_BOTTOM + 84  # S3: above the hotbar
		_hud.get_parent().add_child(hints)  # the HUD layer, so the title screen hides it too
	if _loaded:
		_apply_save(save)
	var stash := build_view.body_for(sim.build.key_for("storage", STASH_CELL))
	if stash != null:
		HomewardGate.starter_kit(stash)
	if args.has("objectives") and not args.has("no-hints"):
		sim.guidance.debug_midway()
		objectives_panel.force_visible = true
	if args.has("feed"):  # F6: the "Live off your base" goals, the first N done (for screenshots)
		var met := int(str(args["feed"])) if str(args["feed"]) != "" else 0
		sim.guidance.active = true
		sim.guidance.completed = true
		sim.guidance.feed_active = true
		for i in Guidance.FEED_STEPS:
			sim.guidance.feed_met[i] = i < met
		sim.guidance.feed_told = met
		objectives_panel.force_visible = true
	if args.has("dig"):  # R1a: the "Dig in" goals, the first N done (for screenshots)
		var dug := int(str(args["dig"])) if str(args["dig"]) != "" else 0
		sim.guidance.active = true
		sim.guidance.completed = true
		sim.guidance.dig_active = true
		sim.learning.knows_all = true  # the Hub, for the picture (a real game learns it from a workbench)
		if dug >= 1:
			var ahead := player.global_position - player.global_basis.z * 5.0
			var cell := BuildGrid.world_to_cell(ahead)
			var stock := Inventory.new()
			stock.give_all({"plank": 50, "nails": 80, "metal_plate": 50, "scrap_metal": 40})
			sim.build.place("foundation", cell, BuildGrid.Side.NORTH, stock)
			sim.build.place("hub", cell, BuildGrid.Side.SOUTH, stock)
		if dug >= 2:
			sim.milestones.done.append("salvage_rig")
		objectives_panel.force_visible = true
	if args.has("defend"):  # F4: the "Defend your base" goals, the first N done (for screenshots)
		var done := int(str(args["defend"])) if str(args["defend"]) != "" else 0
		sim.guidance.active = true
		sim.guidance.completed = true
		sim.guidance.defend_active = true
		sim.guidance.defend_ammo_made = done >= 2
		sim.guidance.defend_fed = done >= 3
		if done >= 1:
			var ahead := player.global_position - player.global_basis.z * 4.0
			var cell := BuildGrid.world_to_cell(ahead)
			var stock := Inventory.new()
			stock.give_all({"plank": 50, "nails": 80, "metal_plate": 50})
			sim.build.place("foundation", cell, BuildGrid.Side.NORTH, stock)
			sim.build.place("nail_turret", cell, BuildGrid.Side.SOUTH, stock)
		objectives_panel.force_visible = true
	objectives_panel.suppressed = args.has("no-hints") or GameSession.skip_hints
	objectives_panel.refresh()
	_build_menus(args)
	_apply_settings()
	if args.has("horde-learned") and not NetSession.is_joiner():  # horde brains: N practice nights first (demo, shots)
		var learned := HordeArena.learn_nights(sim.horde_mind, maxi(1, int(str(args["horde-learned"]))), sim.seed_value)
		print("Horde brains: %d practice nights in the arena: %s" % [learned.size(), " ".join(sim.horde_mind.lines)])
	if args.has("heat"):
		sim.director.heat = args["heat"].to_float()
	if args.has("hurt"):
		sim.player.damage(args["hurt"].to_float())
	for i in roundi(float(args.get("advance", "0")) * SimWorld.TICK_RATE):
		sim.step()
	_apply_time()
	var drive_id: String = args.get("drive", "")
	if drive_id == "":
		drive_id = "car_0"
	if args.has("drive") and sim.enter_car(drive_id) == "":
		_enter_car(drive_id)  # --drive[=car_N]: start in a car (screenshots)
		if args.has("flashlight"):
			driving.toggle_lights()  # --drive --flashlight: headlights on
	if args.has("inventory"):
		sim.player_pos = player.global_position
		inventory_screen.open()
		if args["inventory"] != "":
			inventory_screen.select(args["inventory"], InventoryScreen.POCKETS)  # --inventory=chips, for screenshots
	if args.has("loot"):
		_setup_loot_flag(str(args["loot"]))
	if args.has("build-menu"):
		_open_build_menu()  # S3: --build-menu, for screenshots (B in game)
		if str(args["build-menu"]) != "":
			build_menu.highlight(str(args["build-menu"]))  # P10: --build-menu=smelter points at that piece
			build_menu.show_group(BuildMenu.group_of(str(args["build-menu"])))
	if args.has("hold-remove"):  # P12: --hold-remove[=T]: in build mode looking at the start crate, right-click held T of the way
		builder.set_active(true)
		builder.select_id("wall")
		var crate := sim.build.piece_center(sim.build.key_for("storage", STASH_CELL))
		player.global_position = Vector3(crate.x - 2.2, player.global_position.y, crate.z)
		player.set_look(-90.0, -12.0)
		builder.hold_for_shot(clampf(float(args["hold-remove"]) if str(args["hold-remove"]).is_valid_float() else 0.6, 0.0, 0.99))
	if args.has("tree"):
		_stand_by_tree(str(args["tree"]))  # P11: --tree[=T], for screenshots
	if args.has("wreck"):
		_stand_by_wreck()  # P11: --wreck, for screenshots
	if args.has("truck"):  # R1b: --truck[=quiet], a supply truck off the road ahead, horn stuck on
		_crash_truck_ahead(str(args["truck"]) == "quiet")
	if args.has("piles"):  # R1b: --piles, two forage piles ahead
		_piles_around()
	if args.has("guardian"):  # R1b: --guardian=sheriff|pharmacist|farmer|lineman, before that one at their post
		_stand_before_guardian(str(args["guardian"]))
	if args.has("gear"):
		_give_rolled_gear(args["gear"])  # --gear=yellow: a rolled piece in your pockets, selected
	if args.has("skills"):
		skills_screen.open()  # --skills, for screenshots
	if args.has("perk-pick"):  # F4: --perk-pick, the dawn perk pick with three points, for screenshots
		sim.skills.perk_points = maxi(sim.skills.perk_points, 3)
		skills_screen.open_prompt()  # P13: the quiet-moment pick is the skill tree
	if args.has("weapon"):  # V11: --weapon=axe holds a mint melee weapon of that base (pipe, bat, axe, machete, knife)
		var base := str(args["weapon"])
		if sim.data.gear["bases"].has(base) and sim.data.gear["bases"][base]["slot"] == "weapon":
			var piece := sim.gear.make(base, "civilian", "white")
			sim.gear.pieces.append(piece)
			sim.gear.equip(piece["uid"])
	if args.has("break-windows"):  # W2: --break-windows[=R] breaks every window within R m (12) of you, for screenshots
		var r := float(args["break-windows"]) if str(args["break-windows"]).is_valid_float() else 12.0
		for key: String in sim.build.pieces.keys():
			if sim.piece_material(key) == "glass" and sim.build.piece_center(key).distance_to(player.global_position) <= r:
				sim.player_hit_piece(key, 50.0, "bullet")  # as a shot would: no weapon wear
	if args.has("vault-at"):
		_setup_vault_shot(clampf(float(args["vault-at"]), 0.0, 1.0))
	if args.has("fists"):
		sim.gear.unequip("weapon")  # V12: --fists starts bare-handed (the weapon goes to your pockets)
	if args.has("swing-at"):
		melee.hold_at = clampf(float(args["swing-at"]), 0.0, 1.0)  # V11: freeze the swing there, for screenshots
	if args.has("mod-screen"):
		_give_mod_screen(str(args["mod-screen"]))
	elif args.has("gun") or args.has("workbench") or args.has("shoot") or args.has("aim"):
		_give_gun(args.get("gun", ""), args.has("workbench"))  # M14: --gun[=pistol|rifle|pete], --workbench
	if args.has("hub") or args.has("mast"):  # F2: for screenshots
		var ahead := player.global_position - player.global_basis.z * 5.0
		var cell := Vector2i(floori(ahead.x / BuildGrid.GRID), floori(ahead.z / BuildGrid.GRID))
		var stock := Inventory.new()
		stock.give_all({"plank": 200, "scrap_metal": 200, "nails": 200, "metal_plate": 200})
		if args.has("hub"):
			for id: String in sim.milestones.all().slice(0, int(str(args["hub"])) if str(args["hub"]) != "" else 0):
				sim.milestones.done.append(id)
			sim.build.place("hub", cell, BuildGrid.Side.NORTH, stock)
			sim.inventory.give_all({"plank": 12, "scrap_metal": 8, "nails": 4})
			hub_screen.open()
		else:
			sim.milestones.grant_all_but_final()
			sim.milestones.done.append(sim.milestones.final_id())
			sim.build.place("radio_mast", cell, BuildGrid.Side.NORTH, stock)
			var gen_cell := cell + Vector2i(1, 0)  # F4: the mast needs power to broadcast; a fuelled generator next door
			stock.give_all({"gas_can": 4})
			sim.build.place("foundation", gen_cell, BuildGrid.Side.NORTH, stock)
			sim.build.place("generator", gen_cell, BuildGrid.Side.NORTH, stock)
			sim.power.load_fuel(sim.build.key_for("generator", gen_cell), stock)
			sim.power.wire_nearby()
			sim.start_broadcast(sim.mast_key())
	if args.has("demo-outpost"):  # F1: one of each extractor on its node, running
		sim.power.free = true
		var stock := Inventory.new()
		stock.give_all({"metal_plate": 200, "nails": 200, "scrap_metal": 200})
		var done := {}
		for n: Dictionary in sim.resource_nodes:
			if not done.has(n["kind"]):
				done[n["kind"]] = true
				sim.build.place(n["extractor"], n["cell"], BuildGrid.Side.NORTH, stock)
	if args.has("drop"):  # V34: a row of things lying 1.6-3 m ahead, for screenshots
		var looks := str(args["drop"]).split(",", false)
		var ahead := -player.global_basis.z
		var side := player.global_basis.x
		for i in looks.size():
			var at := player.global_position + ahead * 1.8 + side * (float(i) - (looks.size() - 1) / 2.0) * 0.55
			_lay_for_shot(looks[i], at, player.global_rotation.y + PI + 0.4 * i)
	if args.has("place"):
		var look := str(args["place"])
		if sim.data.items.has(look):
			sim.inventory.add(look, 3)
			placer.start(look)
		else:
			if sim.data.gear["bases"].has(look):
				var piece := sim.gear.make(look, "civilian", "white")
				sim.gear.pieces.append(piece)
				placer.start("", int(piece["uid"]))
	if args.has("throw"):
		var throwable := str(args["throw"])
		if throwable not in ["pipe_bomb", "bottle"]:
			throwable = "pipe_bomb"
		sim.inventory.add(throwable, 1)
		thrower.ready(throwable)
		thrower.hold_preview = true
	if args.has("window"):
		var wh: PackedStringArray = str(args["window"]).split("x")  # P2: --window=1280x720, a smaller window
		if wh.size() == 2:
			get_window().size = Vector2i(int(wh[0]), int(wh[1]))
	if args.has("aim"):
		if str(args["aim"]) != "irons":  # V15: --aim=irons holds iron-sight ADS without fitting the scope
			var scope := sim.gear.make("scope", "civilian", "white")  # P2: --aim fits a scope and holds the
			sim.gear.pieces.append(scope)                              # zoom, for screenshots
			sim.attach_part(scope["uid"])
		sim.guns.raising = 0.0  # already up, so the screenshot is aimed
		shooter.hold_aim = true
	if args.has("block"):
		melee.hold_block = true  # V15: default pipe, or combine with --weapon / --fists
	if args.has("shoot"):
		shooter.fire.call_deferred()  # --shoot: fire once (screenshots of the HUD line after a shot)
	if args.has("reload-at"):
		shooter.hold_reload_at = clampf(float(args["reload-at"]), 0.0, 1.0)
	if args.has("inspect-at"):
		var at := clampf(float(args["inspect-at"]), 0.0, 1.0)
		if sim.guns.in_hand():
			shooter.hold_inspect_at = at
			shooter.start_inspect()
		else:
			melee.hold_inspect_at = at
			melee.start_inspect()
	if args.has("sensor-screen"):
		_open_sensor(_demo_sensor_key())  # M15: --sensor-screen (with --demo-defense), for screenshots
	if args.has("base-log"):
		_fill_demo_log()
		base_log_screen.open()  # M15: --base-log, for screenshots
	if args.has("horde-mind"):
		base_log_screen.open()  # horde brains: --horde-mind shows what the horde learned (with --horde-learned=N)
	if args.has("map"):
		if str(args["map"]).is_valid_float():
			map_screen.zoom = float(args["map"])  # --map=1: the whole of it
		map_screen.open()  # W3e: --map, for screenshots
	if args.has("tower"):
		_setup_tower(args["tower"])  # M17a: --tower[=N], N phases done and the next one's materials in your pockets
	if args.has("project-screen"):
		_open_project("water_tower")  # M17a: --project-screen, for screenshots
	if args.has("help"):
		help_screen.open()  # P3: --help, the controls screen (F1 in game), for screenshots
	if _shot_path == "" and not menus.is_open() and not inventory_screen.is_open() and not skills_screen.is_open() \
			and not workbench_screen.is_open() and not _m15_screen_open() and not build_menu.is_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_net_setup.call_deferred(args)  # Co-op B: after _ready, when the tree's root can take the link node
	sim.stats.muted = false


## --gear=RARITY (white, blue, yellow, gold, set): puts a rolled piece of that rarity in your pockets and
## opens the inventory screen with it selected, for screenshots and trying gear out.
func _give_rolled_gear(rarity: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var piece := {}
	if rarity == "gold":
		piece = sim.gear.roll_unique(rng, "petes_fire_axe")
	else:
		for i in 2000:
			piece = sim.gear.roll_piece(rng, "factory_crate")
			if piece["rarity"] == (rarity if rarity != "" else "yellow"):
				break
	sim.gear.pieces.append(piece)
	sim.player_pos = player.global_position
	if not inventory_screen.is_open():
		inventory_screen.open()
	inventory_screen.select_gear(piece["uid"])


## --gun[=pistol|rifle|shotgun|crossbow|pete]: a loaded gun in its slot, raised and in your hands.
## It also supplies that gun's ammo. --workbench gives every part and the crafting ingredients
## the bench uses, fits a crude suppressor and opens the workbench screen (for screenshots and trying it).
func _give_gun(which: String, bench: bool) -> void:
	var piece := {}
	if which == "pete":
		piece = sim.gear.roll_unique(RandomNumberGenerator.new(), "petes_deer_rifle")
	else:
		var gun_base: String = {"rifle": "hunting_rifle", "shotgun": "shotgun", "crossbow": "crossbow"}.get(which, "pistol")
		piece = sim.gear.make(gun_base, "civilian", "white")
	sim.gear.pieces.append(piece)
	sim.gear.equip(int(piece["uid"]))  # V14: a pistol lands in the sidearm slot, a rifle in primary
	piece["loaded"] = int(sim.gear.gun_stats(piece)["magazine"])
	var ammo := str(sim.data.guns["guns"][piece["base"]].get("ammo", "ammo_standard"))
	sim.inventory.add(ammo, 24 if ammo == "shells" else (12 if ammo == "bolt" else 30))
	if not sim.guns.in_hand():
		sim.swap_hands()
	sim.guns.raising = 0.0
	if bench:
		for base: String in ["oil_filter_suppressor", "scope", "extended_mag", "padded_stock", "choke"]:
			sim.gear.pieces.append(sim.gear.make(base, "civilian", "blue" if base == "scope" else "white",
					{"accuracy": 0.1} if base == "scope" else {}))
		var first_part := sim.gear.pieces.size() - 5
		if sim.gear.can_attach(piece, int(sim.gear.pieces[first_part]["uid"])) == "":
			sim.attach_part(int(sim.gear.pieces[first_part]["uid"]))
		sim.inventory.give_all({"ammo_casing": 20, "scrap_metal": 8, "gunpowder": 3, "nails": 16, "plank": 5})
		sim.player_pos = player.global_position
		_open_workbench("")


## --mod-screen[=pistol|rifle]: a bare gun and all five parts in pockets, selected in Tab so the
## data-driven slot panel and stat deltas are ready for screenshots.
func _give_mod_screen(which: String) -> void:
	var gun_base := "hunting_rifle" if which == "rifle" else "pistol"
	var gun := sim.gear.make(gun_base, "civilian", "white")
	sim.gear.pieces.append(gun)
	for part_base: String in sim.data.guns["parts"]:
		sim.gear.pieces.append(sim.gear.make(part_base, "civilian", "white"))
	sim.player_pos = player.global_position
	if not inventory_screen.is_open():
		inventory_screen.open()
	inventory_screen.select_gear(int(gun["uid"]), InventoryScreen.POCKETS)


func _open_workbench(key: String) -> void:
	if inventory_screen.is_open():
		inventory_screen.close()
	if skills_screen.is_open():
		skills_screen.close()
	workbench_screen.open(key)


## M15: E on a sensor.
func _open_sensor(key: String) -> void:
	if key == "":
		return
	if inventory_screen.is_open():
		inventory_screen.close()
	if skills_screen.is_open():
		skills_screen.close()
	sensor_screen.open(key)


func _m15_screen_open() -> bool:
	if factory_screen.is_open():
		return true
	return sensor_screen.is_open() or base_log_screen.is_open() or help_screen.is_open() or map_screen.is_open() \
			or project_screen.is_open() or (hub_screen != null and hub_screen.is_open())  # P3: help; M17a: project; F2: Hub


## M17a: E on the water tower.
func _open_project(id: String) -> void:
	if inventory_screen.is_open():
		inventory_screen.close()
	if skills_screen.is_open():
		skills_screen.close()
	sim.player_pos = player.global_position
	project_screen.open(id)


func _open_loot_container(id: String) -> void:
	if not sim.container_exists(id) or sim.active != sim.local:  # co-op C: a joiner's search opens it on their screen
		return
	if skills_screen.is_open():
		skills_screen.close()
	if build_menu.is_open():
		build_menu.close()
	if workbench_screen.is_open():
		workbench_screen.close()
	if sensor_screen.is_open():
		sensor_screen.close()
	if project_screen.is_open():
		project_screen.close()
	if base_log_screen.is_open():
		base_log_screen.close()
	if help_screen.is_open():
		help_screen.close()
	inventory_screen.open_container(id)


func _open_storage(key: String) -> void:
	_open_loot_container(key)


## --loot[=KIND]: a deterministic searched container, open and within reach for layout screenshots.
func _setup_loot_flag(requested: String) -> void:
	var kind := requested if requested != "" else "fridge"
	kind = str({"cabinet": "kitchen", "crate": "factory_crate", "trunk": "car_trunk",
			"corpse": "zombie"}.get(kind, kind))
	var id := ""
	for candidate: String in sim.loot.containers:
		if sim.loot.containers[candidate]["table"] == kind:
			id = candidate
			break
	if id == "" and kind == "zombie":
		var z := sim.horde.spawn("shambler", player.global_position + Vector3(0, 0, -2.0))
		z.take_hit(1000.0, Vector3.ZERO, 0.0)
		sim.step()
		id = SimWorld.CORPSE + str(z.id)
	if id == "":
		sim.add_message("No loot container of kind " + kind, 5.0)
		return
	var at: Vector3 = sim.loot.containers[id]["pos"]
	player.position = Vector3(at.x, 0.0, at.z + 1.5)
	var look := at - player.position
	player.set_look(rad_to_deg(atan2(-look.x, -look.z)), -12.0)
	sim.player_pos = player.position
	if sim.loot.containers[id]["searched"]:
		_open_loot_container(id)
	else:
		sim.reveal_container(id)


## M17a --tower[=N]: N (0-3) of the water tower's phases already done, and what the next one needs in your
## pockets (phase 3's: a generator, a foundation for it, a power pole and gas). Stands you by the tower.
func _setup_tower(arg: String) -> void:
	var n := clampi(int(arg) if arg != "" else 0, 0, sim.projects.phases("water_tower").size())
	var st: Dictionary = sim.projects.state["water_tower"]
	st["phase"] = n
	if n >= sim.projects.phases("water_tower").size() and not sim.projects.is_done("water_tower"):
		sim.projects.done.append("water_tower")
	if n < sim.projects.phases("water_tower").size():
		var ph := sim.projects.current("water_tower")
		sim.inventory.give_all(ph.get("needs", {}))
		if float(ph.get("watts", 0.0)) > 0.0:
			sim.inventory.give_all({"metal_plate": 12, "nails": 12, "plank": 8, "gas_can": 3})
	else:
		sim.inventory.give_all(sim.data.buildables["water_tap"]["cost"])


## The demo base's first sensor (--sensor-screen), or any sensor.
func _demo_sensor_key() -> String:
	var keys := sim.automation.sensors.keys()
	keys.sort()
	return keys[0] if not keys.is_empty() else ""


## --base-log on a fresh game: a few made-up nights so the screen has something to show (screenshots only).
func _fill_demo_log() -> void:
	if not sim.base_log.entries.is_empty():
		return
	var lines := [["day 3 21:12", "Motion sensor (north): 3 zombies, floodlights on"], ["day 3 21:12", "Nail turret (north) killed a shambler"],
			["day 3 21:14", "North barricade under attack: 4 zombies"], ["day 3 21:15", "Noisemaker (east) going off"],
			["day 3 21:19", "Nail turret (north) out of nails"], ["day 3 21:30", "North barricade destroyed"],
			["day 3 22:02", "A horde coming from the north: 8 zombies"], ["day 4 02:40", "Repair station fixed the west wall (200/200 hp)"]]
	for l: Array in lines:
		sim.base_log.now = l[0]
		sim.base_log.add(l[1], Vector3(0, 0, -100), false)
	sim.base_log.now = sim.when_text()


## F4: opens the dawn perk pick when SimWorld says it's time (not in screenshots or tests, not over another screen),
## and closes it if a zombie comes close while it's open.
func _tick_perk_pick() -> void:
	if skills_screen.is_open():
		if skills_screen.prompted and (sim.player.dead or sim.zombie_within(PERK_PICK_CLOSE)):
			skills_screen.close_for("zombie")  # P12: it comes back once things are quiet again
		return
	if _shot_path != "" or GameSession.skip_hints or menus.is_open() or inventory_screen.is_open() 			or skills_screen.is_open() or workbench_screen.is_open() or _m15_screen_open() or build_menu.is_open():
		return
	if sim.perk_offer_ready():
		sim.note_perk_offered()  # P12: counted; Later or a zombie sets the snooze
		skills_screen.open_prompt()  # P13: the tree, with the affordable perks glowing


## First-game hints: a new game only (no save loaded, no --demo-*/--cam/--no-hints, not a screenshot).
func _wants_hints(args: Dictionary) -> bool:
	if args.has("hints"):
		return true
	if _loaded or _shot_path != "" or args.has("no-hints") or args.has("cam") or args.has("inside") or args.has("park") or args.has("loot") \
			or args.has("tower") or GameSession.skip_hints:
		return false
	for key: String in args:
		if key.begins_with("demo"):
			return false
	return true


func _process(delta: float) -> void:
	if _shot_path == "" and not get_tree().paused and not sim.player.dead:
		_autosave += delta / maxf(Engine.time_scale, 1.0)
		if _autosave >= GameSession.AUTOSAVE_SECONDS:
			_autosave = 0.0
			if save_game() == "":
				sim.add_message("Autosaved", 2.0)
	_sync_player()
	if _shot_path == "":
		_footsteps(delta)
	_update_hud(delta)
	if sim.rescue_state == "rescued" and _rescue_was == "broadcasting" and _victory == null:
		_show_victory()  # F2
	_rescue_was = sim.rescue_state
	_tick_perk_pick()  # F4
	_update_indoor_fog(delta)
	if sound_view != null:
		sound_view.indoor = indoor_fog  # V4: indoor echo and muffled wind follow the same eased value
	if _shot_path == "":
		if not sim.paused:
			var played := delta / maxf(Engine.time_scale, 1.0)  # sleeping speeds time up
			sim.stats.add_real_time(played)
			GameSession.slot_real_seconds += played
		if sim.update(delta) > 0:
			_apply_time()
		if NetSession.is_joiner():
			_joiner_tick()
		_follow_cars(delta)
		_tell_zombies()
		return
	_frames += 1
	if _frames == SHOT_DELAY_FRAMES:
		_save_screenshot()


func _dress_world() -> void:
	_first_light = FirstLight.new()
	_first_light.name = "FirstLight"
	add_child(_first_light)
	_first_light.setup(_env, _main_road, build_view, town, suburbs, rural, street_view)


func _apply_time() -> void:
	if _title_camera != null:
		return  # the title screen keeps its own dusk look
	var clock := sim.clock
	var arc := clock.sun_arc_deg()
	var light := clock.daylight()
	var elev := clock.sun_elevation_deg()
	var sky_l := Atmosphere.sky_light(elev)  # V1: keeps a glow through twilight, unlike daylight()
	_sun.rotation_degrees = Vector3(-arc, -30.0, 0.0)
	_sun.light_energy = 1.2 * Atmosphere.sun_strength(elev)  # V1: a low sun is still bright, just orange
	_sun.light_color = Atmosphere.sun_color(elev)
	_moon.rotation_degrees = Vector3(-(arc - 180.0), 150.0, 0.0)
	_moon.light_energy = 0.12 if clock.is_night() else 0.0
	var sky: Array = Atmosphere.sky_colors(elev)
	_sky_mat.sky_top_color = sky[0]
	_sky_mat.sky_horizon_color = sky[1]
	_sky_mat.ground_horizon_color = sky[1]
	_env.background_energy_multiplier = lerpf(0.04, 1.0, sky_l)
	_env.ambient_light_energy = lerpf(0.08, 1.0, sky_l)
	_env.fog_light_energy = lerpf(0.03, 1.0, sky_l)
	# Thicker, darker fog at night; the volumetric part (Forward+ only) is what shows the flashlight beam.
	_fog_density = lerpf(0.02, 0.006, sky_l)
	if clock.season() != season_shown:
		apply_season(clock.season())
	var fog_day := Atmosphere.fog_tint(elev, SeasonLook.fog_day(season_shown))  # M16: colder in winter; V1: warm at dusk
	_env.fog_light_color = Color(0.05, 0.06, 0.09).lerp(fog_day, sky_l)
	_vol_fog_density = lerpf(0.022, 0.002, sky_l)
	if _first_light != null:
		_first_light.light(_env, _sun, _moon, arc, elev)
	_apply_fog()
	_hud.text = "DAY %02d    /    %s    %s" % [clock.day, clock.season_name().to_upper(), clock.clock_text()]


## M16: the season's look: ground, tree leaves, roofs (the fog colour follows in _apply_time).
func apply_season(season: String) -> void:
	season_shown = season
	if _first_light != null:
		_first_light.season(season)
	if _ground_mesh != null:
		_ground_mesh.material_override = SeasonLook.ground_material(season)
	if street_view != null:
		street_view.apply_season(season)
	if suburb_view != null:
		suburb_view.apply_season(season)
	if suburb_street_view != null:
		suburb_street_view.apply_season(season)
	if rural_town_view != null:
		rural_town_view.apply_season(season)
		rural_view.apply_season(season)
	if town_view != null:
		town_view.apply_season(season)
	if park_view != null:
		park_view.apply_season(season)
	if downtown_view != null:
		downtown_view.apply_season(season)
	if country_view != null:
		country_view.apply_season(season)
	if far_view != null:
		far_view.apply_season(season)
		far_town_view.apply_season(season)
		far_rural_view.apply_season(season)


## Q2: 1 while the camera is under a roof (TownView knows the house cells and the factory hall), else 0.
func indoor_fog_target() -> float:
	var cam := get_viewport().get_camera_3d()
	if town_view == null or cam == null or _title_camera != null:
		return 0.0
	if park_view != null and park_view.is_under_roof(cam.global_position):
		return 1.0  # M17a: inside a warehouse
	if downtown_view != null and downtown_view.is_under_roof(cam.global_position):
		return 1.0  # W3b: inside a shop
	if suburb_view != null and suburb_view.is_under_roof(cam.global_position):
		return 1.0  # W3c: in a West or East Street house
	if rural_view != null and (rural_view.is_under_roof(cam.global_position) or rural_town_view.is_under_roof(cam.global_position)):
		return 1.0  # W3d: in a barn, a farmhouse or the cabin
	if far_view != null and (far_rural_view.is_under_roof(cam.global_position) or far_town_view.is_under_roof(cam.global_position)):
		return 1.0
	return 1.0 if town_view.is_under_roof(cam.global_position) else 0.0


## Q2: eases indoor_fog toward its target over FOG_EASE s (snaps on the first frame, so a screenshot
## taken inside shows it) and re-applies the densities. Light, colour and night darkness are untouched.
func _update_indoor_fog(delta: float) -> void:
	if _title_camera != null:
		return
	var want := indoor_fog_target()
	var was := indoor_fog
	indoor_fog = want if not _fog_started else move_toward(indoor_fog, want, delta / FOG_EASE)
	_fog_started = true
	if indoor_fog != was:
		_apply_fog()


## Q2: the fog densities for this hour, thinned by how far indoors the camera is.
func fog_targets() -> Vector2:
	var k := lerpf(1.0, INDOOR_FOG, indoor_fog)
	return Vector2(_fog_density * k, _vol_fog_density * k)


func _apply_fog() -> void:
	if _title_camera != null:
		return
	var d := fog_targets()
	_env.fog_density = d.x
	_env.volumetric_fog_density = d.y


func _build_environment() -> void:
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	Atmosphere.setup_environment(_env)  # V1: tone mapping, colour grade, effect strengths
	_env.fog_enabled = true
	_env.fog_density = 0.008
	_env.fog_sky_affect = 0.3  # V1: the sky shows through the day haze
	_env.volumetric_fog_enabled = true  # Forward+ only; the Compatibility renderer (cloud screenshots) ignores it
	_env.volumetric_fog_albedo = Color(0.8, 0.82, 0.85)
	_env.volumetric_fog_length = 48.0
	_env.glow_enabled = true  # machine lamps bloom a little at night
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	add_child(_sun)
	_moon = DirectionalLight3D.new()
	_moon.light_color = Color(0.55, 0.65, 1.0)
	add_child(_moon)
	_sun.directional_shadow_max_distance = 90.0
	Atmosphere.apply_quality(_env, _sun, Settings.graphics)  # V1: SSAO, SSIL, SDFGI, volumetric fog per preset


## Tells the sim where the player is; freezes the player while dead.
func _sync_player() -> void:
	var p := sim.player
	if inventory_screen.is_open() and (p.dead or p.asleep):
		inventory_screen.close()
	if skills_screen.is_open() and (p.dead or p.asleep):
		skills_screen.close()
	if workbench_screen.is_open() and (p.dead or p.asleep):
		workbench_screen.close()
	if sensor_screen.is_open() and (p.dead or p.asleep):
		sensor_screen.close()
	if project_screen.is_open() and (p.dead or p.asleep):
		project_screen.close()
	if build_menu.is_open() and (p.dead or p.asleep):
		build_menu.close()
	var vault_active := not sim.player_vault.is_empty()
	if vault_active:
		var key: String = sim.player_vault["key"]
		if not player.vaulting:
			player.begin_vault(build_view.body_for(key))
		player.show_vault(sim.player_vault["from"] as Vector3, sim.player_vault["to"] as Vector3, sim.vault_fraction())
		view_feel.vault_fraction = sim.vault_fraction()
	elif player.vaulting:
		var landing: Vector3 = sim.vault_landing if sim.vault_landing.is_finite() else player.global_position
		player.end_vault(landing)
		sim.vault_landing = Vector3.INF
		view_feel.vault_fraction = -1.0
	else:
		view_feel.vault_fraction = -1.0
	# no walking while sorting your pockets, spending perk points, at the workbench or in the build menu
	player.frozen = p.dead or p.asleep or inventory_screen.is_open() or skills_screen.is_open() or workbench_screen.is_open() \
			or _m15_screen_open() or build_menu.is_open() or vault_active
	var sprint_requested := player.wish_sprint
	if player.use_device_input:
		sprint_requested = Input.is_action_pressed("sprint")
	shooter.sprinting = sprint_requested or driving != null or vault_active  # V15: requesting sprint drops ADS immediately
	var aimed := driving == null and not vault_active and shooter.aiming()
	sim.guns.aiming = aimed
	p.aiming = aimed
	p.set_blocking(driving == null and not vault_active and melee.blocking())
	# V28: the sim supplies a brute's shove; the CharacterBody resolves it against world collision.
	if p.knockback != Vector3.ZERO:
		player.apply_knockback(p.knockback)
		p.knockback = Vector3.ZERO
	player.speed_multiplier = p.speed_multiplier()
	player.can_sprint = p.can_sprint()
	p.sprinting = Vector2(player.velocity.x, player.velocity.z).length() > Player.WALK_SPEED + 0.5
	if _shot_path == "" and not NetSession.is_joiner():  # Co-op B: the host's sleep speeds the host's clock, not a joiner's walking
		Engine.time_scale = float(sim.data.survival["sleep_time_scale"]) if sim.all_asleep() else 1.0
	if driving != null and p.dead:
		_exit_car()
	if not sim.player.dead and driving == null and not vault_active and not player.vaulting:
		sim.player_pos = player.global_position  # while driving, the car reports where you are
	sim.player_lit = player.flashlight.visible
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		sim.player_facing = -cam.global_basis.z  # S4: for the jumpscare rules
	sim.player_sneaking = driving == null and player.crouching and player.is_on_floor() \
			and Vector2(player.velocity.x, player.velocity.z).length() > 0.5


## Footsteps make noise: walking barely carries, sprinting does; crouching is silent.
func _footsteps(delta: float) -> void:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if driving != null or sim.player.dead or player.crouching or not player.is_on_floor() or speed < 0.5:
		_step_timer = 0.0
		return
	var sprinting := speed > Player.WALK_SPEED + 0.5
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = SPRINT_STEP if sprinting else WALK_STEP
		sim.make_noise(player.global_position, "footstep_sprint" if sprinting else "footstep_walk")


func _can_use_locator() -> bool:
	return InputSetup.captured() and not sim.player.dead and not sim.player.asleep and driving == null \
			and sim.player_vault.is_empty() and not builder.active and not placer.active() and not shooter.aiming() \
			and not menus.is_open() and not inventory_screen.is_open() and not skills_screen.is_open() \
			and not workbench_screen.is_open() and not _m15_screen_open() and not build_menu.is_open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("free_mouse"):
		if not menus.is_open():
			if builder.active:
				if not builder.drop_wire():  # a power line in hand goes first
					builder.set_active(false)  # S3: Esc stops building first; Esc again pauses
			else:
				_open_pause()  # closing it again is handled by Menus, which runs while paused
			get_viewport().set_input_as_handled()
		return
	if menus.is_open():
		return
	if event.is_action_pressed("objectives"):
		Settings.show_objectives = not Settings.show_objectives
		Settings.save_settings()
		objectives_panel.refresh()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("help") and not help_screen.is_open() and not inventory_screen.is_open() 			and not skills_screen.is_open() and not workbench_screen.is_open() and not _m15_screen_open():
		help_screen.open()  # P3: F1; it closes itself on F1 or Esc
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quicksave"):
		var why := save_game()
		sim.add_message("Game saved (F9 loads it)" if why == "" else why, 3.0)
		return
	if event.is_action_pressed("quickload"):
		load_game()
		return
	if sim.player.asleep:
		if event is InputEventKey and event.pressed and not event.echo:
			sim.wake_up()  # any key wakes you
		return
	if driving != null:
		if event.is_action_pressed("interact"):
			_exit_car()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("bandage"):  # H is the horn while you drive
			sim.honk()
			return
		if event.is_action_pressed("refuel"):  # R in a car without its key: hotwire
			var why := sim.hotwire()
			if why != "":
				sim.add_message(why, 3.0)
			return
		if event.is_action_pressed("inventory") or event.is_action_pressed("skills"):
			return  # no rummaging while driving
		if event.is_action_pressed("build_mode") or InputSetup.hotbar_slot(event) != -1:
			return  # S3: no building or snacking from the driver's seat either
	if workbench_screen.is_open() or _m15_screen_open():
		return  # they close themselves on E, Tab or Esc (the base log on L too)
	if event.is_action_pressed("base_log") and not sim.player.dead:
		base_log_screen.open()  # M15: L
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") and not sim.player.dead:
		sim.player_pos = player.global_position
		map_screen.open()  # W3e: M
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("swap_hands") and not sim.player.dead and InputSetup.captured():
		thrower.cancel()
		shooter.cancel_inspect()
		melee.cancel_inspect()
		sim.add_message(sim.swap_hands(), 2.0)  # M14: Q, melee weapon or gun
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quick_equip") and not sim.player.dead and driving == null:
		sim.add_message(sim.quick_equip_better(), 3.0)
		if inventory_screen.is_open():
			inventory_screen.refresh()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory") and not sim.player.dead:
		sim.player_pos = player.global_position
		if skills_screen.is_open():
			skills_screen.close()
		inventory_screen.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skills") and not sim.player.dead and not inventory_screen.is_open():
		skills_screen.open()
		get_viewport().set_input_as_handled()
		return
	if not InputSetup.captured():
		return
	if (event.is_action_pressed("locator") or locator.drawn) and _can_use_locator() and locator.handle(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("jump") and not sim.player.dead and driving == null:
		interactor.update_target()
		if interactor.target_key != "" and sim.build.is_broken(interactor.target_key):
			sim.player_pos = player.global_position
			var aiming_now := shooter.aiming()
			sim.guns.aiming = aiming_now
			sim.player.aiming = aiming_now
			var why := sim.start_vault(interactor.target_key)
			if why != "":
				sim.add_message(why, 2.5)
			else:
				shooter.cancel_inspect()
				melee.cancel_inspect()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("inspect") and not sim.player.dead and driving == null:
		if sim.guns.in_hand():
			shooter.start_inspect()
		else:
			melee.start_inspect()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("build_mode") and not sim.player.dead:
		_open_build_menu()  # S3: B (the menu's own _input closes it)
		get_viewport().set_input_as_handled()
		return
	var slot := InputSetup.hotbar_slot(event)
	if slot != -1 and not sim.player.dead:
		_hotbar_press(slot)  # S3: 1-9, 0 (a screen with the mouse free takes these first, to assign)
		get_viewport().set_input_as_handled()
		return
	var msg := ""
	if event.is_action_pressed("eat"):
		msg = sim.eat_best()
	elif event.is_action_pressed("drink"):
		msg = sim.drink_best()
	elif event.is_action_pressed("bandage"):
		msg = sim.use_bandage()
	if msg != "":
		sim.add_message(msg, 2.5)


# --- Menus, saving, settings ----------------------------------------------------

func _build_menus(args: Dictionary) -> void:
	menus = Menus.new()
	add_child(menus)
	menus.new_game.connect(_start_new_game)
	menus.continue_game.connect(continue_game)
	menus.delete_slot_requested.connect(func(slot: int) -> void:
		var why := GameSession.delete_slot(slot)
		menus.update_slots(GameSession.slot_summaries())
		if why != "":
			menus.set_status(why))
	menus.resume.connect(_resume)
	menus.save_requested.connect(func() -> void:
		var why := save_game()
		menus.set_status("Saved." if why == "" else why))
	menus.load_requested.connect(load_game)
	menus.host_now.connect(_host_now)  # Co-op B
	menus.join_opened.connect(func() -> void: _listen_for_games.call_deferred())  # deferred: the screen may open during _ready
	menus.join_requested.connect(func(address: String, port: int, p_name: String) -> void:
		GameSession.net_name = p_name
		_start_join(address, port, p_name))
	menus.base_log_requested.connect(func() -> void:
		_resume()
		base_log_screen.open())
	menus.quit_to_title.connect(func() -> void:
		save_game()
		if NetSession.current != null and is_instance_valid(NetSession.current):
			NetSession.current.close()  # Co-op B: the link ends with the game
		GameSession.started = false
		_reload_with(""))
	menus.settings_changed.connect(_apply_settings)
	menus.help_requested.connect(func(from: String) -> void:
		menus.hide_all()
		help_screen.open(from))
	help_screen.closed.connect(func(from: String) -> void:  # back to the menu it was opened from
		if from == "title":
			menus.show_title(GameSession.slot_summaries())
		elif from == "pause":
			menus.show_pause(FileAccess.file_exists(GameSession.save_path)))
	var has_save := FileAccess.file_exists(GameSession.save_path)
	var flags := _from_flags(args)
	if args.has("title") or args.has("slots") or args.has("new-game") or args.has("join-screen") or (not flags and not GameSession.skip_menu and not GameSession.started and not _loaded):
		menus.show_title(GameSession.slot_summaries())
		if args.has("slots"):
			menus.open_slots(false)
		elif args.has("join-screen"):  # Co-op B: the join screen, for screenshots
			menus.show_join()
		elif args.has("new-game"):  # V29: the New game screen (name and difficulty) for that slot, for screenshots
			var slot_arg := str(args["new-game"])
			menus.open_slots(true)
			menus.choose_slot(int(slot_arg) if slot_arg.is_valid_int() else 2)
		_title_view(true)
		if _shot_path == "":  # a screenshot needs the frame counter running
			get_tree().paused = true
	elif args.has("pause"):
		menus.set_stats(sim.stats_text())
		menus.set_difficulty(sim.difficulty.display_name())
		menus.show_pause(has_save)
	elif args.has("settings"):
		menus.show_settings("pause")
	else:
		GameSession.started = true


func _start_new_game(slot: int, profile_name: String, difficulty: String) -> void:
	session_log.finish()  # finish the old profile's log before the selected slot name changes
	var why := GameSession.start_new_slot(slot, profile_name, difficulty)
	if why != "":
		menus.set_status(why)
		return
	GameSession.started = true
	_reload_with("")  # rebuild a truly fresh world before play starts


func continue_game(slot: int) -> void:
	session_log.finish()
	GameSession.select_slot(slot)
	_reload_with(GameSession.save_path)


func _open_pause() -> void:
	menus.set_stats(sim.stats_text())
	menus.set_difficulty(sim.difficulty.display_name())
	menus.show_pause(FileAccess.file_exists(GameSession.save_path))
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _resume() -> void:
	Settings.save_settings()
	menus.hide_all()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_settings() -> void:
	player.mouse_sensitivity = Player.MOUSE_SENSITIVITY * Settings.mouse_sensitivity
	sim.clock.seconds_per_day = Settings.day_minutes * 60.0
	if not NetSession.is_joiner():  # horde brains run on the host only (a joiner's sim is paused)
		sim.enable_horde_brains(Settings.horde_brains or _horde_flag)
	Settings.apply_engine()
	Atmosphere.apply_quality(_env, _sun, Settings.graphics)
	if _first_light != null:
		_first_light.quality(_env, _sun, Settings.graphics)


## Saves the game (sim state plus where you're looking). Returns "" or what went wrong.
func save_game() -> String:
	if NetSession.is_joiner():
		return "Only the host saves the game"  # Co-op B
	sim.player_pos = player.global_position
	return SaveGame.write(sim, GameSession.save_path,
			{"look": [player.rotation_degrees.y, player.head.rotation_degrees.x],
			"meta": GameSession.make_meta(sim)})


## Loads the last save: the scene restarts and lays the save over a freshly built town.
func load_game() -> void:
	if NetSession.is_joiner():
		sim.add_message("The host's world is the game; there's nothing to load here", 3.0)  # Co-op B
		return
	if not FileAccess.file_exists(GameSession.save_path):
		sim.add_message("No save yet (F5 saves)", 3.0)
		return
	_reload_with(GameSession.save_path)


func _reload_with(path: String) -> void:
	if NetSession.is_host():
		NetSession.current.say_loading()
	GameSession.pending_load = path
	if path != "":
		GameSession.started = true
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _apply_save(save: Dictionary) -> void:
	var why := SaveGame.apply(sim, save)
	if why != "":
		sim.add_message(why, 6.0)
		return
	if NetSession.is_joiner():  # Co-op B: this machine draws the joiner's slot and never runs the rules
		var slot := NetSession.current.local_slot
		if slot >= 0 and slot < sim.players.size():
			sim.local = slot
			sim.active = slot
		sim.paused = true
	else:
		for i in range(1, sim.players.size()):
			sim.players[i].away = true  # nobody has joined yet; a saved co-op player is back when they do
	if not SaveGame.holds_props(save):
		town_pieces += sim.place_props(town)  # W1c: furnish an older save's houses (not where you built)
	if not SaveGame.holds_park(save):
		sim.spawn_park_zombies(park)  # M17a: the park is new to this save, and so are its zombies
	if not SaveGame.holds_downtown(save):
		sim.spawn_downtown_zombies(downtown)  # W3b: likewise downtown
	if not SaveGame.holds_suburbs(save):
		sim.spawn_house_zombies(suburbs)  # W3c: and West and East Street's
	if not SaveGame.holds_rural(save):
		_spawn_rural_zombies()  # W3d: and the countryside's
	if not SaveGame.holds_far(save):
		_spawn_far_zombies()
	if not SaveGame.holds_supplies(save):
		sim.spawn_guardians()  # R1b: the named dead are new to this save
	player.position = sim.player_pos
	for car: CarBody in cars.values():
		car.place_from_sim()  # parked where you left it
	var look: Array = save.get("look", [0.0, 0.0])
	player.set_look(float(look[0]), float(look[1]))
	if NetSession.is_joiner() and sim.players.size() > 1:  # Co-op B: you arrive facing the host
		var to: Vector3 = sim.players[0].pos - player.position
		if Vector2(to.x, to.z).length() > 0.5:
			player.set_look(rad_to_deg(atan2(-to.x, -to.z)), 0.0)
	node_view.drop_missing()  # a deposit new to the map stays out of your base
	nav.bake_near(player.position)  # the saved base changes where zombies can walk: here first, the rest in the background
	far_view.catch_up(player.position)
	_apply_time()
	sim.add_message("Loaded: day %d, %s" % [sim.clock.day, sim.clock.clock_text()], 3.0)


func _on_respawned() -> void:
	player.position = sim.spawn_point
	player.velocity = Vector3.ZERO


func _update_hud(delta: float) -> void:
	_hold_ring.set_progress(builder.remove_progress())  # P12
	if build_menu.is_open():
		sim.stats.build_menu_seconds += delta  # P12: for the session log
	_build_label.text = builder.status_text() if builder.active else ""
	var pockets := _pocket_summary()
	if pockets != _materials_hud.text:
		_materials_hud.text = pockets
		var line_width := _materials_hud.get_theme_font("font").get_multiline_string_size(
				pockets, HORIZONTAL_ALIGNMENT_LEFT, -1, _materials_hud.get_theme_font_size("font_size")).x
		_materials_hud.offset_left = -16 - minf(MATERIALS_WIDTH, line_width + 30)
		_materials_hud.offset_bottom = _materials_hud.offset_top
	var use := _car_hud() if driving != null else interactor.status_text()
	if use != "" and melee.last_message != "" and not use.contains(melee.last_message):
		use += "
" + melee.last_message  # P11: "Chopping: 40%" under the tree you're looking at
	_interact_label.text = use if use != "" else (shooter.last_message if shooter.last_message != "" else melee.last_message)
	var gun_up := driving == null and sim.guns.in_hand() and sim.ready_throw == "" and not builder.active and not sim.player.dead
	scope_overlay.show_scope(shooter.scope_weight() if gun_up else 0.0)  # V39: the scope's own reticle
	# The warning and its key stay readable below the eyepiece, even when the slots retract.
	hotbar_view.visible = not scope_overlay.visible and not sim.player.dead
	_vitals.refresh(sim, delta, driving != null, Input.is_action_pressed("read_gauges"), scope_overlay.visible)
	_prompts.refresh(_vitals, key_hint_text())
	crosshair.visible = gun_up and not shooter.aiming()  # V15: irons hide it; V39: a scope shows its own reticle
	_dot.visible = not gun_up
	if gun_up:
		crosshair.update_from(sim.guns.spread_deg(), player.camera)
	var notes := PackedStringArray()
	for m: Dictionary in sim.messages:
		notes.append(m["text"])
	_message_label.text = "\n".join(notes)
	_perk_badge.visible = sim.skills.perk_points > 0
	_perk_badge.position.x = _hud.get_global_rect().end.x + 8
	_perk_badge_label.text = "K: %d perk point%s to spend" % [sim.skills.perk_points, "" if sim.skills.perk_points == 1 else "s"]
	_update_gear_toast()
	objectives_panel.refresh()
	_build_label.position.y = 52.0
	if objectives_panel.visible:
		_build_label.position.y = objectives_panel.position.y + objectives_panel.size.y + 8.0
	# As wide as its text, up to the pockets' column: a long line wraps instead of running under that and off a small window.
	var wide := _build_label.get_theme_font("font").get_multiline_string_size(_build_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			_build_label.get_theme_font_size("font_size")).x + 4.0
	_build_label.size = Vector2(minf(wide, _build_label.get_viewport_rect().size.x - MATERIALS_WIDTH - 48.0), 0.0)
	var overlay := noise_overlay.status_text()
	var level := sim.director.level_name()
	_heat_label.text = overlay if overlay != "" else ({"calm": "", "noticed": "The noise is being noticed",
			"group": "The dead are gathering", "horde": "Something big is coming"}[level])
	_heat_label.visible = not _heat_label.text.is_empty()
	# Q2: its own line under the materials block (it used to sit 30 px down, on the carry-weight line).
	_heat_label.position.y = _materials_hud.position.y + maxf(_materials_hud.size.y, _materials_hud.get_combined_minimum_size().y) + 6.0
	locator.refresh(delta, locator.drawn and _can_use_locator(), _heat_label.get_global_rect().end.y + 8.0,
			hotbar_view.get_global_rect().position.y - 12.0)
	_fit_interaction_prompt()
	_place_messages()
	var hp := sim.player.health
	if hp < _last_health:
		_hurt_flash.color.a = 0.45
	_last_health = hp
	_hurt_flash.color.a = maxf(0.0, _hurt_flash.color.a - delta * 1.5)
	_death_label.visible = sim.player.dead
	if sim.player.dead:
		_hurt_flash.color.a = 0.6
		_death_label.text = "You died\nYour things are in a bag where you fell\nRespawning in %d" % ceili(sim.player.respawn_timer)


## Leave the charging dock legible when the player looks directly at the
## supplies. Long inventories also need to wrap before the handheld.
func _fit_interaction_prompt() -> void:
	var view := get_viewport().get_visible_rect().size
	var stash := interactor.target_key != "" and interactor.target_key == sim.build.key_for("storage", STASH_CELL)
	var edge := locator.position.x - 12.0 if locator.visible else view.x - 12.0
	var width := minf(edge - 12.0, 1120.0)
	var left := roundf(minf((view.x - width) * .5, edge - width))
	if hints != null and hints.visible:
		hints.size = Vector2(width, 0)
		hints.position = Vector2(left, hotbar_view.position.y - 10.0 - hints.size.y)
		hints.modulate.a = 0.0 if scope_overlay.visible else 1.0
	_interact_label.size.x = width
	var height := _interact_label.get_combined_minimum_size().y
	_interact_label.size.y = height
	var y := view.y * .5 + (minf(view.y * .15, 130.0) if stash else 40.0)
	var bottom := hotbar_view.get_global_rect().position.y - 8.0
	if hints != null and hints.visible:
		bottom = minf(bottom, hints.get_global_rect().position.y - 6)
	if bottom > view.y * .5:
		y = minf(y, bottom - height)
	_interact_label.position = Vector2(left, roundf(y))


## Keep weapon, ammunition and weight in view. The full bill of materials belongs
## to the build tool. A long pocket list would otherwise displace the scanner.
func _pocket_summary() -> String:
	if builder.active:
		return builder.materials_text() + "\n" + sim.guns.hands_text()
	var kg := "%.1f / %d kg" % [sim.carried_kg(), roundi(sim.carry_limit())]
	if driving != null:
		return kg + "    /    E  Exit car"
	if get_viewport().get_visible_rect().size.y < 640:
		return sim.guns.hands_text() + "    /    " + kg + "    /    Tab"
	return sim.guns.hands_text() + "\n" + kg + "    /    Tab  Pockets"


## The messages and the better-gear line under them: between the two corner blocks while there's room to read there
## (lower when a line of theirs reaches in), otherwise under both blocks, as wide as the window (a small one used to squeeze them into a column a word wide).
func _place_messages() -> void:
	var view := _message_label.get_viewport_rect().size
	var side := MATERIALS_WIDTH + 32.0
	var top := 60.0
	if view.x - 2.0 * side < MESSAGE_ROOM:
		side = 24.0
	for corner: Control in [_hud, _build_label, objectives_panel, _materials_hud, _heat_label]:
		var at := corner.get_global_rect()
		if corner.visible and (not corner is Label or (corner as Label).text != "") and at.end.x > side and at.position.x < view.x - side:
			top = maxf(top, at.end.y + 6.0)  # under what reaches in between (the build tool's long line does at any size)
	top = minf(top, view.y * 0.45)  # never down on the hotbar, however much the corners hold
	_lay_line(_message_label, side, top)
	var under := top + _message_label.get_combined_minimum_size().y + 6.0 if _message_label.text != "" else top
	_lay_line(_gear_toast_label, side, maxf(128.0, under))


func _lay_line(label: Label, side: float, top: float) -> void:
	label.offset_left = side
	label.offset_right = -side
	label.offset_top = top
	label.offset_bottom = top  # as tall as its text


func _update_gear_toast() -> void:
	var uid := sim.guidance.better_gear_uid
	var piece := sim.gear.find(uid)
	_gear_toast_label.visible = uid >= 0 and sim.guidance.better_gear_seconds > 0.0 and not piece.is_empty()
	if not _gear_toast_label.visible:
		return
	var slot := sim.gear.slot_of(piece)
	var rarity: Dictionary = sim.data.gear["rarities"][piece["rarity"]]
	var item_name := str(piece["name"] if piece["rarity"] in ["gold", "set"] else sim.gear.base_of(piece)["name"])
	_gear_toast_label.text = "%s %s: better than your %s slot. Press Y to wear" % [rarity["name"],
			item_name.to_lower(), slot]
	_gear_toast_label.add_theme_color_override("font_color", sim.gear.color(piece))


func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.set_meta("shot_surface", "Ground")
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = GROUND_SIZE
	mesh.mesh = plane
	mesh.position.z = GROUND_Z
	mesh.material_override = Surfaces.material("ground", 6.0, Color(0.62, 0.64, 0.56))
	_ground_mesh = mesh  # M16: retinted per season (apply_season)
	ground.add_child(mesh)
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()  # a box, not an endless plane, so the navmesh baker can read it
	slab.size = Vector3(GROUND_SIZE.x, 2, GROUND_SIZE.y)
	shape.shape = slab
	shape.position = Vector3(0, -1.0, GROUND_Z)
	ground.add_child(shape)
	add_child(ground)


func _build_town(lay_houses: bool = true, lay_factory: bool = true, lay_props: bool = true) -> void:
	# A road running north (-Z) with houses on both sides and the factory at the far end.
	# Houses (W1a) are build-grid pieces from TownPlan: floors, walls, doors, windows and a bed, laid as
	# if built (so they muffle, break and save like the player's own), plus a roof drawn by TownView.
	# Searchable things: fridges and cabinets inside the houses, every car's trunk, crates in the factory.
	# The factory (W1b) is a hall of the same pieces: brick walls, a wide open doorway on the road, windows.
	_main_road = MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(8, 0.02, 130)
	_main_road.mesh = slab
	_main_road.position = Vector3(0, 0.01, -55)
	_main_road.material_override = Surfaces.material("asphalt", 4.0, Color(0.55, 0.55, 0.55))
	add_child(_main_road)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 48:
		rng.randf()  # the twelve old box houses drew 4 numbers each: keep the draws so the cars don't move
	town = TownPlan.generate(sim.seed_value, sim.data)
	sim.know_houses(town)  # P3: which houses you go into, for the session log
	if lay_houses:
		town_pieces = sim.place_town(town)
	if lay_factory:
		town_pieces += sim.place_factory(town)
	if lay_props:
		town_pieces += sim.place_props(town)  # W1c: furniture
	for c: Dictionary in town["containers"]:
		var fridge: bool = c["table"] == "fridge"
		var box := _add_container(c["id"], c["table"], SimWorld.town_container_pos(c), Vector3(0.7, 1.6, 0.7),
				Color(0.85, 0.85, 0.8) if fridge else Color(0.55, 0.42, 0.3))
		var out := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][c["side"]] as Vector2
		_dress(box, "fridge" if fridge else "cabinet", atan2(out.x, out.y))  # back to the wall, facing the room
	town_view = TownView.new()
	add_child(town_view)
	town_view.setup(town, sim.build)
	for i in 3:
		var cell: Vector2i = town["factory"]["crates"][i]
		var at := Vector3((cell.x + 0.5) * BuildGrid.GRID, 0.6, (cell.y + 0.5) * BuildGrid.GRID)  # on the hall's floor
		var crate := _add_container("factory_crate_%d" % i, "factory_crate", at, Vector3(1.2, 1.0, 1.0),
				Color(0.45, 0.4, 0.25))
		_dress(crate, "storage", 0.0, Color.WHITE, Vector3(1.2 / 1.4, 1.0, 1.0))  # the player's crate model, a bit narrower
	for i in 4:
		var car_color := Color(0.5, 0.2, 0.15).lerp(Color(0.2, 0.3, 0.45), rng.randf())
		var id := "car_%d" % i
		var type: String = CAR_TYPES[i % CAR_TYPES.size()]
		var size: Array = sim.data.vehicles[type]["size"]
		var car_pos := Vector3(rng.randf_range(-2.5, 2.5), float(size[1]) / 2.0, -15.0 - i * 22.0)
		sim.loot.add(id, "car_trunk", car_pos)  # look at the back of the car to search its trunk
		sim.add_car(id, type, car_pos, 0.0 if i % 2 == 0 else PI)
		var car := CarBody.new()
		add_child(car)
		car.setup(sim, id, car_color * 1.6)
		cars[id] = car
	# A1: street scenery off the road (lamps, mailboxes, fences, searchable trash cans, trees) and road markings.
	street = StreetPlan.generate(sim.seed_value, town)
	sim.place_street(street)
	street_view = StreetView.new()
	add_child(street_view)
	street_view.setup(sim, street)


## W3a (Emmitt: "it needs a much bigger world"): the roads out of town (WorldMap) and the countryside round it.
func _build_country() -> void:
	road_view = RoadView.new()
	road_view.name = "RoadView"
	add_child(road_view)
	var keep_out: Array = []  # F1: nothing grows on the resource nodes
	var later: Array = []  # nor on those added to the map since, without moving any other tree
	for n: Dictionary in sim.resource_nodes:
		var list := later if n["added"] else keep_out
		list.append(Vector2(n["pos"].x, n["pos"].z))
		list.append(Vector2(n["prop_pos"].x, n["prop_pos"].z))
	for sp: Dictionary in sim.supplies.truck_cfg().get("spots", []):  # R1b: nor where a supply truck may land
		keep_out.append(Vector2(float(sp["pos"][0]), float(sp["pos"][1])))
	country = CountryPlan.open_up(CountryPlan.generate(sim.seed_value, keep_out, later), func(p: Vector2) -> bool:
		return FarPlan.near_old_rail(p) or (WorldMap.AREAS["rail_yard"] as Rect2).has_point(p))
	sim.place_country(country)  # W3d: the wrecks' trunks can be searched
	country_view = CountryView.new()
	country_view.name = "CountryView"
	add_child(country_view)
	country_view.setup(country)
	country_view.salvage = sim.salvage  # P11: felled trees go
	node_view = NodeView.new()
	node_view.name = "NodeView"
	add_child(node_view)
	node_view.setup(sim)


## M17a: the industrial park north of the factory hall (ParkPlan): the park road's asphalt, the warehouses
## (pieces laid unless the save holds them), their crates, the wrecks on the road (CarBodies), the wire fence
## and the water tower (ParkView), and the tower's project site.
func _build_park(lay_pieces: bool = true) -> void:
	var road := ParkPlan.road_rect()
	_add_block(Vector3(road.get_center().x, 0.01, road.get_center().y), Vector3(road.size.x, 0.02, road.size.y),
			Color(0.17, 0.17, 0.19), false, Surfaces.material("asphalt", 4.0, Color(0.5, 0.5, 0.5)))
	park = ParkPlan.generate(sim.seed_value)
	park_pieces = sim.place_park(park, lay_pieces)
	park_view = ParkView.new()
	add_child(park_view)
	park_view.setup(sim, park)
	for w: Dictionary in park["wrecks"]:
		var car := CarBody.new()
		add_child(car)
		car.setup(sim, w["id"], Color(0.32, 0.24, 0.2))  # burned-out rust
		cars[w["id"]] = car


## W3c: the houses down both sides of West and East Street (SuburbPlan), made like the town's: laid as pieces
## (round an older save's own pieces: SimWorld.place_suburbs leaves out any house that would land on them) unless
## the save holds them, their fridges and cabinets (as in _build_town), roofs (a second TownView), and the
## mailboxes, trash cans and trees (a second StreetView, no road markings).
func _build_suburbs(held: bool, save: Dictionary) -> void:
	var full := SuburbPlan.generate(sim.seed_value)
	var taken := {}
	if held:
		sim.suburbs_skipped = Array(save.get("suburbs_skipped", []))
	elif _loaded:
		for p: Dictionary in save.get("pieces", []):
			taken[str(p.get("key", ""))] = true
	suburbs = sim.place_suburbs(full, not held, taken)
	for c: Dictionary in suburbs["containers"]:
		var fridge: bool = c["table"] == "fridge"
		var box := _add_container(c["id"], c["table"], SimWorld.town_container_pos(c), Vector3(0.7, 1.6, 0.7),
				Color(0.85, 0.85, 0.8) if fridge else Color(0.55, 0.42, 0.3))
		var out := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][c["side"]] as Vector2
		_dress(box, "fridge" if fridge else "cabinet", atan2(out.x, out.y))
	suburb_view = TownView.new()
	add_child(suburb_view)
	suburb_view.setup(suburbs, sim.build)
	suburb_street_view = StreetView.new()
	add_child(suburb_street_view)
	suburb_street_view.setup(sim, {"items": suburbs["items"],
			"markings": {"dashes": [], "dash_size": Vector3(0.15, 0.02, 1.0), "kerbs": [], "kerb_height": 0.1}})
	sim.know_houses({"houses": town["houses"] + suburbs["houses"]})  # P3: the session log names them too


## W3d: the two farms and the hunting cabin (RuralPlan), like _build_suburbs: laid round an older save's own pieces
## unless the save holds them, the farmhouses' fridges and cupboards and the cabin's cupboard (as in _build_town),
## their roofs (a TownView), the barns' roofs and the fixtures (RuralView), and the corn, field fences and yard hay
## (a second CountryView, no edge wall).
func _build_rural(held: bool, save: Dictionary) -> void:
	var full := RuralPlan.generate(sim.seed_value)
	var taken := {}
	if held:
		sim.rural_skipped = Array(save.get("rural_skipped", []))
	elif _loaded:
		for p: Dictionary in save.get("pieces", []):
			taken[str(p.get("key", ""))] = true
	rural = sim.place_rural(full, not held, taken)
	for c: Dictionary in rural["containers"]:
		var fridge: bool = c["table"] == "fridge"
		var box := _add_container(c["id"], c["table"], SimWorld.town_container_pos(c), Vector3(0.7, 1.6, 0.7),
				Color(0.85, 0.85, 0.8) if fridge else Color(0.55, 0.42, 0.3))
		var out := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][c["side"]] as Vector2
		_dress(box, "fridge" if fridge else "cabinet", atan2(out.x, out.y))
	rural_town_view = TownView.new()
	add_child(rural_town_view)
	rural_town_view.setup(rural, sim.build)
	rural_view = RuralView.new()
	add_child(rural_view)
	rural_view.setup(sim, rural)
	rural_scatter = CountryView.new()
	rural_scatter.name = "RuralScatter"
	add_child(rural_scatter)
	rural_scatter.setup({"props": rural["outdoor"]}, false)
	sim.know_houses({"houses": town["houses"] + suburbs["houses"] + rural["houses"]})


## The far land (FarPlan): its buildings laid as pieces like the farms (unless the save holds them), the old railway, and
## FarView, which grows the rest round you as you go.
func _build_far(held: bool, save: Dictionary) -> void:
	var full := FarPlan.places(sim.seed_value)
	var taken := {}
	if held:
		sim.far_skipped = Array(save["far_skipped"])
	elif _loaded:
		for p: Dictionary in save.get("pieces", []):
			taken[str(p.get("key", ""))] = true
	far = sim.place_far(full, not held, taken)
	for c: Dictionary in far["containers"]:
		var fridge: bool = c["table"] == "fridge"
		var box := _add_container(c["id"], c["table"], SimWorld.town_container_pos(c), Vector3(0.7, 1.6, 0.7),
				Color(0.85, 0.85, 0.8) if fridge else Color(0.55, 0.42, 0.3))
		var out := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][c["side"]] as Vector2
		_dress(box, "fridge" if fridge else "cabinet", atan2(out.x, out.y))
	far_town_view = TownView.new()
	add_child(far_town_view)
	far_town_view.setup(far, sim.build)
	far_rural_view = RuralView.new()
	add_child(far_rural_view)
	far_rural_view.setup(sim, far)
	far_view = FarView.new()
	far_view.name = "FarView"
	add_child(far_view)
	far_view.setup(sim, far)
	sim.know_houses({"houses": town["houses"] + suburbs["houses"] + rural["houses"] + far["houses"]})


func _spawn_far_zombies() -> void:
	sim.spawn_house_zombies(far)
	sim.spawn_park_zombies({"zombies": far["yard_zombies"] + WorldMap.roadside_zombies(sim.seed_value, FAR_ROADSIDE, true)})


## The navmesh tiles with more on them than grass and trees (NavBaker.busy_tiles): all of the old map, and in the far
## land whatever is built or stands there. Track doesn't count: you walk over it.
func _busy_tiles() -> Dictionary:
	var out := {}
	var mark := func(x: float, z: float, r: float) -> void:
		var lo := NavBaker.tile_of(Vector3(x - r, 0, z - r))
		var hi := NavBaker.tile_of(Vector3(x + r, 0, z + r))
		for tz in range(lo.y, hi.y + 1):
			for tx in range(lo.x, hi.x + 1):
				out[Vector2i(tx, tz)] = true
	var heart := WorldMap.HEART
	for tz in range(floori(heart.position.y / NavBaker.TILE), ceili(heart.end.y / NavBaker.TILE)):
		for tx in range(floori(heart.position.x / NavBaker.TILE), ceili(heart.end.x / NavBaker.TILE)):
			out[Vector2i(tx, tz)] = true
	for key: String in sim.build.pieces:
		if sim.build.pieces[key]["id"] != "rail":
			var at := sim.build.piece_center(key)
			mark.call(at.x, at.z, 2.0)
	for b: Dictionary in far["big"]:
		var size: Vector3 = FarPlan.SIZES[b["model"]]
		mark.call(b["pos"].x, b["pos"].z, maxf(size.x, size.z) * float(b["scale"]) * 0.75)
	for list: Array in [far["wrecks"], far["fixtures"], far["outdoor"].filter(func(o: Dictionary) -> bool: return o["kind"] != "corn_row")]:
		for it: Dictionary in list:
			mark.call(it["pos"].x, it["pos"].z, 3.0)
	for n: Dictionary in sim.resource_nodes:
		mark.call(n["prop_pos"].x, n["prop_pos"].z, 5.0)
	return out


## W3d: a zombie in one of the farmhouses or the cabin (house-style), one in each barn, two in each field, one by
## the cabin.
func _spawn_rural_zombies() -> void:
	sim.spawn_house_zombies(rural)
	sim.spawn_park_zombies({"zombies": rural["yard_zombies"]})


## W3b: downtown along Market Street (DowntownPlan): the shops (pieces laid unless the save holds them), their
## shelves, counters, lockers, pumps and dumpsters (containers), roofs, signs and the canopy (DowntownView), and
## the wrecks on the street (CarBodies).
func _build_downtown(lay_pieces: bool = true) -> void:
	downtown = DowntownPlan.generate(sim.seed_value)
	downtown_pieces = sim.place_downtown(downtown, lay_pieces)
	downtown_view = DowntownView.new()
	add_child(downtown_view)
	downtown_view.setup(sim, downtown)
	for w: Dictionary in downtown["wrecks"]:
		var car := CarBody.new()
		add_child(car)
		car.setup(sim, w["id"], Color(0.32, 0.24, 0.2))  # burned-out rust
		cars[w["id"]] = car


func _add_container(id: String, table: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := _add_block(pos, size, color)
	body.set_meta("container_id", id)
	sim.loot.add(id, table, pos)
	return body


## Swap a town block's box for assets/models/<model>.glb (tools/art/<model>.py), keeping its collider.
## `paint` tints the model's "Car Paint" surface. If the model hasn't been made, the box stays.
func _dress(body: StaticBody3D, model: String, yaw: float, paint := Color.WHITE, scale := Vector3.ONE) -> void:
	var path := "res://assets/models/%s.glb" % model
	if body == null or not ResourceLoader.exists(path):
		return
	for child in body.get_children():
		if child is MeshInstance3D:
			child.queue_free()
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.rotation.y = yaw
	node.scale = scale
	body.add_child(node)
	if paint == Color.WHITE:
		return
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.resource_name == "Car Paint":
				mat = mat.duplicate()
				mat.albedo_color = paint.clamp()
				mesh.set_surface_override_material(s, mat)


func _build_player(args: Dictionary) -> void:
	player = Player.new()
	player.position = SPAWN
	add_child(player)
	if args.has("cam"):
		var v := PackedFloat64Array()
		for part in String(args["cam"]).split(","):
			v.append(part.to_float())
		while v.size() < 5:
			v.append(0.0)
		player.position = Vector3(v[0], v[1], v[2])
		player.set_look(v[3], v[4])
	if args.has("at") and AT_PLACES.has(str(args["at"])):  # W3a: a named spot on the bigger map, for screenshots
		var at: Array = AT_PLACES[str(args["at"])]
		player.position = at[0]
		player.set_look(at[1], at[2])
	if args.has("park"):  # M17a: at the park's south entrance, outside the hall's north doorway, looking north
		player.position = ParkPlan.ENTRANCE
		player.set_look(0.0, 0.0)
	if args.has("tower"):  # M17a: beside the tower, on its road side, looking at it
		player.position = ParkPlan.TOWER_POS + Vector3(-6.0, 0.0, 1.5)
		player.set_look(-100.0, 18.0)
	if args.has("inside"):
		var inside := String(args["inside"]).split(",")
		_stand_inside(inside[0].to_int(), inside[1] if inside.size() > 1 else "")
	if args.has("flashlight"):
		player.flashlight.visible = true
	if _shot_path != "":
		player.use_device_input = false  # stand still for the photo
	player.camera.current = true
	sim.spawn_point = player.position
	sim.player_pos = player.position
	sim.player.respawned.connect(_on_respawned)


## P11 --tree[=T]: an axe in hand, a few steps from the town tree nearest you, looking at it; with T it's felled and
## held at fraction T (0-1) of its fall.
func _stand_by_tree(t: String) -> void:
	var best: StaticBody3D = null
	for b: StaticBody3D in street_view.bodies:
		if b.get_meta("street_kind", "") == "tree" and (best == null
				or b.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position)):
			best = b
	if best == null:
		return
	var foot: Vector3 = best.get_meta("tree")[2]
	var away := Vector3(player.global_position.x - foot.x, 0.0, player.global_position.z - foot.z)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3.BACK
	player.global_position = Vector3(foot.x, player.global_position.y, foot.z) + away * (4.5 if t != "" else 1.6)
	player.set_look(rad_to_deg(atan2(away.x, away.z)), 12.0 if t != "" else 4.0)
	_hold_weapon("axe")
	if t != "":
		var info: Array = best.get_meta("tree")
		while not sim.salvage.felled.has(info[0]):
			sim.salvage.hit_tree(info[0], info[1], 999.0, "axe")
		if t == "sapling":  # R1a: --tree=sapling: felled three days ago, growing back
			sim.salvage.felled[info[0]] = sim.clock.day - Salvage.SAPLING_DAYS
			sim.salvage.last_felled = ""
			sim.salvage.changes += 1
		else:
			CountryView.hold_fall = clampf(t.to_float(), 0.0, 1.0)


## P11 --wreck: beside the nearest car that won't drive (one you can strip for scrap), looking at its side.
func _stand_by_wreck() -> void:
	var best := ""
	for id: String in cars:
		if sim.wreck_type(id) != "" and (best == "" or (cars[id] as Node3D).global_position.distance_to(player.global_position)
				< (cars[best] as Node3D).global_position.distance_to(player.global_position)):
			best = id
	if best == "":
		return
	var car: Node3D = cars[best]
	var side := car.global_basis.x.normalized()
	player.global_position = Vector3(car.global_position.x, player.global_position.y, car.global_position.z) + side * 2.4
	player.set_look(rad_to_deg(atan2(side.x, side.z)), -10.0)


func _hold_weapon(base: String) -> void:
	var piece := sim.gear.make(base, "civilian", "white")
	sim.gear.pieces.append(piece)
	sim.gear.equip(piece["uid"])


## --inside=N: stand in house N's kitchen, across the cell from its fridge, looking at it.
## --inside=N,PROP (W1c): stand in front of that house's PROP (counter, table, couch, shelf, bathtub, toilet).
func _stand_inside(n: int, prop := "") -> void:
	var house: Dictionary = town["houses"][clampi(n, 0, town["houses"].size() - 1)]
	for p: Dictionary in town["props"]:
		if p["house"] != house["name"] or p["id"] != prop:
			continue
		var facing := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][p["side"]] as Vector3
		var cell_mid := Vector3((p["cell"].x + 0.5) * BuildGrid.GRID, 0.1, (p["cell"].y + 0.5) * BuildGrid.GRID)
		player.position = cell_mid + facing * 0.75  # across the cell from it, clear of the wall opposite
		player.set_look(rad_to_deg(atan2(facing.x, facing.z)), -20.0)
		return
	for c: Dictionary in town["containers"]:
		if c["id"] != "%s_fridge" % house["name"]:
			continue
		var fridge := SimWorld.town_container_pos(c)
		var out := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][c["side"]] as Vector3
		var cell_mid := Vector3((c["cell"].x + 0.5) * BuildGrid.GRID, 0.1, (c["cell"].y + 0.5) * BuildGrid.GRID)
		player.position = cell_mid - out * 0.75
		var d := fridge - player.position
		player.set_look(rad_to_deg(atan2(-d.x, -d.z)), -12.0)


## V17 --vault-at=T: compose the screenshot at the nearest window already broken by --break-windows,
## stand on its nearer side, face it, start the real sim action, then hold that action at T.
func _setup_vault_shot(fraction: float) -> void:
	var nearest := ""
	var best := INF
	for key: String in sim.build.pieces:
		if not sim.build.is_broken(key):
			continue
		var distance := sim.build.piece_center(key).distance_squared_to(player.global_position)
		if distance < best:
			best = distance
			nearest = key
	if nearest == "":
		push_warning("--vault-at needs a broken window; combine it with --break-windows")
		return
	var piece: Dictionary = sim.build.pieces[nearest]
	var center := sim.build.piece_center(nearest)
	var yaw := sim.build.yaw_for(piece["id"], piece["cell"], piece["side"])
	var normal := Basis(Vector3.UP, deg_to_rad(yaw)).z
	var side := 1.0 if (player.global_position - center).dot(normal) >= 0.0 else -1.0
	player.global_position = Vector3(center.x, player.global_position.y, center.z) + normal * side * 1.05
	var toward := center - player.global_position
	player.set_look(rad_to_deg(atan2(-toward.x, -toward.z)), 0.0)
	sim.player_pos = player.global_position
	var why := sim.start_vault(nearest)
	if why == "":
		sim.set_vault_fraction(fraction)
	else:
		push_warning("--vault-at could not start: " + why)


func _build_building(args: Dictionary) -> void:
	# The debug kit waits in a crate next to the start; you carry a little food, water and a bandage.
	# (A loaded save brings back its own crates and pockets instead.)
	if not _loaded:
		sim.place_start_stash(STASH_CELL)
		sim.inventory.give_all({"clean_water": 1, "chips": 1, "bandage": 1})
	build_view = BuildView.new()
	add_child(build_view)
	for p: Dictionary in town["pieces"] + town["factory"]["pieces"] + park.get("pieces", []) + downtown.get("pieces", []) + suburbs.get("pieces", []) + rural.get("pieces", []) + far.get("pieces", []):
		build_view.styles[TownPlan.piece_key(p)] = p["style"]  # brick, siding, plaster, factory, floor; M17a park_brick, corrugated
	build_view.setup(sim.build)
	builder = BuildController.new()
	add_child(builder)
	builder.setup(sim, player.camera, [player.get_rid()])
	add_child(CartView.new(sim))  # F5: supply carts
	add_child(RailView.new(sim, build_view))
	add_child(SupplyView.new(sim))  # R1b: crashed supply trucks and forage piles
	add_child(PeerView.new(sim))  # Co-op B: the other players
	if args.has("peers"):
		_show_peers.call_deferred(str(args["peers"]))
	var ports := PortView.new()  # P4: machines' IN/OUT arrows, belt ends' ticks and crosses
	add_child(ports)
	ports.setup(sim)
	factory_view = FactoryView.new()
	add_child(factory_view)
	factory_view.setup(sim, build_view)
	factory_view.ports = ports
	wire_view = WireView.new()
	add_child(wire_view)
	wire_view.setup(sim)
	sound_view = SoundView.new()
	add_child(sound_view)
	sound_view.setup(sim)
	interactor = Interactor.new()
	add_child(interactor)
	interactor.setup(sim, player.camera, builder, [player.get_rid()])
	factory_screen = FactoryScreen.new()
	add_child(factory_screen)
	interactor.opened_factory.connect(func(key: String) -> void: factory_screen.open(sim, key))
	interactor.entered_car.connect(_enter_car)
	interactor.opened_workbench.connect(_open_workbench)
	interactor.opened_hub.connect(func(_key: String) -> void: hub_screen.open())  # F2
	interactor.opened_sensor.connect(_open_sensor)
	interactor.opened_project.connect(_open_project)
	interactor.opened_container.connect(_open_loot_container)
	interactor.opened_storage.connect(_open_storage)
	interactor.started_wire.connect(func(key: String) -> void:
		builder.select_id("power_line")
		builder.set_active(true)
		var why := builder.start_wire(key)
		if why != "":
			sim.add_message(why, 3.0))
	defense_view = DefenseView.new()
	add_child(defense_view)
	defense_view.setup(sim, build_view)
	if args.has("demo-base"):
		_place_demo_base()
	if args.has("demo-factory"):
		_place_demo_factory()
	if args.has("demo-farm"):
		_place_demo_farm()
	if args.has("demo-defense"):
		_place_demo_defense()
	if args.has("demo-stove"):
		_place_demo_stove()
	if args.has("demo-logistics"):
		_place_demo_logistics()
	if args.has("demo-floors"):
		_place_demo_floors()
	if args.has("demo-belts"):
		_place_demo_belts()
	if args.has("demo-coal"):
		_build_demo_coal()
	if args.has("demo-power"):
		_place_demo_power(str(args["demo-power"]) == "wire")
	if args.has("demo-carts"):
		_place_demo_carts()
	if args.has("demo-rails"):
		_place_demo_rails()
	if args.has("build"):
		builder.set_active(true)
		builder.select_id(args["build"])
		builder.slab = clampi(int(str(args.get("slab", "1"))), 1, 4)
		if args.has("zoop"):  # F3: a drag in progress, for screenshots
			var ahead := player.global_position - player.global_basis.z * 3.5
			var right := player.global_basis.x
			builder.dragging = true
			builder.drag_from = BuildGrid.world_to_cell(ahead - right * BuildGrid.GRID * (maxi(2, int(str(args["zoop"]))) - 1))
			builder.drag_side = BuildGrid.Side.NORTH


## F3 --demo-logistics: four belts on bare ground running north from 4 m ahead, loaded with nails, into a
## splitter that feeds a crate (on its foundation) ahead, left and right. Built from a stock, not your pockets.
func _place_demo_logistics() -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 200, "scrap_metal": 200, "nails": 200, "metal_plate": 200})
	var c0 := BuildGrid.world_to_cell(player.global_position) + Vector2i(0, -2)
	var n := BuildGrid.Side.NORTH
	for i in 4:
		sim.build.place("belt", c0 + Vector2i(0, -i), n, stock)
		var belt: Factory.Belt = sim.factory.belts.get(c0 + Vector2i(0, -i))
		if belt != null:
			for k in 4:
				belt.items.append({"item": "nails", "pos": 0.75 - 0.25 * k, "prev": 0.75 - 0.25 * k})
	var at := c0 + Vector2i(0, -4)
	sim.build.place("splitter", at, n, stock)
	for out: Array in [[Vector2i(0, -1), n], [Vector2i(-1, 0), BuildGrid.Side.WEST], [Vector2i(1, 0), BuildGrid.Side.EAST]]:
		var d: Vector2i = out[0]
		sim.build.place("belt", at + d, out[1], stock)
		sim.build.place("foundation", at + d * 2, n, stock)
		sim.build.place("storage", at + d * 2, n, stock)


## Upper floors --demo-floors: a two-storey factory just north of spawn, open to the south: a smelter feeds a belt and a belt lift,
## which hands its plates to a belt and a press upstairs; a ramp inside goes up. Built from a stock, power free.
func _place_demo_floors() -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 900, "scrap_metal": 900, "nails": 900, "metal_plate": 900})
	var c0 := Vector2i(-2, -1)
	var up := BuildGrid.UPSTAIRS
	var S := BuildGrid.Side
	sim.power.free = true
	for x in 4:
		for z in 4:
			sim.build.place("foundation", c0 + Vector2i(x, -z), 0, stock)
	for i in 4:
		sim.build.place("wall", c0 + Vector2i(i, -3), S.NORTH, stock)
		sim.build.place("wall", c0 + Vector2i(0, -i), S.WEST, stock)
		sim.build.place("wall", c0 + Vector2i(3, -i), S.EAST, stock)
	sim.build.place("ramp", c0 + Vector2i(3, 0), S.NORTH, stock)
	var ceiling := []
	for x in 4:
		for z in 4:
			if x < 3 or z > 1:
				ceiling.append(c0 + Vector2i(x, -z) + up)
	for again in 3:  # each hangs on one nearer a wall
		for c: Vector2i in ceiling:
			sim.build.place("foundation", c, 0, stock)
	sim.build.place("smelter", c0 + Vector2i(0, -1), S.EAST, stock)
	sim.build.place("belt", c0 + Vector2i(1, -1), S.EAST, stock)
	sim.build.place("belt_lift", c0 + Vector2i(2, -1), S.NORTH, stock)
	sim.build.place("belt", c0 + Vector2i(2, -2) + up, S.WEST, stock)
	sim.build.place("belt", c0 + Vector2i(1, -2) + up, S.WEST, stock)
	sim.build.place("press", c0 + Vector2i(0, -2) + up, S.WEST, stock)
	for i in 3:
		sim.build.place("barricade", c0 + Vector2i(0, -i) + up, S.WEST, stock)
	var m: Variant = sim.factory.machines.get(c0 + Vector2i(0, -1))
	if m != null:
		(m as Factory.Machine).input["scrap_metal"] = 20


## --demo-belts: just north of spawn, a loop of things riding up a sloped belt, across a floor and down another, round
## four corners for ever; to its right a smelter, a splitter, crates and a belt lift. Built from a stock, power free.
func _place_demo_belts() -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 900, "scrap_metal": 900, "nails": 900, "metal_plate": 900})
	var up := BuildGrid.UPSTAIRS
	var S := BuildGrid.Side
	sim.power.free = true
	for x in range(-3, 1):
		sim.build.place("foundation", Vector2i(x, -6), 0, stock)
		sim.build.place("wall", Vector2i(x, -6), S.NORTH, stock)
		sim.build.place("foundation", Vector2i(x, -6) + up, 0, stock)
		sim.build.place("foundation", Vector2i(x, -5) + up, 0, stock)
	for x in [3, 4]:
		sim.build.place("foundation", Vector2i(x, 1), 0, stock)
		sim.build.place("wall", Vector2i(x, 1), S.SOUTH, stock)
		sim.build.place("foundation", Vector2i(x, 1) + up, 0, stock)
		sim.build.place("foundation", Vector2i(x, 0) + up, 0, stock)
	sim.build.place("storage", Vector2i(4, 1) + up, S.NORTH, stock)
	for c: Vector2i in [Vector2i(3, -4), Vector2i(1, -2), Vector2i(3, 0)]:
		sim.build.place("foundation", c, 0, stock)
	for p: Array in [["belt", Vector2i(-3, -2), S.EAST], ["belt", Vector2i(-2, -2), S.EAST], ["belt", Vector2i(-1, -2), S.EAST],
			["belt", Vector2i(0, -2), S.NORTH], ["belt_slope", Vector2i(0, -3), S.NORTH], ["belt", Vector2i(0, -5) + up, S.WEST],
			["belt", Vector2i(-1, -5) + up, S.WEST], ["belt", Vector2i(-2, -5) + up, S.WEST], ["belt", Vector2i(-3, -5) + up, S.SOUTH],
			["belt_slope", Vector2i(-3, -3), S.NORTH], ["smelter", Vector2i(3, -4), S.SOUTH], ["belt", Vector2i(3, -3), S.SOUTH],
			["splitter", Vector2i(3, -2), S.SOUTH], ["belt", Vector2i(2, -2), S.WEST], ["storage", Vector2i(1, -2), S.EAST],
			["belt", Vector2i(3, -1), S.SOUTH], ["storage", Vector2i(3, 0), S.SOUTH], ["belt", Vector2i(4, -2), S.SOUTH],
			["belt_lift", Vector2i(4, -1), S.SOUTH], ["belt", Vector2i(4, 0) + up, S.SOUTH]]:
		var why := sim.build.place(p[0], p[1], p[2], stock)
		if why != "":
			push_warning("--demo-belts: %s at %s: %s" % [p[0], p[1], why])
	var riders := ["plank", "metal_plate", "nails", "canned_food", "scrap_metal", "clean_water", "cotton", "wall_panel",
			"ammo_casing", "vegetable", "shells", "gas_can", "gunpowder", "repair_kit", "medkit"]
	var i := 0
	for c: Vector2i in sim.factory.belts:
		if c.x <= 0 and not sim.factory.belts[c].climbs():
			for at: float in [0.75, 0.25]:
				sim.factory.belts[c].items.append({"item": riders[i % riders.size()], "pos": at, "prev": at})
				i += 1
	var smelter: Factory.Machine = sim.factory.machines.get(Vector2i(3, -4))
	if smelter != null:
		smelter.input["scrap_metal"] = 20


## F5 --demo-carts: a home cart stop and crate just ahead-left, and a pickup stop 30 m up the road with a crate of
## scrap, so its cart sets off home at once (use --advance to catch it on the road). Built from a stock.
func _place_demo_carts() -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 200, "scrap_metal": 200, "nails": 200, "metal_plate": 200})
	var c0 := BuildGrid.world_to_cell(player.global_position) + Vector2i(-2, -2)
	for c: Vector2i in [c0, c0 + Vector2i(0, -15)]:
		sim.build.place("cart_stop", c, BuildGrid.Side.NORTH, stock)
		sim.build.place("foundation", c + Vector2i(-1, 0), BuildGrid.Side.NORTH, stock)
		sim.build.place("storage", c + Vector2i(-1, 0), BuildGrid.Side.NORTH, stock)
	var crate: Variant = sim.storages.get(sim.build.key_for("storage", c0 + Vector2i(-1, -15)))
	if crate != null:
		(crate as Inventory).add("scrap_metal", 30)


## --demo-coal: a coal plant that runs itself at the coal hills' first seam, and you in front of it: the drill's coal goes
## along three belts into a generator, which powers the drill. Two lumps start it.
func _build_demo_coal() -> void:
	var seam := sim.resource_node("coal_hills_1")
	var c: Vector2i = seam["cell"]
	var stock := Inventory.new()
	stock.give_all({"metal_plate": 200, "nails": 200, "scrap_metal": 200, "plank": 200, "coal": 2})
	for p: Array in [["coal_drill", 0, 0], ["belt", 1, 0], ["belt", 2, 0], ["belt", 3, 0], ["foundation", 4, 0], ["coal_generator", 4, 0], ["power_pole", 2, -2]]:
		var why := sim.build.place(p[0], c + Vector2i(p[1], p[2]), BuildGrid.Side.EAST, stock)
		if why != "":
			push_warning("--demo-coal: %s: %s" % [p[0], why])
	sim.power.load_fuel(sim.build.key_for("coal_generator", c + Vector2i(4, 0)), stock)
	sim.power.wire_nearby()
	player.position = Vector3(seam["pos"].x + 4.0, 0.05, seam["pos"].z + 7.5)
	player.set_look(0.0, -10.0)


## --demo-power: a fuelled generator, a pole, a smelter and a press on its lines, a smelter with none (its bolt shows), and
## a line of three towers off to the north. `wire`: a line from the pole in your hand. Built from a stock.
func _place_demo_power(wire: bool) -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 200, "scrap_metal": 300, "nails": 300, "metal_plate": 300, "gas_can": 8})
	var c0 := BuildGrid.world_to_cell(player.global_position)
	var S := BuildGrid.Side
	var key := {}
	for p: Array in [["gen", "generator", -3, -4], ["pole", "power_pole", -1, -6], ["a", "smelter", 1, -5], ["b", "press", 3, -5],
			["c", "smelter", 5, -5], ["t0", "power_tower", 1, -12], ["t1", "power_tower", 9, -60], ["t2", "power_tower", 17, -108]]:
		var cell := c0 + Vector2i(p[2], p[3])
		if not p[1] in ["power_pole", "power_tower"]:
			sim.build.place("foundation", cell, 0, stock)
		var why := sim.build.place(p[1], cell, S.SOUTH if p[1] != "power_tower" else S.NORTH, stock)
		if why != "":
			push_warning("--demo-power: %s: %s" % [p[1], why])
		key[p[0]] = sim.build.key_for(p[1], cell, S.NORTH)
	sim.power.load_fuel(key["gen"], stock)
	for j: Array in [["gen", "pole"], ["pole", "a"], ["pole", "b"], ["pole", "t0"], ["t0", "t1"], ["t1", "t2"]]:
		if sim.power.wire_why(key[j[0]], key[j[1]]) == "":
			sim.power.lay_wire(key[j[0]], key[j[1]])
	for id: String in ["a", "b"]:
		sim.factory.machines[sim.build.pieces[key[id]]["cell"]].input = {"scrap_metal": 20}
	sim.messages.clear()
	if wire:
		builder.select_id("power_line")
		builder.set_active(true)
		builder.start_wire(key["pole"])


## --demo-rails: a railway ahead of you: a station with crates of goods to your left, track across and round a corner,
## and a station with an empty crate to your right. Built from a stock.
func _place_demo_rails() -> void:
	var stock := Inventory.new()
	stock.give_all({"plank": 400, "scrap_metal": 400, "nails": 400, "metal_plate": 400})
	var S := BuildGrid.Side
	var c0 := BuildGrid.world_to_cell(player.global_position) + Vector2i(-4, -7)
	var line := [["rail_station", Vector2i(0, 0), S.EAST]]
	for x in range(1, 7):
		line.append(["rail", Vector2i(x, 0), S.EAST])
	for z in range(0, 4):
		line.append(["rail", Vector2i(7, z), S.SOUTH])
	line.append(["rail_station", Vector2i(7, 4), S.SOUTH])
	for c: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(8, 4)]:
		line.append(["foundation", c, S.NORTH])
		line.append(["storage", c, S.SOUTH])
	for p: Array in line:
		var why := sim.build.place(p[0], c0 + p[1], p[2], stock)
		if why != "":
			push_warning("--demo-rails: %s at %s: %s" % [p[0], c0 + p[1], why])
	for load: Array in [[Vector2i(-1, -1), {"scrap_metal": 150}], [Vector2i(0, -1), {"plank": 150, "metal_plate": 60}]]:
		var crate: Variant = sim.storages.get(sim.build.key_for("storage", c0 + load[0]))
		if crate != null:
			(crate as Inventory).give_all(load[1])


## M16 --demo-stove: a stove loaded with 10 planks (burning) in the free floor cell of the house you stand in
## (--inside) in the same room nearest 3 m from you, its fire facing you, and you turned to look at it. Outside a house it goes
## on a new foundation 4 m ahead.
func _place_demo_stove() -> void:
	var here := BuildGrid.world_to_cell(player.global_position)
	var cells: Array = []
	for house: Dictionary in town.get("houses", []):
		if here in house["cells"]:
			cells = house["cells"]
	var taken := {here: true}
	for c: Dictionary in town.get("containers", []):
		taken[c["cell"]] = true
	var inv := Inventory.new()
	inv.give_all({"plank": 30, "scrap_metal": 20, "nails": 20})
	var best := Vector2i(here.x, here.y - 2)
	var best_d := INF
	for c: Vector2i in cells:
		var mid := Vector3((c.x + 0.5) * BuildGrid.GRID, 0.0, (c.y + 0.5) * BuildGrid.GRID)
		if taken.has(c) or sim.build.pieces.has("o:%d:%d" % [c.x, c.y]) or sim.noise.walls_between(player.global_position, mid, true) > 0:
			continue  # free, and in the same room (no wall between)
		var d := absf(Vector2((c.x + 0.5) * BuildGrid.GRID - player.global_position.x,
				(c.y + 0.5) * BuildGrid.GRID - player.global_position.z).length() - 3.0)
		if d < best_d:
			best_d = d
			best = c
	if cells.is_empty():
		sim.build.place("foundation", best, 0, inv)
	var to := Vector3((best.x + 0.5) * BuildGrid.GRID, 0.0, (best.y + 0.5) * BuildGrid.GRID) - player.global_position
	var side := (BuildGrid.Side.EAST if to.x < 0.0 else BuildGrid.Side.WEST) if absf(to.x) > absf(to.z) 			else (BuildGrid.Side.SOUTH if to.z < 0.0 else BuildGrid.Side.NORTH)
	if sim.build.place("stove", best, side, inv) == "":
		sim.climate.load_fuel(sim.build.key_for("stove", best), inv)
		sim.climate.tick(SimWorld.TICK, sim.clock.seconds_per_hour())  # lit now, for a screenshot
	player.set_look(rad_to_deg(atan2(-to.x, -to.z)), -18.0)


## A 4 x 3 floor just north of spawn with a back wall and two side walls.
func _place_demo_base() -> void:
	var stock := sim.stock_at(SPAWN)
	for x in range(-2, 2):
		for z in range(-1, 2):
			sim.build.place("foundation", Vector2i(x, z), 0, stock)
	for x in range(-2, 2):
		sim.build.place("wall", Vector2i(x, -1), BuildGrid.Side.NORTH, stock)
	sim.build.place("wall", Vector2i(-2, -1), BuildGrid.Side.WEST, stock)
	sim.build.place("wall", Vector2i(1, -1), BuildGrid.Side.EAST, stock)


func _build_zombies(args: Dictionary) -> void:
	nav = NavBaker.new()
	add_child(nav)
	nav.setup(self, NAV_BOUNDS, build_view, _busy_tiles)  # W3a: tiles; the pieces re-read on their own
	var t0 := Time.get_ticks_usec()
	nav.bake_near(player.global_position)  # where you are now; the rest of the map bakes in the background
	first_bake_ms = (Time.get_ticks_usec() - t0) / 1000.0
	far_view.catch_up(player.global_position)  # after the bake: its trees aren't for the navmesh
	if DisplayServer.get_name() != "headless":
		print("Town: %d town pieces laid (houses and factory), %d park pieces, first navmesh bake %.0f ms" % [town_pieces,
				park_pieces, first_bake_ms])
	sim.build.piece_added.connect(func(k: String) -> void: nav.request_rebake(sim.build.piece_center(k)))
	sim.build.piece_removed.connect(func(_k: String, p: Dictionary) -> void:
		nav.request_rebake(sim.build.center_for(p["id"], p["cell"], p.get("side", BuildGrid.Side.NORTH))))
	sim.build.piece_changed.connect(func(k: String) -> void: nav.request_rebake(sim.build.piece_center(k)))  # doors
	if not _loaded:
		if args.has("demo-homeward"):
			# Waiting off the pad. After the first sound, ordinary hearing, sight,
			# obstacles, aggro and walking decide everything, including the count.
			for at: Vector3 in [Vector3(25, 0, 13), Vector3(23, 0, 15.2), Vector3(27.5, 0, 15.8)]:
				var walker := sim.horde.spawn("shambler", at)
				walker.facing = Vector3.RIGHT
				walker._timer = 45.0
		var street_count := int(args["zombies"]) if args.has("zombies") \
				else sim.difficulty.count("zombie_count", DEFAULT_ZOMBIES)
		sim.horde.spawn_town(street_count)
		if args.get("zombies", "") != "0":
			sim.spawn_house_zombies(town)  # W1b: one waits inside about one house in three
			sim.spawn_old_pete()  # M13: the named zombie in the factory hall, with his fire axe
			sim.spawn_guardians()  # R1b: the sheriff, the pharmacist, the farmer and the lineman at their posts
			sim.spawn_park_zombies(park)  # M17a: shamblers and runners in and between the warehouses
			sim.spawn_downtown_zombies(downtown)  # W3b: in the shops and on Market Street
			sim.spawn_house_zombies(suburbs)  # W3c: one in about a third of West and East Street's houses
			_spawn_rural_zombies()  # W3d: in a farmhouse or the cabin, the barns, the fields
			sim.spawn_park_zombies({"zombies": WorldMap.roadside_zombies(sim.seed_value, ROADSIDE_ZOMBIES)})  # W3e: on the roads between
			_spawn_far_zombies()
	if args.has("zombie"):
		var v := String(args["zombie"]).split(",")
		for i in range(0, v.size() - 1, 2):
			var z := sim.horde.spawn(args.get("zombie-type", "shambler"), Vector3(v[i].to_float(), 0, v[i + 1].to_float()))
			z.facing = (player.position - z.pos).normalized()
			var bodies := String(args.get("zombie-body", "")).split(",", false)
			if not bodies.is_empty():  # V36: e.g. --zombie-body=heavy,short to see their hats
				ZombieBody.forced_bodies[z.id] = bodies[(i >> 1) % bodies.size()]
			if args.has("dead-zombies"):  # S4: a corpse to look at (with --advance so the sim registers it)
				ZombieBody.settle_deaths = true  # V35: shown already fallen
				ZombieBody.forced_death_style = str(args.get("death-style", ""))
				z.take_hit(1000.0, Vector3.ZERO, 0.0)
	zombie_view = ZombieView.new()
	add_child(zombie_view)
	zombie_view.setup(sim, player)
	melee = Melee.new()
	add_child(melee)
	melee.setup(sim, player.camera, builder, [player.get_rid()])
	shooter = Shooter.new()
	add_child(shooter)
	shooter.setup(sim, player.camera, builder, [player.get_rid()])
	thrower = Thrower.new()
	add_child(thrower)
	thrower.setup(sim, player.camera, builder)
	view_feel = ViewFeel.new()
	add_child(view_feel)
	view_feel.setup(sim, player)
	melee.feel = view_feel
	melee.nodes = node_view
	shooter.feel = view_feel
	thrower.feel = view_feel
	bag_view = BagView.new()
	add_child(bag_view)
	bag_view.setup(sim)
	placer = Placer.new()  # V34: added after melee, shooter and thrower, so it sees the clicks first while placing
	add_child(placer)
	placer.setup(sim, player.camera, [player.get_rid()])
	noise_overlay = NoiseOverlay.new()
	add_child(noise_overlay)
	noise_overlay.setup(sim)
	noise_overlay.visible = args.has("noise-overlay")


## Smelter -> 3 belts -> press, running east just north of spawn, with 20 scrap loaded,
## powered by a fuelled generator and a pole.
func _place_demo_factory() -> void:
	var E := BuildGrid.Side.EAST
	var stock := sim.stock_at(SPAWN)
	for x in range(-2, 3):
		sim.build.place("foundation", Vector2i(x, 0), 0, stock)
	sim.build.place("smelter", Vector2i(-2, 0), E, stock)
	for x in range(-1, 2):
		sim.build.place("belt", Vector2i(x, 0), E, stock)
	sim.build.place("press", Vector2i(2, 0), E, stock)
	# Power: a generator behind the smelter and a pole to reach the press.
	sim.build.place("foundation", Vector2i(-2, 1), 0, stock)
	sim.build.place("generator", Vector2i(-2, 1), E, stock)
	sim.build.place("power_pole", Vector2i(0, 1), E, stock)
	sim.power.load_fuel(sim.build.key_for("generator", Vector2i(-2, 1)), stock)
	var feed := Inventory.new()
	feed.add("scrap_metal", 20)
	sim.factory.hand_interact(Vector2i(-2, 0), feed)
	sim.power.wire_nearby()


## Two short lines a row apart: rain collector -> belt -> purifier, and planter -> belt -> canner.
func _place_demo_farm() -> void:
	var E := BuildGrid.Side.EAST
	var stock := sim.stock_at(SPAWN)
	for z in [-1, 1]:
		for x in range(-2, 1):
			sim.build.place("foundation", Vector2i(x, z), 0, stock)
		sim.build.place("belt", Vector2i(-1, z), E, stock)
	sim.build.place("rain_collector", Vector2i(-2, -1), E, stock)
	sim.build.place("purifier", Vector2i(0, -1), E, stock)
	sim.build.place("planter", Vector2i(-2, 1), E, stock)
	sim.build.place("canner", Vector2i(0, 1), E, stock)
	sim.build.place("foundation", Vector2i(1, 0), 0, stock)
	sim.build.place("solar_panel", Vector2i(1, 0), E, stock)  # silent power for the purifier and canner
	sim.power.wire_nearby()
	sim.factory.machines[Vector2i(-2, 1)].input = {"seeds": 3, "dirty_water": 3}
	sim.factory.machines[Vector2i(0, 1)].input = {"metal_plate": 3}


## A 2 x 2 walled square just north of spawn: door on the south side, barricades on the north with a
## loaded nail turret behind them, and two spike strips further out.
func _place_demo_defense() -> void:
	var stock := sim.stock_at(SPAWN)
	var S := BuildGrid.Side
	for x in [-1, 0]:
		for z in [-1, 0]:
			sim.build.place("foundation", Vector2i(x, z), 0, stock)
	for x in [-1, 0]:
		sim.build.place("barricade", Vector2i(x, -1), S.NORTH, stock)
	for z in [-1, 0]:
		sim.build.place("wall", Vector2i(-1, z), S.WEST, stock)
		sim.build.place("wall", Vector2i(0, z), S.EAST, stock)
	sim.build.place("wall", Vector2i(-1, 0), S.SOUTH, stock)
	sim.build.place("door", Vector2i(0, 0), S.SOUTH, stock)
	sim.build.place("nail_turret", Vector2i(0, -1), S.NORTH, stock)
	sim.factory.hand_interact(Vector2i(0, -1), stock)
	for x in [-1, 0]:
		sim.build.place("spikes", Vector2i(x, -3), 0, stock)
	# M15: a hopper of nails behind the turret, a motion sensor that turns on two floodlights, a bear trap,
	# a tripwire in front, a generator for the lights, and a decoy noisemaker 30 m east on its own pole line.
	stock.give_all({"metal_plate": 40, "nails": 200, "plank": 20, "scrap_metal": 10, "gas_can": 2})
	sim.build.place("hopper", Vector2i(0, 0), S.NORTH, stock)
	sim.factory.hand_interact(Vector2i(0, 0), stock)
	sim.build.place("generator", Vector2i(-1, 0), S.NORTH, stock)
	sim.power.load_fuel(sim.build.key_for("generator", Vector2i(-1, 0)), stock)
	for c: Vector2i in [Vector2i(-2, -2), Vector2i(1, -2)]:
		sim.build.place("floodlight", c, S.NORTH, stock)
		sim.toggle_floodlight(sim.build.key_for("floodlight", c))  # lit every night, for the demo
	sim.build.place("motion_sensor", Vector2i(-2, -1), S.NORTH, stock)
	sim.set_sensor_action(sim.build.key_for("motion_sensor", Vector2i(-2, -1)), "decoy")
	for c: Vector2i in [Vector2i(1, -1), Vector2i(7, -1), Vector2i(13, -1)]:
		sim.build.place("power_pole", c, S.NORTH, stock)
	sim.build.place("noisemaker", Vector2i(15, -1), S.NORTH, stock)
	sim.power.wire_nearby()
	sim.build.place("bear_trap", Vector2i(-1, -4), 0, stock)
	for x in [-1, 0]:
		sim.build.place("tripwire", Vector2i(x, -4), S.NORTH, stock)


func _instrument_label(px: int, accent: Color, right := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", FieldHUD.TEXT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101f20de")
	style.set_corner_radius_all(4)
	style.border_color = accent
	style.set_border_width(SIDE_RIGHT if right else SIDE_LEFT, 4)
	style.content_margin_left = 13
	style.content_margin_right = 13
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	label.add_theme_stylebox_override("normal", style)
	return label


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	var toast_layer := CanvasLayer.new()
	toast_layer.layer = 6  # above the live loot/inventory screen, where the upgrade is usually taken
	_hud = _instrument_label(19, Wayline.AMBER)
	_hud.position = Vector2(16, 12)
	layer.add_child(_hud)
	_perk_badge = PanelContainer.new()
	_perk_badge.position = Vector2(300, 12)
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(0.16, 0.12, 0.035, 0.9)
	badge_style.border_color = Color(0.95, 0.8, 0.55)
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(5)
	badge_style.content_margin_left = 9
	badge_style.content_margin_right = 9
	badge_style.content_margin_top = 4
	badge_style.content_margin_bottom = 4
	_perk_badge.add_theme_stylebox_override("panel", badge_style)
	_perk_badge_label = _outlined_label(16)
	_perk_badge_label.add_theme_color_override("font_color", Color(0.95, 0.8, 0.55))
	_perk_badge.add_child(_perk_badge_label)
	layer.add_child(_perk_badge)

	objectives_panel = ObjectivesPanel.new()
	objectives_panel.position = Vector2(16, 54)
	objectives_panel.setup(sim)
	layer.add_child(objectives_panel)

	_build_label = _outlined_label(20)
	_build_label.position = Vector2(16, 52)
	_build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layer.add_child(_build_label)
	heard_map = HeardMap.new()  # F5: the shape of how far the piece you're placing is heard
	layer.add_child(heard_map)
	heard_map.setup(builder)
	_materials_hud = _instrument_label(17, FieldHUD.MINT, true)
	_materials_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_materials_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# Q2: a capped column that wraps, so a long pocket list can't reach the messages in the middle.
	_materials_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_materials_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_materials_hud.offset_top = 12
	_materials_hud.offset_right = -16
	_materials_hud.offset_left = -16 - MATERIALS_WIDTH
	layer.add_child(_materials_hud)

	_interact_label = _outlined_label(20)
	_interact_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_interact_label.position += Vector2(0, 40)
	_interact_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(_interact_label)

	_vitals = FieldHUD.new()
	layer.add_child(_vitals)
	_vitals.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_vitals.offset_left = -FieldHUD.WIDTH * .5
	_vitals.offset_right = FieldHUD.WIDTH * .5
	_vitals.offset_top = -HOTBAR_BOTTOM + 4
	_vitals.offset_bottom = -FieldPrompts.HEIGHT - 4

	_hurt_flash = ColorRect.new()
	_hurt_flash.color = Color(0.6, 0.0, 0.0, 0.0)
	_hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hurt_flash)
	layer.move_child(_hurt_flash, 0)  # under the text

	_message_label = _outlined_label(26)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Q5: a centred column between the top-left and top-right blocks that wraps, so a long message
	# ("Smelter placed. It needs power: ...") can't run under the clock or the pockets (_place_messages).
	_message_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
	layer.add_child(_message_label)

	_gear_toast_label = _outlined_label(23)
	_gear_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_gear_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gear_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_layer.add_child(_gear_toast_label)

	_heat_label = _instrument_label(17, Wayline.AMBER, true)
	_heat_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_heat_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_heat_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
	layer.add_child(_heat_label)

	_death_label = _outlined_label(34)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_label.visible = false
	layer.add_child(_death_label)

	_prompts = FieldPrompts.new()
	layer.add_child(_prompts)
	_prompts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompts.offset_top = -FieldPrompts.HEIGHT

	hotbar_view = HotbarView.new()  # S3: bottom centre, above the health and key-hint lines
	hotbar_view.setup(sim, builder)
	hotbar_view.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	hotbar_view.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hotbar_view.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hotbar_view.position.y -= HOTBAR_BOTTOM
	layer.add_child(hotbar_view)

	_dot = ColorRect.new()
	_dot.color = Color(1, 1, 1, 0.8)
	_dot.size = Vector2(4, 4)
	_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	layer.add_child(_dot)
	scope_overlay = ScopeOverlay.new()  # V39: under the crosshair and the rest of the HUD
	layer.add_child(scope_overlay)
	layer.move_child(scope_overlay, 0)
	crosshair = Crosshair.new()  # P2: its ticks ignore the mouse too (it sets that on its own children)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	crosshair.visible = false
	layer.add_child(crosshair)
	_hold_ring = BuildController.HoldRing.new()  # P12
	_hold_ring.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_hold_ring.visible = false
	layer.add_child(_hold_ring)
	# The HUD only shows things; it must never catch the mouse. A locked mouse sits in the middle of the
	# screen, right on the crosshair, and a HUD element there would swallow every look and click.
	for child in layer.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	add_child(toast_layer)


## P3: the one-line key hint at the bottom: only the keys that fit what you're doing. In a car its keys; in
## build mode the piece keys; otherwise the keys of what you look at (Interactor.keys()), the gun's or the
## pipe's, then walking about. F1 help is always last, and the least useful keys drop off to fit KEY_HINT_MAX.
## V34 (--drop): lays one item or a white gear piece of base `look` on the ground at `at`, turned to `yaw`.
func _lay_for_shot(look: String, at: Vector3, yaw: float) -> void:
	if sim.data.items.has(look):
		sim.bags.append({"id": sim._next_bag, "pos": at, "items": {look: 1}, "gear": [], "kind": SimWorld.ITEM, "yaw": yaw})
		sim._next_bag += 1
	elif sim.data.gear["bases"].has(look):
		sim.bags.append({"id": sim._next_bag, "pos": at, "items": {}, "gear": [sim.gear.make(look, "civilian", "white")],
				"kind": SimWorld.ITEM, "yaw": yaw})
		sim._next_bag += 1


## F2: a run that shows something built (a --demo-*, an outpost, the hit zones...) keeps the test world's unlocked
## pieces, so its turrets, panels and extractors can go up.
## Started with flags, so there's no title screen (unless the one flag asks for a title screen).
func _from_flags(args: Dictionary) -> bool:
	var title_only := args.size() == 1 and (args.has("title") or args.has("slots") or args.has("new-game") or args.has("join-screen"))
	return not args.is_empty() and not title_only


func _demo_run(args: Dictionary) -> bool:
	for key: String in args:
		if key == "demo-homeward":
			continue  # keep the first day's normal learning and Hub progression
		if key.begins_with("demo") or key in ["workbench", "sensor-screen", "mast"]:
			return true
	return false


## F2: the rescue came: a screen saying so, once, over the game (which carries on behind it).
func _show_victory() -> void:
	_victory = CanvasLayer.new()
	_victory.layer = 8
	add_child(_victory)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	_victory.add_child(box)
	var title := Label.new()
	title.text = "RESCUED"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.55))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var body := Label.new()
	body.name = "VictoryText"
	body.text = "The helicopter came at dawn on day %d.\nZombies killed: %d    Milestones: %d of %d" % [sim.rescue_day,
			sim.stats.kills, sim.milestones.done.size(), sim.milestones.all().size()]
	body.add_theme_font_size_override("font_size", 22)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(body)
	var keep := Button.new()
	keep.name = "KeepPlaying"
	keep.text = "Keep playing"
	keep.custom_minimum_size = Vector2(260, 52)
	keep.focus_mode = Control.FOCUS_NONE
	keep.pressed.connect(func() -> void:
		_victory.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	box.add_child(keep)
	box.position -= box.get_combined_minimum_size() / 2.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func key_hint_text() -> String:
	var parts := PackedStringArray()
	if sim.player.dead:
		pass
	elif driving != null:
		parts.append_array(["WASD drive", "Space handbrake", "E get out", "H horn", "F lights"])
	elif builder.active and builder.piece() == "power_line":
		parts.append_array(["LMB join two things", "R pole or tower", "RMB put it down", "hold RMB take lines off", "B menu", "Esc stop"])
	elif builder.active:
		parts.append_array(["1-0 hotbar", "R rotate", "LMB place (drag: a row)", "hold RMB remove", "B menu", "Esc stop", "wheel next"])
	elif placer != null and placer.active():
		parts.append_array(["LMB put down", "wheel turn", "RMB or Esc stop"])  # V34
	else:
		parts.append_array(interactor.keys())
		if sim.guidance.better_gear_uid >= 0 and sim.guidance.better_gear_seconds > 0.0:
			parts.append("Y wear better gear")
		if sim.ready_throw != "":
			parts.append_array(["LMB hold/release throw", "RMB cancel"])  # V30: a throwable is readied
		elif sim.guns.in_hand():
			parts.append_array(["LMB fire", "RMB aim", "R reload", "V inspect"])
			parts.append("Q pipe")
		else:
			parts.append_array(["LMB swing", "RMB block", "V inspect"])
			if not sim.gear.gun().is_empty():
				parts.append("Q gun")
		parts.append_array(["WASD move", "E use", "B build", "J locator", "1-0 hotbar", "Tab gear", "M map", "K skills", "L log", "F light"])
	return fit_key_hint(parts)


## One key per part (the first part naming a key wins), then " · " between them, "F1 help" last, dropping
## parts from the end until the line fits KEY_HINT_MAX.
static func fit_key_hint(parts: PackedStringArray) -> String:
	var out := PackedStringArray()
	var keys := {}
	for p: String in parts:
		var key := p.split(" ")[0]
		if not keys.has(key):
			keys[key] = true
			out.append(p)
	while not out.is_empty() and (" · ".join(out) + " · F1 help").length() > KEY_HINT_MAX:
		out.remove_at(out.size() - 1)
	out.append("F1 help")
	return " · ".join(out)


func _outlined_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	return label


func _add_block(pos: Vector3, size: Vector3, color: Color, collide: bool = true,
		surface: StandardMaterial3D = null) -> StaticBody3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = surface if surface != null else _flat_material(color)
	if not collide:
		mesh.position = pos
		add_child(mesh)
		return null
	var body := StaticBody3D.new()
	body.position = pos
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)
	return body


func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


func _save_screenshot() -> void:
	var image := get_viewport().get_texture().get_image()
	var path := _shot_path
	if path.begins_with("user://") or path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := image.save_png(path)
	print("SCREENSHOT ", path if err == OK else "FAILED (%s)" % error_string(err))
	get_tree().quit()


## Parses `--key=value` / `--key` flags given after `--` on the command line.
## R1b: --truck: a supply truck off the road 12 m ahead of you, horn blaring, its zombies round it (quiet: searched,
## so the horn's stopped), for screenshots and trying it.
func _crash_truck_ahead(quiet: bool) -> void:
	var ahead := player.global_position - player.global_basis.z * 12.0
	var t := sim.supplies.add_truck(Vector3(ahead.x, 0.0, ahead.z), player.rotation.y + 0.6, sim.clock.day,
			sim.clock_hours() + 6.0, -1, "the road ahead")
	sim.place_truck(t, quiet)
	if quiet:
		sim.reveal_container(t["id"])


## R1b: --piles: a scrap pile and a log pile a few metres ahead, left and right.
func _piles_around() -> void:
	var fwd := -player.global_basis.z
	var right := player.global_basis.x
	var kinds: Array = sim.supplies.piles_cfg().get("kinds", ["scrap_pile"])
	for i in 2:
		var at := player.global_position + fwd * 5.0 + right * (3.0 if i == 0 else -3.0)
		sim.supplies.add_pile(str(kinds[i % kinds.size()]), Vector3(at.x, 0.0, at.z), sim.clock.day)
	player.set_look(player.rotation_degrees.y, -12.0)


## R1b: --guardian=TYPE: the named guardians at their posts (if --zombies=0 left them out), and you 5 m in front of
## that one, looking at them.
func _stand_before_guardian(type: String) -> void:
	sim.spawn_guardians()
	for id: int in sim.horde.zombies:
		var z: ZombieBrain = sim.horde.zombies[id]
		if z.type == type:
			var at := z.pos + z.facing * 5.0
			player.position = Vector3(at.x, 0.0, at.z)
			var to := z.pos - player.position
			player.set_look(rad_to_deg(atan2(-to.x, -to.z)), -6.0)
			return


# --- Co-op B: the house network ------------------------------------------------------------

## Co-op B: hosting (--host[=PORT], the title's "Host a game", the pause menu's "Host this game") and joining
## (--join=ADDR[:PORT], the title's "Join a game"), once the world is built. A joiner's scene attaches the copy it
## just loaded; a first --join run starts the link and reloads when the world arrives.
func _net_setup(args: Dictionary) -> void:
	if args.has("host") or GameSession.net_role == "host" or NetSession.is_host():  # (a load keeps the link)
		var net := NetSession.start(get_tree().root)
		if net.role == "":
			var port := int(str(args["host"])) if args.has("host") and str(args["host"]) != "" else NetSession.PORT
			var why := net.host(_net_name(args), port)
			sim.add_message(why if why != "" else "Hosting on the house network (port %d): others can Join a game" % port, 6.0)
		if net.role == "host":
			net.attach(sim)
	elif NetSession.is_joiner():
		NetSession.current.attach(sim)
		var gate := NetGate.new(sim)
		add_child(gate)  # last, so it sees the actions first
		NetSession.current.link_failed.connect(func(why: String) -> void:
			gate.shut = true
			sim.players[0].away = true
			sim.add_message("%s. This world has stopped: Esc, then quit to the title and join again" % why, 600.0))
		NetSession.current.snapshot_arrived.connect(_reload_with.bind(NetSession.JOIN_FILE), CONNECT_ONE_SHOT)  # the host loaded a save
		(sim as GuestWorld).host_spoke.connect(_on_host_spoke)
		sim.add_message("You're in %s's world" % sim.players[0].name, 8.0)
	elif args.has("join"):
		var target := str(args["join"]).split(":")
		_start_join(target[0], int(target[1]) if target.size() > 1 and target[1].is_valid_int() else NetSession.PORT,
				_net_name(args))


## --peers[=WEAPON]: both survivors ahead of the player, looking back, with that weapon in hand (an axe, a pistol...).
func _show_peers(weapon: String) -> void:
	var ahead := -player.global_basis.z
	for look: String in SurvivorBody.MODELS:
		var slot: PlayerSlot = sim.players[sim.add_player("Dad" if look == "big" else "Kid")]
		slot.look = look
		if weapon != "":
			var piece: Dictionary = slot.gear.make(weapon, "civilian", "white")
			slot.gear.pieces.append(piece)
			slot.gear.equip(piece["uid"])
			slot.guns.hands = "melee" if Melee.MODELS.has(weapon) else ("sidearm" if weapon == "pistol" else "primary")
		slot.pos = player.global_position + ahead * 3.0 + player.global_basis.x * (-0.7 if look == "big" else 0.6)
		slot.facing = -ahead


## The join screen is up: hear the hosts on the house network.
func _listen_for_games() -> void:
	var why := NetSession.start(get_tree().root).listen()
	if why != "":
		menus.set_status(why)


func _net_name(args: Dictionary) -> String:
	if args.has("name") and str(args["name"]) != "":
		return str(args["name"])
	if GameSession.net_name != "":
		return GameSession.net_name
	return GameSession.current_slot_name


## Starts joining; when the world arrives the scene reloads as a load of it (the link outlives the reload).
func _start_join(address: String, port: int, p_name: String) -> void:
	var net := NetSession.start(get_tree().root)
	if net.role != "":
		return
	var why := net.join(address, port, p_name)
	if why != "":
		menus.set_status(why)
		sim.add_message(why, 6.0)
		return
	net.snapshot_arrived.connect(func() -> void:
		GameSession.started = true
		_reload_with(NetSession.JOIN_FILE), CONNECT_ONE_SHOT)
	net.link_failed.connect(func(w: String) -> void:
		menus.set_status(w)
		sim.add_message(w, 6.0)
		net.close(), CONNECT_ONE_SHOT)
	sim.add_message("Joining %s..." % address, 6.0)


## The pause menu's "Host this game": open the port on the game already running.
func _host_now() -> void:
	var net := NetSession.start(get_tree().root)
	var why := ""
	if net.role == "":
		why = net.host(_net_name({}), NetSession.PORT)
	if net.role == "host":
		net.attach(sim)
	menus.set_status("Hosting: others pick Join a game on their title screen" if why == "" else why)


## Co-op B: a joiner's frame: the sky follows the host's clock, and the host may say I'm not in that car after all.
func _joiner_tick() -> void:
	_apply_time()
	if driving != null and sim.vehicles.driving != driving.id:
		_exit_car()


## Co-op C: the zombies here mind every living player, not only the one on this PC.
func _tell_zombies() -> void:
	ZombieBody.player_dead = sim.players[sim.local].stats.dead
	ZombieBody.others.clear()
	for i in sim.players.size():
		var s: PlayerSlot = sim.players[i]
		if i != sim.local and not s.away and not s.stats.dead:
			ZombieBody.others.append(s.pos)


## Co-op: cars somebody else drives (and on a joiner's PC every car but its own) go where the sim says they are.
func _follow_cars(delta: float) -> void:
	if sim.players.size() < 2:
		return
	for id: String in cars:
		if cars[id] != driving and sim.vehicles.cars.has(id):  # parked ones too: one just left glides the last bit
			cars[id].follow(delta)


## Co-op C: the host said something new of my pockets, a crate or a container: the open screen shows it.
func _on_host_spoke() -> void:
	if get_viewport().gui_is_dragging():
		return  # not from under the mouse
	for screen: Node in [inventory_screen, skills_screen, workbench_screen, build_menu]:
		if screen.is_open():
			screen.refresh()


func _parse_user_args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var parts := arg.substr(2).split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else ""
	return out


## The title screen's backdrop: a still, foggy dusk view down the main street. It only changes the
## camera and the lighting, never the sim, because "New game" carries on in this same world.
func _title_view(on: bool) -> void:
	for layer: CanvasLayer in find_children("*", "CanvasLayer", true, false):
		if layer != menus:
			layer.visible = not on  # no HUD over the title
	if not on:
		if _title_camera != null:
			_title_camera.queue_free()
			_title_camera = null
			player.camera.current = true
			_apply_time()
		return
	_title_camera = Camera3D.new()
	add_child(_title_camera)
	_title_camera.position = Vector3(-1.5, 2.0, 2.0)  # just north of the stash crate, so it's out of shot
	_title_camera.look_at(Vector3(1.0, 2.2, -60.0))
	_title_camera.fov = 60.0
	_title_camera.current = true
	_sun.rotation_degrees = Vector3(-7.0, -60.0, 0.0)
	_sun.light_color = Color(1.0, 0.62, 0.38)
	_sun.light_energy = 0.7
	_moon.light_energy = 0.0
	_env.background_energy_multiplier = 0.35
	_env.ambient_light_energy = 0.3
	_env.fog_density = 0.018
	_env.fog_light_color = Color(0.36, 0.33, 0.4)
	_env.fog_light_energy = 0.6
	_env.volumetric_fog_density = 0.012
	if _first_light != null:
		_first_light.light(_env, _sun, _moon, 7.0, 10.0)


func _exit_tree() -> void:
	Surfaces.clear_cache()
	BeltLook.clear_cache()
	MachineLook.clear_cache()
	ImpactFx.clear_cache()
	InventoryScreen.clear_cache()
	SoundView.clear_cache()


## S3: B. The build menu, with the mouse free; the other screens close.
func _open_build_menu() -> void:
	if inventory_screen.is_open():
		inventory_screen.close()
	if skills_screen.is_open():
		skills_screen.close()
	sim.player_pos = player.global_position
	sim.stats.build_menu_opens += 1  # P12: for the session log
	build_menu.open()


## S3: a hotbar key on foot. V19: in build mode the keys read the build bar (a piece: build it; the same key
## again stops building); otherwise the hands bar (a weapon slot: draw that weapon; an item: use it). An empty
## key says how to fill it.
func _hotbar_press(i: int) -> void:
	var bar := Hotbar.BUILD_BAR if builder.active else Hotbar.HANDS_BAR
	match sim.hotbar.kind(i, bar):
		"build":
			var id := sim.hotbar.id(i, bar)
			if builder.active and builder.piece() == id:
				builder.set_active(false)
			else:
				builder.select_id(id)
				builder.set_active(true)
		"item":
			var item := sim.hotbar.id(i, bar)
			sim.add_message(sim.use_item(item), 2.5)
			if sim.ready_throw == item:
				thrower.hold_preview = true
		"slot":
			sim.add_message(sim.draw_weapon(sim.hotbar.id(i, bar)), 2.0)
		_:
			if bar == Hotbar.BUILD_BAR:
				sim.add_message("Key %s is empty on the build bar: press it on a piece in the build menu (B)" % Hotbar.key_name(i), 4.0)
			else:
				sim.add_message("Key %s is empty: press it on an item or a weapon in your pockets (Tab)" % Hotbar.key_name(i), 4.0)


## Get into a car: its camera takes over and the walker is switched off until you get out.
func _enter_car(id: String) -> void:
	if inventory_screen.is_open():
		inventory_screen.close()
	if skills_screen.is_open():
		skills_screen.close()
	if workbench_screen.is_open():
		workbench_screen.close()
	if build_menu.is_open():
		build_menu.close()
	builder.set_active(false)
	driving = cars[id]
	_set_walker(false)
	driving.drive(true)
	sim.add_message("W/S gas and brake · A/D steer · Space handbrake · H horn · F lights · E get out", 6.0)


func _exit_car() -> void:
	var at := sim.exit_car()
	driving.drive(false)
	driving = null
	player.global_position = Vector3(at.x, 0.1, at.z)
	player.velocity = Vector3.ZERO
	_set_walker(true)
	player.camera.current = true
	nav.request_rebake(Vector3(at.x, 0, at.z))  # zombies walk round the parked car


func _set_walker(on: bool) -> void:
	player.visible = on
	player.collision_layer = Layers.WORLD if on else 0
	# Fix 2026-10-13: while you drive, the hidden walker stood at the car door still colliding (an invisible
	# post the car could hit). Nothing collides with it until you get out.
	player.collision_mask = Player.MASK if on else 0
	for node: Node in [player, interactor, melee, shooter, builder]:
		node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## The driving readout: speed, gas, damage and the keys.
func _car_hud() -> String:
	var c: Dictionary = sim.vehicles.cars[driving.id]
	var s := sim.vehicles.stats(driving.id)
	var line := "%s · %d km/h · gas %.1f / %d · damage %d%%" % [s["name"], roundi(absf(driving.forward_speed()) * 3.6),
			c["fuel"], int(s["tank"]), roundi(100.0 * (1.0 - float(c["hp"]) / float(s["hp"])))]
	var keys := "[E] get out   [H] horn   [F] lights   [Space] handbrake"
	if sim.vehicles.hotwire_left > 0.0:
		line += " · hotwiring..."
	elif not c["running"]:
		if not sim.vehicles.can_start(driving.id, sim.inventory):
			var need := int(sim.data.skills["hotwire_level"])
			if sim.skills.level("mechanics") >= need:
				line += " · no key"
				keys = "[R] hotwire   " + keys
			else:
				line += " · no key (hotwiring needs Mechanics %d)" % need
		else:
			line += " · " + ("out of gas" if float(c["fuel"]) <= 0.0 else "engine dead")
	return line + "
" + keys
