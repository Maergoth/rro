extends RefCounted
## Small, reusable room meshes. Bake the parts of each serving together once
## so a full service window still costs one instance per actual plate.
const Mains=preload("res://scripts/menu_mains.gd")
const Sides=preload("res://scripts/menu_sides.gd")
const Drinks=preload("res://scripts/menu_glass.gd")
const Meal=preload("res://scripts/meal_finish.gd")
const Shapes=preload("res://scripts/food_shapes.gd")
const DRESSINGS:={
	"ranch":"fff1d1","caesar":"f4d694","balsamic":"683a29","honey-mustard":"f9af26",
	"blue-cheese":"dce4e4","italian":"ebbb65","thousand-island":"f4805e","french":"eb4f1e",
	"green-goddess":"80ab53","raspberry":"ba1848","sesame":"c68141","ginger":"f88021",
	"chipotle-ranch":"e77c4e","lemon-tahini":"ecd484","poppy-seed":"f9deb8","citrus":"efb620",
	"avocado-lime":"b8d36d","chili-crisp":"ad2210","pesto":"37682c","maple-dijon":"ce8d21"
}
var meshes:={}
var parts:={}
var surface: SurfaceTool
var mark_food:=false
var food_part:=false
var meal_coat:=Meal.BASE
var heat_tint:=Color.WHITE
var grill_finish:=""

# Both the menu grip and the hand reaching for a glass use the same
# first-person skin tones, independent of the table's overhead lamp.
static var _hand:ShaderMaterial
static func hand_material() -> ShaderMaterial:
	if _hand:return _hand
	_hand=ShaderMaterial.new()
	_hand.shader=Shader.new()
	_hand.shader.code="""
shader_type spatial;
render_mode unshaded;
void fragment() {
	vec3 tone=COLOR.rgb;
	if (!OUTPUT_IS_SRGB) tone=mix(tone/12.92,pow((tone+.055)/1.055,vec3(2.4)),step(vec3(.04045),tone));
	float fill=dot(NORMAL,normalize(vec3(-.26,.65,.52)));
	ALBEDO=tone*(.60+.19*smoothstep(-.2,-.13,fill)+.19*smoothstep(.5,.57,fill));
	ROUGHNESS=1.;
	SPECULAR=0.;
}
"""
	return _hand

func _start(serving_mesh:=false) -> void:
	mark_food=serving_mesh
	heat_tint=Color.WHITE
	grill_finish=""
	food_part=false
	meal_coat=Meal.BASE
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _finish(key: String) -> ArrayMesh:
	if mark_food:surface.set_material(Meal.served())
	else:
		var material:=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.vertex_color_is_srgb=true
		material.roughness=.72
		surface.set_material(material)
	# The small props share repeated rim and face vertices. Keep only recent
	# combinations in the cache, any visible plate retains its own reference.
	surface.index()
	var mesh:=surface.commit()
	surface=null
	if meshes.size()>=128:meshes.erase(meshes.keys()[0])
	meshes[key]=mesh
	return mesh

# Opt in only rigid props. Food uses its serving shader and surfaces that
# are replaced by an emissive or interactive screen keep their own UVs.
func _textured(key:String,page:String) -> ArrayMesh:
	var mesh:=_finish(key)
	if page:
		preload("res://runtime3d/normal_pages.gd").bind_solid(mesh.surface_get_material(0),page)
	return mesh

func _prepare_shape(shape:String) -> void:
	if not parts.has(shape):
		var piece: PrimitiveMesh
		if shape=="box":
			var box:=BoxMesh.new()
			box.size=Vector3.ONE*2.
			piece=box
		elif shape in ["ring","rim"]:
			var ring:=TorusMesh.new()
			ring.inner_radius=.90 if shape=="rim" else .53
			ring.outer_radius=1.
			ring.rings=18 if shape=="rim" else 13
			ring.ring_segments=5
			piece=ring
		elif shape in ["disk","bowl","button","wedge","cone","tumbler"]:
			var disk:=CylinderMesh.new()
			disk.radial_segments=3 if shape=="wedge" else 9 if shape=="button" else 20
			disk.rings=0
			disk.top_radius=1.
			disk.bottom_radius=.67 if shape=="bowl" else .12 if shape=="cone" else .83 if shape=="tumbler" else 1.
			piece=disk
		else:
			var ball:=SphereMesh.new()
			ball.radius=1.
			ball.height=2.
			ball.radial_segments=7 if shape=="pearl" else 12
			ball.rings=3 if shape=="pearl" else 5
			piece=ball
		parts[shape]=piece.get_mesh_arrays()

