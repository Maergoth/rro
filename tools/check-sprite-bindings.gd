extends SceneTree
## Run after the Node sprite checks and a Godot --import. Pass an optional
## absolute manifest path after -- when testing a separate copy of the project.

const Floor = preload("res://scripts/restaurant_floor.gd")
const Inventory = preload("res://scripts/inventory_panel.gd")
const CLIENT := "apps/client-godot/"

var restaurant := Floor.new()
var inventory := Inventory.new()
var ids := {}
var paths := {}
var counts := {"furniture": 0, "roleItems": 0}
var rotations := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := ProjectSettings.globalize_path("res://").path_join("../../planning/sprite-manifest.json").simplify_path()
	if args.size() == 1:
		path = args[0]
	var ok := args.size() <= 1 and check_manifest(path)
	restaurant.free()
	inventory.free()
	print(JSON.stringify({"ok": ok, "checked": counts, "footprintRotations": rotations}))
	quit(0 if ok else 1)

func check_manifest(path: String) -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("schemaVersion") != 1 or not data.get("sprites") is Array or not data.get("counts") is Dictionary:
		printerr("Invalid sprite manifest at ", path)
		return false
	for entry in data.sprites:
		if not entry is Dictionary or not check_binding(entry):
			printerr("Failed binding for ", entry)
			return false
	for group in counts:
		if counts[group] == 0 or counts[group] != data.counts.get(group):
			printerr("Missing or inconsistent sprite count for ", group)
			return false
	return true

func check_binding(entry: Dictionary) -> bool:
	var id := str(entry.get("id", ""))
	var group := str(entry.get("group", ""))
	var path := str(entry.get("path", ""))
	if id.is_empty() or group not in counts or not path.begins_with(CLIENT + "assets/") or not path.ends_with(".png"):
		return false
	var key := group + "/" + id
	if ids.has(key) or paths.has(path):
		printerr("Duplicate ID or path for ", key)
		return false
	ids[key] = true
	paths[path] = true

	var texture: Texture2D
	if group == "furniture":
		if not entry.has("assetId") or not entry.get("footprint") is Dictionary:
			return false
		texture = restaurant.texture_for(entry)
		if not check_footprint(id, entry.footprint):
			return false
	else:
		if not entry.has("iconId"):
			return false
		var icon := inventory.make_icon(entry)
		if icon is TextureRect:
			texture = icon.texture
		if icon != null:
			icon.free()

	var expected := "res://" + path.trim_prefix(CLIENT)
	if texture == null or texture.resource_path != expected:
		printerr("Missing or fallback texture. Expected ", expected, ", got ", texture.resource_path if texture else "none")
		return false
	if texture.get_width() != entry.get("width") or texture.get_height() != entry.get("height"):
		printerr("Wrong imported dimensions for ", expected, ", got ", texture.get_size())
		return false
	counts[group] += 1
	return true

# Exercise the actual selection logic for every occupied cell and the surrounding
# one-cell perimeter. This checks hit testing, not the on-screen draw transform.
func check_footprint(id: String, footprint: Dictionary) -> bool:
	var size := Vector2i(int(footprint.get("width", 0)), int(footprint.get("height", 0)))
	if size.x <= 0 or size.y <= 0:
		return false
	restaurant.set_content({"furniture": [{"id": id, "width": size.x, "height": size.y}]})
	var origin := Vector2i(3, 5)
	for degrees in [0, 90, 180, 270]:
		var bounds := Rect2i(origin, size if degrees % 180 == 0 else Vector2i(size.y, size.x))
		restaurant.set_layout({"objects": [{"definitionId": id, "x": origin.x, "y": origin.y, "rotation": degrees}]})
		for y in range(origin.y - 1, bounds.end.y + 1):
			for x in range(origin.x - 1, bounds.end.x + 1):
				var cell := Vector2i(x, y)
				var hit: bool = restaurant.object_at(cell).get("definitionId") == id
				if hit != bounds.has_point(cell):
					printerr("Incorrect selection for ", id, " at ", degrees, " degrees, cell ", cell)
					return false
		rotations += 1
	return true
