extends SceneTree
## Exercise both finishes of every footprint through the same placement,
## seating, service and host paths used by a shift. No server or saves.
const Room=preload("res://scripts/iso_room.gd")
const Tables=preload("res://scripts/dining_tables.gd")
const Escort=preload("res://scripts/host_escort.gd")
const Finish=preload("res://scripts/home_finish.gd")
var view:=Room.new()
var failures:=[]

class HostDesk extends Control:
	var game=self
	var realtime=self
	var latest_snapshot:Dictionary
	var current_floor:Dictionary
	var task_id:="seating"
	var current_shift_id:="shift"
	var phase:=0
	var turn_away:Button
	var waiting:=false
	var command:=""
	var sent:=[]
	func return_ticket() -> void:pass
	func send_command(kind,shift,payload) -> String:
		sent.append([kind,shift,payload])
		return "lead-request"

func _check_choice(layout:Dictionary) -> void:
	var desk:=HostDesk.new()
	root.add_child(desk)
	desk.current_floor={"iso":view}
	var a:={"tableObjectId":layout.objects[0].id,"label":"T1","sectionIndex":0,"serverName":"Erin","blocked":false}
	var b:={"tableObjectId":layout.objects[1].id,"label":"T2","sectionIndex":1,"serverName":"Sol","blocked":false}
	desk.latest_snapshot={"layout":layout,"hostStand":{"floorTables":[a,b]}}
	var host:=Escort.new()
	desk.add_child(host)
	var plan:={"guests":5,"choices":[{"table":"T1+T2","members":[a,b],"capacity":5,"code":-55}]}
	host.setup(desk,{"challenge":{"seating":plan},"partyId":"party","context":{}})
	await process_frame
	var button:Button=host.choices[0]
	if button.text.contains("Blocked") or not button.tooltip_text.contains("Erin"):failures.append("Missing section details")
	var marked:=b.duplicate()
	marked.blocked=true
	desk.latest_snapshot.hostStand.floorTables=[a,marked]
	host.refresh_floor()
	await process_frame
	if not button.text.contains("Blocked") or not button.tooltip_text.contains("Sol   ·   Blocked") or button.disabled:
		failures.append("Mark on second table must be visible and advisory")
	if not button.has_focus() or not host.table_buttons.has(b.tableObjectId):failures.append("Lost focus or map hit target on refresh")
	button.pressed.emit()
	if desk.sent!=[["task.action","shift",{"taskId":"seating","phase":0,"escort":"lead","tableCode":-55}]]:
		failures.append("Marked choice must still submit the original combined table code")
	desk.free()

func _initialize() -> void:
	run.call_deferred()

func _surface(model:Node3D) -> PackedVector3Array:
	# Sample actual triangles, including the imported banquette, so a return
	# of the split tabletop fails even if catalog heights haven't changed.
	var meshes:=model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D:meshes.append(model)
	var triangles:=PackedVector3Array()
	for node in meshes:
		if node.name.begins_with("Setting-"):continue
		var faces:PackedVector3Array=node.mesh.get_faces()
		var local:Transform3D=model.global_transform.affine_inverse()*node.global_transform
		for i in range(0,faces.size(),3):
			var a:=local*faces[i]
			var b:=local*faces[i+1]
			var c:=local*faces[i+2]
			if absf(a.y-.748)<.003 and absf(b.y-.748)<.003 and absf(c.y-.748)<.003:
				triangles.append_array(PackedVector3Array([a,b,c]))
	return triangles

func _supported(faces:PackedVector3Array,p:Vector3,label:String) -> void:
	for j in range(0,faces.size(),3):
		if Geometry3D.ray_intersects_triangle(p+Vector3.UP,Vector3.DOWN,faces[j],faces[j+1],faces[j+2])!=null:return
	failures.append(label+" floats at "+str(p))

func _check_rails(obj:Dictionary,model:Node3D,entry:Dictionary) -> void:
	# Sample the actual occupied set, including loose chairs slid out to
	# their seated positions. The grid centre is independent of the art.
	var width:=float(entry.footprint[0])
	var span:=Vector2(2,width) if obj.rotation%180 else Vector2(width,2)
	var center:=(Vector2(obj.x,obj.y)+span*.5)*.5
	var front:=Vector3.BACK.rotated(Vector3.UP,model.rotation.y)
	var limit:=0.
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var local:=model.transform*model.global_transform.affine_inverse()*part.global_transform
		var bounds:=part.get_aabb()
		for i in 8:
			var point:Vector3=local*bounds.get_endpoint(i)
			limit=maxf(limit,absf(front.dot(point-Vector3(center.x,0,center.y))))
	if limit>.671:failures.append(obj.id+" intrudes into aisle at "+str(limit))

