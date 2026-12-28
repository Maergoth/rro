extends "res://scripts/service_props.gd"
## World-space hot line. Rows are indexed by the appliance's local position,
## not the shift-wide display number. All lengths below are in metres.
const INK:="22262f"
const IRON:="464951"
const METAL:="9fa6ac"
const SIZES:={"F008":6,"F026":6,"F027":2,"F107":5,"F108":5,"F109":5,"F110":5,"F111":7,"F112":5,
	"F119":2,"F120":2,"F121":2,"F122":2,"F123":2,"F124":2}
const Recipe=preload("res://scripts/recipe_target.gd")
var live:Dictionary={}
var previews:Dictionary={}
var shells:Dictionary={}
var loaded:=-1
var clock:=0.

# These use the same mesh cache, vertex declarations and materials as the
# first real order. No burners, tasks or live dish IDs are allocated.
func first_service() -> Array[Mesh]:
	return [_pan(true,true,"grill"),_steam(),_food("house","Burger","grill",4)]

static func _key(appliance:Node3D) -> String:
	return str(appliance.get_meta("model_key",appliance.name)).trim_suffix("-alt")

static func capacity(appliance:Node3D) -> int:
	return int(SIZES.get(_key(appliance),0)) if is_instance_valid(appliance) else 0

static func _offset(key:String,position:int) -> Vector3:
	var n:int=SIZES.get(key,0)
	if not n:return Vector3.ZERO
	var i:=position-1
	if n==2:return Vector3(0 if not position else (i-.5)*.587,.714,0)
	if n==6:
		var small:=key=="F008"
		var z:float=.042 if not position else .042+(-1. if i<3 else 1.)*(.18 if small else .305)
		return Vector3(0 if not position else (i%3-1)*(.413 if small else .58),.769,z)
	# Cast-iron inserts fit the five- and seven-zone house ranges.
	if not position:return Vector3(0,.823,.04)
	var back:=floori(n*.5)
	var cols:=back if i<back else n-back
	var j:=i if i<back else i-back
	return Vector3((j-(cols-1)*.5)*1.702/cols,.823,-.237 if i<back else .317)

static func center(appliance:Node3D,position:=0) -> Vector3:
	if not is_instance_valid(appliance):return Vector3.ZERO
	return appliance.to_global(_offset(_key(appliance),position))

func _setup(appliance:Node3D) -> void:
	if appliance.has_meta("live_grill"):return
	var key:=_key(appliance)
	var n:=capacity(appliance)
	if n==0:return
	appliance.set_meta("live_grill",true)
	if n==6:return
	# The catalog bakes in a display pot and a sample patty. Remove those
	# surfaces on live copies only, preserving knobs, vents and splashbacks.
	var skin:String=appliance.get_meta("model_key",key)
	var item:=appliance.find_child(skin+"_Mesh",true,false) as MeshInstance3D
	if item and skin!="F027":
		if not shells.has(skin):
			var shell:=ArrayMesh.new()
			for s in item.mesh.get_surface_count():
				var src:=item.mesh.surface_get_arrays(s)
				var indices:PackedInt32Array=src[Mesh.ARRAY_INDEX]
				var vertices:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
				var keep:=PackedInt32Array()
				for j in range(0,indices.size(),3):
					var p:=vertices[indices[j]]
					if n==2:
						if absf(p.x)<.6 and absf(p.z)<.32 and p.y>.711:continue
					elif p.y>.769 and p.z>-.56:continue
					keep.append(indices[j])
					keep.append(indices[j+1])
					keep.append(indices[j+2])
				if keep.is_empty():continue
				src[Mesh.ARRAY_INDEX]=keep
				shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,src)
				shell.surface_set_material(shell.get_surface_count()-1,item.mesh.surface_get_material(s))
			shells[skin]=shell
		item.mesh=shells[skin]
	var name:="CastIron"+str(n)
	if not meshes.has(name):
		_start()
		if n==2:
			_part("box",Vector3(0,.705,0),Vector3(.636,.009,.316),"686a6b")
			for i in 27:
				_part("box",Vector3(.045*(i-13),.714,0),Vector3(.004,.0008,.315),"54585b")
		else:
			_part("box",Vector3(0,.782,.04),Vector3(.88,.014,.553),"363941")
			for i in n:
				var off:=_offset(key,i+1)
				_part("disk",off+Vector3.DOWN*.023,Vector3(.184,.004,.184),INK)
				_part("rim",off+Vector3.DOWN*.018,Vector3(.107,.113,.107),"686e77")
				_part("disk",off+Vector3.DOWN*.019,Vector3(.067,.007,.067),"555e66")
				for spoke in 4:
					var a:=spoke*PI*.5
					_part("box",off+Vector3(sin(a)*.132,-.012,cos(a)*.132),Vector3(.011,.012,.056),IRON,Vector3(0,a,0))
		_finish(name)
	_instance(appliance,meshes[name],name)

