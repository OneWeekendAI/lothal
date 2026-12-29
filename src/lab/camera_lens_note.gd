class_name CameraLensNote
extends RefCounted
## The one place the camera-obstruction warning may read a lens angle (FRAME-100 B3).
##
## CameraView and AirframeModel must never read a field of view (tests/test_camera_view.gd scans them): nearly every
## catalogue lens is an ESTIMATE. A lens whose `estimated` flag is false is a PUBLISHED figure with a cited source
## (today only cam_sentera_6x_multispectral: 47 deg HFOV, Freefly docs page for the Sentera 6X, cited in the part's `source`).
## This helper returns that published horizontal field of view, and 0.0 for every estimated or missing lens, so an
## estimate can never reach a warning through it.

## Published horizontal field of view in degrees, or 0.0 when the camera's lens is estimated, missing or unusable.
static func published_view_width_deg(camera_part: Dictionary) -> float:
	if camera_part.is_empty():
		return 0.0
	var lens := FpvLens.from_part(camera_part)
	if bool(lens["is_default"]) or bool(lens["estimated"]):
		return 0.0
	return float(lens["hfov_deg"])
