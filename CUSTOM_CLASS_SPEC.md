# Custom classes: spec (heavy-lift item 4)

What it is. A custom class is a user-defined entry in the class picker. It stores a layout (arm count, optional arm angles, coaxial or not), an arm length, a max prop size, motor and stack mounts, a frame mass and a base built-in class. The base class supplies the motor, prop, pack and electronics the class starts from. Defaults come from the prop size: the nearest built-in class by prop range, its arm length scaled by prop size, its mounts.

Storage. One record per class under "classes" in custom_parts.json (CustomClasses, same shared document as every custom part, same trash). Saving a class also saves ONE custom frame part (custom_<slug>_frame) carrying arm_count / arm_angles_deg / motors_per_arm; the class seeds that frame. So Build, the sim, warnings, suggestions and the MCP see an ordinary custom frame and need no special case. A plain even quad keeps no arm_count (standard M1..M4 quad).

Mass is labelled. Typed mass_g is "yours" (mass_basis user). Left blank it is derived: for a light base, base frame mass x (arms / base arms) x (arm mm / base arm mm); for a heavy (tube-arm) base, from geometry (n x (carbon tube + joint) + motor mounts + two hub plates, CustomClasses._tube_frame_mass, every constant labelled), never by scaling the X4 frame. The formula with its inputs is stored as mass_note and shown on the class screen, the editor and the frame's source line.

No limits. Refused with a reason only: fewer than 1 arm, an angle list whose length is not the arm count, NaN, arm length or mass not positive, a base class that is not built-in. Everything else is accepted and warned on by the existing checks (motor-out, odd arms, prop clearance).

Operations (command registry, all kind store, parity-tested): create_class, update_class, duplicate_class, delete_class (to the parts trash; restore_trashed_part brings it back), list_classes. create_project / set_drone_class accept a custom class id. The UI dialog calls the same ops.

Deleting. The class record goes to the trash; its frame stays. A project using the class keeps its frame, so it builds and flies as before, with the warning "Class ... is missing, geometry kept". Editing a class rewrites its frame under the same id, so projects follow the edit.

UI. The class picker gets a small "Custom class" button. Creating or editing opens an editor: fields on the left, a live 3D preview on the right drawn from the geometry (FrameModel on the MotorGeometry, one motor and a translucent prop disc per motor, so overlapping props are visible). A custom class on show also gets Edit, Duplicate and Delete. The picker draws a custom class with the same preview (no GLB). The Design Space keeps showing the base class model as a labelled stand-in for the frame (as for any custom frame); the sim draws the airframe procedurally from the geometry.

Tests (each mutation-proven, see CUSTOM_CLASS_TRACKER.md): UI == MCP files; save/reopen identical; picker lists it; hover stable on a custom hex; motor-out warning count matches arm count; delete leaves projects working with the warning; no-overlap at 1280x720; windowed screenshots.

Also fixed: the frame layout sliders now go through the op frame_regenerate_layout and the coverage scanner bans FrameLayouts.apply_layout outside src/airframe; the weight ring formats large masses in kg.