func _instance(parent:Node3D,mesh:Mesh,label:String) -> MeshInstance3D:
	var obj:=MeshInstance3D.new()
	obj.name=label
	obj.mesh=mesh
	parent.add_child(obj)
	return obj

func _clear(list:Dictionary,id:String) -> void:
	if is_instance_valid(list[id].root):list[id].root.free()
	list.erase(id)

func sync(view,data:Dictionary) -> void:
	if loaded!=view.map_hash:
		loaded=view.map_hash
		clear_preview()
		for obj in view.placed.values():_setup(obj)
	var busy:Array=data.get("kitchen",{}).get("burners",[])
	var seen:={}
	if busy:
		var tasks:={}
		for task in data.get("tasks",[]):
			if task.get("challengeKind")=="sear" or task.get("context",{}).get("panActive"):tasks[task.id]=task
		var batches:={}
		for side in data.kitchen.get("sidePans",[]):
			if side.hot and side.state=="cooking":batches[side.id]=side
		for b in busy:
			var model:Node3D=view.placed.get(b.get("applianceId",""))
			var slot:=int(b.get("position",0))
			if slot<1 or slot>capacity(model):continue
			var id:String=b.taskId
			if batches.has(id):
				var batch:Dictionary=batches[id]
				var recipe_side:={"action":"side","artId":batch.sideId,"amount":batch.amount}
				_show(live,model,slot,id,recipe_side,.7,0)
				seen[id]=true
				continue
			var task:Dictionary=tasks.get(id,{})
			var ctx:Dictionary=task.get("context",{})
			var recipe:Dictionary=ctx.merged(ctx.panArt,true) if ctx.get("panArt") else ctx
			var heat:=float(recipe.get("heat",1))*.296
			if ctx.has("browning"):heat=float(ctx.browning)/12.
			_show(live,model,slot,id,recipe,heat,int(task.get("phaseIndex",0)))
			if recipe.has("flipped") and recipe.get("action")!="baste":
				var marks:String=recipe.get("grillMarks","none") if recipe.flipped else "none"
				if marks=="crosshatch" and absf(absf(float(recipe.get("panRotation",0)))-90.)>8.:marks="parallel"
				show_marks(id,marks)
			seen[id]=true
	for id in live.keys():
		if not seen.has(id):_clear(live,id)
	_visibility()

func _visibility() -> void:
	# Server reservations always win, including a reservation that arrives
	# between selecting a cut and confirming placement.
	for p in previews.values():
		if not is_instance_valid(p.root):continue
		p.root.visible=true
		for row in live.values():
			if is_instance_valid(row.root) and p.root.get_parent()==row.root.get_parent() and p.slot==row.slot:
				p.root.visible=false
				break

func preview(appliance:Node3D,position:int,task_id:String,recipe:Dictionary,heat:float=-1.,phase:int=0) -> void:
	if position<1 or position>capacity(appliance):return
	_setup(appliance)
	_show(previews,appliance,position,task_id,recipe,heat,phase)
	_visibility()

func clear_preview(task_id:String="") -> void:
	for id in previews.keys():
		if not task_id or task_id==id:_clear(previews,id)
	_visibility()

func turn(task_id:String,degrees:float) -> void:
	var row:Dictionary=previews.get(task_id,live.get(task_id,{}))
	if row and is_instance_valid(row.food):row.food.rotation.y=-deg_to_rad(degrees)

func show_marks(task_id:String,pattern:String) -> void:
	var row:Dictionary=previews.get(task_id,live.get(task_id,{}))
	if not row or row.get("pattern","none")==pattern or not is_instance_valid(row.food):return
	row.pattern=pattern
	_update_cut(row)

func flip(task_id:String) -> void:
	var row:Dictionary=previews.get(task_id,live.get(task_id,{}))
	if not row or not is_instance_valid(row.food):return
	row.flip_at=clock

static func heat_step(heat:float) -> int:
	# Match the 250-unit progression exposed to the cook by perception.ts.
	return clampi(floori(heat*12.+.00001),0,18) if heat>=0. else -1