func _part(shape: String,at: Vector3,radii: Vector3,tint: String,angles:=Vector3.ZERO) -> void:
	var finish:=meal_coat
	if mark_food and food_part and meal_coat==Meal.BASE:
		if shape=="box":shape="dice" if radii.y>=.003 else "scorch"
		if shape=="disk" and radii.y>.004 and radii.y<radii.x:shape="fruit"
		finish=Shapes.FINISH.get(shape,finish)
	if not parts.has(shape):
		if Shapes.FINISH.has(shape) or shape=="porcelain":parts[shape]=Shapes.template(shape)
		else:_prepare_shape(shape)
	var arrays: Array=parts[shape]
	var basis:=Basis.from_euler(angles)
	var shade:=Color(tint)
	if food_part:shade*=heat_tint
	if grill_finish and finish in [Meal.SEARED,Meal.FLAKE]:
		if grill_finish=="overdone":shade=shade.lerp(Color("462416"),.52)
		else:shade=shade.lerp(Color("e99380" if finish==Meal.SEARED else "ffbb9f"),.41)
	# The food mask stays independent of the finish on the same triangle.
	if mark_food:surface.set_uv(Vector2(float(food_part),finish))
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	surface.set_color(shade)
	var tones=arrays[Mesh.ARRAY_COLOR]
	for i in arrays[Mesh.ARRAY_INDEX]:
		if tones!=null:surface.set_color((shade*tones[i]).clamp())
		surface.set_normal((basis*(normals[i]/radii)).normalized())
		surface.add_vertex(at+basis*(points[i]*radii))

# Preserve serving vessels when the food inside them ages or is eaten.
func _crock(at:Vector3,radii:Vector3,tint:String) -> void:
	var edible:=food_part
	food_part=false
	_part("bowl",at,radii,tint)
	food_part=edible

func _glass(id:String,toppings:Array=[],temperature:="",level:=6) -> ArrayMesh:
	var key:="glass/%s/%s/%s/%d"%[id,temperature,",".join(toppings),level]
	if meshes.has(key):return meshes[key]
	var separate: Array=[]
	var extras:=_portions(toppings,separate)
	_start(true)
	Drinks.build(self,id,temperature,extras,level)
	meal_coat=Meal.BASE
	for i in separate.size():
		_ramekin(Vector3(-.081,0.,.055*(i-1)),separate[i])
	return _finish(key)

func serving(row: Dictionary,index:=0,in_pan:=false,loose:=false) -> ArrayMesh:
	# Use the same recipe data for the kitchen window, the loaded tray and
	# the seat. A prep slot tells the cook how to work, not what to draw.
	var items:Array=row.get("meals",[])
	var detail:Dictionary=items[index] if index<items.size() and items[index] else row.get("servingDetails",row)
	var fallback:String=row.get("extra","tomato" if row.get("tomato",false) else row.get("menuId",""))
	var recipe:String=detail.get("extra","tomato" if detail.get("tomato",false) else detail.get("menuId",detail.get("id",fallback)))
	if detail.has("slot"):recipe=detail.get("id",detail.slot)
	var side:String=Sides.slot(str(detail.get("side",detail.get("sideSlot",row.get("side","")))))
	if in_pan:side=""
	var raw: Array=detail.get("modifiers",[])
	var raw_sides: Array=detail.get("sideModifiers",[])
	var temp: String=detail.get("temperature","")
	var omit: bool="no-tomato" in raw or "side-sliced-tomato" in raw or detail.get("omitTomato",false) or row.get("omitTomato",false)
	var key:="plate/%s/%s/%s/%s/%s/%s"%[recipe,side,temp,",".join(raw),",".join(raw_sides),omit]
	var cooked:=str(detail.get("cookFinish",""))
	if cooked not in ["underdone","overdone"]:cooked=""
	if cooked:key+="/"+cooked
	if loose:key="loose/"+key
	if in_pan:key+="/pan"
	if meshes.has(key):return meshes[key]
	var separate: Array=[]
	var extras:=_portions(raw,separate)
	var sides:=_portions(raw_sides,separate)
	_start(true)
	if in_pan:
		_part("bowl",Vector3(0,.015,0),Vector3(.148,.015,.148),"272934")
		_part("rim",Vector3(0,.03,0),Vector3(.15,.11,.15),"565964")
		_part("box",Vector3(0,.032,.159),Vector3(.018,.006,.03),"a0afae")
		_part("box",Vector3(0,.042,.225),Vector3(.016,.012,.054),"252731",Vector3(-.14,0,0))
		separate.clear()
	elif not loose:
		meal_coat=Meal.CERAMIC
		_part("porcelain",Vector3.ZERO,Vector3.ONE,"ffffff")
		meal_coat=Meal.BASE
	food_part=true
	grill_finish=cooked
	var p:=Vector3(-.043 if side else 0.,.031,0.)
	var h:=0.
	match recipe:
		"house","smash","smokehouse","mushroom-swiss","green-chile","chicken-burger","lamb-burger","portobello","bean-burger":
			_burger(p,recipe,extras,omit,not side.is_empty())
		"pancakes","egg-muffin","waffle","french-toast","omelet","steak-eggs","breakfast-hash":h=_griddle(p,recipe)
		"cubano","reuben","cheesesteak","patty-melt","steak-sandwich","chicken-club","fish-sandwich","avocado-toast","cheese-toast","bruschetta","smoked-fish":h=_sandwich(p,recipe)
		"fish-tacos","breakfast-burrito","buffalo-wrap","quesadilla","cannoli":h=_wrap(p,recipe)
		"teriyaki-bowl","salmon-bowl","spinach-dip","tomato-soup","onion-soup","chowder","chicken-noodle","leek-soup","gazpacho","hummus","flan","creme-brulee","lava-cake","rice-pudding","mousse","cobbler":h=_bowl(p,recipe)
		"wings","mozzarella-sticks","calamari","nachos","dumplings","pretzel","crab-cakes","sugar-cookie","beignets","churros":h=_snacks(p,recipe)
		"cake","apple-pie","pecan-pie","lime-pie","lemon-tart","cheesecake","carrot-cake","brownie","bread-pudding","tiramisu","sundae","banana-split","vanilla-scoop","lemon-sorbet","peaches":
			h=Mains.sweets(self,p,recipe)
		"garden","wedge","caprese","beet","shrimp-cocktail","melon","cobb","greek","southwest","pear-salad","tomato","peppers","zucchini","pineapple","stuffed-mushrooms":
			h=Mains.starter(self,p,recipe)
		"":pass
		_:h=Mains.plate(self,p,recipe,temp)
	grill_finish=""
	if h>0.:_garnish(p+Vector3.UP*h,extras,1.)
	if side:
		var spot:=Vector3(0 if loose else .079,.031,0)
		var surface_y:=Sides.serve(self,spot,side,loose)
		if loose and Sides.BOWLS.has(side):surface_y-=.046
		_garnish(spot+Vector3.UP*surface_y,sides,.64)
	food_part=false
	for i in mini(5,separate.size()):
		var cup:=Vector3([.049,.049,-.093,-.093,.0][i],.032,[.11,-.11,.079,-.079,.125][i])
		if loose:cup=Vector3(.08 if side else .106,.032,(i-(separate.size()-1)*.5)*.058)
		_ramekin(cup,separate[i])
	return _finish(key)

