extends Control
## The preview is a small live restaurant. It uses exactly the same camera,
## mesh loader, wardrobe, lighting and shadow paths as a shift.
const UI = preload("res://scripts/atlas_ui.gd")
const EYE:float=preload("res://scripts/world_scale.gd").EYE
const Room = preload("res://scripts/iso_room.gd")
var samples: Label
var scene
var actor
var elapsed := 0.0
var caption: Label
var arrows: Array[Button] = []
var appearance := false
var portrait := false
var viewpoint := 0
# Fixed viewpoints let players compare the same materials across quality levels.
const VIEWS := [
	["Dining table",Vector3(1.86,EYE,3.14),Vector3(1.17,.76,2.05)],
	["Oak floor",Vector3(2.26,EYE,2.09),Vector3(1.72,.02,1.12)],
	["Coffee bar",Vector3(2.92,EYE,1.40),Vector3(2.63,1.115,.26)],
	["Brick wall",Vector3(.73,EYE,1.42),Vector3(.02,1.09,.66)],
]

func _ready() -> void:
	var surface := Panel.new()
	UI.place(self,surface,Rect2(0,0,710,816))
	surface.add_theme_stylebox_override("panel",UI.box(Color("11363b"),Color("31636b"),38,2))
	UI.text(self,Rect2(164,24,161,60),"LIVE PREVIEW",16,UI.GOLD,790,HORIZONTAL_ALIGNMENT_LEFT,false,2)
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
	# Hang the preview's lamp through the same placement path as a shift.
	var pendant:={"definitionId":"pendants","id":"lamp","x":1.54,"y":3.94,"rotation":0}
	scene.stage({"width":8,"height":7,"cells":cells,"walls":walls,"objects":[pendant]})
	for item in [["F007",2.63,.39,0.0],["F015",.92,.27,0.0],["F048",1.27,2.22,0.0],
		["F024",1.97,.39,0.0],["F038",3.57,.54,0.0]]:
		var id:String=scene.library.index[item[0]].id
		scene.place_furniture(scene.dressing,id,Vector3(item[1],0,item[2]),{}).rotation.y=item[3]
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
	caption = UI.text(self,Rect2(225,724,260,61),"",20,UI.PAPER,670,HORIZONTAL_ALIGNMENT_CENTER)
	for side in [-1,1]:
		var b := UI.button(self,Rect2(330+side*154,728,53,53),"",turn.bind(side))
		UI.skin(b,Color("234c51"),Color("548185"),Color("38696b"),27)
		UI.mark(b,"left" if side<0 else "right",13,13,27,UI.GOLD)
		arrows.append(b)
	scene.eye_level(true)
	scene.scenery.preview_street(scene)
	scene.scenery.visible=true
	inspect_surface()

func turn(side: int) -> void:
	viewpoint = posmod(viewpoint+side,VIEWS.size())
	inspect_surface()

func show_section(section: String) -> void:
	if not is_instance_valid(actor):return
	portrait = section=="Characters"
	appearance = portrait or section=="Appearance"
	for arrow in arrows:arrow.visible=not appearance
	inspect_surface()

func inspect_surface() -> void:
	if not is_instance_valid(caption):return
	var view: Array = ["Uniform",Vector3(3.17,EYE,3.79),Vector3(2.72,EYE-.31,2.18)] if appearance else VIEWS[viewpoint]
	# Frame the face and shoulders closely enough to see the weave and
	# pigment even in the half-width preview at 720p.
	if portrait:view=["Characters",Vector3(2.86,EYE-.04,3.15),Vector3(2.72,EYE-.135,2.18)]
	caption.text = view[0]
	var lens: Camera3D = scene.lens
	lens.projection = Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	lens.near = .035
	lens.fov = 45. if appearance else 65.
	lens.position = view[1]
	lens.look_at(view[2],Vector3.UP)
	for wall in scene.walls:wall[0].visible = true
	scene.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*scene.sunlight.basis.z)

func _process(delta: float) -> void:
	if not is_instance_valid(actor):return
	elapsed += delta
	actor.pose(0,elapsed,1.0,sin(elapsed*1.9)*.8)