static func describe(recipe:Dictionary,heat:float,phase:int=0) -> Array:
	var action:=str(recipe.get("action","grill"))
	if not recipe.has("action") and recipe.get("menuId") in ["special","tasting"] and not recipe.get("tomato"):
		action=["grill","baste","onion"][clampi(phase,0,2)]
	var art:=str(recipe.get("artId",recipe.get("servingDetails",{}).get("id",recipe.get("menuId",recipe.get("id","special")))))
	# Tomato describes the small cooking station. A themed menu can use that
	# slot for anything from zucchini to soup. Prefer its actual recipe.
	if Recipe.is_tomato(recipe) and not recipe.get("artId",""):art="tomato"
	var family:=str(recipe.get("family","Burger" if art=="house" else "Steak"))
	var cut:=[art,family,action,heat_step(heat)]
	if action=="baste":
		cut.append(clampi(int(recipe.get("searedLevel",8)),0,18))
		cut.append(recipe.get("searedMarks","parallel"))
	return cut

func _show(list:Dictionary,model:Node3D,slot:int,id:String,recipe:Dictionary,heat:float,phase:int) -> void:
	var row:Dictionary=list.get(id,{})
	if row and (not is_instance_valid(row.root) or row.root.get_parent()!=model or row.slot!=slot):
		_clear(list,id)
		row={}
	if not row:
		var root:=Node3D.new()
		root.name="Cookware"
		model.add_child(root)
		root.position=_offset(_key(model),slot)
		var pan:=_instance(root,null,"Pan")
		var food:=_instance(root,null,"Food")
		var smoke:=_instance(root,_steam(),"Steam")
		smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var griddle:=capacity(model)==2
		var side:=signf(root.position.x) if absf(root.position.x)>.01 else 1.
		pan.rotation.y=side*(.72 if root.position.z>=0 else 2.36)
		if capacity(model)==6 and _key(model)=="F008":pan.rotation.y=.76 if root.position.z>=0 else 2.36
		row={"root":root,"pan":pan,"food":food,"slot":slot,"griddle":griddle,"smoke":smoke,
			"offset":absf(float(id.hash()%1000))*.01,"signature":-1}
		list[id]=row
	var cut:=describe(recipe,heat,phase)
	var action:String=cut[2]
	var level:int=cut[3]
	var sig:=hash([cut,recipe.get("amount",0)])
	if recipe.has("panRotation"):row.food.rotation.y=-deg_to_rad(float(recipe.panRotation))
	if sig==row.signature:return
	row.signature=sig
	# The same task can change cuts or phases. A new ingredient shouldn't
	# inherit the previous sear, even in a partial room snapshot.
	if row.has("cut") and (cut[0]!=row.cut[0] or action!=row.cut[2]):
		row.pattern="none"
		if not recipe.has("panRotation"):row.food.rotation.y=0.
	var skillet:bool=action!="grill" or not row.griddle
	row.pan.mesh=_pan(skillet,level>=0,action)
	if action=="side":row.food.mesh=_side_pan(cut[0],int(recipe.amount))
	else:
		cut[3]=maxi(level,0)
		row.cut=cut
		_update_cut(row)
	row.surface=.019 if skillet else .002
	row.food.position.y=row.surface
	row.smoke.visible=level>=3
	row.smoke.scale=Vector3.ONE*(.41+level*.033)

func _side_pan(id:String,count:int) -> ArrayMesh:
	var key:="side-pan/%s/%d"%[id,count]
	if meshes.has(key):return meshes[key]
	_start(true)
	food_part=true
	for i in count:
		var angle:=TAU*i/count
		var p:=Vector3(sin(angle),0.,cos(angle))*(.069 if count>1 else 0.)
		Sides.serve(self,p,Sides.slot(id),true)
	return _finish(key)

func finished_mesh(cut:Array,pattern:String) -> ArrayMesh:
	if cut[2]=="baste" and cut.size()>=6:return _food(cut[0],cut[1],cut[2],cut[3],cut[5],cut[4])
	return _food(cut[0],cut[1],cut[2],cut[3],pattern)

func _update_cut(row:Dictionary) -> void:
	row.food.mesh=finished_mesh(row.cut,row.get("pattern","none"))