func _burger(p:Vector3,id:String,extras:Array,omit:bool,has_side:bool) -> void:
	# Turn the two halves along the plate when fries occupy the right edge.
	var axis:=Vector3(0,0,.058) if has_side else Vector3(-.06,0,0)
	var lid:=p-axis
	var stack:=p+axis
	var spread:String={"smash":"b82516","smokehouse":"793a24","mushroom-swiss":"fff0c6",
		"chicken-burger":"e9a924","lamb-burger":"fff9e8","portobello":"66912c","bean-burger":"fff0c6"}.get(id,"e58341")
	_part("bun",lid+Vector3.UP*.013,Vector3(.054,.013,.054),"c57129",Vector3(PI,0,0))
	_part("crust",lid+Vector3.UP*.021,Vector3(.054,.005,.054),"edb767")
	_part("fruit",lid+Vector3.UP*.027,Vector3(.045,.002,.045),spread)
	for i in 7:
		var fleck:=lid+Vector3(.029*cos(i*2.4),.029,.025*sin(i*2.4))
		_part("ball",fleck,Vector3(.004,.001,.002),"87471f" if i%2 else "6a8631")
	_part("crust",stack+Vector3.UP*.01,Vector3(.049,.01,.049),"d68637")
	var patty:String={"chicken-burger":"c97e3d","portobello":"4d231b","bean-burger":"844327"}.get(id,"66341c")
	_part("cutlet" if id=="chicken-burger" else "patty",stack+Vector3.UP*.029,Vector3(.052,.009,.052),patty)
	var h:=.038
	if id=="smash":
		_part("patty",stack+Vector3.UP*.045,Vector3(.053,.007,.053),"4f2217")
		h+=.014
	for i in extras.count("cheddar")+int(id=="mushroom-swiss"):
		_part("melt",stack+Vector3.UP*(h+.002),Vector3(.042,.002,.042),"fff2be" if id=="mushroom-swiss" and i==0 else "fca824",Vector3(0,.3+i*.6,0))
		h+=.004
	for i in 9:
		_part("leaf",stack+Vector3(.038*cos(i*.7),h+.004,.038*sin(i*.7)),Vector3(.021,.009,.022),"7aaa37" if i%2 else "9ec241",Vector3(.16,-i*.7,.18))
	h+=.008
	if not omit:
		var double_slice:bool="sliced-tomato" in extras
		for i in (2 if double_slice else 1):
			var at:=stack+Vector3(.026*i-.013 if double_slice else 0.,h+.005,0.)
			_part("disk",at,Vector3(.039,.005,.039),"ca3222")
			_part("disk",at+Vector3.UP*.005,Vector3(.033,.001,.033),"f96348")
			for j in 5:_part("ball",at+Vector3(.022*cos(j*1.26),.006,.022*sin(j*1.26)),Vector3(.004,.001,.002),"ffd176")
			h+=.011
	var top:=extras.duplicate()
	if id=="mushroom-swiss":top.push_front("mushroom")
	if id=="green-chile":top.push_front("chile")
	for ingredient in top:
		match ingredient:
			"bacon":
				for n in [-1,1]:_part("slice",stack+Vector3.UP*(h+.004+.001*n),Vector3(.055,.003,.008),"a93e25",Vector3(0,.55*n,0))
			"onion","chile","pickle","mushroom":
				var tint:String={"onion":"c17ab4","chile":"67872c","pickle":"acc236","mushroom":"a97849"}[ingredient]
				for i in 3:
					var at:=stack+Vector3(.024*cos(i*2.1+h*53),h+.004,.024*sin(i*2.1+h*53))
					_part("ring" if ingredient in ["onion","chile"] else "disk",at,Vector3(.019,.004,.019),tint)
			_:continue
		h+=.007

