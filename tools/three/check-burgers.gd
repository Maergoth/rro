extends SceneTree
## Exercise actual Godot plate composition and in-room servings. No player data.
const Art=preload("res://scripts/menu_art.gd")
const Props=preload("res://scripts/service_props.gd")
const PassBoard=preload("res://scripts/pass_station.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(message:String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	var prop:=Props.new()
	var count:=0
	for id in ["house","smash","smokehouse","green-chile","mushroom-swiss","bean-burger","chicken-burger","lamb-burger","portobello"]:
		var seen:={}
		for mods in [[],["no-tomato"],["extra-sliced-tomato"],["side-sliced-tomato"],["cheddar","extra-bacon"],["side-onion","side-pickle"]]:
			var menu:=Art.texture(id,mods)
			var main:=Art.texture(id,mods,"","base")
			var served:=Art.texture(id,mods,"","complete")
			if not menu or not main or not served:
				fail("Missing illustration "+id);return
			if seen.has(menu):
				fail("Duplicate plate "+id);return
			seen[menu]=true
			var mesh:=prop.serving({"slot":"house","id":id,"course":"main","side":"fries","modifiers":mods})
			var bounds:=mesh.get_aabb()
			if bounds.size.y<.05 or bounds.size.x>.34 or bounds.size.z>.34:
				fail("Out of bounds "+id+str(mods)+str(bounds));return
			count+=1
	print("Checked %d open burgers on the menu, pass and 3D plates."%count)
	if DisplayServer.get_name()=="headless":
		quit();return
	root.content_scale_size=Vector2i(960,460)
	var board:=PassBoard.new()
	root.add_child(board)
	board.setup({"kind":"inspect","recipe":{"id":"house","name":"House burger","side":"Fries","burger":{"id":"house","modifiers":["extra-sliced-tomato","cheddar"]},"layout":{"main":[0,-24],"side":[19,61],"garnish":[-34,-29],"finish":"Tomato"}},"parts":[{"kind":"garnish","label":"Tomato"}]},2)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var file:=ProjectSettings.globalize_path("res://../../run/models/open-burger.png")
	if root.get_texture().get_image().save_png(file)!=OK:
		fail("Could not write pass preview");return
	quit()