func animate(delta:float) -> void:
	clock+=delta
	if not live and not previews:return
	for list in [live,previews]:
		for row in list.values():
			if not is_instance_valid(row.root) or not row.root.visible:continue
			if row.has("flip_at"):
				# A short toss about the cut's own center, landing on its other face.
				var elapsed:=clampf(clock-row.flip_at,0.,.38)
				# Both faces share a mesh. Swap to the cooked face edge-on.
				var angle:float=PI*(elapsed/.38-(1. if elapsed>=.19 else 0.))
				var center:float=row.food.get_aabb().get_center().y
				row.food.rotation.z=angle
				row.food.position.y=row.surface+center*(1.-cos(angle))+4.905*elapsed*(.38-elapsed)
				if elapsed>=.38:row.erase("flip_at")
			if not row.smoke.visible:continue
			var t:float=clock+row.offset
			row.smoke.position=Vector3(.007*sin(t*4.),.064+.012*sin(t*5.),.005*cos(t*3.))
			row.smoke.rotation.y=.57*t

func _steam() -> ArrayMesh:
	if meshes.has("steam"):return meshes.steam
	_start()
	for i in 3:
		for j in 6:
			var x:=.043*(i-1)+.012*sin(j*1.41+i)
			var puff:=Vector3(.012+j*.003,.028,.011+j*.003)
			_part("pearl",Vector3(x,.03+j*.034,.032*cos(i*4.)),puff,"f9f2dd")
	var fog:=_finish("steam")
	var mat:=fog.surface_get_material(0) as StandardMaterial3D
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a=.092
	return fog

func _pan(skillet:bool,lit:bool,action:String) -> ArrayMesh:
	var key:="pan/%s/%s/%s"%[skillet,lit,action]
	if meshes.has(key):return meshes[key]
	_start()
	if skillet:
		_part("disk",Vector3.UP*.008,Vector3(.14,.008,.14),INK)
		_part("disk",Vector3.UP*.016,Vector3(.139,.002,.139),IRON)
		_part("rim",Vector3.UP*.023,Vector3(.149,.385,.149),"33353c")
		_part("rim",Vector3.UP*.04,Vector3(.149,.082,.149),METAL)
		_part("box",Vector3(0,.038,.16),Vector3(.022,.009,.03),METAL,Vector3(-.25,0,0))
		_part("box",Vector3(0,.057,.216),Vector3(.019,.012,.052),"2f2c31",Vector3(-.25,0,0))
		_part("ring",Vector3(0,.072,.269),Vector3(.018,.027,.022),IRON,Vector3(-.25,0,0))
		if lit:
			for i in 14:
				var a:=i*TAU/14.
				_part("cone",Vector3(sin(a)*.124,.011,cos(a)*.124),Vector3(.009,.021,.019),"ef9838",Vector3(PI,a,0))
	else:
		_part("disk",Vector3.UP*.001,Vector3(.126,.001,.118),"79563b" if lit else "494c50")
	if lit:
		var baste:=action in ["baste","onion"]
		if baste:_part("disk",Vector3.UP*.019,Vector3(.132,.002,.132),"d39931")
		for i in 19:
			var a:=i*2.4
			var r:=.098+.029*sin(i*1.6)
			_part("pearl",Vector3(sin(a)*r,.021 if skillet else .002,cos(a)*r),Vector3(.005,.002,.004),"fff1a8" if baste else "d99856")
	return _textured(key,"steel")

