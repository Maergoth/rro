extends "res://scripts/service_props.gd"
## Fixtures are in metres. Merge by object so an entire place setting,
## including the flatware, moves with its table in a single draw.
const INK:="222935"
const WALNUT:="522d23"
const COPPER:="b96a33"
const GOLD:="e5b764"
const PORCELAIN:="f8eacb"
const ENAMEL:="175654"
const STEEL:="9eacb1"
const TABLES:=["table-two","table-four","booth","banquette","precision-dining-booth","bar-seat","bar-pair"]
const UI=preload("res://scripts/atlas_ui.gd")
const Shade=preload("res://scripts/lamp_shade.gd")
const Finish=preload("res://scripts/home_finish.gd")
var fixture_paint:ShaderMaterial
var high:Node3D
var pendants:Array[Vector3]=[]
var diffusers:Array[Vector3]=[]
var hood_lights:Array[Vector3]=[]
var sconces:Array[Vector3]=[]
var spaces:Dictionary={}
var upper_spaces:Array[Dictionary]=[]
const Spaces=preload("res://scripts/floor_spaces.gd")
const STOREY=preload("res://scripts/movement.gd").STOREY
var house_glass:StandardMaterial3D
var dining_lens:=Shade.glass(1.)
var kitchen_lens:=Shade.glass(1.)
var counter_strip:ShaderMaterial
static var _strip_shader:Shader
var kitchen_strip:ShaderMaterial
var minute_hands:Array[Node3D]=[]
var hour_hands:Array[Node3D]=[]
var clock_time:=""
var receipts:Array[Node3D]=[]

# These meshes have fixed dimensions and read-only finishes. Keep clock hands,
# receipts, display controls and every light's dimmer on the new room. In
# particular, never carry across a ceiling or anything using fixture_paint.
const REUSABLE_FITTINGS:=[
	"ServicePOS"+ENAMEL,"ServicePOS"+WALNUT,"OrderScreen","HostSign",
	"FirstAid","KitStand","LightSwitch","Slider","OrderSlip","HouseClock","WalnutFrame"]

func reuse_fittings(previous:Dictionary) -> void:
	for key:String in REUSABLE_FITTINGS:
		if previous.has(key):meshes[key]=previous[key]

# Keep the same physical finish codes as the room furniture. UV.x is
# constant across each part, including settings appended at turned seats.
func refresh_surfaces(relief) -> void:
	if fixture_paint:fixture_paint=Finish.bind_pages(fixture_paint,relief)

func _coat(id:int) -> void:
	surface.set_uv(Vector2(id,0))

func _fixture(key:String) -> void:
	if not fixture_paint:fixture_paint=Finish.bind_pages(null)
	_finish(key).surface_set_material(0,fixture_paint)

func index_spaces(layout:Dictionary) -> void:
	spaces=Spaces.index(layout)
	upper_spaces.clear()
	if layout.has("editLevel"):return
	for floor_plan:Dictionary in layout.get("site",{}).get("upper",[]):
		upper_spaces.append(Spaces.index({"cells":floor_plan.cells,"floorTypes":layout.get("floorTypes",{})}))

# Use the bulb's actual position in metres, including offsets on turned hoods
# and wall lights. Kitchen fixtures keep their original, full-power material.
func space_at(at:Vector3) -> String:
	var level:=maxi(0,floori(at.y/STOREY))
	if level>upper_spaces.size():return ""
	var areas:Dictionary=upper_spaces[level-1] if level else spaces
	return areas.get(Vector2i(floori(at.x*2.),floori(at.z*2.)),"")

func in_kitchen(at:Vector3) -> bool:
	return space_at(at)=="kitchen"

func near_kitchen(at:Vector3) -> bool:
	for axis:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		if in_kitchen(at+axis*.5) or in_kitchen(at+axis):return true
	return false

func _bulb(node:MeshInstance3D,at:Vector3) -> void:
	if in_kitchen(at):return
	if not house_glass:house_glass=node.mesh.surface_get_material(0).duplicate()
	node.material_override=house_glass

func dim_bulbs(gain:float) -> void:
	dining_lens.set_shader_parameter("power",gain)
	if counter_strip:counter_strip.set_shader_parameter("power",gain)
	if house_glass:
		var value:=lerpf(.82,1.,gain)
		house_glass.albedo_color=Color(value,value,value)

func _lens(node:MeshInstance3D,at:Vector3,index:=0) -> void:
	node.set_surface_override_material(index,kitchen_lens if in_kitchen(at) else dining_lens)

func _hanging_light(fixture:Node3D) -> void:
	# Purchased pendants and acoustic lights mark only the actual glass as
	# Glow. Keep their enamel, brass and acoustic backing on the stock finish.
	for part:MeshInstance3D in fixture.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat:=part.mesh.surface_get_material(i)
			if mat and mat.resource_name=="Glow":_lens(part,fixture.position,i)

