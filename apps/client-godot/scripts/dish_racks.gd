extends "res://scripts/service_props.gd"
## Metres in the appliance's local axes. Both families have the same
## conveyor height, with different baskets on either side of the hood.
const DECK:=.753
const PLATE:="fffbf1"
const EDGE:="b5ccce"
const TEAL:="287f83"
const STEEL:="9fb8c2"
const RUST:="ae4725"
var shells:Dictionary={}

static func machine(id:String) -> bool:
	return id=="dish-machine" or id=="dish-machine-high-temp" or id.ends_with("-dish-machine")

static func wide(model:Node3D) -> bool:
	return not str(model.get_meta("model_key")).begins_with("F011")

static func offset(big:bool) -> float:
	return .6415 if big else .469

static func _strip_plates(arrays:Array,big:bool) -> void:
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var keep:=PackedInt32Array()
	for j in range(0,indices.size(),3):
		var p:=points[indices[j]]
		if p.y>.759 and p.y<(1.075 if big else .958) and absf(p.z)<(.36 if big else .227) and absf(absf(p.x)-offset(big))<(.186 if big else .131):
			continue
		keep.append(indices[j])
		keep.append(indices[j+1])
		keep.append(indices[j+2])
	arrays[Mesh.ARRAY_INDEX]=keep

# The imported showroom machine has permanent demo plates fused into
# its paint surface. Filter just the two basket interiors once per model.
# No shared source mesh or builder preview is modified.
func empty_baskets(model:Node3D) -> void:
	if model.has_meta("live_baskets"):return
	var key:String=model.get_meta("model_key")
	var part:=model.find_child(key+"_Mesh",true,false) as MeshInstance3D
	if not part:return
	if not shells.has(key):
		var src:=part.mesh
		var shell:=ArrayMesh.new()
		var big:=wide(model)
		for n in src.get_surface_count():
			var arrays:=src.surface_get_arrays(n)
			# The material order differs between finishes.
			_strip_plates(arrays,big)
			shell.add_surface_from_arrays(src.surface_get_primitive_type(n),arrays)
			shell.surface_set_material(n,src.surface_get_material(n))
		shells[key]=shell
	part.mesh=shells[key]
	model.set_meta("live_baskets",true)

func _tier(half:Vector3,gap:float,trim:String) -> void:
	for x in [-1,1]:
		for z in [-1,1]:
			_part("box",Vector3(x*half.x,(gap+.079)*.5,z*half.z),Vector3(.009,(gap+.079)*.5,.009),STEEL)
		_part("box",Vector3(x*half.x,gap+.074,0),Vector3(.009,.007,half.z),trim)
		_part("box",Vector3(0,gap+.074,x*half.z),Vector3(half.x,.007,.009),trim)
	_part("box",Vector3.UP*(gap-.011),Vector3(half.x,.011,half.z),trim)

func _upright(p:Vector3,r:float,dirty:bool,i:int) -> void:
	var angle:=Vector3(0,0,-PI*.5 if dirty else PI*.5)
	var shade:="e9d5af" if dirty else PLATE
	var edge:="ab8755" if dirty else TEAL
	var dir:=Vector3.RIGHT if dirty else Vector3.LEFT
	var center:=p+Vector3.UP*r
	_part("bowl",center,Vector3(r,.008,r),shade,angle)
	_part("disk",center+dir*.008,Vector3(.91*r,.0015,.91*r),edge,angle)
	_part("disk",center+dir*.010,Vector3(.86*r,.001,.86*r),shade,angle)
	# Dividers support the dishes even when the rack is almost empty.
	for sign_z in [-1,1]:
		_part("box",p-dir*.013+Vector3(0,r*.35,sign_z*.55*r),Vector3(.003,r*.35,.005),STEEL)
	if dirty:
		var food:String=[RUST,"91562f","bd7429","753522","977929"][i%5]
		for j in 5:
			var a:=float(i*7+j*11)
			var bit:=Vector3(0,sin(a),cos(a))*(.54 if j%2==0 else .34)*r
			_part("button",center+dir*.012+bit,Vector3(.14*r,.002,.22*r),food if j else "6f3b1c",angle)
		for j in 1+i%3:
			var a:=sin(5.2*i+4.*j)*1.26
			var rim:=center+Vector3(0,cos(a),sin(a))*(r-.004)
			_part("ball",rim,Vector3(.012,.007,.012+.003*(i%4)),food,Vector3(a,0,0))

