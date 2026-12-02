class_name FrameSwap
extends RefCounted
## Swapping the frame from the catalog (PLAN item 8). Pure: no Node, nothing kept.
##
## Every frame is offered on every class. One with a drawing (`DesignSession.frame_document_path`) shows
## its own plates; one without keeps the class model on screen and the design says so (a callout), so
## the class's own drawing is never shown under another frame's name.


## Frames the session could swap to: [{id, name, mass_g, drawn, fits, reason}], the fitted frame excluded.
## EVERY catalog frame is offered on every class (policy: any part on any drone). `drawn` says a frame
## document draws it (the 3D shows its own plates); without one the class model stays on screen and the
## design says so. `fits` / `reason` are ClassFit's shelf note, never a refusal.
static func offerings(session: DesignSession, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var fitted := String(session.selection.get("frame", ""))
	for part in catalog.list_category("frame"):
		var id := String((part as Dictionary).get("part_id", ""))
		if id == fitted:
			continue
		var fit := ClassFit.verdict(session.drone_class, "frame", id, catalog)
		out.append({"id": id, "name": String(part.get("name", id)), "mass_g": float(part.get("mass_g", 0.0)),
			"drawn": DesignSession.frame_document_path(id) != "", "fits": bool(fit["fits"]), "reason": String(fit["reason"])})
	return out


## A line saying what a swap here does not give you. Never a reason a frame is refused.
static func why_not(session: DesignSession, _catalog: PartsCatalog) -> String:
	if not DesignSession.FRAME_DOCUMENTS.has(session.drone_class):
		return "This class's frame is moulded or ducted and has no drawing: any frame can be fitted, but the class model stays on screen and its frame cannot be edited."
	return "A frame without a drawing can be fitted too; the class model then stays on screen and says so."


## What leaving the frame costs: the edits made to it, which a swap discards (undo brings them back).
static func drops_edits(session: DesignSession, catalog: PartsCatalog) -> bool:
	return not session.frame_edit(catalog).is_empty()
