extends Control
## The preview is a small live restaurant. It uses exactly the same camera,
## mesh loader, wardrobe, lighting and shadow paths as a shift.
const UI = preload("res://scripts/atlas_ui.gd")
const Room = preload("res://scripts/iso_room.gd")
var samples: Label
var scene
var actor
var elapsed := 0.0
var goal := .68
var camera_button: Button
var caption: Label
var arrows: Array[Button] = []
var inspecting := false
var viewpoint := 0
# Fixed viewpoints let players compare the same materials across quality levels.
const VIEWS := [
	["Dining table",Vector3(1.86,1.53,3.14),Vector3(1.17,.76,2.05)],
	["Oak floor",Vector3(2.26,1.53,2.09),Vector3(1.72,.02,1.12)],
	["Coffee bar",Vector3(2.92,1.53,1.40),Vector3(2.63,.93,.26)],
	["Brick wall",Vector3(.73,1.53,1.42),Vector3(.02,1.09,.66)],
]

func _ready() -> void:
	var surface := Panel.new()
	UI.place(self,surface,Rect2(0,0,710,816))
	surface.add_theme_stylebox_override("panel",UI.box(Color("11363b"),Color("31636b"),38,2))
	UI.text(self,Rect2(38,24,258,60),"LIVE PREVIEW",17,UI.GOLD,790,HORIZONTAL_ALIGNMENT_LEFT,false,3)
	samples = UI.text(self,Rect2(326,24,340,60),"",18,Color("c4dfda"),680,HORIZONTAL_ALIGNMENT_RIGHT)
	if not Room.available():return
	scene = Room.new()
	UI.place(self,scene,Rect2(2,96,706,605))
	scene.resized.connect(inspect_surface)
	scene.lens.environment.background_color = Color("11363b")
	var cells := []
	var walls := []
	for x in 8:
		for y in 7:
			cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
			if x==0 or y==0:
				var window := (x==0 and y in [2,3,4])
				walls.append({"x":x,"y":y,"edge":"west" if x==0 else "north",
					"openingType":"window" if window else "solid",
					"wallStyleId":"exposed-brick" if x==0 else "painted-plaster"})
	walls.append({"x":0,"y":0,"edge":"north","openingType":"solid","wallStyleId":"painted-plaster"})
	scene.zoom = .97
	scene.pan = Vector3(0,-.22,0)
	scene.angle = goal
	scene.stage({"width":8,"height":7,"cells":cells,"walls":walls,"objects":[]})
	for item in [["F007",2.63,.39,0.0],["F015",.92,.27,0.0],["F048",1.27,2.22,0.0],
		["F014",1.27,2.22,0.0],["F024",1.97,.39,0.0],["F038",3.57,.54,0.0]]:
		scene.place(scene.dressing,item[0],Vector3(item[1],0,item[2]),item[3])
	actor = scene.wardrobe.new()
	scene.room.add_child(actor)
	actor.setup(scene.renderer.load_art)
	var look: Dictionary = scene.appearance.DEFAULT.duplicate()
	look.hair = 4
	look.primary = "803633"
	actor.equip(scene.wardrobe.outfit(look))
	actor.style(look)
	actor.scale = Vector3.ONE*Room.ACTOR_SCALE
	actor.position = Vector3(2.72,0,2.18)
	actor.rotation.y = .34
	caption = UI.text(self,Rect2(225,724,260,61),"Rotate the room",20,UI.PAPER,670,HORIZONTAL_ALIGNMENT_CENTER)
	for side in [-1,1]:
		var b := UI.button(self,Rect2(330+side*154,728,53,53),"",turn.bind(side))
		UI.skin(b,Color("234c51"),Color("548185"),Color("38696b"),27)
		UI.mark(b,"left" if side<0 else "right",13,13,27,UI.GOLD)
		arrows.append(b)
	camera_button = UI.button(self,Rect2(448,728,216,53),"First person",toggle_camera,20)
	camera_button.hide()
	UI.skin(camera_button,Color("234c51"),Color("7ed6c4"),Color("38696b"),27)

func turn(side: int) -> void:
	if inspecting:
		viewpoint = posmod(viewpoint+side,VIEWS.size())
		inspect_surface()
		return
	goal += PI*.25*side

func show_section(section: String) -> void:
	if not is_instance_valid(actor):return
	var quality := section == "Quality"
	if inspecting and not quality:toggle_camera()
	camera_button.visible = quality
	var center := 222 if quality else 355
	caption.position.x = center-130
	arrows[0].position.x = center-180
	arrows[1].position.x = center+127
	if inspecting:return
	# Keep the same room, angle, lighting and pose between appearance choices.
	var close := section == "Appearance"
	scene.zoom=.39*Room.ACTOR_SCALE if close else .97
	scene.pan=actor.position+Vector3.UP*Room.ACTOR_SCALE-scene.focus if close else Vector3(0,-.22,0)
	scene.refresh_camera()

func toggle_camera() -> void:
	inspecting = not inspecting
	scene.eye_level(inspecting)
	if inspecting:scene.scenery.preview_street(scene)
	scene.scenery.visible=inspecting
	camera_button.text = "Room overview" if inspecting else "First person"
	if inspecting:
		inspect_surface()
	else:
		caption.text = "Rotate the room"
		scene.lens.projection = Camera3D.PROJECTION_ORTHOGONAL
		scene.lens.keep_aspect = Camera3D.KEEP_WIDTH
		scene.lens.near = .05
		scene.refresh_camera()

func inspect_surface() -> void:
	if not inspecting:return
	var view: Array = VIEWS[viewpoint]
	caption.text = view[0]
	var lens: Camera3D = scene.lens
	lens.projection = Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	lens.near = .035
	lens.fov = 65.
	lens.position = view[1]
	lens.look_at(view[2],Vector3.UP)
	for wall in scene.walls:wall[0].visible = true
	scene.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*scene.sunlight.basis.z)

func _process(delta: float) -> void:
	if not is_instance_valid(actor):return
	elapsed += delta
	actor.pose(0,elapsed,1.0,sin(elapsed*1.9)*.8)
	if not inspecting and absf(scene.angle-goal) > .0001:
		scene.angle = lerpf(scene.angle,goal,1.0-exp(-9.0*delta))
		scene.refresh_camera()
