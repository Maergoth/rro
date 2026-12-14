extends RefCounted
## Small, reusable room meshes. Bake the parts of each serving together once
## so a full service window still costs one instance per actual plate.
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

func _start() -> void:
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _finish(key: String) -> ArrayMesh:
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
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

func _part(shape: String,at: Vector3,radii: Vector3,tint: String,angles:=Vector3.ZERO) -> void:
	if not parts.has(shape):
		var piece: PrimitiveMesh
		if shape=="box":
			var box:=BoxMesh.new()
			box.size=Vector3.ONE*2.
			piece=box
		elif shape=="ring":
			var ring:=TorusMesh.new()
			ring.inner_radius=.53
			ring.outer_radius=1.
			ring.rings=14
			ring.ring_segments=6
			piece=ring
		elif shape=="disk" or shape=="bowl":
			var disk:=CylinderMesh.new()
			disk.radial_segments=20
			disk.rings=0
			disk.top_radius=1.
			disk.bottom_radius=.67 if shape=="bowl" else 1.
			piece=disk
		else:
			var ball:=SphereMesh.new()
			ball.radius=1.
			ball.height=2.
			ball.radial_segments=12
			ball.rings=5
			piece=ball
		parts[shape]=piece.get_mesh_arrays()
	var arrays: Array=parts[shape]
	var basis:=Basis.from_euler(angles)
	var shade:=Color(tint)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		surface.set_color(shade)
		surface.set_normal((basis*(normals[i]/radii)).normalized())
		surface.add_vertex(at+basis*(points[i]*radii))

