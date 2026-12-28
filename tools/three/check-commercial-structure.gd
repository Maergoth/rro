extends SceneTree
## A two-storey dining room and detached annex share a patio. Run headless
## by default. A user-approved capture requires -- --capture <directory>.
const Room=preload("res://scripts/iso_room.gd")
const Video=preload("res://scripts/video_settings.gd")
const District=preload("res://scripts/city_neighborhood.gd")
const Ground=preload("res://scripts/city_terrain.gd")
const RayScene=preload("res://scripts/rt_scene.gd")
const NAME:="Cypress Quay"
var failed:=false
var directory:=""

func _initialize() -> void:
	root.unfocusable=true
	root.gui_disable_input=true
	if DisplayServer.get_name()!="headless":
		var args:=OS.get_cmdline_user_args()
		if not args.has("--capture") or args.find("--capture")+1>=args.size():
			quit(1)
			return
		directory=args[args.find("--capture")+1]
		root.position=Vector2i(-32000,-32000)
		DirAccess.make_dir_recursive_absolute(directory)
	create_timer(130.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,description:String) -> void:
	if not ok:
		push_error(description)
		failed=true

static func wall(floor_data:Dictionary,p:Vector2i,edge:String,opening:String,style:String) -> void:
	floor_data.walls.append({"x":p.x,"y":p.y,"edge":edge,"openingType":opening,"wallStyleId":style})

static func room(floor_data:Dictionary,area:Rect2i,door:int,style:String) -> void:
	for x in range(area.position.x,area.end.x):
		for y in range(area.position.y,area.end.y):
			var p:=Vector2i(x,y)
			var kitchen:=y<9 and x<25 and x>=11 and door>=0
			floor_data.cells.append({"x":x,"y":y,"surfaceId":"quarry-tile" if kitchen else "pecan-parquet","roomTag":"kitchen" if kitchen else "dining"})
			var window:="window" if y%7 in [2,3,4] else "solid"
			if x==area.position.x:wall(floor_data,p,"west",window,style)
			if x==area.end.x-1:wall(floor_data,p,"east",window,style)
			if y==area.position.y:wall(floor_data,p,"north","solid",style)
			if y==area.end.y-1:
				var opening:="door" if x==door else "window" if x%6 in [1,2,3,4] and abs(x-door)>1 else "solid"
				wall(floor_data,p,"south",opening,style)

static func fixture(floor_data:Dictionary,definition:String,x:int,y:int,r:=0,level:=0) -> void:
	var id:=definition+str(x)+"-"+str(y)+("-up" if level else "")
	floor_data.objects.append({"id":id,"definitionId":definition,"rotation":r,"x":x,"y":y,"level":level})

static func plan() -> Dictionary:
	var loft:={"cells":[],"walls":[],"objects":[]}
	var layout:={"restaurantId":"property","cells":[],"width":44,"height":44,"walls":[],"objects":[],
		"lot":{"id":"example","width":44,"height":44,"street":13.4,"obstacles":[]},
		"entrance":{"x":13.5,"y":22.5,"edge":"south"},
		"parking":[{"index":3,"x":23,"y":34,"rotation":90,"space":"marked-parking-bay-00","front":"wheel-stop-00","side":"bollard-00","vehicle":"display"}],
		"outside":[{"id":"garden","x":11.,"z":13.6,"rotation":0,"sku":"patio-umbrella-00"},{"id":"bench","x":9.,"z":12.4,"rotation":0,"sku":"waiting-bench-00"}],
		"site":{"upper":[loft],"stairs":[{"level":0,"x":5,"y":7}]}}
	room(layout,Rect2i(3,3,22,20),13,"kiln-brick")
	room(layout,Rect2i(30,9,11,11),35,"sage-plaster")
	room(loft,Rect2i(3,3,22,20),-1,"linen-plaster")
	for x in range(5,37):
		for y in range(23,31):layout.cells.append({"x":x,"y":y,"surfaceId":"outdoor-paver","roomTag":"outdoor"})
	for x in range(11,25):
		wall(layout,Vector2i(x,8),"south","service-door" if x==14 else "solid","white-bead")
	for y in range(3,9):wall(layout,Vector2i(11,y),"west","solid","subway-tile")
	fixture(layout,"host-stand",15,19)
	fixture(layout,"range",14,3)
	fixture(layout,"prep",18,3)
	fixture(layout,"pass",20,7,180)
	fixture(layout,"plants",7,21)
	for y in [11,15,19]:fixture(layout,"table-four",20,y)
	fixture(layout,"table-two",7,17)
	fixture(layout,"table-four",34,13)
	fixture(layout,"large-planter",20,5,0,1)
	fixture(layout,"plants",12,3,0,1)
	fixture(layout,"table-two",7,17,0,1)
	fixture(layout,"table-four",16,15,90,1)
	fixture(layout,"range",15,3,0,1)
	fixture(layout,"bar-well",14,9,0,1)
	fixture(layout,"pos-terminal",11,14,0,1)
	for c in loft.cells:
		if c.x>=15 and c.x<18 and c.y<9:c.surfaceId="rubber-kitchen"
	return layout

