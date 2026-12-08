class_name RoomHost
extends Control
## The rooms, and the rules for entering and leaving them (labs-and-sim.md §1).
##
## This holds everything that used to live in `DesignApp` except the tab bar itself: Lab, the four
## benches, Studio, Sim, and the two stores every room touches. A shell decides
## how the builder ASKS for a room — eight tabs, or a dropdown and a Lab/Sim toggle — and this
## decides what actually happens when they do.
##
## **Extracted so there is exactly one owner of "no room is left running".** The rule is not
## expressible as a convention: it is `_close_rooms()` freeing an instance immediately, and every
## room that could have drained a pack writing its consequence back on the way out. Two shells each
## with their own copy would be two things that could leave a Powertrain turning behind a screen
## nobody is looking at, and the only evidence would be a battery that was wrong later. So the new
## shell does not reimplement any of this — it embeds one of these.
##
## The important behaviour, unchanged from where it was written:
##
## **Sim does not exist while you are in Lab.** It is instantiated when entered and FREED when
## left — not hidden, not paused. A paused node still holds a chase camera, a DroneAudio bus and a
## HUD CanvasLayer, and a flag saying it is idle is something that can rot. A freed instance cannot.
##
## **Lab persists.** It is cheap — no integrator lives in it — and the frame you chose should still
## be chosen when you walk back from the field. This is labs-and-sim.md §4's boundary: the build
## crosses from Lab to Sim, and nothing crosses back except consequences.
##
## Consequence worth naming: because Sim is rebuilt on entry, a lap in progress does not survive a
## trip to the garage. That is the intended reading — you landed and walked away.

const SIM_SCENE := "res://src/scenes/main.tscn"

var lab: LabScreen
## The flight simulation, or null whenever Lab is showing. Null IS the assertion — see above.
var sim: Node = null
## THE BENCHES AND STUDIO ARE NOT ROOMS ANY MORE (M15): the thrust stand, ESC bench and frame bench are Bench tabs of the
## Motor, ESC and Frame sheets, and Studio is the Flights drawer, all over the Design Space. Nothing here holds one.
## THERE IS NO FIELD EDITOR HERE ANY MORE (F11), and its absence is the slice.
##
## Laying out a course was a ROOM — a door off the Rooms menu, a screen of its own, a second
## viewport, its own copy of "which course is open". F10 made the field a SYSTEM on the dock, and
## F11 moved the authoring into it: `FieldSystem` is built once by `DesignApp` and shown with its
## icon, so there is nothing here to open and nothing to free. What used to be this room's one
## unusual property — that it costs no charge, because nothing in it turns — is unchanged and is
## now a property of a system rather than of a door.
## The courses that have been laid out, and which one is flown. Held here for the same reason
## `pack_charge` is: two rooms touch it — the editor writes it and the field reads it — and one
## instance within a session is what stops the door from handing over a stale copy.
##
## LOADED IN `_init`, NOT HERE, and that is not a style choice — see the block comment there. The
## order these two are built in is load-bearing, and a `:=` initialiser hides that order inside the
## order two `var` lines happen to sit in.
var course_library: CourseLibrary
## The PLACES those courses are laid out in — the ground, the obstacles and the elevation. Held
## beside the courses and for the same reason: two rooms touch it, and one instance within a
## session is what stops the door from handing over a stale copy.
var site_library: SiteLibrary
## The WEATHER those places are flown in — the wind, the gustiness and the temperature. Held beside
## the sites and for the same reason: the field editor switches it and the garage reads it, and two
## copies would be two opinions.
##
## LOADED IN `_init`, NOT HERE, like the two above, and for the same load-bearing reason — see the
## block comment there.
var conditions_library: ConditionsLibrary
## How much charge is in each pack right now. Loaded once on startup and held here rather than in
## any one room, because it is the one piece of state every room touches: two benches and the
## field all drain it, and Lab is where it gets charged back up. It is saved whenever a room that
## could have changed it is closed.
var pack_charge: PackCharge

## How much of the top of the screen the SHELL has already covered — the old tab bar's height, or
## zero for a shell whose chrome floats. Lab and every Control room are inset below it; Sim is told
## about it rather than inset, because it is a Node3D scene that owns the whole window and draws its
## own panel underneath.
##
## A property rather than a constant because it is the one thing about the rooms that genuinely
## differs between the two shells, and the alternative — each shell laying out the rooms itself —
## is how the lifecycle rules would end up duplicated again by a slower route.
var top_inset := 0.0:
	set(value):
		top_inset = value
		if _host != null:
			_host.offset_top = value
		if sim != null:
			sim.ui_top_inset = value

## Emitted whenever the room changed, so a shell can restyle whatever it uses to show which room
## you are in without this file knowing whether that is a row of buttons or a two-state toggle.
signal room_changed