func serving(row: Dictionary) -> ArrayMesh:
	# The pass, the carried tray and the seated guest share one recipe key.
	row=row.get("servingDetails",row)
	var dish: String=row.get("extra","tomato" if row.get("tomato",false) else row.get("menuId","house"))
	# Guest checks carry both the recipe ID and its production slot.
	# Service-window rows can still refer to just the slot and a side label.
	var recipe: String=row.get("id",dish) if row.has("slot") else dish
	var side: String=row.get("sideSlot",row.get("side",""))
	var side_recipe: String=row.get("side",side)
	var raw: Array=row.get("modifiers",[])
	var raw_sides: Array=row.get("sideModifiers",[])
	var temp: String=row.get("temperature","")
	var omit: bool="no-tomato" in raw or "side-sliced-tomato" in raw or row.get("omitTomato",false)
	var key:="plate/%s/%s/%s/%s/%s/%s"%[recipe,side_recipe,temp,",".join(raw),",".join(raw_sides),omit]
	if meshes.has(key):return meshes[key]
	var separate: Array=[]
	var extras:=_portions(raw,separate)
	var sides:=_portions(raw_sides,separate)
	_start()
	_part("bowl",Vector3(0,.01,0),Vector3(.15,.01,.15),"c5cdd3")
	_part("disk",Vector3(0,.021,0),Vector3(.15,.003,.15),"fff5db")
	_part("disk",Vector3(0,.025,0),Vector3(.132,.002,.132),"2c6b70")
	_part("disk",Vector3(0,.028,0),Vector3(.125,.003,.125),"f1ece2")
	var p:=Vector3(-.035 if side else 0.,.031,0.)
	if row.has("slot"):
		dish=row.slot
		if row.get("course")=="main":
			match recipe:
				"house","smash","smokehouse","mushroom-swiss","green-chile","chicken-burger","lamb-burger","portobello","bean-burger":dish="house"
				"shrimp","beef-skewers","chicken-kebab","lamb-kebab","pork-skewers","halloumi":dish="skewers"
				"tasting","chicken-and-onions","chicken-fajitas","veg-fajitas":dish="tasting"
				_:dish="special"
	# A board slot controls preparation. The customer's recipe controls the shape.
	match recipe:
		"pancakes","egg-muffin","waffle","french-toast","omelet","steak-eggs","breakfast-hash":dish="griddle"
		"cubano","reuben","cheesesteak","patty-melt","steak-sandwich","chicken-club","fish-sandwich","avocado-toast","cheese-toast","bruschetta","smoked-fish":dish="deli"
		"fish-tacos","breakfast-burrito","buffalo-wrap","quesadilla","cannoli":dish="wrap"
		"teriyaki-bowl","salmon-bowl","spinach-dip","tomato-soup","onion-soup","chowder","chicken-noodle","leek-soup","gazpacho","hummus":dish="soup"
		"flan","creme-brulee","lava-cake","rice-pudding","mousse","cobbler":dish="pudding"
		"wings","mozzarella-sticks","calamari","nachos","dumplings","pretzel","crab-cakes","sugar-cookie","beignets","churros":dish="snacks"
	var height:=.075
	match dish:
		"griddle":height=_griddle(p,recipe)
		"deli":height=_sandwich(p,recipe)
		"wrap":height=_wrap(p,recipe)
		"soup","pudding":height=_bowl(p,recipe)
		"snacks":height=_snacks(p,recipe)
		"garden":
			_salad(p,1.)
			var accents: Dictionary={"cobb":["ffffd5","eca130"],"greek":["e8ece0","35213c"],"southwest":["ffbf37","d48336"],"pear-salad":["fffba4","914316"],"beet":["ae2645","fff9ea"]}
			if accents.has(recipe):
				for i in 8:
					var at:=p+Vector3(.064*cos(i*2.4),.076,.05*sin(i*2.4))
					_part("box",at,Vector3(.012,.009,.015),accents[recipe][i%2],Vector3(.12,i,.16))
				height=.085
		"cake":
			height=.103
			var crumb: String={"tiramisu":"c87c43","cheesecake":"fff2c4","carrot-cake":"bf5c27","lemon-tart":"f2cf46","lime-pie":"b8dc71","apple-pie":"cc7134"}.get(recipe,"562c25")
			_part("box",p+Vector3.UP*.046,Vector3(.054,.046,.074),crumb)
			for y in [.04,.09]:_part("box",p+Vector3.UP*y,Vector3(.057,.007,.076),"fff2da" if recipe=="tiramisu" else "c78858" if y<.08 else "301b25")
			_part("ball",p+Vector3.UP*.11,Vector3(.033,.021,.033),"fff3d3")
			_part("ball",p+Vector3.UP*.136,Vector3.ONE*.018,"db243b")
		"sundae":
			height=.12
			_part("bowl",p+Vector3.UP*.034,Vector3(.079,.035,.079),"57acb3")
			for i in 3:
				_part("ball",p+Vector3(.032*cos(i*2.1),.08,.032*sin(i*2.1)),Vector3.ONE*.041,["f390a4","fff9d4","b14070"][i])
			_part("ball",p+Vector3.UP*.133,Vector3.ONE*.021,"aa113f")
		"tomato":
			height=.046
			var color: String={"zucchini":"9fb956","pineapple":"ffcc55","stuffed-mushrooms":"995839","cheese-toast":"efa949"}.get(recipe,"d43e20")
			for i in 2:
				var q:=p+Vector3((i-.5)*.116,.018,0)
				_part("disk",q,Vector3(.056,.018,.056),color)
				_part("disk",q+Vector3.UP*.019,Vector3(.043,.003,.043),"fc7540" if recipe=="tomato" else color)
				for n in 3:_part("box",q+Vector3(0,.022,(n-1)*.022),Vector3(.043,.002,.004),"7a3021")
				_part("ball",q+Vector3(.012,.026,0),Vector3(.02,.006,.012),"7dae32")
		"skewers":
			height=.046
			for n in [-1,1]:
				var center:=p+Vector3(.032*n,.024,0.)
				_part("box",center,Vector3(.002,.002,.107),"dfac67")
				for i in 5:
					var tint: String="6d9d33" if i%2 else "f48954" if recipe=="shrimp" else "ba6539"
					_part("box",center+Vector3(0,0,.035*(i-2)),Vector3(.025,.021,.016),tint,Vector3(.04*i,0,.16*i))
		"special","tasting":
			var color: String={"rare":"b34e40","medium-rare":"9d4d39","medium-well":"6f3321","well-done":"4e281e"}.get(temp,"743425")
			if recipe in ["salmon","salmon-honey","trout","tuna","lobster-tail"]:color="f0784d"
			elif recipe in ["tofu","scallops","swordfish","cauliflower"]:color="e4bc79"
			elif recipe.begins_with("chicken") or recipe.begins_with("pork"):color="ce713c"
			elif recipe in ["eggplant","veg-fajitas"]:color="946446"
			_part("ball",p+Vector3.UP*.03,Vector3(.071,.037,.106),color)
			for i in 5:
				_part("box",p+Vector3(0,.064-absf(i-2)*.005,(i-2)*.028),Vector3(.059-absf(i-2)*.009,.003,.005),"3a221f",Vector3(0,.37,0))
			if dish=="tasting":
				for i in 4:_part("ball",p+Vector3(.036,.062,i*.026-.038),Vector3(.027,.009,.008),"d08a2c",Vector3(0,-.46,0))
			elif recipe=="special" or "garlic-butter" in extras:
				_part("box",p+Vector3.UP*.073,Vector3(.019,.007,.019),"ffcf54")
		_:
			_burger(p,recipe,extras,omit,not side.is_empty())
	if dish!="house":_garnish(p+Vector3.UP*height,extras,1.)
	if side:
		p=Vector3(.075,.034,0)
		if side_recipe in ["grits","oatmeal","yogurt","soup-beans","pasta-salad","noodles","black-beans","rice","wild-rice","coconut-rice","pilaf","risotto","mac","fruit"]:
			var fill: String={"soup-beans":"973b25","black-beans":"483038","pasta-salad":"8ba853","noodles":"c48745","mac":"ffbc32","yogurt":"fff4db","fruit":"f69050"}.get(side_recipe,"eed8a9")
			_part("bowl",p+Vector3.UP*.024,Vector3(.049,.024,.049),"2f7977")
			_part("disk",p+Vector3.UP*.049,Vector3(.045,.003,.045),fill)
			for i in 8:_part("box",p+Vector3(.028*sin(i*2.4),.055,.026*cos(i*2.4)),Vector3(.009,.005,.005),"b2493c" if side_recipe in ["fruit","yogurt"] else "e9b574",Vector3(.21,i,0))
		elif side_recipe in ["hash-browns","plantains","onion-rings"]:
			for i in 4:
				var shape:="ring" if side_recipe=="onion-rings" else "disk"
				_part(shape,p+Vector3(0,.012+i*.006,.031*(i-1.5)),Vector3(.036,.013,.03),"de902d",Vector3(.22,.1,0))
		elif "salad" in side.to_lower():_salad(p,.49)
		elif "potato" in side.to_lower():
			for i in 4:_part("box",p+Vector3(.03*(i%2),.022,.04*(i-2)),Vector3(.018,.019,.018),"d6933e",Vector3(.1,i,.24))
		else:
			for i in 7:
				var shade: String=(["85ad28","df7122"] if "veg" in side.to_lower() else ["ffd361","eda32c"])[i%2]
				_part("box",p+Vector3(.018*((i%3)-1),.011+.017*floorf(i/3.),.012*(i-3)),Vector3(.008,.008,.052),shade,Vector3(.12,.4*sin(i),.05))
		_garnish(p+Vector3.UP*.047,sides,.68)
	for i in separate.size():
		var corner:=Vector3(0,.032,.121) if i==4 else Vector3(-.091 if i<2 else .091,.032,.088 if i%2 else -.088)
		if dish=="house":
			corner=Vector3([.072,.072,-.117,-.117,.012][i],.032,[.095,-.095,.04,-.04,.126][i])
		_ramekin(corner,separate[i])
	return _finish(key)