func _griddle(p:Vector3,id:String) -> float:
	if id in ["pancakes","egg-muffin","waffle","french-toast"]:
		var muffin:=id=="egg-muffin"
		var shape:="toast" if id=="french-toast" else "sponge" if id=="waffle" else "crust"
		for i in 3:
			var tint: String=["e5ab5c","733521","f5cd77"][i] if muffin else ["aa5718","d98b38","f8bb54"][i]
			_part(shape,p+Vector3(.003*i,.011+.022*i,0),Vector3(.075,.011,.075),tint)
			if muffin and i==1:_part("box",p+Vector3.UP*.044,Vector3(.061,.005,.061),"fff3d4")
		if id=="waffle":
			for i in 5:
				for axis in [0.,PI*.5]:
					var offset:=Vector3(.026*(i-2),.069,0).rotated(Vector3.UP,axis)
					_part("box",p+offset,Vector3(.004,.004,.067),"c77423",Vector3(0,axis,0))
		if not muffin:
			_part("melt",p+Vector3.UP*.072,Vector3(.024,.006,.022),"ffeb8b",Vector3(0,.37,0))
			for i in 3:
				_part("drizzle",p+Vector3(.015*(i-1),.067,.025),Vector3(.004,.002,.033),"bc5717",Vector3(0,.31,0))
		return .077
	if id=="omelet":
		_part("ball",p+Vector3.UP*.03,Vector3(.069,.032,.108),"ffbd39")
		for i in 6:_part("box",p+Vector3(.048,.043,.03*(i-2.5)),Vector3(.014,.009,.012),["e54626","559b42"][i%2])
		return .062
	if id=="breakfast-hash":
		for i in 14:
			_part("box",p+Vector3(.035*(i%3-1),.019,.034*(floorf(i/3.)-2)),Vector3(.02,.018,.021),["b7681d","dc9837","9a3622"][i%3],Vector3(.1,i,.3))
	else:Mains.steak(self,p,"strip",.066,.097,.044,"703424","9e4720")
	for z in [-.038,.038]:
		_part("ball",p+Vector3(0,.049,z),Vector3(.055,.008,.041),"fffde8")
		_part("ball",p+Vector3(.007,.06,z),Vector3(.021,.014,.021),"ffa616")
	return .068

func _sandwich(p:Vector3,id:String) -> float:
	var open:=id in ["avocado-toast","cheese-toast","bruschetta","smoked-fish"]
	var tint: String={"avocado-toast":"8fb952","cheese-toast":"ffba2e","reuben":"b63932","bruschetta":"da3e25","smoked-fish":"eb874b","cubano":"bd6b43",
		"steak-sandwich":"84472a","fish-sandwich":"d18525","chicken-club":"eeba7b","cheesesteak":"975836"}.get(id,"744022")
	var bread:="915526" if id in ["reuben","patty-melt"] else "dda04e"
	_part("toast",p+Vector3.UP*.014,Vector3(.064,.014,.093),bread)
	var layer:="fillet" if "fish" in id else "fruit" if open else "slice"
	for i in 6:
		var q:=p+Vector3(.005*cos(i*1.8),.038,(i-2.5)*.029)
		_part(layer,q,Vector3(.062,.013,.02),tint,Vector3(.26,.13*cos(i),.04))
	if open:
		for i in 8:
			var q:=p+Vector3(.032*cos(i*2.4),.054,.062*sin(i*2.4))
			_part("pearl",q,Vector3(.011,.004,.007),"ffde84" if id=="cheese-toast" else "4b8f32",Vector3(.16,i,0))
		return .055
	_part("melt",p+Vector3.UP*.052,Vector3(.068,.005,.095),"ffc84c")
	if id in ["chicken-club","fish-sandwich","steak-sandwich"]:
		for i in 7:_part("leaf",p+Vector3(.058*sin(i*1.78),.055,.077*cos(i*1.78)),Vector3(.025,.009,.025),"87b634")
	if id=="cheesesteak":
		for n in [-1,1]:_part("ball",p+Vector3(.048*n,.063,0),Vector3(.027,.029,.105),"dc8833")
		return .062
	_part("toast",p+Vector3.UP*.07,Vector3(.064,.014,.093),bread)
	for n in 5:_part("box",p+Vector3(0,.084,(n-2)*.033),Vector3(.058,.001,.004),"955018",Vector3(0,.22,0))
	return .086