var _host: Control
var _showing_lab := true


func _init(p_catalog: PartsCatalog = null, p_tweaks: AssemblyTweaks = null,
		p_pack_charge: PackCharge = null) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_PASS

	# ---------------------------------------------------------------------------
	# THE MIGRATION RUNS FIRST. THIS ORDER IS THE FEATURE.
	# ---------------------------------------------------------------------------
	#
	# `SiteLibrary.migrate_courses()` REWRITES `courses.json` — it is what puts a `site_id` into
	# every record of a v1 file. So a CourseLibrary loaded before it runs is loaded from the old
	# document: every course comes back with no site id, reads as the default field, and the garage
	# quotes sea-level air at a builder who typed 3500 m. It does not even stop there — the first
	# edit in the field editor would save that `default_site` back over the migrated pointer and
	# orphan the site the migration had just made, losing the elevation for good.
	#
	# Both used to be `var x := …` initialisers, which run in DECLARATION order, and the comment on
	# them claimed this order while the declarations had the opposite one. Two lines that must
	# happen in a particular order are written here, in that order, where the order is visible.
	site_library = SiteLibrary.migrate_courses()
	course_library = CourseLibrary.load_from()

	# AND THE ABSORPTION RUNS AFTER THE MIGRATION, for the same reason the migration runs before
	# the courses: it drains the slot the migration fills. Run first, it would find nothing parked
	# on a v1 install, and a builder who typed 35 C into a v1 course would walk into the garage
	# reading 15 C — the typed fact lost silently on the one launch that was supposed to rescue it.
	#
	# The two files are written only when something actually moved. Saving unconditionally here
	# would rewrite `sites.json` and `conditions.json` on every launch for ever, which is exactly
	# the quiet rewrite of a builder's own file that the byte-identity checks exist to prevent.
	conditions_library = ConditionsLibrary.load_from()
	var field := OpCtx.new()
	field.courses = course_library
	field.sites = site_library
	field.conditions = conditions_library
	var absorbed := Ops.run("absorb_parked_temperatures", field)
	if not absorbed["ok"]:
		push_warning(String(absorbed["error"]))

	pack_charge = p_pack_charge if p_pack_charge != null else PackCharge.load_from()

	# Lab's Controls go in a host inset below whatever chrome the shell draws. Sim is added as a
	# direct child instead, because it is a Node3D scene carrying its own cameras and its own HUD
	# layer and has no business inside a Control layout.
	_host = Control.new()
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_host.anchor_right = 1.0
	_host.anchor_bottom = 1.0
	_host.offset_top = top_inset
	add_child(_host)

	lab = LabScreen.new(
		p_catalog if p_catalog != null else catalog_for_lab(), p_tweaks, pack_charge)
	# The garage quotes its numbers in the air of the course that is selected to be flown. Set here
	# rather than read by Lab, so there is one owner of the library and one reader of it.
	lab.air = air_of_selected_course()
	# The weather those numbers are quoted under, set the same way and for the same reason as
	# `air` above — the selected conditions, not a bare default, from the first frame Lab draws.
	lab.wind_mps = conditions_library.selected().wind_speed_mps
	lab.conditions_name = conditions_library.selected().conditions_name
	_host.add_child(lab)


## The air the garage quotes its numbers in: the air of the PLACE the selected course is laid out
## in (design §3.1). Not the course's — a course has no air to give any more, and it never should
## have had one — and emphatically not a hard-coded standard, which reads identically on a fresh
## install and is wrong for everybody who has typed an elevation.
##
## A course pointing at a site that is not there falls back to the selected site rather than to
## standard air, on the same rule: the builder is somewhere, and the nearest true answer to where
## is where they are.
##
## THE TEMPERATURE COMES FROM THE SELECTED CONDITIONS, not from the site, and not from a hard-coded
## standard — the second of which reads identically on a fresh install and is wrong for everybody
## who has switched to a hot day. `compose` handles a null on either side as the standard half.
func air_of_selected_course() -> AirDensity:
	return AirDensity.compose(site_of_selected_course(), conditions_library.selected())


## The place the selected course is laid out in — where the builder is. Split out of
## `air_of_selected_course()` because the absorption in `_init` needs the same answer before there
## is any air to ask for, and two spellings of "where are we" is how the two would come to disagree.
func site_of_selected_course() -> Site:
	var course := course_library.selected()
	var where: Site = null
	if course != null:
		where = site_library.site(course.site_id)
	return where if where != null else site_library.selected()


func catalog_for_lab() -> PartsCatalog:
	return PartsCatalog.load_with_custom()


func showing_lab() -> bool:
	return _showing_lab


## Back to the garage. Whatever was running is removed from the tree and freed immediately rather
## than queue_free()'d, so that "the flight loop has stopped" is true the moment this returns
## instead of at the end of the frame — which is also what makes it testable synchronously.
func show_lab() -> void:
	_close_rooms()
	_showing_lab = true
	lab.visible = true
	room_changed.emit()