func _burger(p:Vector3,id:String,extras:Array,omit:bool,has_side:bool) -> void:
	# Turn the two halves along the plate when fries occupy the right edge.
	var axis:=Vector3(0,0,.058) if has_side else Vector3(-.06,0,0)
	var lid:=p-axis
	var stack:=p+axis
	var spread:String={"smash":"b82516","smokehouse":"793a24","mushroom-swiss":"fff0c6",
		"chicken-burger":"e9a924","lamb-burger":"fff9e8","portobello":"66912c","bean-burger":"fff0c6"}.get(id,"e58341")
	_part("ball",lid+Vector3.UP*.018,Vector3(.052,.018,.052),"ba6425")
	_part("disk",lid+Vector3.UP*.021,Vector3(.054,.005,.054),"edb767")
	_part("disk",lid+Vector3.UP*.027,Vector3(.045,.002,.045),spread)
	for i in 7:
		var fleck:=lid+Vector3(.029*cos(i*2.4),.029,.025*sin(i*2.4))
		_part("ball",fleck,Vector3(.004,.001,.002),"87471f" if i%2 else "6a8631")
	_part("disk",stack+Vector3.UP*.01,Vector3(.049,.01,.049),"d68637")
	var patty:String={"chicken-burger":"c97e3d","portobello":"4d231b","bean-burger":"844327"}.get(id,"66341c")
	_part("disk",stack+Vector3.UP*.029,Vector3(.052,.009,.052),patty)
	var h:=.038
	if id=="smash":
		_part("disk",stack+Vector3.UP*.045,Vector3(.053,.007,.053),"4f2217")
		h+=.014
	for i in extras.count("cheddar")+int(id=="mushroom-swiss"):
		_part("box",stack+Vector3.UP*(h+.002),Vector3(.042,.002,.042),"fff2be" if id=="mushroom-swiss" and i==0 else "fca824",Vector3(0,.3+i*.6,0))
		h+=.004
	for i in 9:
		_part("ball",stack+Vector3(.038*cos(i*.7),h+.004,.038*sin(i*.7)),Vector3(.019,.005,.018),"7aaa37" if i%2 else "9ec241")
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
				for n in [-1,1]:_part("box",stack+Vector3.UP*(h+.004+.001*n),Vector3(.055,.003,.008),"a93e25",Vector3(0,.55*n,0))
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
		var shape:="box" if id in ["waffle","french-toast"] else "disk"
		for i in 3:
			var tint: String=["e5ab5c","733521","f5cd77"][i] if muffin else ["aa5718","d98b38","f8bb54"][i]
			_part(shape,p+Vector3(.003*i,.011+.022*i,0),Vector3(.075,.011,.075),tint)
			if muffin and i==1:_part("box",p+Vector3.UP*.044,Vector3(.061,.005,.061),"fff3d4")
		if id=="waffle":
			for i in 5:
				for axis in [0.,PI*.5]:
					var offset:=Vector3(.026*(i-2),.069,0).rotated(Vector3.UP,axis)
					_part("box",p+offset,Vector3(.004,.004,.067),"c77423",Vector3(0,axis,0))
		if not muffin:_part("box",p+Vector3.UP*.071,Vector3(.024,.005,.022),"ffeb8b",Vector3(0,.37,0))
		return .077
	if id=="omelet":
		_part("ball",p+Vector3.UP*.03,Vector3(.069,.032,.108),"ffbd39")
		for i in 6:_part("box",p+Vector3(.048,.043,.03*(i-2.5)),Vector3(.014,.009,.012),["e54626","559b42"][i%2])
		return .062
	if id=="breakfast-hash":
		for i in 14:
			_part("box",p+Vector3(.035*(i%3-1),.019,.034*(floorf(i/3.)-2)),Vector3(.02,.018,.021),["b7681d","dc9837","9a3622"][i%3],Vector3(.1,i,.3))
	else:_part("ball",p+Vector3.UP*.022,Vector3(.066,.027,.097),"713828")
	for z in [-.038,.038]:
		_part("ball",p+Vector3(0,.049,z),Vector3(.055,.008,.041),"fffde8")
		_part("ball",p+Vector3(.007,.06,z),Vector3(.021,.014,.021),"ffa616")
	return .068