func _wrap(p:Vector3,id:String) -> float:
	if id=="quesadilla":
		for i in 3:
			var q:=p+Vector3(0,.014+i*.012,(i-1)*.049)
			for n in [-1,0,1]:
				_part("wedge",q+Vector3.UP*.006*n,Vector3(.079,.003,.067),"ed8f12" if n==0 else "ffda92",Vector3(.16,i*.55,0))
		return .052
	var shell:="c97e33" if id=="cannoli" else "ffe6b3"
	var fill: String={"cannoli":"fff0d6","breakfast-burrito":"ffb529","fish-tacos":"94bd38","quesadilla":"fdb22f"}.get(id,"ec6237")
	for i in [-1,1]:
		var q:=p+Vector3(.038*i,.035,.009*i)
		if id=="fish-tacos":
			for edge in [-1,1]:_part("crust",q+Vector3(.023*edge,.006,0),Vector3(.043,.005,.079),shell,Vector3(0,0,1.57+.25*edge))
			for n in 5:_part("box",q+Vector3(0,.027,.028*(n-2)),Vector3(.018,.014,.016),fill if n%2 else "f3b16f",Vector3(.12,n,.16))
		else:
			_part("crust",q,Vector3(.035,.082,.035),shell,Vector3(PI*.5,0,0))
			for end in [-1,1]:
				var opening:=q+Vector3(0,0,.083*end)
				_part("disk",opening,Vector3(.029,.003,.029),fill,Vector3(PI*.5,0,0))
				for j in [-1,1]:_part("box",opening+Vector3(.011*j,.007*j,.004*end),Vector3(.009,.008,.006),"699833" if j<0 else "bd462e",Vector3(0,.1,.3))
	return .074

func _bowl(p:Vector3,id:String,in_pan:=false) -> float:
	var rice:=id in ["teriyaki-bowl","salmon-bowl"]
	var custard:=id in ["flan","lava-cake"]
	var radius:=.116 if in_pan else .077 if rice else .098
	var fill: String={"tomato-soup":"db471c","gazpacho":"c33c28","chowder":"f0dba7","chicken-noodle":"efb243","spinach-dip":"669747","leek-soup":"afd26e","onion-soup":"9c5322","flan":"d27921","creme-brulee":"c6761b","lava-cake":"541f1a","mousse":"6e3428","cobbler":"593759","hummus":"ddb679"}.get(id,"f8e4bc")
	var bowl:=Vector3(radius,.038,radius)
	if custard:_part("bowl",p+Vector3.UP*.038,bowl,"f0ae45" if id=="flan" else fill)
	elif not in_pan:_crock(p+Vector3.UP*.038,bowl,"397776")
	if id in ["tomato-soup","gazpacho","chowder","chicken-noodle","leek-soup","onion-soup"]:meal_coat=Meal.LIQUID
	var height:=.021 if in_pan else .08
	_part("disk",p+Vector3.UP*(height-.004),Vector3(radius*.93,.017 if in_pan else .003,radius*.93),fill)
	meal_coat=Meal.BASE
	var top:=p+Vector3.UP*(.035 if in_pan else height)
	if rice:
		for i in 6:
			var q:=top+Vector3(.035*cos(i*1.05),.009,.035*sin(i*1.05))
			_part("fillet" if id=="salmon-bowl" else "slice",q,Vector3(.022,.013,.016),"ff8959" if id=="salmon-bowl" else "8d4026",Vector3(.2,i,.05))
		for i in 9:
			_part("leaf",top+Vector3(.014*cos(i*2.4),.012,.014*sin(i*2.4)),Vector3(.007,.006,.018),"5f9631" if i%2 else "a3c150",Vector3(.3,i,.1))
		return .105
	match id:
		"tomato-soup","leek-soup","gazpacho","hummus","spinach-dip":
			var oil:="f2b336" if id in ["hummus","spinach-dip"] else "fff0c1"
			for i in 2:
				_part("rim",top+Vector3(.007*i,0,.009*i),Vector3(.051-.018*i,.033,.042-.012*i),oil,Vector3(0,.6*i,0))
			for i in 5:
				var a:=i*2.4
				_part("leaf",top+Vector3(.014*cos(a),.004,.012*sin(a)),Vector3(.01,.005,.016),"6da734" if i%2 else "3c893b",Vector3(.17,-a,.12))
		"onion-soup":
			for i in 2:
				var q:=top+Vector3(.032*(i*2-1),.003,.01*i)
				_part("toast",q,Vector3(.025,.008,.053),"b16226",Vector3(0,-.23,0))
				_part("melt",q+Vector3.UP*.009,Vector3(.021,.006,.049),"ffe594",Vector3(0,-.23,0))
		"chowder","chicken-noodle":
			for i in 12:
				var angle:=i*2.4
				var q:=top+Vector3(.018*sqrt(i)*cos(angle),0,.018*sqrt(i)*sin(angle))
				if id=="chicken-noodle" and i%2:_part("rim",q,Vector3(.026,.04,.011),"ffe188",Vector3(.14,i,.19))
				else:_part("dice",q,Vector3(.01,.006,.009),["ef7e27","fff1bc","82a343"][i%3],Vector3(.2,i,.05))
		"flan","creme-brulee","lava-cake":
			_part("fruit",top,Vector3(.072,.004,.076),"603220" if id=="lava-cake" else "b75816")
			for i in 7:
				_part("drizzle",top+Vector3(.017*(i-3),.005,0),Vector3(.003,.002,.057-.003*(i-3)*(i-3)),"301820" if id=="lava-cake" else "f7af49",Vector3(0,.12,0))
		_:
			for i in 7:
				var q:=top+Vector3(.041*sin(i*.898),.008,.041*cos(i*.898))
				_part("bun" if id=="cobbler" else "fruit",q,Vector3(.024,.014,.02) if id=="cobbler" else Vector3(.013,.012,.012),"efa94e" if id=="cobbler" else "c81d45" if i%2 else "673859")
			_part("bun",top+Vector3.UP*.011,Vector3(.027,.019,.027),"fff5dd")
			return .111
	return .092