func district_view(view:Room) -> Ground:
	var district:=District.new()
	view.viewport_3d.add_child(district)
	district.region="us-gulf"
	district.daylight_setup()
	var terrain:=Ground.new()
	district.add_child(terrain)
	terrain.ground=district.paint.duplicate()
	terrain.install_sun(district.paint,district.daylight,district.sun)
	view.scenery._paint=district.paint
	view.lens.environment.sky=district.exterior.sky
	view.lens.environment.background_mode=Environment.BG_SKY
	var block:=district.make_block(0.,"street")
	block._width=22.
	block._depth=22.
	block._grove=true
	block._street()
	block._neighborhood()
	for x in range(-4,6):
		block._building(x*9.2,-10.,true)
	block._bake(block)
	terrain.register_block(block)
	return terrain

static func intersects(points:PackedVector3Array,start:Vector3,end:Vector3) -> bool:
	for i in range(0,points.size(),3):
		if Geometry3D.segment_intersects_triangle(start,end,points[i],points[i+1],points[i+2])!=null:return true
	return false

func check_service(view:Room,layout:Dictionary) -> void:
	var motion:=preload("res://scripts/movement.gd").new()
	var tiles:=PackedByteArray()
	tiles.resize(layout.width*layout.height)
	motion.map={"width":layout.width,"height":layout.height,"cells":tiles,"boxes":[],
		"stairs":layout.site.stairs,"upper":[{"cells":tiles.duplicate(),"boxes":[[10.,6.,13.,9.]]}]}
	motion.position=Vector2(9.9,7.5)
	check(motion.allowed(Vector2(10.1,7.5)),"Upper fixture blocked the ground floor")
	motion.elevation=3.
	check(not motion.allowed(Vector2(10.1,7.5)),"Upstairs fixture has no collision")
	view.coworkers._build(view,layout.merged({"collision":motion.map},true))
	var used:Array[Vector3]=[]
	var serving:=view.coworkers._spot(view,"table-two7-17-up","server",used)
	check(is_equal_approx(serving.y,3.),"Server walked to a downstairs seat")
	var actor:=Node3D.new()
	view.room.add_child(actor)
	var bottom:=Vector3(3.25,0.,7.25)
	var top:=Vector3(3.25,3.,3.75)
	actor.position=bottom
	var worker:={"actor":actor,"goal":bottom,"yaw":0.,"path":[]}
	for target:Vector3 in [top,bottom]:
		view.coworkers._route(view,worker,target,1000 if target==top else 3000)
		check(worker.path.size()>=8,"Coworker did not queue both landings")
		for i in 180:
			motion.advance_walk(worker,1./60.)
			var p:=actor.position
			check(absf(p.y-clampf(7.-p.z,0.,3.))<.001 and absf(p.x-3.25)<.001,"Crew left stair ramp")
		check(actor.position.is_equal_approx(target),"Coworker missed service level")
	actor.free()

func check_delivery(view:Room) -> void:
	var lens:=preload("res://scripts/table_camera.gd").new()
	for id:String in ["table-two7-17-up","table-two7-17"]:
		var table:Node3D=view.placed[id]
		var slot:=table.global_transform.translated(Vector3.UP*.77)
		lens.focus(view,"server",{0:{"plate":slot,"drink":slot,"face":slot.origin+Vector3.UP*.52}})
		lens.update(.5)
		check(table.is_visible_in_tree(),"Hidden handoff target "+id)
		var level:Node3D=view.commercial.upper[0].root
		check(level.is_visible_in_tree()==id.ends_with("-up"),"Wrong deck in delivery camera "+id)
		check(not view.commercial.ceilings[1].is_visible_in_tree(),"Ceiling obscured handoff "+id)
		lens.finish()
		check(view.commercial.ceilings[1].is_visible_in_tree(),"Closing a delivery did not restore the loft")