func _sandwich(p:Vector3,id:String) -> float:
	var open:=id in ["avocado-toast","cheese-toast","bruschetta","smoked-fish"]
	var tint: String={"avocado-toast":"8fb952","cheese-toast":"ffba2e","reuben":"b63932","bruschetta":"da3e25","smoked-fish":"eb874b","cubano":"bd6b43"}.get(id,"744022")
	var bread:="915526" if id in ["reuben","patty-melt"] else "dda04e"
	_part("box",p+Vector3.UP*.014,Vector3(.064,.014,.093),bread)
	for i in 6:_part("ball",p+Vector3(0,.038,(i-2.5)*.032),Vector3(.067,.015,.023),tint,Vector3(.16,.11,.02))
	if open:return .052
	_part("box",p+Vector3.UP*.052,Vector3(.068,.005,.095),"ffc84c")
	_part("box",p+Vector3.UP*.07,Vector3(.064,.014,.093),bread)
	for n in 5:_part("box",p+Vector3(0,.084,(n-2)*.033),Vector3(.058,.001,.004),"955018",Vector3(0,.22,0))
	return .086

func _wrap(p:Vector3,id:String) -> float:
	var shell:="c97e33" if id=="cannoli" else "ffe6b3"
	var fill: String={"cannoli":"fff0d6","breakfast-burrito":"ffb529","fish-tacos":"94bd38","quesadilla":"fdb22f"}.get(id,"ec6237")
	for i in [-1,1]:
		var q:=p+Vector3(.038*i,.035,.009*i)
		if id=="fish-tacos":
			for edge in [-1,1]:_part("disk",q+Vector3(.023*edge,.006,0),Vector3(.043,.005,.079),shell,Vector3(0,0,1.57+.25*edge))
			for n in 5:_part("box",q+Vector3(0,.027,.028*(n-2)),Vector3(.018,.014,.016),fill if n%2 else "f3b16f",Vector3(.12,n,.16))
		else:
			_part("disk",q,Vector3(.035,.082,.035),shell,Vector3(PI*.5,0,0))
			for end in [-1,1]:
				var opening:=q+Vector3(0,0,.083*end)
				_part("disk",opening,Vector3(.029,.003,.029),fill,Vector3(PI*.5,0,0))
				for j in [-1,1]:_part("box",opening+Vector3(.011*j,.007*j,.004*end),Vector3(.009,.008,.006),"699833" if j<0 else "bd462e",Vector3(0,.1,.3))
	return .074

