extends "measure-assets.gd"
## Headless geometry inspection. Share the catalog traversal with the surface
## audit, then replace raw furniture bounds with the real placement transforms.
const Ruler=preload("yardstick.gd")
const Guide=preload("res://scripts/world_scale.gd")
const StreetPlayers=preload("res://scripts/street_players.gd")
const Worktops=preload("res://scripts/worktop_base.gd")
const Actor=preload("res://runtime3d/wardrobe.gd")
const Walk=preload("res://scripts/local_walk.gd")
var actors:Array=[]
var placed:Dictionary={}

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	run.call_deferred()

func players(view:Room,ruler:MeshInstance3D) -> void:
	assert(is_equal_approx(Guide.ACTOR,StreetPlayers.ACTOR_SCALE))
	assert(is_equal_approx(Guide.ACTOR,view.ACTOR_SCALE))
	assert(is_equal_approx(Walk.EYE,Guide.EYE))
	var actor:=Actor.new()
	view.room.add_child(actor)
	actor.setup(studio.load_art)
	actor.scale=Vector3.ONE*view.ACTOR_SCALE
	actor.position=ruler.position+Vector3(.45,0,0)
	# Each face, both builds, and every shoe in circulation. Use a shaved
	# head for the anatomical height and repeat in each original haircut.
	for i in Actor.HEADS.size():
		for haircut in [10,i+int(i>=10)]:
			var look:=Actor.Appearance.DEFAULT.duplicate()
			look.head=i
			look.hair=haircut
			look.shoes=i%Actor.SHOES.size()
			look.broad=bool(i%2)
			var ready:=actor.equip(Actor.outfit(look))
			assert(ready)
			actor.style(look)
			actor.pose(0,0.)
			var h:=Ruler.body(actor)
			var eyes:=Ruler.eye(actor)
			assert(absf(h.x)<.025 and h.y>=1.72 and h.y<2.05,str([i,haircut,h]))
			assert(absf(eyes-Guide.EYE)<.02)
			StreetPlayers.sit(actor,Guide.DINING_SURFACE)
			var seated:=Ruler.eye(actor)
			assert(absf(seated-Guide.DINING_EYE)<.02)
			actors.append({"face":Actor.HEADS[i],"cut":"shaved" if haircut==10 else Actor.HAIR[i],
				"feet":h.x,"top":h.y,"eyes":eyes,"seated":seated})
	actor.free()

func tree(id:String,node:Node3D) -> void:
	super.tree(id,node)
	if id.begins_with("home/") and node.has_meta("seat_height"):
		var seat:float=node.get_meta("seat_height")
		var row:Dictionary=records.back()
		placed[id]={"span":row.span,"seat":seat,"seated":seat+Guide.SEATED_RISE}

# Use the broad horizontal plane in the working band for models with no
# named socket. This excludes risers, legs, taps, vertical backs and signs.
func horizontal(node:Node3D,pose:Transform3D,levels:Dictionary) -> void:
	pose*=node.transform
	if node is MeshInstance3D and node.mesh:
		var faces:PackedVector3Array=node.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var a:=pose*faces[i]
			if a.y<.7 or a.y>1.:continue
			var b:=pose*faces[i+1]
			var c:=pose*faces[i+2]
			if absf(a.y-b.y)>.002 or absf(a.y-c.y)>.002:continue
			var area:=(c-a).cross(b-a).y*.5
			if area<.000002:continue
			var mm:=roundi((a.y+b.y+c.y)*1000./3.)
			levels[mm]=float(levels.get(mm,0.))+area
	for child in node.get_children():
		if child is Node3D:horizontal(child,pose,levels)

func surface(model:Node3D,low:int,high:int) -> float:
	var levels:={}
	horizontal(model,Transform3D.IDENTITY,levels)
	var best_area:=.035
	var work:=0.
	for mm in levels:
		if mm>=low and mm<=high and levels[mm]>best_area:
			best_area=levels[mm]
			work=mm*.001
	return work

