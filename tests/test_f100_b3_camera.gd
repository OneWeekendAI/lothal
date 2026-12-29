class_name TestF100B3Camera
extends RefCounted
## FRAME-100 B3: the P10c prop/guard-in-camera check (angle off the lens centreline) still works on dev, and a
## PUBLISHED lens (only cam_sentera_6x_multispectral, 47 deg HFOV, Freefly docs) is used while every ESTIMATED lens
## stays out of the warning text.
##   - the published-lens sentence fails if the helper is stubbed to 0.0 (the Sentera case then says "No lens angle is published");
##   - the estimate-stays-out check fails if the helper stops filtering `estimated` (it would then quote 133 deg etc.).

static func _airframe(catalog: PartsCatalog, camera_id: String) -> AirframeModel:
	var build := Build.from_ids(catalog, "frame_5in_cinewhoop", "motor_2207_1960kv", "prop_5x43x3",
		ReferenceBuild.BATTERY_ID, Build.DEFAULT_ESC_ID, Build.DEFAULT_FC_ID, {"camera": camera_id}, null, "guard_duct_5in_cinewhoop")
	var tweaks := AssemblyTweaks.new()
	tweaks.set_mm(AssemblyTweaks.CAMERA_TILT, 0.0)
	var airframe := AirframeModel.new()
	airframe.rebuild(build, tweaks)
	return airframe


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()

	var published := catalog.get_part("cam_sentera_6x_multispectral")
	var estimated := catalog.get_part("cam_micro_analog")
	r.append(TestResult.new("f100 b3: only a published lens yields a field of view (Sentera 47, estimated micro 0)",
		is_equal_approx(CameraLensNote.published_view_width_deg(published), 47.0) and CameraLensNote.published_view_width_deg(estimated) == 0.0
		and CameraLensNote.published_view_width_deg({}) == 0.0,
		"sentera %s micro %s" % [CameraLensNote.published_view_width_deg(published), CameraLensNote.published_view_width_deg(estimated)]))

	var est_air := _airframe(catalog, "cam_micro_analog")
	var est_w := est_air.camera_view_warnings()
	r.append(TestResult.new("f100 b3: an estimated-lens camera still gets the angle-off-centre warning and no quoted field of view",
		est_w.size() == 1 and est_w[0].id == &"camera_obstruction" and float(est_w[0].values["closest_deg"]) > 0.0
		and not bool(est_w[0].values["lens_published"]) and est_w[0].message.contains("No lens angle is published for this camera")
		and not est_w[0].message.contains("133") and not est_w[0].message.contains("horizontal field of view is"),
		est_w[0].message if est_w.size() == 1 else "warnings %d" % est_w.size()))
	est_air.free()

	var pub_air := _airframe(catalog, "cam_sentera_6x_multispectral")
	var pub_w := pub_air.camera_view_warnings()
	var ok := pub_w.size() == 1 and bool(pub_w[0].values["lens_published"]) and pub_w[0].message.contains("published horizontal field of view is 47°") \
		and pub_w[0].message.contains("vertical field is not published")
	r.append(TestResult.new("f100 b3: a published-lens camera's warning quotes its 47 degree horizontal field and says the vertical is not published",
		ok, pub_w[0].message if pub_w.size() == 1 else "warnings %d" % pub_w.size()))
	if pub_w.size() == 1:
		var deg := float(pub_w[0].values["closest_deg"])
		r.append(TestResult.new("f100 b3: 'inside the published field' agrees with the angle against half the field (23.5)",
			bool(pub_w[0].values["inside_published_hfov"]) == (deg <= 23.5), "closest %.2f deg" % deg))
	pub_air.free()
	return r
