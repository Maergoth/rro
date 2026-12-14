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

func _ready() -> void:
	var surface := Panel.new()
	UI.place(self,surface,Rect2(0,0,710,816))
	surface.add_theme_stylebox_override("panel",UI.box(Color("11363b"),Color("31636b"),38,2))
	UI.text(self,Rect2(38,24,258,60),"LIVE PREVIEW",17,UI.GOLD,790,HORIZONTAL_ALIGNMENT_LEFT,false,3)
	samples = UI.text(self,Rect2(326,24,340,60),"",18,Color("c4dfda"),680,HORIZONTAL_ALIGNMENT_RIGHT)
	if not Room.available():return
	scene = Room.new()
	UI.place(self,scene,Rect2(2,96,706,605))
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
	actor.position = Vector3(2.72,0,2.18)
	actor.rotation.y = .34
	UI.text(self,Rect2(95,724,520,61),"Rotate the room",20,UI.PAPER,670,HORIZONTAL_ALIGNMENT_CENTER)
	for side in [-1,1]:
		var b := UI.button(self,Rect2(330+side*154,728,53,53),"",turn.bind(side))
		UI.skin(b,Color("234c51"),Color("548185"),Color("38696b"),27)
		UI.mark(b,"left" if side<0 else "right",13,13,27,UI.GOLD)

func turn(side: int) -> void:
	goal += PI*.25*side

func focus_actor(close: bool) -> void:
	if not is_instance_valid(actor):return
	# Keep the same room, angle, lighting and pose between appearance choices.
	scene.zoom=.39 if close else .97
	scene.pan=actor.position+Vector3.UP-scene.focus if close else Vector3(0,-.22,0)
	scene.refresh_camera()

func _process(delta: float) -> void:
	if not is_instance_valid(actor):return
	elapsed += delta
	actor.pose(0,elapsed,1.0,sin(elapsed*1.9)*.8)
	if absf(scene.angle-goal) > .0001:
		scene.angle = lerpf(scene.angle,goal,1.0-exp(-9.0*delta))
		scene.refresh_camera()