func fixtures(view:Room) -> void:
	for entry in view.library.data.models:
		if not str(entry.key).begins_with("F"):continue
		for seat in entry.get("seats",[]):
			assert(is_equal_approx(float(seat.surface)*.5,Guide.DINING_SURFACE),entry.key)
		var variant:={"variant":"alternate" if entry.code!=entry.key else "standard"}
		var model:=view.place_furniture(view.dressing,entry.id,Vector3.ZERO,variant)
		var sample:=Sample.new()
		sample.collect(model)
		var row:={"span":[sample.box.size.x,sample.box.size.y,sample.box.size.z],"base":sample.box.position.y}
		if model.has_meta("hanger"):
			assert(row.base>=1.88 and absf(sample.box.end.y-Room.WALL_HEIGHT)<.001,str([entry.id,sample.box]))
			row.ceiling=true
			Room.center_furniture(model,Vector3(2,0,3))
			assert(absf(model.position.y+float(entry.max[2])-Room.WALL_HEIGHT)<.001)
		var rise:=Worktops.rise(entry.id)
		if rise:
			var floor:=sample.box.position.y
			assert(absf(floor)<.004 and model.has_node("ToeKick"),str([entry.id,floor]))
			row.rise=rise
			# Check the actual hot line and pass sockets, including the
			# alternate finish. Moving an editor ghost must preserve height.
			model.rotation.y=PI*.5
			Room.center_furniture(model,Vector3(2,0,3))
			Room.center_furniture(model,Vector3(3,0,2))
			assert(is_equal_approx(model.position.y,rise))
			if view.grill.capacity(model):
				for j in view.grill.capacity(model):
					var stove:float=view.grill.center(model,j+1).y
					assert(absf(stove-.875)<.001,entry.key)
					row.work=stove
			elif entry.get("passSlots",[]):
				var slot:Array=entry.passSlots[0]
				var deck:=model.to_global(Vector3(slot[0],slot[1],slot[2])).y
				assert(absf(deck-.88)<.002,str([entry.id,deck]))
				row.work=deck
			else:
				row.work=surface(model,840,930)
				assert(row.work>0.,entry.key+" has no reachable counter")
		elif entry.get("seats",[]).size()>=2:
			row.work=surface(model,730,780)
			assert(row.work>0.,entry.key+" has no dining top")
		placed[entry.key]=row
		model.free()

func run() -> void:
	Engine.set_meta("rro_video",{"surfaces":3,"characters":3})
	var folder:=OS.get_cmdline_user_args()[0]
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("definitions.json")))
	var view:=Room.new()
	root.add_child(view)
	studio.shaders()
	var ruler:=Ruler.new().model()
	view.room.add_child(ruler)
	var bounds:=ruler.get_aabb()
	var unit:=bounds.size.y
	assert(is_zero_approx(bounds.position.y) and absf(unit-.9144)<.000001)
	var doc:=GLTFDocument.new()
	var data:=GLTFState.new()
	if doc.append_from_scene(ruler,data)!=OK or doc.write_to_filesystem(data,folder.path_join("yardstick.glb"))!=OK:
		push_error("Could not export the measuring stick")
		quit(1)
		return
	var restored:=Library.geometry(folder.path_join("yardstick.glb"))
	var test:=Sample.new()
	test.collect(restored)
	assert(absf(test.box.size.y-unit)<.000001)
	restored.free()
	players(view,ruler)
	fixtures(view)
	var count:=placed.size()
	view.free()
	library=Library.new()
	packed()
	yard()
	streets()
	interiors(catalog)
	studio.free()
	var result:={}
	for item:Dictionary in records:
		var key:String=item.key
		assert(not result.has(key))
		result[key]=placed.get(key,{"span":item.span})
	var file:=FileAccess.open(folder.path_join("measurements.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"yard":unit,"actors":actors,"models":result}))
	file.close()
	print("Measured ",actors.size()," player looks, ",count," restaurant placements and ",result.size()," total model records.")
	quit()