func _snacks(p:Vector3,id:String) -> float:
	if id=="pretzel":
		for i in [-1,1]:
			_part("ring",p+Vector3(.043*i,.026,0),Vector3(.066,.073,.091),"b75d1e")
			_part("box",p+Vector3(0,.044,.015),Vector3(.014,.014,.094),"df8534",Vector3(0,i*.48,0))
		return .061
	var count:=3 if id in ["sugar-cookie","crab-cakes","beignets"] else 6
	var stick:=id in ["mozzarella-sticks","churros"]
	var shape: String={"calamari":"ring","wings":"cutlet","dumplings":"bun","sugar-cookie":"crust","crab-cakes":"patty","beignets":"sponge"}.get(id,"fry")
	var tint: String={"wings":"b73a11","dumplings":"f2d396","nachos":"ffb932","beignets":"fcdcac","mozzarella-sticks":"f2ad3a"}.get(id,"d68834")
	if id=="nachos":shape="wedge"
	for i in count:
		var a:=TAU*i/count
		var q:=p+Vector3(.061*cos(a),.023,.061*sin(a))
		if stick:q=p+Vector3(.038*(i%3-1),.021,.046*(1 if i<3 else -1))
		var half:=Vector3(.017,.017,.053) if stick else Vector3(.046,.017,.046) if count==3 else Vector3(.03,.027,.03)
		if id=="wings":
			half=Vector3(.037,.021,.025)
			_part("box",q+Vector3(.042*cos(a),.008,.042*sin(a)),Vector3(.019,.006,.006),"ffefdb",Vector3(0,-a,0))
		elif id=="dumplings":
			half=Vector3(.021,.023,.03)
			for j in [-1,0,1]:
				var crest:=Vector3(0,.02,.012*j).rotated(Vector3.UP,-a)
				_part("box",q+crest,Vector3(.008,.007,.004),"bf8535",Vector3(0,-a,.15))
		_part(shape,q,half,tint,Vector3(.1,.12 if stick else -a,.1))
		if id=="sugar-cookie":
			for j in 4:_part("ball",q+Vector3(.023*cos(j*1.7),.018,.024*sin(j*1.7)),Vector3(.007,.004,.007),"582919")
	return .048

func _portions(raw:Array,separate:Array) -> Array:
	var toppings: Array=[]
	for id in raw:
		if id.begins_with("side-"):
			separate.append(id.trim_prefix("side-"))
		elif id.begins_with("extra-"):
			var base:String=id.trim_prefix("extra-")
			toppings.append(base)
			if base!="sliced-tomato":toppings.append(base)
		else:toppings.append(id)
	return toppings