## Out to the field, flying what the garage built. The scene is instantiated fresh, handed
## Lab's selection, and only THEN added to the tree — the hand-over has to land before _ready
## runs, or the flight scene would spend a moment on a different aircraft and rebuild.
##
## This is the build crossing the boundary (labs-and-sim.md §4), and it is the whole point of
## the door: pick the 7" frame in the garage and the airframe in the field is a 7", because
## both rooms generate it from the same Build rather than each drawing their own.
func show_sim(session_build: Build = null, session_selection: Dictionary = {}, session_class: String = "") -> void:
	_close_rooms()
	if sim == null:
		sim = load(SIM_SCENE).instantiate()
		sim.initial_selection = session_selection.duplicate(true) if not session_selection.is_empty() else lab.selection()
		# The Design Space's own Build, when there is one: Sim flies THIS object rather than
		# rebuilding from ids (which drops class, tweaks and anything the rails cannot hold).
		sim.initial_build = session_build
		# And its class, so the field draws the Design Space's model for it (SimDroneModel).
		sim.initial_drone_class = session_class
		sim.initial_frame_edit = lab.frame_edit()
		# And the drawing itself, so the field draws the plates the garage drew. Without it a saved
		# 3" drawing flew its own mass and arm but stood on screen as a generic plate from specs.
		sim.initial_frame_document = lab.frame_document
		_unplug_for(sim.initial_selection)
		# Handed over rather than loaded by Sim, so both rooms are looking at ONE set of packs
		# within a session. Sim drains it and writes back on landing; it authors nothing else.
		sim.pack_charge = pack_charge
		# The field crosses the door the same way the build does, and in the same direction only.
		# Handed over rather than re-loaded so a course laid out next door is the course you fly
		# without a trip through the file; Sim reads it and never writes it (labs-and-sim.md §4).
		sim.course_library = course_library
		# And the places those courses are in, for the same reason: the ground the aircraft can
		# crash into is the terrain the editor next door authored, not a second copy read off
		# disk before the save. Handed over BEFORE adopt_selected_course(), which resolves the
		# open course's site through it.
		sim.site_library = site_library
		# AND THE WEATHER, across the same door and for the same reason. Sim used to do
		# `ConditionsLibrary.load_from()` in its own `_ready` — a second copy read off disk before
		# the save, which is the thing the comment four lines up forbids in as many words. It was
		# safe only because every weather edit saves synchronously; that is a property of the
		# Field room today, not a guarantee, and it is exactly the seam an unpersisted piece of
		# weather state falls through. Handed over BEFORE `adopt_selected_course()`, which reads
		# the selected conditions into the lap key.
		sim.conditions_library = conditions_library
		sim.adopt_selected_course()
		# Sim is a direct child rather than living in `_host`, so nothing insets it below the
		# shell's chrome the way Lab is inset. Its panel is told how much room that chrome takes
		# instead.
		sim.ui_top_inset = top_inset
		add_child(sim)
	_showing_lab = false
	lab.visible = false
	room_changed.emit()


## The three lines every Control room repeats on the way in. Collected because they are one step —
## "this room is now the room you are in" — and a room that was added to the tree without Lab being
## hidden would draw over the garage rather than replacing it.
func _enter_room(room: Control) -> void:
	_host.add_child(room)
	_showing_lab = false
	lab.visible = false
	room_changed.emit()


## Takes the pack this room is about to use off the charger. A pack cannot be plugged in and
## under load at once, and — the part that actually bites — every one of these rooms snapshots
## the pack on the way in and writes it back on the way out, so a charger still running into one
## of them has its whole contribution overwritten when you come back. Charging a pack you are
## NOT taking with you carries on untouched.
func _unplug_for(selection: Dictionary) -> void:
	if lab == null or lab.charge_panel == null:
		return
	if lab.charge_panel.release(str(selection.get("battery", ""))):
		pack_charge.save()


## Tears down whichever room is currently running. Freed immediately rather than
## queue_free()'d, so "the loop has stopped" is true the moment this returns instead of at the
## end of the frame — which is also what makes it testable synchronously.
## Every room that could have drained a pack writes its consequence back on the way out, and the
## store is saved once. Collected here rather than inside each room because the write-back is a
## property of LEAVING, and a room that saved on its own could only do it by guessing when it was
## about to be freed.
func _close_rooms() -> void:
	if sim != null:
		sim.persist_pack_charge()
		remove_child(sim)
		sim.free()
		sim = null
	# Only when a room actually changed something. Opening a bench and walking straight back out
	# must not rewrite the file — see PackCharge._dirty.
	if pack_charge.has_unsaved_changes():
		pack_charge.save()