func _cup(p:Vector3) -> void:
	_part("tumbler",p+Vector3.UP*.05,Vector3(.038,.05,.038),TEAL)
	_part("disk",p+Vector3.UP*.1,Vector3(.038,.002,.038),PLATE)
	_part("disk",p+Vector3.UP*.102,Vector3(.033,.001,.033),"6e9ba2")
	_part("ring",p+Vector3(0,.055,.04),Vector3(.022,.013,.03),"4a9f9e",Vector3(0,0,PI*.5))

func _spoon(p:Vector3) -> void:
	_part("box",p+Vector3.UP*.07,Vector3(.006,.07,.004),STEEL)
	_part("ball",p+Vector3.UP*.149,Vector3(.02,.031,.006),"ddebf0")
	_part("ball",p+Vector3(0,.149,.004),Vector3(.015,.024,.004),"91b2c1")
	_part("tumbler",p+Vector3.UP*.039,Vector3(.026,.039,.026),TEAL)

# A slot is an actual piece. Dirty dishes pack closer than the separated
# plate, cup and cutlery slots in the clean rack.
func basket(big:bool,capacity:int,count:int,dirty:bool,items:Array,waiting:bool) -> ArrayMesh:
	var key:="rack/%s/%d/%d/%s/%s/%s"%[big,capacity,count,dirty,items,waiting]
	if meshes.has(key):return meshes[key]
	_start()
	var trim:=RUST if dirty else TEAL
	var gap:=.311 if big else .25
	var half:=Vector3(.194,0,.403) if big else Vector3(.141,0,.248)
	var per_level:=18 if dirty else 6
	var columns:=9 if dirty else 3
	for z in [-1,1]:
		_part("box",Vector3(0,.085,z*(half.z+.009)),Vector3(half.x,.006,.012),"ffae25" if waiting and dirty else trim)
	if capacity>per_level:_tier(half,gap,trim)
	for i in mini(count,capacity):
		var slot:=i%per_level
		var z:=1. if slot%2==0 else -1.
		var x:float=(floorf(slot*.5)-(columns-1)*.5)*(half.x*1.85/columns)
		var p:=Vector3(x,gap*floorf(float(i)/per_level),z*half.z*.5)
		var shape:=int(items[i]) if i<items.size() else 0
		if shape==1:_cup(p)
		elif shape==2:_spoon(p)
		else:_upright(p,(.133 if big else .106)-.003*(i%3),dirty,i)
	return _finish(key)

func hand_rack(items:Array) -> ArrayMesh:
	var key:="clean/%s"%str(items)
	if meshes.has(key):return meshes[key]
	_start()
	_part("box",Vector3(0,-.012,0),Vector3(.223,.012,.143),TEAL)
	for sign_x in [-1,1]:
		_part("box",Vector3(sign_x*.217,.027,0),Vector3(.007,.036,.143),TEAL)
		_part("box",Vector3(0,.026,sign_x*.137),Vector3(.218,.035,.007),TEAL)
		_part("box",Vector3(0,.061,sign_x*.137),Vector3(.22,.005,.008),STEEL)
	for i in items.size():
		var p:=Vector3(.12*(i-(items.size()-1)*.5),0,0)
		match int(items[i]):
			1:_cup(p)
			2:_spoon(p)
			_:_upright(p,.104,false,i)
	return _finish(key)