func _mesh(parent:Node3D,key:String,at:=Vector3.ZERO,yaw:=0.,flat:=false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=key
	parent.add_child(node)
	node.position=at
	node.rotation.y=yaw
	if not meshes.has(key):
		var page:=""
		if not flat:
			if key in ["HostSign","WalnutFrame","HouseClock","CofferedCeiling"]:page="timber"
			elif key=="OrderSlip":page="paper"
			elif key in ["LightSwitch","Slider"] or key.begins_with("ServicePOS"):page="resin"
		var made:=_textured(key,page)
		var mat:=made.surface_get_material(0) as StandardMaterial3D
		mat.vertex_color_is_srgb=true
		if flat:mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	node.mesh=meshes[key]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _box(at:Vector3,size:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	_part("box",at,size*.5,tint,tilt)

func _round(at:Vector3,width:float,height:float,tint:String) -> void:
	_part("disk",at,Vector3(width,height,width)*.5,tint)

# Revolve an enamel or metal section. The profile can turn back under a
# rim so that a fixture seen from below has a real underside.
func _profile(at:Vector3,rings:Array,tints:Array,steps:=24,coats:Array=[],stretch:=1.) -> void:
	for i in range(1,rings.size()):
		if coats:_coat(coats[i-1])
		var a:Vector2=rings[i-1]
		var b:Vector2=rings[i]
		var slope:=Vector2(a.y-b.y,b.x-a.x).normalized()
		var tint:=Color(tints[i-1])
		var face:=[2,1,3] if a.x==0. else [0,1,2] if b.x==0. else [0,1,2,2,1,3]
		for j in steps:
			for k in face:
				var angle:float=TAU*(j+(k&1))/steps
				var radial:=Vector3(sin(angle),0,cos(angle))
				var section:=a if k<2 else b
				surface.set_color(tint)
				var normal:=radial*slope.x+Vector3.UP*slope.y
				normal.x/=stretch
				radial.x*=stretch
				surface.set_normal(normal.normalized())
				surface.add_vertex(at+radial*section.x+Vector3.UP*section.y)

func _pendant(parent:Node3D,point:Vector3,finish:String) -> void:
	pendants.append(point)
	var key:="Pendant-"+finish
	if not meshes.has(key):
		_start()
		_coat(Finish.ALLOY)
		_round(Vector3(0,.472,0),.148,.026,INK)
		_round(Vector3(0,.453,0),.086,.018,GOLD)
		_coat(Finish.PLAIN)
		_round(Vector3(0,.337,0),.011,.235,INK)
		_coat(Finish.ALLOY)
		_round(Vector3(0,.215,0),.048,.075,COPPER)
		_round(Vector3(0,.199,0),.076,.02,GOLD)
		_profile(Vector3.ZERO,[Vector2(.037,.186),Vector2(.082,.174),Vector2(.131,.147),
			Vector2(.178,.099),Vector2(.219,.03),Vector2(.239,.021),Vector2(.239,.003),
			Vector2(.229,0)],[GOLD,finish,finish,finish,COPPER,GOLD,INK],32,
			[Finish.ALLOY,Finish.ENAMEL,Finish.ENAMEL,Finish.ENAMEL,Finish.ALLOY,Finish.ALLOY,Finish.PLAIN])
		_fixture(key)
	_mesh(parent,key,point)
	if not meshes.has("FrostedGlass"):
		_start()
		# UV.y=2 keeps the opaque backing in the same draw as the globe.
		surface.set_uv(Vector2(0,2))
		_profile(Vector3.ZERO,[Vector2(.229,0),Vector2(.208,.009),Vector2(.161,.07),Vector2(.09,.094)],
			["c68442","eda953","ffdb95"],32)
		surface.set_uv(Vector2.ZERO)
		_part("ball",Vector3(0,.063,0),Vector3(.099,.085,.099),"fff8d6")
	_lens(_mesh(parent,"FrostedGlass",point,0.,true),point)

# The bar's concealed strip sits in the brass lip below the worktop.
# Keep its warm falloff on the cabinet, out of neighbouring aisles.
func _counter_light(counter:MeshInstance3D) -> void:
	if not _strip_shader:
		_strip_shader=Shader.new()
		_strip_shader.code="""
shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never;
uniform float power=1.;
varying float height;
void vertex(){height=VERTEX.y;}
void fragment(){
	if(height>.872){discard;}
	float glow=height>=.859?.8:.31*exp(-(.859-height)*8.);
	vec3 amber=vec3(1.,.61,.27)*glow*mix(.4,1.,power);
	ALBEDO=OUTPUT_IS_SRGB?amber:pow(amber,vec3(2.2));
}
"""
	if not counter_strip:
		counter_strip=ShaderMaterial.new()
		counter_strip.shader=_strip_shader
	if in_kitchen(counter.position):
		if not kitchen_strip:
			kitchen_strip=counter_strip.duplicate()
			kitchen_strip.set_shader_parameter("power",1.)
		counter.material_overlay=kitchen_strip
	else:counter.material_overlay=counter_strip

func _panel(p:Vector3) -> void:
	diffusers.append(p+Vector3.DOWN*.065)
	_box(p,Vector3(.872,.066,.302),"718387")
	_box(p+Vector3.DOWN*.034,Vector3(.837,.015,.27),INK)

func _ceiling(view,layout:Dictionary,shades:Array[Vector3]) -> void:
	# The freeform roof has its own lights, overhangs and staircase openings.
	if layout.has("site"):return
	# A single ceiling mesh replaces separate grid tiles in worker view
	# and a second, incompatible ceiling in guest view.
	var width:float=view.map_size.x
	var depth:float=view.map_size.y
	var h:float=view.WALL_HEIGHT
	for key in ["CofferedCeiling","Diffusers","KitchenDiffusers"]:meshes.erase(key)
	_start()
	_box(Vector3(width*.5,h+.032,depth*.5),Vector3(width+.032,.068,depth+.032),"f1ddbc")
	for x in range(1,ceili(width),2):
		_box(Vector3(x,h-.018,depth*.5),Vector3(.096,.057,depth),WALNUT)
		_box(Vector3(x,h-.048,depth*.5),Vector3(.067,.009,depth),"995935")
	for z in range(1,ceili(depth),2):
		_box(Vector3(width*.5,h-.009,z),Vector3(width,.026,.067),"a46f4a")
	# The insulated walk-in has a lower ceiling. Large units already have
	# a pair of strips, while compact units need a panel under the cabinet.
	var cooler:=Rect2i()
	var strips:Array[Vector3]=[]
	if layout.get("walkIn"):
		var area:Dictionary=layout.walkIn
		cooler=Rect2i(area.x,area.y,area.width,area.height)
		var center:=Vector3(area.x+area.width*.5,0,area.y+area.height*.5)*.5
		if minf(area.width,area.height)<5.:_panel(center+Vector3.UP*2.36)
		else:
			var across:Vector3=Vector3.RIGHT*area.width if area.door.edge in ["north","south"] else Vector3.BACK*area.height
			for side in [-1.,1.]:strips.append(center+across*side*.12+Vector3.UP*2.30)
	# Leave the dining grid clear where pendants already cover the tables.
	for x in range(4,int(layout.width),6):
		for z in range(3,int(layout.height),6):
			if cooler.has_point(Vector2i(x,z)):continue
			var section:String=spaces.get(Vector2i(x,z),"")
			if section.is_empty() or section=="outdoor":continue
			if section in ["dining","bar"] and shades.any(func(s:Vector3):return Vector2(s.x,s.z).distance_squared_to(Vector2(x,z)*.5)<3.24):continue
			_panel(Vector3(x*.5,h-.05,z*.5))
	# Narrow kitchens may fall between every column on the ceiling grid.
	# Add a panel only where the nearest kitchen light would miss a worktop.
	var covered:={}
	for p in diffusers+strips:
		if in_kitchen(p):_cover_prep(covered,p)
	for tile:Vector2i in spaces:
		if spaces[tile]!="kitchen" or covered.has(tile) or cooler.has_point(tile):continue
		var mid:=Vector3(clampf(tile.x*.5+.25,.48,width-.48),h-.05,tile.y*.5+.25)
		if not in_kitchen(mid):continue
		_panel(mid)
		_cover_prep(covered,mid)
	_mesh(high,"CofferedCeiling")
	# Preserve batching, with at most one extra draw for the kitchen circuit.
	var groups:={}
	for p in diffusers:
		var key:="KitchenDiffusers" if in_kitchen(p) else "Diffusers"
		if not groups.has(key):groups[key]=[]
		groups[key].append(p)
	for key in groups:
		_start()
		for p:Vector3 in groups[key]:
			for side in [-1.,1.]:_box(p+Vector3(0,.018,.062*side),Vector3(.786,.021,.101),"fffaf0")
		_bulb(_mesh(high,key,Vector3.ZERO,0.,true),groups[key][0])
	diffusers.append_array(strips)

func _cover_prep(covered:Dictionary,at:Vector3) -> void:
	var point:=Vector2(at.x,at.z)*2.-Vector2.ONE*.5
	for x in range(floori(point.x)-5,ceili(point.x)+6):
		for y in range(floori(point.y)-5,ceili(point.y)+6):
			if point.distance_squared_to(Vector2(x,y))<=25.:covered[Vector2i(x,y)]=true

func _setting(p:Vector3,side:float,small:bool) -> void:
	# Use the outside edge opposite the guest's glass. The cleared centre
	# remains free for the actual meal, menu and table checks.
	var span:=.163 if small else .245
	var cloth:=p+Vector3(0,.7505,0)
	_coat(Finish.CLOTH)
	_box(cloth,Vector3(span,.002,.316),"4b3025")
	_box(cloth+Vector3.UP*.001,Vector3(span-.006,.002,.309),"b98047")
	_box(cloth+Vector3.UP*.002,Vector3(span-.011,.002,.305),"e4ca9c")
	var n:=p+Vector3(0,.756,side*.133)
	_box(n,Vector3(.144,.006,.047),ENAMEL)
	_box(n+Vector3.UP*.004,Vector3(.136,.004,.041),"317570")
	for offset in [-.055,.055]:
		_box(n+Vector3(offset,.0065,0),Vector3(.003,.001,.04),PORCELAIN)
	# Fork and spoon. Keep distinct tines even at the closest guest FOV.
	_coat(Finish.ALLOY)
	for sw in [-1,1]:
		var handle:=n+Vector3(-.022*side,.009,sw*.009)
		_box(handle,Vector3(.103,.003,.006),STEEL)
		_box(handle+Vector3(0,.0016,.001),Vector3(.097,.001,.002),PORCELAIN)
		var head:=n+Vector3(.047*side,.009,sw*.009)
		if sw<0:
			_box(head-Vector3(.017*side,0,0),Vector3(.014,.003,.014),STEEL)
			for j in 4:_box(head+Vector3(0,0,(j-1.5)*.004),Vector3(.023,.002,.002),PORCELAIN)
		else:
			# Pressed steel with a shallow bowl and a rolled outer lip.
			_profile(head,[Vector2(0,-.002),Vector2(.005,-.0015),Vector2(.008,.001),
				Vector2(.009,.002),Vector2(.009,.001),Vector2(.005,-.0025),Vector2(0,-.003)],
				[STEEL,"c8d4d5","dae3df",STEEL,"82949c",STEEL],14,[],2.25)
	_box(n-Vector3(.018*side,-.012,0),Vector3(.011,.003,.047),GOLD)

func _shakers(p:Vector3) -> void:
	_coat(Finish.WOOD)
	_box(p+Vector3.UP*.006,Vector3(.074,.012,.139),WALNUT)
	_coat(Finish.ALLOY)
	_box(p+Vector3.UP*.013,Vector3(.07,.003,.134),GOLD)
	for direction in [-1.,1.]:
		var q:=p+Vector3(0,.015,direction*.033)
		var glaze:=PORCELAIN if direction<0. else "294948"
		var foot:="ded4bb" if direction<0. else "193534"
		# Rolled foot, rounded shoulder, enamel band and a spun brass lid.
		_profile(q,[Vector2(0,0),Vector2(.021,0),Vector2(.024,.004),Vector2(.024,.009),
			Vector2(.023,.011),Vector2(.024,.055),Vector2(.023,.058),Vector2(.023,.061),
			Vector2(.022,.067),Vector2(.017,.074),Vector2(.017,.077),Vector2(.019,.079),
			Vector2(.019,.086),Vector2(.016,.089),Vector2(0,.09)],
			[foot,STEEL,GOLD,foot,glaze,glaze,GOLD,glaze,glaze,INK,COPPER,GOLD,GOLD,"f5cc7b"],16,
			[Finish.ENAMEL,Finish.ALLOY,Finish.ALLOY,Finish.ENAMEL,Finish.ENAMEL,
			Finish.ENAMEL,Finish.ALLOY,Finish.ENAMEL,Finish.ENAMEL,Finish.ALLOY,
			Finish.ALLOY,Finish.ALLOY,Finish.ALLOY,Finish.ALLOY])
		var holes:=5 if direction<0. else 3
		for j in holes:
			var phase:=TAU*j/holes
			_round(q+Vector3(sin(phase)*.009,.0897,cos(phase)*.009),.003,.0009,INK)

func _table(model:Node3D,obj:Dictionary,library) -> void:
	var id:String=obj.definitionId
	# Owner-selected centrepieces and alternate circular tops use their
	# own footprint. Never duplicate a place setting or cover a socket.
	if obj.get("tabletop",{}).get("sku") or (id=="table-two" and obj.get("variant")=="alternate"):return
	var entry:Dictionary=library.index[model.get_meta("model_key")]
	var key:="Setting-"+id+("-alt" if id=="banquette" and obj.get("variant")=="alternate" else "")
	if not meshes.has(key):
		# Reuse the same cutlery and mat around a circular or square top.
		# Bake all the settings into a single draw for the entire table.
		if not meshes.has("Setting-single"):
			_start()
			_setting(Vector3.ZERO,1.,false)
			_fixture("Setting-single")
		_start()
		match id:
			"table-two":
				for side in [-1.,1.]:_setting(Vector3(-side*.116,0,0),side,true)
			"table-four","booth":
				for side in [-1.,1.]:
					for z in [-1.,1.]:
						_setting(Vector3(-side*(.23 if id=="booth" else .255),0,z*.214),side,false)
				_shakers(Vector3(0,.749,0))
			_:
				for seat in entry.seats:
					var basis:Basis=library.facing(seat)
					var center:Vector3=library.hip(seat)+basis.z*float(seat.get("reach",.425))
					surface.append_from(meshes["Setting-single"],0,Transform3D(basis.rotated(Vector3.UP,-PI*.5),center))
				# The imported mats use indices, while shakers add raw vertices.
				surface.deindex()
				if id=="banquette":
					for side in [-1.,1.]:_shakers(Vector3(side*.41,.749,.06))
				elif entry.seats.size()>3:_shakers(Vector3(0,.749,0))
		_fixture(key)
	_mesh(model,key)

func _hood(point:Vector3,yaw:float) -> void:
	hood_lights.append(point+Vector3(0,1.97,.297).rotated(Vector3.UP,yaw))
	if not meshes.has("Extractor"):
		_start()
		_coat(Finish.ALLOY)
		_box(Vector3(0,2.445,0),Vector3(.747,.412,.498),"748491")
		for y in [2.332,2.565]:_box(Vector3(0,y,0),Vector3(.766,.034,.516),"475763")
		_box(Vector3(0,2.229,0),Vector3(1.312,.166,.649),"78828a")
		_box(Vector3(0,2.134,0),Vector3(1.464,.164,.794),STEEL)
		_box(Vector3(0,2.043,0),Vector3(1.478,.061,.813),"4c5760")
		_box(Vector3(0,2.02,0),Vector3(1.486,.027,.824),"d4dcdf")
		_coat(Finish.PLAIN)
		_box(Vector3(0,2.003,0),Vector3(1.38,.024,.742),INK)
		for side in [-1.,1.]:
			_box(Vector3(.483*side,2.112,.399),Vector3(.288,.077,.016),"425560")
			for i in 4:
				_box(Vector3(.483*side+(i-1.5)*.058,2.115,.409),Vector3(.039,.03,.012),"90dfb6" if i==0 else "95a4ae")
		_coat(Finish.ALLOY)
		for i in 26:
			_box(Vector3((i-12.5)*.049,1.986,-.044),Vector3(.028,.034,.517),"82939b",Vector3(0,0,-.41))
		_fixture("Extractor")
	_mesh(high,"Extractor",point,yaw)
	if not meshes.has("TaskLight"):
		_start()
		_box(Vector3(0,1.987,.297),Vector3(1.164,.018,.063),"fff6d4")
	_bulb(_mesh(high,"TaskLight",point,yaw,true),hood_lights.back())

const Taps=preload("res://scripts/dispenser_art.gd")
func _fountain(model:Node3D,count:=4) -> void:
	var key:="Fountain" if count==4 else "Fountain10"
	if not meshes.has(key):
		_start()
		# The front shelf is below the tap sightline. Leave headroom for
		# a full glass and its straw, with both tray stacks over the taps.
		_coat(Finish.ALLOY)
		_box(Vector3(0,.902,.233),Vector3(.926,.035,.431),STEEL)
		_coat(Finish.PLAIN)
		_box(Vector3(0,.922,.233),Vector3(.91,.004,.414),INK)
		_coat(Finish.ALLOY)
		_box(Vector3(0,.903,.451),Vector3(.916,.018,.005),ENAMEL)
		for side in [-1.,1.]:
			_box(Vector3(side*.424,.797,.228),Vector3(.025,.178,.389),STEEL)
			_box(Vector3(side*.445,.861,.233),Vector3(.021,.052,.42),COPPER)
		_coat(Finish.PLAIN)
		for slot in 8:
			var pad:=Vector3(-.374+.217*(slot%4),.924,.34-.2*(slot>>2))
			_round(pad,.127,.0019,"264b53")
			_box(pad+Vector3(.103,0.,.03),Vector3(.085,.002,.004),GOLD)
		# One stationary mesh for both the hot brewer and cold taps.
		_coat(Finish.ENAMEL)
		preload("res://scripts/brew_machine.gd").shell(self)
		_box(Vector3(.191,1.057,-.232),Vector3(.354,.034,.266),INK)
		_coat(Finish.ALLOY)
		_box(Vector3(.191,1.075,-.224),Vector3(.341,.011,.229),STEEL)
		for i in 14:_box(Vector3(.044+.022*i,1.082,-.188),Vector3(.01,.006,.132),INK)
		_box(Vector3(.191,1.227,-.327),Vector3(.348,.329,.086),"576575")
		_coat(Finish.ENAMEL)
		_box(Vector3(.191,1.406,-.237),Vector3(.37,.101,.245),INK)
		_box(Vector3(.191,1.457,-.237),Vector3(.349,.017,.222),COPPER)
		_box(Vector3(.191,1.405,-.361),Vector3(.323,.073,.006),ENAMEL)
		for i in 8:
			_box(Vector3(.191,1.135+.021*i,-.371),Vector3(.273,.008,.005),INK)
		for side in [-1.,1.]:
			_box(Vector3(.191+.174*side,1.232,-.327),Vector3(.005,.298,.062),"798e9a")
			for j in 5:_box(Vector3(.191+.178*side,1.132+.017*j,-.327),Vector3(.004,.008,.047),INK)
		for i in count:
			var x:=Taps.spout_x(i,count)
			var k:=1. if count==4 else .425
			var color:String=Taps.HUES[i]
			_coat(Finish.ENAMEL)
			_box(Vector3(x,1.412,-.111),Vector3(.074*k,.069,.008),color)
			_part("disk",Vector3(x,1.415,-.104),Vector3(.019*k,.003,.019*k),PORCELAIN,Vector3(PI*.5,0,0))
			_box(Vector3(x,1.41,-.1),Vector3(.023*k,.006,.003),color,Vector3(0,0,.35))
			_coat(Finish.ALLOY)
			_round(Vector3(x,1.345,-.172),.044*sqrt(k),.036,STEEL)
			_round(Vector3(x,1.327,-.172),.024*sqrt(k),.024,INK)
			_box(Vector3(x,1.237,-.253),Vector3(.029*sqrt(k),.145,.012),"c5d1cd",Vector3(.2,0,0))
		_fixture(key)
	_mesh(model,key)
	model.set_meta("tap_count",count)

# One half-metre tile, with the display and keypad facing the work point.
func service_terminal(parent:Node3D,point:Vector3,yaw:float,alternate:=false) -> MeshInstance3D:
	var shell:=WALNUT if alternate else ENAMEL
	var key:="ServicePOS"+shell
	var tilt:=Vector3(-.19,0,0)
	var pivot:=Vector3(0,1.245,.082)
	if not meshes.has(key):
		_start()
		_box(Vector3(0,.026,0),Vector3(.48,.052,.46),INK)
		_box(Vector3(0,.088,-.025),Vector3(.414,.072,.334),"142c35")
		_box(Vector3(0,.121,-.018),Vector3(.454,.014,.399),GOLD)
		_box(Vector3(0,.47,-.018),Vector3(.45,.685,.393),shell)
		_box(Vector3(0,.468,.18),Vector3(.392,.616,.008),"132835")
		_box(Vector3(0,.468,.186),Vector3(.373,.598,.008),shell)
		_box(Vector3(0,.692,.196),Vector3(.16,.016,.018),GOLD)
		for i in 4:
			_box(Vector3(0,.227+.033*i,.192),Vector3(.232,.013,.005),"132835")
		# Recess the shelf beneath its brass cap and set the keypad 6 mm
		# inside each side of the continuous back panel.
		_box(Vector3(0,.835,.004),Vector3(.466,.054,.458),INK)
		_box(Vector3(0,.866,.007),Vector3(.47,.012,.459),GOLD)
		_box(Vector3(0,1.165,-.076),Vector3(.45,.59,.279),shell)
		var pad:=Vector3(0,.938,.104)
		var slope:=Vector3(.35,0,0)
		var pad_basis:=Basis.from_euler(slope)
		_box(pad,Vector3(.438,.055,.239),STEEL,slope)
		for row in 4:
			for col in 4:
				var tint:String=INK if col<3 else ["dd6956",GOLD,ENAMEL,"4caf8a"][row]
				var button:=pad+pad_basis*Vector3(.022+.045*col,.034,-.036+.041*row)
				_box(button,Vector3(.038,.016,.031),tint,slope)
		_box(Vector3(-.111,.968,.128),Vector3(.172,.021,.092),INK,slope)
		_box(Vector3(-.111,.983,.117),Vector3(.136,.012,.02),GOLD,slope)
		_box(Vector3(-.111,1.016,.147),Vector3(.109,.09,.003),PORCELAIN,Vector3(.71,0,0))
		for i in 4:
			_box(Vector3(-.118,1.002+i*.009,.139+i*.008),Vector3(.068,.003,.003),INK)
		_box(pivot,Vector3(.473,.446,.13),INK,tilt)
		_box(pivot+Basis.from_euler(tilt)*Vector3(0,0,.066),Vector3(.43,.32,.006),STEEL,tilt)
		_box(Vector3(0,1.468,-.034),Vector3(.477,.022,.352),GOLD)
		_box(Vector3(0,1.49,-.035),Vector3(.468,.02,.347),shell)
	var kiosk:=_mesh(parent,key,point,yaw)
	kiosk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not meshes.has("OrderScreen"):
		_start()
		_box(Vector3.ZERO,Vector3(.418,.308,.004),"e1f6ef")
		_box(Vector3(0,.124,.003),Vector3(.417,.056,.002),ENAMEL)
		for col in 4:
			var tint:String=[GOLD,"58c7ad","e67b54","90b9e3"][col]
			_box(Vector3(-.15+.098*col,.124,.005),Vector3(.086,.031,.002),tint)
			for row in 4:
				var y:=.058-.054*row
				var size:=.077 if row%2==0 else .054
				if col==0:_box(Vector3(-.18+size*.5,y,.003),Vector3(size,.009,.002),INK)
				else:_box(Vector3(-.15+.098*col,y,.003),Vector3(.086,.042,.002),tint)
	var display:=_mesh(kiosk,"OrderScreen",pivot+Basis.from_euler(tilt)*Vector3(0,0,.071),0.,true)
	display.rotation=tilt
	var badge:=_letter(kiosk,pivot+Basis.from_euler(tilt)*Vector3(0,.187,.067),"P O S",.036)
	badge.rotation=tilt
	return kiosk

var dimmer:Node3D
var kit:Node3D

func _medical_kit(mount) -> void:
	kit=null
	if not mount:return
	var normal:=Vector3(mount.dx,0,mount.dy)
	var pole:=normal.is_zero_approx()
	if pole:normal=Vector3.BACK
	var point:=Vector3(mount.x*.5,1.60,mount.y*.5)+normal*.09
	if not meshes.has("FirstAid"):
		_start()
		_box(Vector3.ZERO,Vector3(.402,.302,.101),INK)
		_box(Vector3(0,0,.032),Vector3(.394,.294,.058),PORCELAIN)
		_box(Vector3(0,0,.062),Vector3(.368,.272,.014),ENAMEL)
		_box(Vector3(0,.028,.072),Vector3(.144,.046,.008),"dbffed")
		_box(Vector3(0,.028,.072),Vector3(.046,.144,.008),"dbffed")
		for side in [-1.,1.]:
			_box(Vector3(.122*side,.153,.024),Vector3(.048,.014,.072),STEEL)
			_box(Vector3(.122*side,-.144,.064),Vector3(.044,.036,.021),GOLD)
			_box(Vector3(.122*side,-.142,.077),Vector3(.022,.008,.006),INK)
			_box(Vector3(-.196,.09*side,.012),Vector3(.024,.047,.036),STEEL)
	kit=_mesh(high,"FirstAid",point,atan2(normal.x,normal.z))
	_letter(kit,Vector3(0,-.09,.073),"FIRST AID",.032)
	if pole:
		if not meshes.has("KitStand"):
			_start()
			_box(Vector3(0,-.80,-.075),Vector3(.052,1.58,.05),STEEL)
			_box(Vector3(0,-1.58,-.075),Vector3(.33,.04,.27),ENAMEL)
		_mesh(kit,"KitStand",Vector3.ZERO)

func _light_switch(wall:Dictionary) -> void:
	dimmer=null
	if wall.is_empty():return
	var normal:=Vector3(wall.dx,0,wall.dy)
	var point:=Vector3(wall.x*.5,1.18,wall.y*.5)+normal*.053
	if not meshes.has("LightSwitch"):
		_start()
		_box(Vector3.ZERO,Vector3(.167,.243,.023),INK)
		_box(Vector3(0,0,.013),Vector3(.156,.232,.01),GOLD)
		_box(Vector3(0,0,.02),Vector3(.146,.222,.008),ENAMEL)
		_box(Vector3(-.013,-.02,.025),Vector3(.014,.135,.006),INK)
		for i in 3:
			_box(Vector3(.045,-.073+.053*i,.025),Vector3(.012+i*.009,.006,.003),PORCELAIN)
	var plate:=_mesh(high,"LightSwitch",point,atan2(normal.x,normal.z))
	_letter(plate,Vector3(0,.075,.026),"LIGHTS",.025)
	if not meshes.has("Slider"):
		_start()
		_box(Vector3.ZERO,Vector3(.065,.035,.026),PORCELAIN)
		_box(Vector3(0,0,.014),Vector3(.047,.005,.004),COPPER)
	dimmer=_mesh(plate,"Slider",Vector3(-.013,.033,.039))

func _letter(parent:Node3D,at:Vector3,word:String,size:float,reverse:=false) -> Label3D:
	var title:=Label3D.new()
	parent.add_child(title)
	title.font=UI.font(780,true)
	title.text=word
	title.font_size=64
	title.pixel_size=size/64.
	title.modulate=Color(PORCELAIN)
	title.outline_size=0
	title.position=at
	title.double_sided=false
	if reverse:title.rotation.y=PI
	return title

func _host(model:Node3D) -> void:
	if not meshes.has("HostSign"):
		_start()
		_box(Vector3(0,.783,0),Vector3(.39,.027,.084),WALNUT)
		_box(Vector3(0,.801,0),Vector3(.361,.011,.053),GOLD)
		_box(Vector3(0,.9,0),Vector3(.389,.19,.026),WALNUT)
		_box(Vector3(0,.9,0),Vector3(.373,.174,.028),GOLD)
		_box(Vector3(0,.9,0),Vector3(.363,.165,.032),ENAMEL)
		for side in [-1.,1.]:
			for x in [-.139,.139]:
				_box(Vector3(x,.9,.017*side),Vector3(.012,.012,.002),GOLD,Vector3(0,0,PI*.25))
		# A row of upright menu covers and a horizontal brass retainer.
		for i in 5:
			var x:float=-.336
			var z:float=-.024+i*.013
			_box(Vector3(x,.904+.006*(i%2),z),Vector3(.161,.266,.012),ENAMEL if i%2 else "193c3d")
			_box(Vector3(x,.908+.006*(i%2),z),Vector3(.157,.261,.005),PORCELAIN)
			_box(Vector3(x-.071,.904,z),Vector3(.005,.263,.013),GOLD)
		_box(Vector3(-.336,.812,.041),Vector3(.174,.019,.012),GOLD)
		for x in [-.417,-.255]:_box(Vector3(x,.792,.041),Vector3(.012,.044,.012),COPPER)
	var signboard:=_mesh(model,"HostSign",Vector3(0,0,-.16))
	for side in [-1.,1.]:
		_letter(signboard,Vector3(0,.9,.018*side),"Please wait\nto be seated",.043,side<0.)

func _bottle(p:Vector3,tint:String) -> void:
	_coat(Finish.ENAMEL)
	_round(p+Vector3.UP*.066,.067,.132,tint)
	_coat(Finish.PLAIN)
	_round(p+Vector3.UP*.075,.068,.06,PORCELAIN)
	_round(p+Vector3.UP*.066,.069,.012,tint)
	_round(p+Vector3.UP*.137,.071,.015,INK)
	_coat(Finish.ALLOY)
	_round(p+Vector3.UP*.154,.021,.023,STEEL)
	_coat(Finish.PLAIN)
	_box(p+Vector3(.016,.168,0),Vector3(.052,.01,.016),INK)

func _prep(model:Node3D) -> void:
	if not meshes.has("Seasoning"):
		_start()
		for i in 2:_bottle(Vector3(.555+i*.092,.718,.098),"b6432a" if i==0 else "d79826")
		# A folded striped towel, beside the board and clear of the food.
		_coat(Finish.CLOTH)
		_box(Vector3(-.591,.728,.092),Vector3(.162,.027,.183),PORCELAIN)
		for i in 3:_box(Vector3(-.634+i*.012,.742,.092),Vector3(.006,.002,.183),ENAMEL)
		_fixture("Seasoning")
	_mesh(model,"Seasoning")

func _shelf(p:Vector3,yaw:float) -> void:
	if not meshes.has("Shelf"):
		_start()
		_coat(Finish.ALLOY)
		for side in [-1.,1.]:
			_box(Vector3(side*.471,-.061,.018),Vector3(.041,.197,.031),INK)
			_box(Vector3(side*.471,-.09,.081),Vector3(.027,.184,.027),STEEL,Vector3(.927,0,0))
		_box(Vector3(0,0,.133),Vector3(1.205,.034,.261),STEEL)
		_box(Vector3(0,-.011,.256),Vector3(1.214,.038,.019),INK)
		for i in 3:
			var at:=Vector3(-.474+.154*i,.017,.132)
			var hue:String=["aa4933","dca148","487764"][i]
			_coat(Finish.ENAMEL)
			_round(at+Vector3.UP*.122,.128,.244,hue)
			_coat(Finish.PLAIN)
			_round(at+Vector3.UP*.111,.13,.083,PORCELAIN)
			_round(at+Vector3.UP*.138,.131,.008,hue)
			_round(at+Vector3.UP*.086,.131,.004,hue)
			_coat(Finish.ALLOY)
			_round(at+Vector3.UP*.249,.138,.023,INK)
			_round(at+Vector3.UP*.264,.121,.009,GOLD)
		_coat(Finish.ENAMEL)
		for i in 7:
			var y:=.029+.019*i
			_round(Vector3(.086,y,.133),.206,.018,PORCELAIN)
			_round(Vector3(.086,y+.007,.133),.211,.005,ENAMEL)
		for i in 4:
			var pos:=Vector3(.382,.073+.051*i,.131)
			_part("bowl",pos,Vector3(.113,.056,.113),PORCELAIN)
			_round(pos+Vector3.UP*.05,.224,.011,"238682")
		_fixture("Shelf")
	_mesh(high,"Shelf",p,yaw)

func _pass(model:Node3D) -> void:
	if not meshes.has("TicketRail"):
		_start()
		_coat(Finish.ALLOY)
		_box(Vector3(0,1.111,.037),Vector3(1.243,.04,.025),INK)
		_box(Vector3(0,1.115,.052),Vector3(1.234,.016,.008),STEEL)
		_coat(Finish.ENAMEL)
		_box(Vector3(.618,.771,.132),Vector3(.135,.136,.134),INK)
		_box(Vector3(.618,.847,.132),Vector3(.133,.016,.131),"606f74")
		_box(Vector3(.618,.856,.12),Vector3(.108,.006,.017),INK)
		_coat(Finish.PLAIN)
		_box(Vector3(.618,.873,.121),Vector3(.093,.03,.003),PORCELAIN,Vector3(-.08,0,0))
		_box(Vector3(.66,.815,.2),Vector3(.011,.007,.003),"60e6a7")
		_fixture("TicketRail")
	_mesh(model,"TicketRail")
	if receipts:return
	if not meshes.has("OrderSlip"):
		_start()
		_box(Vector3(0,0,0),Vector3(.111,.15,.003),PORCELAIN)
		_box(Vector3(0,.049,.002),Vector3(.096,.041,.002),"be4633")
		for line in 5:
			_box(Vector3(-.012,.023-.016*line,.002),Vector3(.061 if line%2 else .043,.006,.002),INK)
			_box(Vector3(.037,.023-.016*line,.002),Vector3(.011,.006,.002),INK)
	for i in 7:
		var slip:=_mesh(model,"OrderSlip",Vector3(-.49+i*.162,1.021,.045))
		_letter(slip,Vector3(0,.049,.004),"",.03)
		slip.hide()
		receipts.append(slip)

func service(data:Dictionary) -> void:
	if is_instance_valid(dimmer):
		dimmer.position.y=-.073+.053*clampi(int(data.get("shift",{}).get("lightLevel",2)),0,2)
	var tickets:={}
	var loaded:={}
	var tables:={}
	for party in data.get("parties",[]):tables[party.id]=party.get("tableLabel")
	for task in data.get("tasks",[]):
		if task.get("challengeKind")=="tray" and int(task.get("phaseIndex",0))>0:loaded[task.id]=true
		if task.get("activityId")=="cook-heat-control" and task.get("partyId"):
			tickets[task.id]=tables.get(task.partyId,"")
	for row in data.get("pass",[]):
		if row.get("taskId") and not loaded.has(row.taskId):tickets[row.taskId]=row.get("table","")
	var labels:=tickets.values()
	for i in receipts.size():
		var slip:=receipts[i]
		slip.visible=i<labels.size()
		if slip.visible:
			var title:=slip.get_child(0) as Label3D
			title.text=str(labels[i]).get_slice(" ",0).left(4) if labels[i] else ""
	var local:String=data.get("shift",{}).get("service",{}).get("localTime","")
	if clock_time==local or not local.contains(":"):return
	clock_time=local
	var minute:=int(local.get_slice(":",1))
	var hour:=int(local.get_slice(":",0))%12
	for hand in minute_hands:hand.rotation.z=-TAU*minute/60.
	for hand in hour_hands:hand.rotation.z=-TAU*(hour+minute/60.)/12.

func _clock(p:Vector3,yaw:float) -> void:
	if not meshes.has("HouseClock"):
		_start()
		for ring in [[.195,.029,.02,INK],[.184,.022,.038,GOLD],[.168,.018,.047,PORCELAIN]]:
			_part("disk",Vector3(0,0,ring[2]),Vector3(ring[0],ring[1],ring[0]),ring[3],Vector3(PI*.5,0,0))
		for i in 12:
			var angle:=i*TAU/12.
			_box(Vector3(sin(angle)*.143,cos(angle)*.143,.069),Vector3(.009,.029 if i%3==0 else .013,.004),INK,Vector3(0,0,-angle))
		_part("disk",Vector3(0,0,.085),Vector3(.014,.006,.014),"a83b29",Vector3(PI*.5,0,0))
	var clock:=_mesh(high,"HouseClock",p,yaw)
	for long_hand in [true,false]:
		var length:=.128 if long_hand else .084
		var key:="Minutes" if long_hand else "Hours"
		if not meshes.has(key):
			_start()
			_box(Vector3(0,length*.43,.075 if long_hand else .08),Vector3(.008 if long_hand else .014,length,.005),INK)
		var hand:=_mesh(clock,key)
		if long_hand:minute_hands.append(hand)
		else:hour_hands.append(hand)

# Load only the prints actually on display. Each imported texture has its
# own mip chain and is shared across rooms by Godot's resource cache.
const FRAME_WIDTH:=1.215
const PRINTS:=["Harbor","Grove","Alpine","Lemons","Tram","Espresso","Koi","Dahlias",
	"Mesa","Pagoda","Riviera","Aurora","Bistro","Figs","Marsh","Balloons"]

func _print_order(layout:Dictionary) -> Array:
	# A local shuffle keeps the same collection across shifts without touching
	# gameplay randomness. The host stand anchors older layouts without an ID.
	var venue:=str(layout.get("restaurantId",""))
	if venue.is_empty():
		for obj in layout.get("objects",[]):
			if obj.definitionId=="host-stand":
				venue=str(obj.get("id",""))
				break
	var rng:=RandomNumberGenerator.new()
	rng.seed=venue.hash()
	var order:=range(PRINTS.size())
	for i in range(order.size()-1,0,-1):
		var other:=rng.randi_range(0,i)
		var temp:int=order[other]
		order[other]=order[i]
		order[i]=temp
	return order

func _print(p:Vector3,yaw:float,variant:int) -> void:
	if not meshes.has("WalnutFrame"):
		_start()
		_box(Vector3.ZERO,Vector3(FRAME_WIDTH,.895,.064),"321f1b")
		_box(Vector3(0,0,.031),Vector3(1.19,.87,.022),"884727")
		_box(Vector3(0,0,.035),Vector3(1.129,.809,.022),GOLD)
		_box(Vector3(0,0,.044),Vector3(1.11,.79,.012),PORCELAIN)
		_box(Vector3(0,0,.051),Vector3(1.013,.693,.006),INK)
	var frame:=_mesh(high,"WalnutFrame",p,yaw)
	var key:String=PRINTS[variant]
	if not meshes.has(key):
		var ink:=StandardMaterial3D.new()
		ink.albedo_texture=load("res://assets/objects/print-%s.svg"%key.to_lower())
		ink.roughness=1.
		ink.metallic_specular=0.
		ink.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		ink.texture_repeat=false
		var paper:=QuadMesh.new()
		paper.size=Vector2(1.,.68)
		paper.material=ink
		meshes[key]=paper
	# Just ahead of the innermost trim at 54 mm. No floating layers as
	# the viewer passes the frame at an angle.
	_mesh(frame,key,Vector3(0,0,.056))

func _sconce(p:Vector3,yaw:float) -> void:
	sconces.append(p+Vector3(0,.076,.155).rotated(Vector3.UP,yaw))
	if not meshes.has("Sconce"):
		_start()
		_coat(Finish.ENAMEL)
		_part("disk",Vector3.ZERO,Vector3(.081,.021,.081),INK,Vector3(PI*.5,0,0))
		_coat(Finish.ALLOY)
		_part("disk",Vector3(0,0,.026),Vector3(.063,.014,.063),GOLD,Vector3(PI*.5,0,0))
		_box(Vector3(0,0,.096),Vector3(.023,.026,.139),COPPER)
		_round(Vector3(0,.031,.155),.063,.082,COPPER)
		_round(Vector3(0,.062,.155),.108,.022,GOLD)
		_round(Vector3(0,.25,.155),.12,.018,COPPER)
		_coat(Finish.ENAMEL)
		_round(Vector3(0,.264,.155),.087,.012,INK)
		_fixture("Sconce")
	var obj:=_mesh(high,"Sconce",p,yaw)
	if not meshes.has("MilkGlass"):
		_start()
		_round(Vector3(0,.157,.155),.108,.174,"ffedc1")
	_lens(_mesh(obj,"MilkGlass",Vector3.ZERO,0.,true),sconces.back())

func _walls(layout:Dictionary,cells:Dictionary,blocked:Dictionary={},cover:Dictionary={}) -> void:
	for mount:Callable in _wall_mounts(layout,cells,blocked,cover):mount.call()

# Decide spacing and print order once. A street approach can then spread
# the actual mesh builds and picture imports across several frames.
func _wall_mounts(layout:Dictionary,cells:Dictionary,blocked:Dictionary,cover:Dictionary) -> Array[Callable]:
	var mounts:Array[Callable]=[]
	# Only full exterior stretches, leaving doors, windows and their jambs
	# clear. Kitchen zones take open shelving instead of framed prints.
	var edges:={}
	var x_cuts:={}
	var z_cuts:={}
	var rooms:Array=layout.get("rooms",[])
	var switch:Dictionary=layout.get("lightSwitch",{})
	for wall in layout.walls:
		var x:=int(wall.x)
		var z:=int(wall.y)
		var cell:=Vector2i(x,z)
		# A divider can be stored on either side of the shared edge.
		# Record the cell after it, including arches and door frames.
		match wall.edge:
			"west":x_cuts[cell]=true
			"east":x_cuts[cell+Vector2i.RIGHT]=true
			"north":z_cuts[cell]=true
			"south":z_cuts[cell+Vector2i.DOWN]=true
		var finish:String=wall.get("wallStyleId","")
		if wall.openingType!="solid" or finish=="glass-partition":continue
		if blocked.has(cell):continue
		var axis:Vector2i
		var face:Vector3
		match wall.edge:
			"north" when z==0 or (cover.has(cell) and not cover.has(cell+Vector2i.UP)):axis=Vector2i.RIGHT;face=Vector3.BACK
			"south" when z==layout.height-1 or (cover.has(cell) and not cover.has(cell+Vector2i.DOWN)):axis=Vector2i.RIGHT;face=Vector3.FORWARD
			"west" when x==0 or (cover.has(cell) and not cover.has(cell+Vector2i.LEFT)):axis=Vector2i.DOWN;face=Vector3.RIGHT
			"east" when x==layout.width-1 or (cover.has(cell) and not cover.has(cell+Vector2i.RIGHT)):axis=Vector2i.DOWN;face=Vector3.LEFT
			_:continue
		if switch and switch.x==x+.5-face.x*.5 and switch.y==z+.5-face.z*.5:continue
		if layout.get("restroom"):
			var r:Dictionary=layout.restroom
			if Rect2i(r.x,r.y,r.width,r.height).has_point(cell):continue
		if layout.get("walkIn"):
			var cooler:Dictionary=layout.walkIn
			if Rect2i(cooler.x,cooler.y,cooler.width,cooler.height).has_point(cell):continue
		var section:String=cells.get(cell,"")
		if section not in ["dining","kitchen"]:continue
		# The public and private dining rooms often have the same floor.
		var key:=[wall.edge,section,finish]
		for i in rooms.size():
			var zone:Dictionary=rooms[i]
			if Rect2i(zone.x,zone.y,zone.width,zone.height).has_point(cell):key.append(i)
		if not edges.has(key):edges[key]={"axis":axis,"face":face,"section":section,"cells":{}}
		edges[key].cells[cell]=true
	var order:=_print_order(layout)
	var print_count:=0
	var wall_count:=0
	var stock:=0
	for run in edges.values():
		var step:Vector2i=run.axis
		var cuts:=x_cuts if step==Vector2i.RIGHT else z_cuts
		var face:Vector3=run.face
		var yaw:=atan2(face.x,face.z)
		for a:Vector2i in run.cells:
			if run.cells.has(a-step) and not cuts.has(a):continue
			var end:=a
			while run.cells.has(end+step) and not cuts.has(end+step):end+=step
			var length:=(Vector2(a-end).length()+1.)*.5
			var p:=Vector3(a.x+end.x+1,0,a.y+end.y+1)*.25-face*.167+Vector3.UP*1.69
			if run.section=="kitchen":
				if length>=1.83 and stock<3:
					mounts.append(_shelf.bind(p+Vector3.UP*.075,yaw))
					stock+=1
				continue
			if length<2.:
				if length>=1.2:mounts.append(_sconce.bind(p,yaw))
				continue
			var axis:=Vector3(step.x,0,step.y)
			if length>=3.:
				for direction in [-1.,1.]:
					mounts.append(_sconce.bind(p+axis*direction*minf(1.89,length*.352),yaw))
			# Leave the middle of the second wall for the clock. On long
			# stretches hang a pair outside the sconces with clear margins.
			var offsets:=[0.]
			if length>=8.:
				# Each side print needs half a frame and up to 30 cm for the jamb.
				var spacing:=minf(length*.25+1.25,(length-FRAME_WIDTH)*.5-.35)
				offsets=[-spacing,0.,spacing]
			for offset:float in offsets:
				if wall_count==1 and offset==0.:
					mounts.append(_clock.bind(p,yaw))
				else:
					mounts.append(_print.bind(p+axis*offset,yaw,order[print_count%order.size()]))
					print_count+=1
			wall_count+=1
	return mounts

func build(view,layout:Dictionary) -> void:
	advance(view,layout,{},0)

# The cursor belongs to the pending room. Keep just input positions between
# stages. All generated nodes remain under their actual fixture or dressing.
func advance(view,layout:Dictionary,state:Dictionary,until:int) -> bool:
	if not state.has("lights"):
		state.lights=_prepare(view,layout,state)
		state.index=0
		if until and Time.get_ticks_usec()>=until:return false
	while state.mounts:
		var mount:Callable=state.mounts.pop_back()
		mount.call()
		if until and Time.get_ticks_usec()>=until:return false
	var lights:Array[Vector3]=state.lights
	while state.index<layout.objects.size():
		var obj:Dictionary=layout.objects[state.index]
		state.index+=1
		_decorate(view,obj,lights)
		if until and Time.get_ticks_usec()>=until:return false
	lights.append_array(pendants)
	_ceiling(view,layout,lights)
	return true

func _prepare(view,layout:Dictionary,state:Dictionary) -> Array[Vector3]:
	pendants.clear()
	diffusers.clear()
	hood_lights.clear()
	sconces.clear()
	high=Node3D.new()
	high.name="EyeLevelFixtures"
	view.dressing.add_child(high)
	high.visible=view.eye_view
	minute_hands.clear()
	hour_hands.clear()
	receipts.clear()
	clock_time=""
	var cells:={}
	for c in layout.cells:cells[Vector2i(c.x,c.y)]=c.get("roomTag","")
	# Tall furniture breaks up wall runs just like a window or a partition.
	# Reserve its whole turned footprint so neither half of a print, a
	# sconce nor a shelf can end up inside a cabinet.
	var blocked:={}
	var lights:Array[Vector3]=[]
	if layout.get("iceMachine"):
		var ice:Dictionary=layout.iceMachine
		for y in ice.height:
			for x in ice.width:blocked[Vector2i(ice.x+x,ice.y+y)]=true
	for obj in layout.objects:
		if not view.placed.has(obj.id):continue
		if view.placed[obj.id].has_meta("hanger"):
			_hanging_light(view.placed[obj.id])
			lights.append(view.placed[obj.id].position)
			continue
		if obj.get("level",0):continue # Only ground-floor prints use this wall mask.
		var data:Dictionary=view.library.index[view.placed[obj.id].get_meta("model_key")]
		if data.max[2]<1.2:continue
		var span:=Vector2i(obj.get("width",data.footprint[0]),obj.get("height",data.footprint[1]))
		if int(obj.rotation)%180:span=Vector2i(span.y,span.x)
		for z in span.y:
			for x in span.x:blocked[Vector2i(obj.x+x,obj.y+z)]=true
	var mounts:=_wall_mounts(layout,cells,blocked,view.commercial.roof if layout.has("site") else {})
	mounts.append(_light_switch.bind(layout.get("lightSwitch",{})))
	mounts.append(_medical_kit.bind(layout.get("firstAid",layout.get("lightSwitch"))))
	mounts.reverse()
	state.mounts=mounts
	return lights

func _decorate(view,obj:Dictionary,lights:Array[Vector3]) -> void:
	var model:=view.placed.get(obj.id) as Node3D
	if not model:return
	var deck:float=float(obj.get("level",0))*STOREY
	var anchor:=Vector3(model.position.x,deck,model.position.z)
	if obj.definitionId in TABLES or view.library.index[model.get_meta("model_key")].has("top_radius"):
		_table(model,obj,view.library)
		if lights.any(func(p:Vector3):return p.y>=deck and p.y<deck+STOREY and Vector2(p.x,p.z).distance_squared_to(Vector2(model.position.x,model.position.z))<.81):return
		var finish:=ENAMEL if obj.definitionId.begins_with("table-") or obj.definitionId.begins_with("bar-") else "9d402f"
		_pendant(high,model.position+Vector3.UP*2.165,finish)
	elif obj.definitionId in view.parlor_art.SIZES:
		# Light the face of the cabinet, or the two halves of the felt.
		var front:=.36 if obj.definitionId=="dart-board" else 0.
		for side in [-.58,.58] if obj.definitionId=="pool-table" else [0.]:
			var point:=model.position+model.basis*Vector3(side,2.165,front)
			if not lights.any(func(p:Vector3):return p.y>=deck and p.y<deck+STOREY and Vector2(p.x,p.z).distance_squared_to(Vector2(point.x,point.z))<.81):
				_pendant(high,point,ENAMEL)
				lights.append(point)
	elif obj.definitionId in ["host-stand","host-stand-pro"]:
		if obj.definitionId=="host-stand" and obj.get("variant")!="alternate":_host(model)
		# Hang a shade over the ledger, a little forward of the sign.
		# Keep the light with the stand even when it faces a side wall.
		var point:=anchor+model.basis*Vector3(0,2.165,.13)
		if not lights.any(func(p:Vector3):return p.y>=deck and p.y<deck+STOREY and Vector2(p.x,p.z).distance_squared_to(Vector2(point.x,point.z))<.49):
			_pendant(high,point,ENAMEL)
	elif obj.definitionId=="bar-well":
		_counter_light(model)
		for side in [-1.,1.]:
			var point:=model.position+model.basis*Vector3(side*.49,2.165,.12)
			if not lights.any(func(p:Vector3):return p.y>=deck and p.y<deck+STOREY and Vector2(p.x,p.z).distance_squared_to(Vector2(point.x,point.z))<.81):
				_pendant(high,point,ENAMEL)
	elif obj.definitionId=="range":_hood(anchor,model.rotation.y)
	elif obj.definitionId=="service-station":_fountain(model,Taps.capacity(obj))
	elif obj.get("variant")!="alternate":
		match obj.definitionId:
			"prep":_prep(model)
			"pass":_pass(model)