func check_rays(view:Room) -> void:
	var pose:=Transform3D(Basis(Vector3.UP,PI*.5),Vector3(33.,4.,-58.))
	view.room.transform=pose
	check_delivery(view)
	var data:=RayScene.new().build(view)
	check(data.vertices.size()==data.colors.size()*3,"Ray material and triangle count disagree")
	for p:Vector2 in [Vector2(3.2,6.21),Vector2(10.65,14.1),Vector2(14.22,7.38)]:
		check(not intersects(data.vertices,pose*Vector3(p.x,2.56,p.y),pose*Vector3(p.x,3.1,p.y)),"False ray ceiling over "+str(p))
	check(intersects(data.vertices,pose*Vector3(9.,2.52,6.),pose*Vector3(9.,3.15,6.)),"Missing upper deck in district ray geometry")
	check(intersects(data.vertices,pose*Vector3(9.,5.52,6.),pose*Vector3(9.,6.15,6.)),"Missing upper ceiling in district ray geometry")
	check(intersects(data.vertices,pose*Vector3(6.43,4.6,1.23),pose*Vector3(6.43,4.6,1.85)),"Missing loft wall in district ray geometry")
	view.room.transform=Transform3D.IDENTITY

func run() -> void:
	if directory:
		root.position=Vector2i(-25000,-25000)
		root.unfocusable=true
		print("Isolated capture ",root.unfocusable," ",root.position)
		if not root.unfocusable or root.position.x>-10000:
			quit(1)
			return
	Video.read_preferences(ConfigFile.new(),root)
	Video.reset_appearance()
	Video.preset("High")
	Video.apply_quality(root)
	var layout:=plan()
	var view:=Room.new()
	view.playable=true
	view.street_room=true
	view.weather.own_sky=false
	view.size=root.get_visible_rect().size if directory else Vector2(1280,720)
	root.add_child(view)
	check(not view.lens.environment.sky,"Street restaurant allocated a private sky")
	var terrain:=district_view(view)
	check(view.lens.environment.sky==terrain.get_parent().exterior.sky,"Street restaurant did not share district sky")
	view.eye_level(true)
	view.load_supplies()
	var venue:={"name":NAME,"id":"property","frontage":{"display":"vintage-station-wagon-00"}}
	view.stage(layout,venue,true)
	while view.prepared_room:view.furnish_slice(2500)
	view.set_frontage(venue.frontage,layout.parking,layout.outside,layout.lot)
	var site:=view.commercial
	check(site.roof.size()==22*20+11*11 and not site.roof.has(Vector2i(11,25)),"Roof crossed into the patio")
	check(site._opening(0).size()==18 and site._opening(1).is_empty(),"Incorrect stair opening")
	check(site.nameplate and site.nameplate.text==NAME and site.nameplate.get_parent().position.z>11.5,"Nameplate lost its entrance")
	check(view.dressing.has_node("WalnutStair") and site.high.has_node("Level1/Deck1"),"Missing upper deck or staircase")
	check(site.high.get_node("Level1").position.y==3.,"Upper floor rise")
	check(view.weather.windows.any(func(l):return l.position.y>3.),"Upper windows missing daylight")
	check(view.overhead.any(func(l):return l.position.y>3.),"Missing upper fixtures")
	check(view.placed.size()==layout.objects.size(),"Some live floor equipment has no model")
	for obj in layout.objects:
		var p:Vector3=view.placed[obj.id].position
		check(floori(p.y/3.)==obj.level,"Equipment on wrong deck "+obj.id)
	check(view.placed["table-two7-17-up"].position.is_equal_approx(view.placed["table-two7-17"].position+Vector3.UP*3.),"Stacked dining seats drifted")
	check(view.bar_art.stations.has("bar-well14-9-up"),"Upper bar rail missing")
	check(view.interiors.hood_lights.size()==2 and view.interiors.hood_lights.back().y>4.9,"Upstairs hood below ceiling")
	check(view.interiors.in_kitchen(Vector3(7.8,5.,2.)) and not view.interiors.in_kitchen(Vector3(9.8,5.,2.)) and view.interiors.in_kitchen(Vector3(9.8,2.,2.)),"Lighting crossed between floors")
	check(view.interiors.pendants.any(func(p):return p.y>5.),"Missing upper table pendants")
	check(view.outside.has("garden") and view.mounts.has("3/space") and view.parked.has("display"),"Missing physical outdoor objects")
	check(view.lot.get_node("Parking3").position.is_equal_approx(Vector3(15.75,0,19.)),"Rotated parking center")
	check(view.lot.get_node("Parking3").basis.z.dot(Vector3.LEFT)>.99,"Rotated parking direction")
	check(site.high.get_node("Level1/Deck1").layers & (1<<14)!=0,"Missing district shadow caster")
	check_service(view,layout)
	check_rays(view)
	view.weather.update(view,{"localTime":"15:30","weather":{"cloud":.27}})
	if directory:
		view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		view.lens.keep_aspect=Camera3D.KEEP_HEIGHT
		view.lens.fov=68.
		for preset in Video.available_presets():
			Video.preset(preset)
			Video.apply_quality(root)
			terrain.lighting.update(Vector2(7.,12.))
			await capture(view,preset,"street",Vector3(5.,1.62,21.),Vector3(8.,2.14,9.))
			await capture(view,preset,"window",Vector3(4.,1.55,9.5),Vector3(1.5,1.6,8.5))
			await capture(view,preset,"entry",Vector3(6.75,1.58,11.16),Vector3(7.,1.37,6.))
			await capture(view,preset,"kitchen",Vector3(7.25,1.58,3.61),Vector3(7.25,1.3,8.))
			await capture(view,preset,"loft",Vector3(5.7,4.62,3.16),Vector3(3.45,3.9,6.))
			if preset=="Ultra RT":
				check(view.hardware.effect and view.hardware.effect.dispatches>0,"No hardware rays dispatched")
				if view.hardware.effect:print("Hardware dispatches ",view.hardware.effect.dispatches," triangles ",view.hardware.effect.fixed.triangles)
	view.free()
	var studio:=Room.new()
	studio.size=Vector2(1280,720)
	root.add_child(studio)
	var selected:=layout.merged(layout.site.upper[0],true)
	selected.editLevel=1
	selected.objects=layout.objects.filter(func(o):return o.level==1)
	selected.belowCells=layout.cells
	selected.parking=[]
	selected.outside=[]
	selected.entrance={}
	studio.stage(selected)
	studio.set_frontage({},[],[],layout.lot)
	check(studio.dressing.has_node("Deck1") and studio.dressing.has_node("LevelBelow"),"Missing selected floor or ghost")
	check(studio.dressing.get_node("LevelBelow").get_aabb().end.y>-.11,"Ground covered editor support diagram")
	check(studio.scenery._stairs==[Rect2(2.5,4,1.5,3)],"Editor ground hid stairs")
	check(studio.scenery.has_node("Branches"),"Missing district tree detail in studio")
	check(not studio.commercial.high.visible and studio.dressing.get_node("WalnutStair").position.y==-3.,"Wrong selected floor height")
	check(studio.placed.has("large-planter20-5-up") and studio.placed["table-two7-17-up"].position.y==0. and not studio.placed.has("host-stand15-19"),"Floors combined while editing")
	if directory:await capture(studio,"studio","upper",Vector3(27.,20.,31.),Vector3(11.,0.,11.))
	var vacant:=layout.merged({"editLevel":0,"cells":[],"walls":[],"objects":[],"site":{"upper":[],"stairs":[]},"entrance":{}},true)
	studio.stage(vacant)
	studio.set_frontage({},[],[],layout.lot)
	check(not studio.commercial.roof and not studio.overhead and not studio.dressing.has_node("WalnutStair"),"Vacant lot retained old building")
	studio.free()
	print("Commercial street, kitchen, stair cutouts, loft and studio ", "failed" if failed else "passed")
	await process_frame
	quit(int(failed))

func capture(view,preset:String,key:String,eye:Vector3,aim:Vector3) -> void:
	view.lens.position=eye
	view.lens.look_at(aim)
	for i in 12:await RenderingServer.frame_post_draw
	var file:=directory.path_join(preset.to_lower().replace(" ","-")+"-"+key+".png")
	check(root.get_texture().get_image().save_png(file)==OK,"Could not save "+file)
	print(file)