func _ramekin(at:Vector3,id:String) -> void:
	_part("bowl",at+Vector3.UP*.013,Vector3(.027,.013,.027),"ffeed2")
	_part("disk",at+Vector3.UP*.026,Vector3(.023,.001,.023),"e2c9ac")
	var prior:=meal_coat
	meal_coat=Meal.LIQUID if DRESSINGS.has(id) else Meal.GARNISH
	if id=="sliced-tomato" or DRESSINGS.has(id):
		_part("disk",at+Vector3.UP*.028,Vector3(.022,.003,.022),DRESSINGS.get(id,"e6402f"))
	else:_garnish(at+Vector3.UP*.03,[id],.47)
	meal_coat=prior

func _garnish(p:Vector3,extras:Array,factor:float) -> void:
	for n in extras.size():
		if DRESSINGS.has(extras[n]):
			# Double portions add a second drizzle between the first stripes.
			var extra:bool=n>0 and extras[n]==extras[n-1]
			for i in [-1,0,1]:
				var at:=p+Vector3(.0,.003*i,.037*i+(.017 if extra else -.006))*factor
				_part("ball",at,Vector3(.078,.005,.008)*factor,DRESSINGS[extras[n]],Vector3(0,.19,0))
			continue
		var base:=p+Vector3(.015*sin(n*2.4),.004*n,.019*cos(n*2.4))*factor
		match extras[n]:
			"butter","garlic-butter":
				_part("box",base+Vector3.UP*.006*factor,Vector3(.021,.007,.018)*factor,"ffd249",Vector3(0,.36+.5*n,0))
				if extras[n]=="garlic-butter":
					for i in 5:_part("box",base+Vector3(.013*cos(i*2.4),.013,.011*sin(i*2.4))*factor,Vector3(.004,.001,.002)*factor,"417638",Vector3(0,i,0))
				continue
			"cream","whipped-cream","sour-cream","scoop":
				_part("ball",base+Vector3.UP*.01*factor,Vector3(.035,.028 if extras[n]=="scoop" else .016,.034)*factor,"fff2d5")
				if extras[n]=="whipped-cream":_part("ball",base+Vector3.UP*.024*factor,Vector3(.023,.015,.024)*factor,"fffdf0")
				continue
			"cherry","berries","broccoli","mushroom":
				var color:String={"cherry":"c9202d","berries":"a32852","broccoli":"519734","mushroom":"ba7a44"}[extras[n]]
				for i in (1 if extras[n]=="cherry" else 5):
					var pos:=base+Vector3(.032*cos(i*2.4),.009,.029*sin(i*2.4))*factor
					_part("pearl",pos,Vector3(.013,.012,.013)*factor,"3e3b98" if i%2 and extras[n]=="berries" else color)
				continue
			"fudge","caramel","maple-syrup","honey","gravy","olive-oil":
				var sauce:String={"fudge":"492516","caramel":"a85b26","maple-syrup":"b66323","honey":"f4ae20","gravy":"874627","olive-oil":"dda028"}[extras[n]]
				for i in [-1,0,1]:
					_part("pearl",base+Vector3(0,.004,.026*i)*factor,Vector3(.049,.003,.005)*factor,sauce,Vector3(0,.25+n*.65,0))
				continue
			"lemon-wedge","lime-wedge":
				var lime:bool=extras[n]=="lime-wedge"
				_part("disk",base+Vector3.UP*.004*factor,Vector3(.027,.005,.027)*factor,"76a536" if lime else "ffa22a")
				_part("disk",base+Vector3.UP*.008*factor,Vector3(.023,.002,.023)*factor,"caeb83" if lime else "ffed80")
				continue
		var color: String
		match extras[n]:
			"no-tomato":continue
			"chili","salsa","chili-flakes":color="c5292f"
			"bacon":color="ae3323"
			"onion":color="bb6698"
			"peppercorn","cinnamon":color="5c321b"
			"cheddar","croutons","breadcrumbs":color="f5ac2f"
			"chives","mint","lime-zest","scallions","cucumber-dice","pickle":color="489737"
			_:color="fff3c9"
		for i in 7:
			if extras[n]=="sprinkles":color=["f36083","49acd8","ffb317","854fc3"][i%4]
			var angle:=i*2.4+n*1.2
			var r:float=(.021+i*.003)*factor
			var pos:=p+Vector3(cos(angle)*r,.004*n,sin(angle)*r)
			_part("box",pos,Vector3(.008,.005,.005)*factor,color,Vector3(.3,angle,.2))

func _salad(p: Vector3,factor: float) -> void:
	for i in 9:
		var at:=p+Vector3(.057*cos(i*2.4),.024+.012*floorf(i/3.),.052*sin(i*2.4))*factor
		_part("leaf",at,Vector3(.062,.023,.04)*factor,["428351","90c44d","bfd84a"][i%3],Vector3(.24,i*.63,i*.31))
	for i in 3:_part("fruit",p+Vector3(.04*cos(i*2.1),.073,.04*sin(i*2.1))*factor,Vector3.ONE*.02*factor,"d9442b")

