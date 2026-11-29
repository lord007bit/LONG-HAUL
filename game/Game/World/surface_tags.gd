class_name SurfaceTags
extends RefCounted
## Resolves the tyre-model surface of a physics collider. Sources, in order:
##  1. meta "surface" on the collider (procedural test track);
##  2. meta "extras"["surface"] on the collider (glTF custom property);
##  3. the same on its parent: a Blender object exported with the -col hint
##     becomes MeshInstance3D (with the extras) + StaticBody3D child (the
##     collider the wheel ray hits), verified in test_import_hints.

const DEFAULT: StringName = &"asphalt_dry"


static func surface_of(collider: Object, fallback: StringName = DEFAULT) -> StringName:
	if collider == null:
		return fallback
	var s: StringName = _from(collider)
	if s == &"" and collider is Node:
		var parent: Node = (collider as Node).get_parent()
		if parent != null:
			s = _from(parent)
	return s if s != &"" else fallback


static func _from(o: Object) -> StringName:
	if o.has_meta(&"surface"):
		return StringName(str(o.get_meta(&"surface")))
	if o.has_meta(&"extras"):
		var extras: Variant = o.get_meta(&"extras")
		if extras is Dictionary and (extras as Dictionary).has("surface"):
			return StringName(str((extras as Dictionary)["surface"]))
	return &""