func _bowl(p:Vector3,id:String) -> float:
	var rice:=id in ["teriyaki-bowl","salmon-bowl"]
	var custard:=id in ["flan","lava-cake"]
	var radius:=.077 if rice else .098
	var fill: String={"tomato-soup":"db471c","gazpacho":"c33c28","chowder":"f0dba7","chicken-noodle":"efb243","spinach-dip":"669747","leek-soup":"afd26e","onion-soup":"9c5322","flan":"d27921","creme-brulee":"c6761b","lava-cake":"541f1a","mousse":"6e3428","cobbler":"593759"}.get(id,"f8e4bc")
	_part("bowl",p+Vector3.UP*.038,Vector3(radius,.038,radius),("f0ae45" if id=="flan" else fill) if custard else "397776")
	_part("disk",p+Vector3.UP*.076,Vector3(radius*.93,.003,radius*.93),fill)
	for i in 6:
		var at:=p+Vector3(.04*cos(i*1.05),.082,.04*sin(i*1.05))
		var shade: String=("ff8959" if id=="salmon-bowl" else "8d4026") if rice else "ffe2a0" if id in ["chicken-noodle","onion-soup","cobbler"] else "fff8da"
		_part("box",at,Vector3(.019,.012,.015) if rice else Vector3(.011,.004,.008),shade,Vector3(.2,i,.05))
	return .094 if rice else .084

func _snacks(p:Vector3,id:String) -> float:
	if id=="pretzel":
		for i in [-1,1]:
			_part("ring",p+Vector3(.043*i,.026,0),Vector3(.066,.073,.091),"b75d1e")
			_part("box",p+Vector3(0,.044,.015),Vector3(.014,.014,.094),"df8534",Vector3(0,i*.48,0))
		return .061
	var count:=3 if id in ["sugar-cookie","crab-cakes","beignets"] else 6
	var stick:=id in ["mozzarella-sticks","churros"]
	var shape: String={"calamari":"ring","wings":"ball","dumplings":"ball","sugar-cookie":"disk","crab-cakes":"disk"}.get(id,"box")
	var tint: String={"wings":"b73a11","dumplings":"f2d396","nachos":"ffb932","beignets":"fcdcac"}.get(id,"d68834")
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
	if id=="sliced-tomato" or DRESSINGS.has(id):
		_part("disk",at+Vector3.UP*.028,Vector3(.022,.003,.022),DRESSINGS.get(id,"e6402f"))
	else:_garnish(at+Vector3.UP*.03,[id],.47)

func _garnish(p:Vector3,extras:Array,factor:float) -> void:
	for n in extras.size():
		if DRESSINGS.has(extras[n]):
			# Double portions add a second drizzle between the first stripes.
			var extra:bool=n>0 and extras[n]==extras[n-1]
			for i in [-1,0,1]:
				var at:=p+Vector3(.0,.003*i,.037*i+(.017 if extra else -.006))*factor
				_part("ball",at,Vector3(.078,.005,.008)*factor,DRESSINGS[extras[n]],Vector3(0,.19,0))
			continue
		var color: String
		match extras[n]:
			"no-tomato":continue
			"chili","cherry","berries","bacon","salsa","chili-flakes":color="c5292f"
			"peppercorn","fudge","gravy","mushroom","cinnamon","maple-syrup":color="5c321b"
			"butter","honey","cheddar","olive-oil","caramel","croutons":color="f5ac2f"
			"chives","broccoli","mint","lime-zest","lime-wedge","scallions","cucumber-dice":color="489737"
			"lemon-wedge","garlic-butter":color="ffd664"
			_:color="fff3c9"
		for i in 7:
			var angle:=i*2.4+n*1.2
			var r:float=(.021+i*.003)*factor
			var pos:=p+Vector3(cos(angle)*r,.004*n,sin(angle)*r)
			_part("box",pos,Vector3(.008,.005,.005)*factor,color,Vector3(.3,angle,.2))

func _salad(p: Vector3,factor: float) -> void:
	for i in 9:
		var at:=p+Vector3(.057*cos(i*2.1),.024+.012*floorf(i/3.),.052*sin(i*2.1))*factor
		_part("ball",at,Vector3(.062,.024,.04)*factor,["428351","90c44d","bfd84a"][i%3],Vector3(.24,i*.63,i*.31))
	for i in 3:_part("ball",p+Vector3(.04*cos(i*2.1),.073,.04*sin(i*2.1))*factor,Vector3.ONE*.02*factor,"d9442b")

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
	return _finish(key)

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
