extends Node3D
## One hinged, two-sided entry leaf. The street and the walkable room use
## the same mesh. Only the nearest permitted home animates.
static var panel:ArrayMesh
static var painted:Dictionary={}
var hinge:=MeshInstance3D.new()
var angle:=0.
const WIDTH:=1.04
const FRAME:=1.36

# Give a door its real width even on a saved plan fitted to a smaller site.
# Spread the cut across adjacent panels. Each still has a positive width
# and two openings sharing a pier each get at most half of that pier.
static func clearance(tiles:int,fit:float) -> float:
	return maxf(.34,(FRAME/maxf(fit,.25)-.5*tiles)*.5)

# A positive offset extends the opening, the opposite offset retracts the
# adjoining wall. The same profile is sampled by the exterior and the room.
static func offsets(count:int,doors:PackedInt32Array,fit:float) -> PackedFloat32Array:
	var cuts:=PackedFloat32Array()
	cuts.resize(count+1)
	for tile in doors:
		if tile<0 or tile>=count or doors.has(tile-1):continue
		var end:=tile+1
		while end<count and doors.has(end):end+=1
		var extra:=clearance(end-tile,fit)
		for signum in [-1,1]:
			var edge:int=tile if signum<0 else end
			var left:int=tile-1 if signum<0 else end
			var run:=0
			while left>=0 and left<count and not doors.has(left) and run<12:
				run+=1
				left+=signum
			var shared:=doors.has(left)
			var spread:=minf(extra,run*(.21 if shared else .43))
			var steps:=ceili(spread/.43)
			for k in steps:
				var shift:float=signum*spread*(1.-float(k)/steps)
				var i:int=edge+signum*k
				if absf(shift)>absf(cuts[i]):cuts[i]=shift
	return cuts

# A perpendicular panel terminates the run. Leave the jamb at that
# junction, instead of stealing part of the partition across the corner.
static func trim_junctions(cuts:PackedFloat32Array,spans:Dictionary,row:int) -> void:
	var across:=row>=0
	var normal:=Vector2i.DOWN if across else Vector2i.RIGHT
	for i in cuts.size():
		if cuts[i]==0.:continue
		var joint:=Vector2i(i*2,row) if across else Vector2i(-1-row,i*2)
		if not spans.has(joint-normal) and not spans.has(joint+normal):continue
		# Fitted lots can borrow a fraction of several panels. Stop the
		# entire taper on the far side of the junction.
		var direction:=1 if cuts[i]>0 else -1
		var j:=i
		while j>=0 and j<cuts.size() and cuts[j]*direction>0.:
			cuts[j]=0.
			j+=direction

static func for_spans(spans:Dictionary,size:Vector2i,doorway_fit:float) -> Dictionary:
	# Index by wall line once. Quarter-metre centres are always odd along
	# the wall, even perpendicular to it, including opposite edge labels.
	var cuts:={}
	for at:Vector2i in spans:
		if not spans[at].open:continue
		var horizontal:=at.x%2!=0
		var row:=at.y if horizontal else -at.x-1
		if not cuts.has(row):cuts[row]=PackedInt32Array()
		cuts[row].append((at.x if horizontal else at.y)>>1)
	for row:int in cuts:
		cuts[row]=offsets(size.x if row>=0 else size.y,cuts[row],doorway_fit)
		var line:=row if row>=0 else -row-1
		if line>0 and line<(size.y if row>=0 else size.x)*2:
			trim_junctions(cuts[row],spans,row)
	return cuts

static func edge_offset(cuts: Dictionary,at: Vector2i,step: Vector2i) -> float:
	var row:=at.y if step.x else -at.x-1
	if not cuts.has(row):return 0.
	var i:=(at.x if step.x else at.y)>>1
	return cuts[row][i+1] if step.x+step.y>0 else -cuts[row][i]

const HEIGHT:=2.16

func _init() -> void:
	name="FrontDoor"
	if not panel:panel=make_panel()
	hinge.mesh=panel
	hinge.position=Vector3(-WIDTH*.5,.018,0.)
	add_child(hinge)

static func enamel(exterior:Dictionary) -> Color:
	# Restrict the shared door mesh set to painted trim colors. One leaf
	# serves both the distant facade and the hinged room entrance.
	match exterior.get("roof",{}).get("colorId",""):
		"chestnut":return Color("8c4031")
		"pine":return Color("28604d")
		"ocean":return Color("24567c")
		"slate":
			match exterior.get("wallColorId",""):
				"terracotta":return Color("265056")
				"white","sage":return Color("813044")
				"sand":return Color("495d79")
			return Color("39405b")
	return Color("174949")

func paint(exterior:Dictionary) -> void:
	var color:=enamel(exterior)
	if not painted.has(color):painted[color]=make_panel(color)
	hinge.mesh=painted[color]

func swing(open:bool,delta:float) -> void:
	var target:=1. if open else 0.
	if angle==target:return
	angle=move_toward(angle,target,delta*(3.9 if open else 2.15))
	hinge.rotation.y=smoothstep(0.,1.,angle)*1.48

static func make_panel(color:=Color("174949")) -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube:=BoxMesh.new().get_mesh_arrays()
	var part:=func(x:float,y:float,z:float,w:float,h:float,d:float,hex:String):
		var tone:=Color(hex).srgb_to_linear()
		var extent:=Vector3(w,h,d)
		for idx in cube[Mesh.ARRAY_INDEX]:
			tool.set_normal(cube[Mesh.ARRAY_NORMAL][idx])
			tool.set_color(tone)
			tool.add_vertex(Vector3(x+WIDTH*.5,y,z)+cube[Mesh.ARRAY_VERTEX][idx]*extent)
	part.call(0.,HEIGHT*.5,0.,WIDTH,HEIGHT,.047,color.to_html(false))
	for side in [-1.,1.]:
		# Inset satin glass lights over two raised timber panels.
		part.call(0.,1.546,.026*side,.655,.926,.014,color.darkened(.34).to_html(false))
		for i in 3:
			part.call(0.,1.267+.28*i,.036*side,.57,.24,.014,"78a7ad")
			part.call(0.,1.363+.28*i,.044*side,.57,.035,.005,"a0c2be")
		for i in [-1.,1.]:
			part.call(i*.209,.58,.029*side,.371,.808,.016,color.darkened(.34).to_html(false))
			part.call(i*.209,.58,.039*side,.322,.764,.018,color.lightened(.09).to_html(false))
			part.call(i*.209,.952,.05*side,.322,.014,.007,color.lightened(.3).to_html(false))
		part.call(0.,.077,.03*side,.725,.091,.014,"ad7841")
		part.call(.442,1.006,.04*side,.058,.198,.025,"d09a4b")
		part.call(.442,1.036,.069*side,.031,.039,.05,"714323")
		part.call(.385,1.036,.098*side,.156,.031,.026,"f3c778")
		part.call(.442,.965,.054*side,.01,.031,.006,"473127")
	for y in [.23,1.05,1.95]:part.call(-WIDTH*.5,y,-.023,.028,.115,.036,"dda455")
	tool.index()
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=.5
	tool.set_material(material)
	return tool.commit()
