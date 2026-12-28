extends "res://scripts/service_props.gd"
## Freeform restaurant geometry uses the house flood and the restaurant panel,
## tile and fitting libraries. Coordinates stay in half-metres at every level.
const Envelope=preload("res://scripts/home_envelope.gd")
const Finish=preload("res://scripts/home_finish.gd")
const FloorTiles=preload("res://scripts/floor_tiles.gd")
const WallTiles=preload("res://scripts/wall_tiles.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Radiance=preload("res://scripts/street_radiance.gd")
const RISE:=3.
const TRIM:="244038"
const BRASS:="d8ae67"
const WALNUT:="774831"
const NOSING:="b87745"
const SIDES:={"north":Vector2i.UP,"south":Vector2i.DOWN,"west":Vector2i.LEFT,"east":Vector2i.RIGHT}
var level:=0
var editing:=false
var dimensions:=Vector2i.ZERO
var roof:Dictionary={}
var high:Node3D
var paint:ShaderMaterial
var recessed:Array[Vector3]=[]
var upper_pendants:Array[Vector3]=[]
var stairs:Array=[]
var nameplate:Label3D
var upper_index:=0
var pending:={}
var facade:Array[Node3D]=[]
var shell:Array[MeshInstance3D]=[]
var upper:Array[Dictionary]=[]
var furnishings:Dictionary={}
var ceilings:Dictionary={}

# Keep one zero-offset parent per floor. Overhead interactions can then
# cut away higher storeys without hiding the counter underneath the camera.
func fixtures_at(index:int) -> Node3D:
	if not furnishings.has(index):
		var node:=Node3D.new()
		node.name="Furnishings%d"%index
		high.add_child(node)
		furnishings[index]=node
	return furnishings[index]

func _ceiling_root(parent:Node3D,index:int) -> Node3D:
	if not ceilings.has(index):
		var node:=Node3D.new()
		node.name="Ceiling%d"%index
		parent.add_child(node)
		ceilings[index]=node
	return ceilings[index]

func expose_floor(index:int,hide:Callable) -> Array:
	if index<1 or index>upper.size():
		hide.call(high)
		return []
	hide.call(ceilings.get(index))
	for higher in range(index+1,upper.size()+1):
		hide.call(upper[higher-1].root)
		hide.call(furnishings.get(higher))
	return upper[index-1].spans

static func sunlit(parent:Node3D) -> void:
	if parent is GeometryInstance3D:parent.layers|=Radiance.LAYER
	for part:GeometryInstance3D in parent.find_children("*","GeometryInstance3D",true,false):
		part.layers|=Radiance.LAYER

func light_facade() -> void:
	# Wait for the batched spans. Furniture and the finished room floor
	# stay on the indoor circuit, even with directional shadows disabled.
	for item in facade:sunlit(item)
	facade.clear()

func refresh(relief) -> void:
	paint=Finish.bind_pages(paint,relief)

func _beam(at:Vector3,span:Vector3,tint:String,finish:int,tilt:=Vector3.ZERO) -> void:
	surface.set_uv(Vector2(finish,0))
	_part("box",at,span*.5,tint,tilt)

func _install(parent:Node3D,key:String,at:=Vector3.ZERO) -> MeshInstance3D:
	var model:=MeshInstance3D.new()
	model.name=key
	if surface:
		var mesh:=_finish(key)
		mesh.surface_set_material(0,paint)
	model.mesh=meshes[key]
	model.position=at
	parent.add_child(model)
	if not key.begins_with("DownlightFrames"):shell.append(model)
	return model

# Each staircase rises along -Z. Neither landing is a hole. Cut the same
# six rows out of the downstairs ceiling, the upstairs slab and its finish.
func _opening(lower:int) -> Dictionary:
	var cells:={}
	for flight:Dictionary in stairs:
		if int(flight.level)!=lower:continue
		for y in range(1,7):
			for x in 3:cells[Vector2i(flight.x+x,flight.y+y)]=true
	return cells

func _flight(parent:Node3D,flight:Dictionary,height:float) -> void:
	const STEPS:=16
	const STEP:=3./STEPS
	const PITCH:=PI*.25
	if not meshes.has("WalnutStair"):
		_start()
		for i in STEPS:
			var top:=Vector3(0.,(i+1)*STEP,1.5-(i+.5)*STEP)
			_beam(top+Vector3.DOWN*.021,Vector3(1.39,.042,STEP+.017),WALNUT,Finish.WOOD)
			_beam(top+Vector3(0.,-.014,STEP*.5+.009),Vector3(1.394,.027,.023),NOSING,Finish.WOOD)
			_beam(top+Vector3(0.,-.113,STEP*.5-.011),Vector3(1.37,.151,.025),"583525",Finish.WOOD)
			for side in [-1.,1.]:
				_beam(top+Vector3(.584*side,.002,STEP*.25),Vector3(.039,.005,.019),BRASS,Finish.ALLOY)
		_beam(Vector3(0.,1.41,0.),Vector3(1.398,.135,4.24),"5e402e",Finish.WOOD,Vector3(PITCH,0,0))
		for side in [-1.,1.]:
			var x:float=.692*side
			_beam(Vector3(x,1.48,0.),Vector3(.092,.229,4.24),TRIM,Finish.ENAMEL,Vector3(PITCH,0,0))
			for post in 9:
				var p:=Vector3(x,post*.375,1.5-post*.375)
				_beam(p+Vector3.UP*.473,Vector3(.049,.98,.049),TRIM,Finish.ENAMEL)
				_beam(p+Vector3.UP*.151,Vector3(.067,.085,.067),BRASS,Finish.ALLOY)
			for y in [.37,.68]:
				_beam(Vector3(x,1.5+y,0.),Vector3(.021,.021,4.25),BRASS,Finish.ALLOY,Vector3(PITCH,0,0))
			_beam(Vector3(x,2.438,0.),Vector3(.077,.073,4.199),WALNUT,Finish.WOOD,Vector3(PITCH,0,0))
			_beam(Vector3(x,2.48,0.),Vector3(.044,.012,4.15),NOSING,Finish.WOOD,Vector3(PITCH,0,0))
	var center:=Vector3(flight.x*.5+.75,height,flight.y*.5+2.)
	_install(parent,"WalnutStair",center)
	if not meshes.has("LandingRail"):
		_start()
		for x in [-.69,0.,.69]:
			_beam(Vector3(x,.441,0.),Vector3(.056,.922,.056),TRIM,Finish.ENAMEL)
		_beam(Vector3(0.,.929,0.),Vector3(1.46,.076,.081),WALNUT,Finish.WOOD)
		for y in [.29,.61]:
			_beam(Vector3(0.,y,0.),Vector3(1.387,.023,.023),BRASS,Finish.ALLOY)
	_install(parent,"LandingRail",center+Vector3(0.,RISE,1.5))
	# Fill the triangular void above each sloping handrail at the loft.
	if not meshes.has("StairGuard"):
		_start()
		for side in [-1.,1.]:
			var x:float=.693*side
			for z in [-.75,0.,.75]:
				_beam(Vector3(x,.44,z),Vector3(.046,.927,.046),TRIM,Finish.ENAMEL)
			_beam(Vector3(x,.929,0.),Vector3(.08,.076,3.01),WALNUT,Finish.WOOD)
			for y in [.29,.61]:
				_beam(Vector3(x,y,0.),Vector3(.023,.023,3.),BRASS,Finish.ALLOY)
	_install(parent,"StairGuard",center+Vector3.UP*RISE)

func _slab(parent:Node3D,cells:Array,index:int) -> void:
	if not cells:return
	var tiles:={}
	for c:Dictionary in cells:tiles[Vector2i(c.x,c.y)]=true
	_start()
	for strip in Envelope.strips(tiles,dimensions):
		var middle:=Vector3((strip[0]+strip[2]*.5)*.5,-.174,(strip[1]+strip[3]*.5)*.5)
		_beam(middle,Vector3(strip[2]*.5,.276,strip[3]*.5),"aea494",Finish.STONE)
	facade.append(_install(parent,"Deck%d"%index))

# Merge the perimeter runs independent of the floor mesh. Corner returns
# close over the half-panel seams but never span a missing part of the roof.
func _cornice(cover:Dictionary,height:float) -> void:
	for side:Vector2i in SIDES.values():
		var axis:=Vector2i.RIGHT if side.y else Vector2i.DOWN
		for tile:Vector2i in cover:
			if cover.has(tile+side) or (cover.has(tile-axis) and not cover.has(tile-axis+side)):continue
			var end:=tile
			while cover.has(end+axis) and not cover.has(end+axis+side):end+=axis
			var along:=Vector3(axis.x,0.,axis.y)
			var across:=Vector3(side.x,0.,side.y)
			var span:=(Vector2(end-tile).length()+1.)*.5
			var middle:=Vector3(tile.x+end.x+1,height*4.,tile.y+end.y+1)*.25+across*.25
			_beam(middle+Vector3.UP*.147,along*(span+.112)+across.abs()*.123+Vector3.UP*.3,TRIM,Finish.ENAMEL)
			_beam(middle+Vector3.UP*.283+across*.033,along*(span+.162)+across.abs()*.114+Vector3.UP*.052,BRASS,Finish.ALLOY)
			_beam(middle+Vector3.UP*.034+across*.032,along*(span+.163)+across.abs()*.115+Vector3.UP*.075,"593629",Finish.WOOD)

func _ceiling(parent:Node3D,index:int,cover:Dictionary,opening:Dictionary,h:float) -> void:
	var lid:=cover.duplicate()
	for p in opening:lid.erase(p)
	if not lid:return
	_start()
	for strip in Envelope.strips(lid,dimensions):
		var width:float=strip[2]*.5
		var depth:float=strip[3]*.5
		var x:float=strip[0]*.5
		var z:float=strip[1]*.5
		var center:=Vector3(x+width*.5,h,z+depth*.5)
		_beam(center+Vector3.UP*.032,Vector3(width,.068,depth),"f1ddbc",Finish.WOOD)
		_beam(center+Vector3.UP*.139,Vector3(width,.154,depth),"47535b",Finish.ALLOY)
		for i in range(ceili((x-1.)*.5),ceili((x+width-1.)*.5)):
			var beam:=Vector3(2*i+1.,h-.018,center.z)
			_beam(beam,Vector3(.096,.057,depth),WALNUT,Finish.WOOD)
			_beam(beam+Vector3.DOWN*.03,Vector3(.067,.009,depth),"995935",Finish.WOOD)
		for i in range(ceili((z-1.)*.5),ceili((z+depth-1.)*.5)):
			_beam(Vector3(center.x,h-.009,2*i+1.),Vector3(width,.026,.067),"a46f4a",Finish.WOOD)
	_cornice(cover,h)
	facade.append(_install(parent,"Canopy%d"%index))

# Request a panel only where the slab really exists. Keep the small rooms
# at the ends of the lot lit even if they fall between two ceiling rows.
func _lights(parent:Node3D,cover:Dictionary,opening:Dictionary,h:float,offset:float,shades:Array) -> void:
	var dark:=cover.duplicate()
	for p in opening:dark.erase(p)
	for lamp:Vector3 in shades:
		_cover(dark,Vector2(lamp.x,lamp.z)*2.-Vector2.ONE*.5,3.6)
	var centers:Array[Vector2i]=[]
	for x in range(4,dimensions.x,6):
		for y in range(3,dimensions.y,6):
			var p:=Vector2i(x,y)
			if not dark.has(p):continue
			centers.append(p)
			_cover(dark,p,4.6)
	for p:Vector2i in dark.keys():
		if not dark.has(p):continue
		centers.append(p)
		_cover(dark,p,5.)
	if not centers:return
	_start()
	for p in centers:
		var at:=Vector3(p.x*.5+.25,h-.042,p.y*.5+.25)
		_beam(at,Vector3(.386,.079,.386),TRIM,Finish.ENAMEL)
		_beam(at+Vector3.DOWN*.04,Vector3(.357,.025,.357),BRASS,Finish.ALLOY)
		recessed.append(at+Vector3.UP*(offset-.088))
	_install(parent,"DownlightFrames%d"%roundi(offset))
	_start()
	for p in centers:
		_beam(Vector3(p.x*.5+.25,h-.103,p.y*.5+.25),Vector3(.318,.024,.318),"fff6e0",Finish.PLAIN)
	var lens:=_finish("OpalGlass%d"%roundi(offset))
	var mat:=lens.surface_get_material(0) as StandardMaterial3D
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var node:=MeshInstance3D.new()
	node.mesh=lens
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

static func _cover(dark:Dictionary,point:Vector2,radius:float) -> void:
	for x in range(floori(point.x-radius),ceili(point.x+radius)+1):
		for y in range(floori(point.y-radius),ceili(point.y+radius)+1):
			if Vector2(x,y).distance_squared_to(point)<=radius*radius:dark.erase(Vector2i(x,y))

func _nameplate(parent:Node3D,entrance:Dictionary,title:String) -> void:
	if not title or not entrance.get("edge") in SIDES:return
	var direction:Vector2i=SIDES[entrance.edge]
	var at:=Vector3(entrance.x*.5,2.762,entrance.y*.5)
	var normal:=Vector3(direction.x,0.,direction.y)
	var panel:=Node3D.new()
	panel.name="EntrySign"
	panel.position=at+normal*.39
	panel.rotation.y=atan2(normal.x,normal.z)
	parent.add_child(panel)
	_start()
	_beam(Vector3.ZERO,Vector3(2.43,.422,.107),"792e2d",Finish.ENAMEL)
	for edge in [-1.,1.]:
		_beam(Vector3(0.,edge*.192,.054),Vector3(2.421,.022,.026),BRASS,Finish.ALLOY)
		_beam(Vector3(edge*1.196,0.,.054),Vector3(.021,.37,.026),BRASS,Finish.ALLOY)
		_beam(Vector3(edge*1.107,0.,.058),Vector3(.078,.078,.028),BRASS,Finish.ALLOY,Vector3(0.,0.,PI*.25))
		_beam(Vector3(edge*1.16,-.26,.33),Vector3(.029,.034,.79),BRASS,Finish.ALLOY,Vector3(.175,0,0))
		_beam(Vector3(edge*1.16,-.067,.37),Vector3(.021,.026,.838),TRIM,Finish.ENAMEL,Vector3(.68,0,0))
		_beam(Vector3(edge*1.16,.128,.053),Vector3(.065,.065,.066),BRASS,Finish.ALLOY)
	# Keep the valance above the lintel. The same dyed canvas wraps the
	# front hem, with a narrow brass bar between the folded seams.
	for i in range(-4,5):
		var tint:="a63b36" if i%2==0 else "f5e7c6"
		_beam(Vector3(i*.29,-.292,.32),Vector3(.29,.042,.814),tint,Finish.CLOTH,Vector3(.175,0,0))
		_beam(Vector3(i*.29,-.418,.704),Vector3(.29,.113,.039),tint,Finish.CLOTH)
	_beam(Vector3(0.,-.465,.705),Vector3(2.631,.025,.046),BRASS,Finish.ALLOY)
	facade.append(_install(panel,"LetterBoard"))
	nameplate=Label3D.new()
	nameplate.font=UI.font(810,true)
	nameplate.font_size=80
	nameplate.text=title.replace("\n"," ").replace("\r"," ")
	nameplate.pixel_size=minf(.0039,2.05/maxf(1.,nameplate.font.get_string_size(nameplate.text,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x))
	nameplate.modulate=Color("fff0cf")
	nameplate.outline_size=4
	nameplate.outline_modulate=Color("512623")
	nameplate.position=Vector3(0.,.008,.062)
	nameplate.visibility_range_end=95.
	panel.add_child(nameplate)

func _ghost(parent:Node3D,cells:Array) -> void:
	var below:={}
	for c:Dictionary in cells:below[Vector2i(c.x,c.y)]=true
	if not below:return
	var piece:=MeshInstance3D.new()
	piece.name="LevelBelow"
	piece.mesh=Envelope.ceiling(below,dimensions,-.097)
	var mat:=piece.mesh.surface_get_material(0) as StandardMaterial3D
	mat.albedo_color=Color("629aa3")
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)

static func _paved(cells:Array,opening:Dictionary) -> Array:
	if not opening:return cells
	return cells.filter(func(c):return not opening.has(Vector2i(c.x,c.y)))

func start(view,layout:Dictionary,venue:Dictionary,finishes:Dictionary) -> void:
	refresh(view.library.relief)
	editing=layout.has("editLevel")
	level=int(layout.get("editLevel",0))
	dimensions=Vector2i(layout.width,layout.height)
	stairs=layout.site.get("stairs",[])
	roof=Envelope.covered(layout.merged({"sparse":true},true))
	high=Node3D.new()
	high.name="UpperStructure"
	high.visible=view.eye_view or view.street_room
	view.dressing.add_child(high)
	var hole:=_opening(level-1)
	finishes.cells=_paved(finishes.cells,hole)
	if level:
		_slab(view.dressing,finishes.cells,level)
		var under:=_paved(layout.get("belowCells",[]),hole)
		_ghost(view.dressing,under)
	_ceiling(high,level,roof,_opening(level),view.WALL_HEIGHT)
	for f:Dictionary in stairs:
		if editing and int(f.level) not in [level,level-1]:continue
		var parent:Node3D=view.dressing if editing or int(f.level)==0 else high
		_flight(parent,f,(int(f.level)-level)*RISE)
	if not level:_nameplate(high,layout.get("entrance",{}),venue.get("name",""))

func _shades(view,deck:float) -> Array:
	var shades:Array=[]
	for child:Node3D in view.placed.values():
		if child.has_meta("hanger") and is_equal_approx(child.position.y-child.get_meta("hanger"),deck):
			shades.append(child.position)
	if view.playable:
		for lamp:Vector3 in view.interiors.pendants:
			if lamp.y>=deck and lamp.y<deck+RISE:shades.append(lamp)
	return shades

func ground_lights(view) -> void:
	_lights(high,roof,_opening(level),view.WALL_HEIGHT,0.,_shades(view,0.))

func advance(view,layout:Dictionary,until:int) -> bool:
	if editing:return true
	var plans:Array=layout.site.get("upper",[])
	while upper_index<plans.size():
		var floor_plan:Dictionary=plans[upper_index]
		var index:=upper_index+1
		if not pending:
			var storey:=Node3D.new()
			storey.name="Level%d"%index
			storey.position.y=index*RISE
			high.add_child(storey)
			var cells:=_paved(floor_plan.cells,_opening(index-1))
			var cover:=Envelope.covered({"walls":floor_plan.walls,"width":dimensions.x,"height":dimensions.y,"sparse":true})
			var opening:=_opening(index)
			_slab(storey,cells,index)
			var overhead:=_ceiling_root(storey,index)
			_ceiling(overhead,index,cover,opening,view.WALL_HEIGHT)
			var panels:=WallTiles.new()
			var references:={"root":storey,"cells":cells,"edges":floor_plan.walls,"cover":cover,"spans":[],"fixtures":[]}
			upper.append(references)
			view.place_walls(floor_plan.walls,{},panels,storey,cover)
			var shades:=_shades(view,storey.position.y)
			# Pre-migration saved previews may still contain local decor.
			for obj:Dictionary in floor_plan.get("objects",[]):
				var model:Node3D=view._fixture(obj,storey)
				if model:references.fixtures.append(model)
				if model and model.has_meta("hanger"):
					shades.append(model.position)
					upper_pendants.append(model.position+Vector3.UP*(storey.position.y+model.get_meta("hanging_bottom")-.025))
			_lights(overhead,cover,opening,view.WALL_HEIGHT,storey.position.y,shades)
			pending={"tiles":FloorTiles.new(),"panels":panels,"storey":storey,"cells":cells}
			pending.tiles.cover=cover
			pending.tiles.district=view.street_room
			if until and Time.get_ticks_usec()>=until:return false
		if not pending.panels.advance(view,until):return false
		if not pending.tiles.advance(view,pending.cells,until,pending.storey):return false
		pending={}
		upper_index+=1
		if until and Time.get_ticks_usec()>=until:return false
	return true