func _food(art:String,family:String,action:String,level:int,marks:="none",seared_level:=8) -> ArrayMesh:
	var key:="cut/%s/%s/%s/%s/%s"%[art,family,action,level,marks]
	if action=="baste":key+="/"+str(seared_level)
	if meshes.has(key):return meshes[key]
	_start(true)
	food_part=true
	var brown:=clampf(level/8.,0.,1.)
	var charred:=clampf((level-9.)/8.,0.,1.)
	if action=="onion":
		var amber:=Color("ffe4ba").lerp(Color("de862e"),brown).lerp(Color("422018"),charred).to_html(false)
		for i in 11:
			var j:=i*2.39
			var p:=Vector3(.029*sqrt(i)*sin(j),.011+i*.001,.029*sqrt(i)*cos(j))
			_part("ring",p,Vector3(.034,.029,.025),amber,Vector3(.22,j,.33))
			_part("rim",p+Vector3.UP*.004,Vector3(.031,.02,.021),Color(amber).lightened(.22).to_html(false),Vector3(.22,j,.33))
		return _finish(key)
	if family in ["Hot starter","Soup"] and art!="tomato":
		heat_tint=Color("ffe1da").lerp(Color.WHITE,brown).lerp(Color("48312d"),charred)
		if family=="Soup" or art=="spinach-dip":_bowl(Vector3.ZERO,art,true)
		elif art=="cheese-toast":_sandwich(Vector3.ZERO,art)
		elif art in ["peppers","pineapple","stuffed-mushrooms","zucchini"]:Mains.starter(self,Vector3.ZERO,art,brown)
		else:_snacks(Vector3.ZERO,art)
		return _finish(key)
	var raw:="c74548"
	var seared:="984622"
	if art=="tomato":raw="ff6241";seared="b1321b"
	elif art=="shrimp":raw="b8b6ab";seared="ff7642"
	elif art=="halloumi":raw="fffacb";seared="f6b548"
	elif family in ["Chicken","Rice bowl"] or art in ["chicken-kebab","chicken-burger"]:raw="f8ccb2";seared="dc8535"
	elif family in ["Fish","Tacos"]:raw="f8825f" if "salmon" in art else "f7c2ae";seared="e39052"
	elif family in ["Breakfast","Sandwich","Folded tortilla","Wrap"]:raw="ffdda2";seared="d78c3d"
	elif family=="Vegetable":raw="d1e38a";seared="ac9046"
	elif family=="Seafood":raw="ffefcd";seared="e6904e"
	elif family=="Pork":raw="ec8a81";seared="ba6133"
	# The cut keeps its crust and marks. Only the butter starts fresh.
	if action=="baste":
		brown=clampf(seared_level/8.,0.,1.)
		charred=maxf(clampf((seared_level-9.)/8.,0.,1.),clampf((level-14.)/4.,0.,1.))
	var shade:=Color(raw).lerp(Color(seared),brown).lerp(Color("341f1c"),charred)
	var top:=shade.to_html(false)
	var crust:=shade.darkened(.29).to_html(false)
	var glint:=shade.lightened(.37).to_html(false)
	var h:=.039
	var mark_width:=.05
	var mark_length:=.079
	var marked:=action in ["grill","baste"] and marks!="none"
	if art=="tomato":
		h=.029
		_part("fruit",Vector3.UP*.013,Vector3(.091,.013,.091),crust)
		_part("disk",Vector3.UP*.026,Vector3(.084,.002,.084),top)
		for i in 5:
			var a:=i*TAU/5.
			var p:=Vector3(.05*sin(a),.028,.05*cos(a))
			_part("pearl",p,Vector3(.026,.003,.017),crust,Vector3(0,a,0))
			_part("pearl",p+Vector3.UP*.004,Vector3(.009,.003,.005),"ffe497",Vector3(0,a,0))
	elif family=="Burger" or art in ["pancakes","omelet","quesadilla"]:
		h=.018 if art in ["smash","pancakes"] else .031
		mark_width=.07
		var kind:="crust" if family!="Burger" else "cutlet" if art=="chicken-burger" else "patty"
		_part(kind,Vector3.UP*(h*.5),Vector3(.092,h*.5,.092),crust)
		_part(kind,Vector3.UP*(h*.97),Vector3(.09,.004,.09),top)
		for i in 29:
			var a:=i*2.383
			var p:=Vector3(sin(a)*.015*sqrt(i),h+.004,cos(a)*.015*sqrt(i))
			_part("pearl",p,Vector3(.004,.002,.005),glint if i%3==0 else crust)
		h+=.003
	elif family in ["Fish","Tacos"] or art=="salmon-bowl":
		h=.045
		mark_width=.04
		mark_length=.068
		Mains.fish_cut(self,Vector3.ZERO,top,glint)
	elif art=="lobster-tail":
		for i in 6:
			var q:=Vector3(0,.019,(i-3)*.027)
			var w:=.056-.005*i
			_part("fruit",q,Vector3(w,.019,.021),"b83316" if i%2 else "e85221")
			_part("fillet",q+Vector3.UP*.015,Vector3(.65*w,.018,.017),top)
		for i in [-1,0,1]:_part("leaf",Vector3(.02*i,.011,.085),Vector3(.02,.015,.033),"d13414",Vector3(0,.52*i,0))
	elif art in ["chicken-fajitas","veg-fajitas","breakfast-hash"]:
		for i in 13:
			var q:=Vector3(.064*sin(i*2.4),.014+.001*i,.065*cos(i*2.4))
			var size:=Vector3(.021,.014,.021) if art=="breakfast-hash" else Vector3(.012,.011,.045)
			_part("dice" if art=="breakfast-hash" else "slice",q,size,[top,"6fa035","e6411e",crust][i%4],Vector3(.13,i,.21))
			if marked and i%4==0:_part("scorch",q+Vector3.UP*.011,Vector3(.011,.002,.003),"582819",Vector3(.13,i,.21))
		marked=false
	elif family in ["Chicken","Rice bowl"]:
		mark_length=.072
		h=.043
		_part("cutlet",Vector3.UP*.0215,Vector3(.082,.0215,.103),top)
		for i in 4:
			_part("drizzle",Vector3(.002*i,.043,.025*(i-1.5)),Vector3(.022-.002*i,.001,.002),glint,Vector3(0,-.57,0))
	elif art=="shrimp":
		for side in [-1.,1.]:
			_part("box",Vector3(.043*side,.013,0.),Vector3(.003,.003,.114),"cd8e49")
			for i in 3:
				var q:=Vector3(.043*side,.012,(i-1)*.065)
				Mains.shrimp(self,q,Basis(Vector3.UP,side*PI*.5),1.09,top,marked)
				_part("leaf",q+Vector3(0,.001,.03),Vector3(.011,.013,.006),"75a345" if i%2 else "ffc949")
		marked=false
	elif art=="eggplant" or art=="tofu":
		for i in 4:
			var p:=Vector3(.018*cos(i*PI),.015+.002*i,(i-1.5)*.046)
			_part("fruit" if art=="eggplant" else "slice",p,Vector3(.064,.015,.033),"512742" if art=="eggplant" else crust)
			_part("fruit" if art=="eggplant" else "slice",p+Vector3.UP*.014,Vector3(.057,.004,.029),top)
	elif family in ["Skewer","Seafood","Vegetable"] or art=="pork-medallions":
		for side in [-1.,1.]:
			if family=="Skewer":_part("box",Vector3(.044*side,.015,0),Vector3(.004,.004,.115),"c7874b")
			for i in 3:
				var p:=Vector3(side*.044,.017,(i-1)*.061)
				_part("slice" if family=="Skewer" else "filet",p,Vector3(.033,.017,.028),crust)
				_part("fruit",p+Vector3.UP*.017,Vector3(.031,.006,.027),top)
				if family=="Skewer":_part("box",p+Vector3.FORWARD*.026,Vector3(.022,.014,.006),"65ab45" if i%2 else "c53725")
				if marked:Mains.sear(self,p+Vector3.UP*.023,.019,.016,2)
		marked=false
	elif family in ["Sandwich","Breakfast","Folded tortilla","Wrap"]:
		h=.034
		var shape:="crust" if family in ["Folded tortilla","Wrap"] or art=="egg-muffin" else "toast"
		_part(shape,Vector3.UP*.016,Vector3(.073,.016,.078),crust)
		_part(shape,Vector3.UP*.033,Vector3(.069,.003,.074),top)
		for i in 8:_part("pearl",Vector3(.061*sin(i*4.),.036,.062*cos(i*3.)),Vector3(.007,.002,.005),glint)
	else:
		var w:=.063 if art in ["strip","filet"] else .078
		var length:=.068 if art=="filet" else .108
		mark_width=w*.76
		mark_length=length*.81
		h=.057 if art=="filet" else .039
		Mains.steak(self,Vector3.ZERO,art,w,length,h,crust,top)
		if family=="Lamb" or art=="pork-chop":
			_part("button",Vector3(-.045,.022,.078),Vector3(.011,.04,.011),"ffe3af",Vector3(1.47,.21,0))
	if marked:
		Mains.sear(self,Vector3.UP*h,mark_width,mark_length)
		if marks=="crosshatch":
			for i in 4:
				var x:=i/1.5-1.
				_part("scorch",Vector3(x*mark_width*.72,h+.0005-.001*x*x,0),Vector3(.003,.0019,mark_length*(.84-.21*x*x)),"582819",Vector3(0,.26,0))
	if action=="baste":
		var size:=lerpf(.021,.008,clampf(level/14.,0.,1.))
		_part("melt",Vector3(.027,h+.006,.009),Vector3(.022,.008,size),"ffdb59",Vector3(0,.36,0))
		for i in 6:
			_part("leaf",Vector3(.027+.015*sin(i*4.),h+.012,.009+.004*cos(i)),Vector3(.003,.002,.004),"437935")
	return _finish(key)