func _check_finishes() -> void:
	var art:=view.interiors
	art._shelf(Vector3.ZERO,0.)
	art._sconce(Vector3.ZERO,0.)
	art._prep(art.high)
	var paint:ShaderMaterial=art.fixture_paint
	var required:={
		"Shelf":[Finish.ALLOY,Finish.ENAMEL],"Seasoning":[Finish.CLOTH,Finish.ENAMEL,Finish.ALLOY],
		"Sconce":[Finish.ALLOY,Finish.ENAMEL],"Pendant-"+art.ENAMEL:[Finish.ENAMEL,Finish.ALLOY],
		"Setting-table-round-8":[Finish.WOOD,Finish.ENAMEL,Finish.CLOTH,Finish.ALLOY],
		"Setting-single":[Finish.CLOTH,Finish.ALLOY]
	}
	for key in required:
		var mesh:Mesh=art.meshes.get(key)
		if not mesh or mesh.get_surface_count()!=1 or mesh.surface_get_material(0)!=paint:
			failures.append("Missing shared single draw for "+key)
			continue
		var codes:={}
		for uv:Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:codes[roundi(uv.x)]=true
		for code in required[key]:
			if not codes.has(code):failures.append("Missing finish %d on %s"%[code,key])
	var original:Dictionary=Engine.get_meta("rro_video",{})
	for tier in [0,1,2,3,0]:
		Engine.set_meta("rro_video",original.merged({"surfaces":tier},true))
		view.refresh_lighting()
		if art.fixture_paint!=paint or paint.get_shader_parameter("quality")!=tier:
			failures.append("Stale furnishing quality at tier "+str(tier))
		for page in ["timber","steel","woven","glazed"]:
			var expected:Texture2D=view.library.relief.load_map(page) if tier else null
			if paint.get_shader_parameter(page)!=expected:failures.append("Incorrect "+page+" on settings")
	Engine.set_meta("rro_video",original)
	view.refresh_lighting()

func run() -> void:
	view.playable=true
	root.add_child(view)
	view.size=Vector2(1280,720)
	var objects:=[]
	for variant in ["standard","alternate"]:
		for shape in ["round","square"]:
			for count in range(2,9):
				var sku:="table-%s-%d"%[shape,count]
				if Tables.catalog_icon(sku)==null:failures.append("Missing icon for "+sku)
				objects.append({"id":sku+variant,"definitionId":sku,"variant":variant,"rotation":90*(count%4)})
		objects.append({"id":"bench"+variant,"definitionId":"banquette","variant":variant,"rotation":90 if variant=="standard" else 180})
		objects.append({"id":"five"+variant,"definitionId":"precision-dining-booth","variant":variant,"rotation":270 if variant=="standard" else 0})
	for i in objects.size():
		objects[i].x=(i%6)*6+1
		objects[i].y=floori(i/6.)*6+1
	var cells:=[]
	var flags:=[]
	for y in 37:
		for x in 37:
			flags.append(0)
			cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	var layout:={"width":37,"height":37,"walls":[],"objects":objects,"cells":cells,
		"collision":{"width":37,"height":37,"boxes":[],"cells":flags},
		"entrance":{"x":.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":37,"height":37}}
	view.update_snapshot({"layout":layout,"parties":[]})
	view.diners._routes(view,layout)
	await _check_choice(layout)
	var tested:=0
	for obj in objects:
		var booking:Dictionary=view.diners.tables[obj.id]
		var model:Node3D=booking.model
		var entry:Dictionary=booking.entry
		var top:=_surface(model)
		var room_to_model:=model.transform.affine_inverse()
		var count:=6 if obj.definitionId=="banquette" else int(obj.definitionId.get_slice("-",2))
		if obj.definitionId=="precision-dining-booth":count=5
		if entry.seats.size()!=count:failures.append("Wrong capacity "+obj.id)
		var settings:=model.find_child("Setting-"+obj.definitionId+"*",true,false) as MeshInstance3D
		if not settings:failures.append("Missing settings "+obj.id)
		elif count>3 and settings.get_aabb().end.y<.84:failures.append("Missing shakers "+obj.id)
		var plates:=[]
		var drinks:=[]
		for i in count:
			var label:String=obj.id+" seat "+str(i)
			var g:={"seat":i,"identity":label,"trainer":false,"path":[]}
			view.diners._book(view,g,obj.id)
			view.diners.guests["party/"+str(i)]=g
			view.diners._move_chair(view,g,entry.seats[i].park)
			if entry.seats[i].type=="loose" and not g.get("chair"):failures.append("Missing chair "+label)
			var plate:Vector3=room_to_model*g.plate.position
			var cup:Vector3=room_to_model*g.cup.position
			var facing:Basis=room_to_model.basis*g.aim.basis
			g.paper.place_menu({"x":0,"z":0})
			var menu:Vector3=room_to_model*g.paper.transform*(g.paper.book.position-Vector3(.076,0,0))
			if (menu-plate).length()>.016:failures.append("Menu off target "+label)
			if absf((g.aim.affine_inverse()*g.plate.position).x)>.001:failures.append("Plate out of reach "+label)
			for p in plates:
				if plate.distance_to(p)<.231:failures.append("Plates overlap "+label)
			plates.append(plate)
			drinks.append(cup)
			_supported(top,plate,label+" plate")
			_supported(top,cup,label+" drink")
			for x in [-1.,1.]:
				for z in [-1.,1.]:
					_supported(top,plate+facing*Vector3(.158*x,0,.1225*z),label+" mat")
			tested+=1
		if obj.definitionId in ["banquette","precision-dining-booth"]:_check_rails(obj,model,entry)
		for p in plates:
			for cup in drinks:
				if p.distance_to(cup)<.151:failures.append("Glass overlaps plate at "+obj.id)
		var host:=Escort.new()
		host.view=view
		host.plan={"guests":count}
		host.party="party"
		host.activity={"last_seen":{"context":{}}}
		if not host._locate():failures.append("Host could not locate "+obj.id)
		host.free()
		view.diners.guests.clear()
	_check_finishes()
	if failures:
		for i in mini(15,failures.size()):push_error(failures[i])
		print(failures.size()," failures")
		quit(1)
		return
	print("%d seating positions across %d tables passed."%[tested,objects.size()])
	quit()