func shelf_stack(big:bool,count:int) -> ArrayMesh:
	var key:="stored/%s/%d"%[big,count]
	if meshes.has(key):return meshes[key]
	_start()
	for i in count:
		# Each original shelf starts with stacks of three, four and five.
		var p:=Vector3((i%3-1)*(.48 if big else .352),.215+.0215*(i%3)+.021*floorf(i/3.),0)
		_part("tumbler",p+Vector3.UP*.009,Vector3(.1,.009,.1),PLATE)
		_part("disk",p+Vector3.UP*.0195,Vector3(.1,.0015,.1),EDGE)
	return _finish(key)

func sack() -> ArrayMesh:
	if meshes.has("sack"):return meshes.sack
	_start()
	_part("ball",Vector3.UP*.184,Vector3(.182,.184,.155),"253744")
	_part("cone",Vector3.UP*.31,Vector3(.148,.14,.138),"2c404b",Vector3(0,0,PI))
	for i in 7:
		var a:=i*TAU/7.
		var side:=Vector3(sin(a),0,cos(a))
		_part("ball",Vector3.UP*.295+side*.092,Vector3(.033,.136,.018),"405260" if i%2 else "1f2d3b",Vector3(-.49,a,0))
	_part("disk",Vector3.UP*.422,Vector3(.05,.014,.05),"efad36")
	_part("bowl",Vector3.UP*.459,Vector3(.068,.029,.054),"344b58")
	for side in [-1,1]:
		_part("ring",Vector3(.038*side,.462,0),Vector3(.039,.013,.051),"ffbf4a",Vector3(PI*.5,.24*side,0))
	return _finish("sack")

# Hollow liner with a rolled lip. The scraps collect in the bottom,
# become visible through the opening and crest the rim when the can fills.
func bin_mesh(count:int,capacity:int) -> ArrayMesh:
	var fill:=clampf(float(count)/maxi(capacity,1),0.,1.)
	var key:="bin/%d"%roundi(fill*1000)
	if meshes.has(key):return meshes[key]
	_start()
	_part("disk",Vector3.UP*.025,Vector3(.184,.025,.184),"24323e")
	for i in 20:
		var a:=i*TAU/20.
		var side:=Vector3(sin(a),0,cos(a))
		var turn:=Vector3(0,a,0)
		_part("box",side*.177+Vector3.UP*.271,Vector3(.029,.249,.008),"326669" if i%2 else "3e7476",turn)
		_part("box",side*.167+Vector3.UP*.312,Vector3(.028,.265,.007),"25333d" if i%2 else "1b2835",turn)
		var fold:=.064+.012*sin(i*9.)
		_part("box",side*.182+Vector3.UP*(.58-fold),Vector3(.03,fold,.01),"344353" if i%2 else "233342",turn)
	_part("rim",Vector3.UP*.582,Vector3(.199,.145,.199),"455764")
	_part("rim",Vector3.UP*.567,Vector3(.192,.091,.192),"26374a")
	for sign_x in [-1,1]:
		_part("box",Vector3(.194*sign_x,.421,0),Vector3(.019,.014,.058),"233848")
	if count:
		var h:=.051+.522*sqrt(fill)
		_part("disk",Vector3.UP*(h-.013),Vector3(.16,.013,.16),"81634c")
		for i in 19:
			var a:=2.4*i
			var spot:=Vector3(sin(a),0,cos(a))*sqrt(i/19.)*.131+Vector3.UP*(h+.006*sin(i))
			var turn:=Vector3(.38*sin(i*.3),a,.36*cos(a))
			var scrap:String=["d2c7a6","d37b39","657b3f","aa4a2f","e9dfce"][i%5]
			if i%3==0:_part("box",spot,Vector3(.033,.016,.028),scrap,turn)
			else:_part("pearl",spot,Vector3(.029,.028,.04),scrap,turn)
		if fill>.83:
			_part("tumbler",Vector3(.04,h+.024,.016),Vector3(.045,.049,.045),"f4f1df",Vector3(1.09,.65,0))
			_part("tumbler",Vector3(.04,h+.024,.016),Vector3(.046,.025,.046),"c24830",Vector3(1.09,.65,0))
	return _finish(key)
