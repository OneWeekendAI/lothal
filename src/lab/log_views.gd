class_name LogViews
extends RefCounted
## What the Studio reads out of a recorded flight, as data: the channels of one log (the Studio's chart reads) and the
## analysis of it (its report pane). The Studio screen and the MCP flight-log reads both call these.

const TIME_COLUMN := "t_s"


## The named channels with the time column, parsed by the Rust LogReader. -> LogReader's result
## {ok, reason, rows, bad_cells, columns: {name: PackedFloat64Array}}.
static func channels(path: String, picked: PackedStringArray) -> Dictionary:
	var request := PackedStringArray([TIME_COLUMN])
	request.append_array(picked)
	return LogReader.read_columns(path, request)


## The report pane's figures as plain data (FlightAnalysis, unchanged).
static func analysis_summary(analysis: FlightAnalysis) -> Dictionary:
	if analysis == null:
		return {"ok": false, "reason": "no analysis"}
	return {"ok": analysis.ok, "reason": analysis.reason, "rows": analysis.rows, "sample_rate_hz": analysis.sample_rate_hz,
		"gap": analysis.gap, "d_cost": analysis.d_cost, "d_cost_reason": analysis.d_cost_reason, "bin_hz": analysis.bin_hz,
		"frames": analysis.frames, "skipped_frames": analysis.skipped_frames, "spectrum_reason": analysis.spectrum_reason,
		"modelled_resonance_hz": analysis.modelled_resonance_hz, "harmonics": analysis.harmonics,
		"admissible": analysis.admissible, "admissibility": analysis.admissibility,
		"spectrum_mags": Array(analysis.mags)}   # the bins the Studio draws, from 0 Hz in steps of bin_hz