func shelf(width: float,base_height: float) -> ArrayMesh:
	var key:="rack/%f/%f"%[width,base_height]
	if meshes.has(key):return meshes[key]
	_start()
	_part("box",Vector3(0,-.016,0),Vector3(width,.016,.183),"89969e")
	for side in [-1,1]:
		_part("box",Vector3(0,-.013,.184*side),Vector3(width,.013,.005),"764931")
		_part("box",Vector3(0,-.005,.19*side),Vector3(width,.004,.003),"ffc96e")
	for sign_x in [-1,1]:
		for sign_z in [-1,1]:
			_part("box",Vector3((width-.02)*sign_x,-base_height*.5,.15*sign_z),Vector3(.014,base_height*.5,.014),"475462")
	return _textured(key,"steel")

func dirt(station: String) -> ArrayMesh:
	var key:="crumbs" if station.begins_with("chairs:") else station
	if meshes.has(key):return meshes[key]
	_start()
	if key=="floor":
		for i in 3:
			var shoe:=Vector3(.086 if i%2 else -.086,.007,.27*(i-1))
			_part("ball",shoe,Vector3(.06,.003,.089),"774a32",Vector3(0,.19,0))
			_part("ball",shoe+Vector3(.014,0,.113),Vector3(.049,.003,.037),"774a32")
	elif key=="drinks":
		for i in 14:
			var angle:=TAU*i/14.
			_part("ball",Vector3(.057*cos(angle),0,.057*sin(angle)),Vector3(.009,.006,.019),"af5621",Vector3(0,-angle,0))
	elif key in ["prep","crumbs"]:
		for i in 12:
			var size:=.011+.006*(i%3)
			var shade: String=(["985127","e38e39","7b3113"] if key=="crumbs" else ["da431c","538524","ce4724"])[i%3]
			var p:=Vector3(.116*cos(2.4*i),.008,.057*sin(3.9*i))
			_part("box",p,Vector3(size,.009,.014),shade,Vector3(.08,i,.25))
	else:
		var shade: String={"grill":"542e15","pass":"bf4125","sink":"72876f"}.get(key,"845435")
		for i in 7:
			var size:=.019+.013*(i%3)
			var p:=Vector3(.075*cos(i*2.4),.002,.04*sin(i*4.1))
			_part("ball",p,Vector3(size,.006,size*.63),shade)
			if i%3==2:_part("ball",p+Vector3(.012,.006,.005),Vector3(.013,.002,.004),"ffe6a0")
	return _finish(key)

func spill(juice: bool) -> ArrayMesh:
	var key:="juice" if juice else "water"
	if meshes.has(key):return meshes[key]
	_start()
	# An irregular meniscus with scattered droplets, a tipped takeout cup and
	# glints on the liquid. Keep the footprint clear of floating labels.
	var edge:="963a20" if juice else "15587a"
	var fill:="eb8032" if juice else "249bbd"
	for layer in 2:
		var center:=Vector3(0,.002+.003*layer,0)
		var last:=Vector3.ZERO
		for i in 49:
			var a:=TAU*i/48.
			var radius:=(.43+.062*sin(3*a)+.051*sin(7*a+.29)-.022*layer)
			var point:=center+Vector3(cos(a),0,.76*sin(a))*radius
			if i:
				for v in [center,last,point]:
					surface.set_color(Color(fill if layer else edge))
					surface.set_normal(Vector3.UP)
					surface.add_vertex(v)
			last=point
	for i in 7:
		var p:=Vector3(.536*cos(i*2.45),.004,.415*sin(i*2.45))
		var r:=.027+.013*(i%3)
		_part("ball",p,Vector3(r,.004,r*.8),edge)
		_part("ball",p+Vector3.UP*.003,Vector3(r*.78,.004,r*.59),fill)
	for i in 4:
		var at:=Vector3([-.24,-.16,.12,.26][i],.009,[-.07,.18,-.19,.085][i])
		_part("ball",at,Vector3(.057 if i%2 else .03,.002,.01),"fff6d3",Vector3(0,.38,0))
	var turn:=Vector3(0,0,PI*.5)
	_part("bowl",Vector3(.23,.054,.1),Vector3(.058,.102,.058),"faf3e1",turn)
	_part("bowl",Vector3(.22,.054,.1),Vector3(.059,.044,.059),"d64b38",turn)
	_part("disk",Vector3(.126,.054,.1),Vector3(.062,.007,.062),"fff9e5",turn)
	_part("disk",Vector3(.117,.054,.1),Vector3(.05,.003,.05),edge,turn)
	_part("disk",Vector3(.035,.026,.1),Vector3(.006,.1,.006),"fee09a",turn+Vector3(0,0,.18))
	return _finish(key)
