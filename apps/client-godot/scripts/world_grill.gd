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
			var recipe:Dictionary=ctx.merged(ctx.get("panArt",{}),true)
			var heat:=float(recipe.get("heat",1))*.296
			if ctx.has("browning"):heat=float(ctx.browning)/12.
			_show(live,model,slot,id,recipe,heat,int(task.get("phaseIndex",0)))
			if recipe.has("flipped"):
				var marks:String=recipe.get("grillMarks","none") if recipe.flipped else "none"
				if marks=="crosshatch" and absf(absf(float(recipe.get("panRotation",0)))-90.)>8.:marks="parallel"
				show_marks(id,marks)
			seen[id]=true
	for id in live.keys():
		if not seen.has(id):_clear(live,id)
	_visibility()

func _visibility() -> void:
	for id in live:
		var row:Dictionary=live[id]
		if not is_instance_valid(row.root):continue
		row.root.visible=true
		for p in previews.values():
			if is_instance_valid(p.root) and p.root.get_parent()==row.root.get_parent() and p.slot==row.slot:
				row.root.visible=false
				break

# Preview overlays the local appliance during practice and when selecting a
# cut. It does not consume a burner, fabricate a ticket or change the timer.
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
	var action:=str(recipe.get("action","grill"))
	if not recipe.has("action") and recipe.get("menuId") in ["special","tasting"] and not recipe.get("tomato"):
		action=["grill","baste","onion"][clampi(phase,0,2)]
	var art:=str(recipe.get("artId",recipe.get("servingDetails",{}).get("id",recipe.get("menuId",recipe.get("id","special")))))
	if Recipe.is_tomato(recipe):art="tomato"
	var family:=str(recipe.get("family","Burger" if art=="house" else "Steak"))
	var level:=clampi(roundi(heat*12.),0,18) if heat>=0 else -1
	var sig:=hash([art,family,action,level])
	if recipe.has("panRotation"):row.food.rotation.y=-deg_to_rad(float(recipe.panRotation))
	if sig==row.signature:return
	row.signature=sig
	var skillet:bool=action!="grill" or not row.griddle
	row.pan.mesh=_pan(skillet,level>=0,action)
	if action=="side":row.food.mesh=_side_pan(art,int(recipe.amount))
	else:
		row.cut=[art,family,action,maxi(level,0)]
		_update_cut(row)
	row.surface=.019 if skillet else .002
	row.food.position.y=row.surface
	row.smoke.visible=level>=3
	row.smoke.scale=Vector3.ONE*(.41+level*.033)

func _side_pan(id:String,count:int) -> ArrayMesh:
	var key:="side-pan/%s/%d"%[id,count]
	if meshes.has(key):return meshes[key]
	_start()
	for i in count:
		var angle:=TAU*i/count
		var p:=Vector3(sin(angle),0.,cos(angle))*(.069 if count>1 else 0.)
		Sides.serve(self,p,Sides.slot(id),true)
	return _textured(key,"steel")

func _update_cut(row:Dictionary) -> void:
	var cut:Array=row.cut
	row.food.mesh=_food(cut[0],cut[1],cut[2],cut[3],row.get("pattern","none"))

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

func _food(art:String,family:String,action:String,level:int,marks:="none") -> ArrayMesh:
	var key:="cut/%s/%s/%s/%s/%s"%[art,family,action,level,marks]
	if meshes.has(key):return meshes[key]
	_start()
	var brown:=clampf(level/8.,0.,1.)
	var charred:=clampf((level-9.)/8.,0.,1.)
	if action=="onion":
		var amber:=Color("ffe4ba").lerp(Color("de862e"),brown).lerp(Color("422018"),charred).to_html(false)
		for i in 11:
			var j:=i*2.39
			var p:=Vector3(.029*sqrt(i)*sin(j),.011+i*.001,.029*sqrt(i)*cos(j))
			_part("ring",p,Vector3(.034,.029,.025),amber,Vector3(.22,j,.33))
			_part("rim",p+Vector3.UP*.004,Vector3(.031,.02,.021),Color(amber).lightened(.22).to_html(false),Vector3(.22,j,.33))
		return _textured(key,"rind")
	var raw:="c74548"
	var seared:="984622"
	if art=="tomato":raw="ff6241";seared="b1321b"
	elif family in ["Chicken","Rice bowl"] or art in ["chicken-kebab","chicken-burger"]:raw="f8ccb2";seared="dc8535"
	elif family in ["Fish","Tacos"]:raw="f8825f" if "salmon" in art else "f7c2ae";seared="e39052"
	elif family in ["Breakfast","Sandwich","Folded tortilla","Wrap"]:raw="ffdda2";seared="d78c3d"
	elif family=="Vegetable":raw="d1e38a";seared="ac9046"
	elif family=="Seafood":raw="ffefcd";seared="e6904e"
	elif family=="Pork":raw="ec8a81";seared="ba6133"
	if action=="baste":brown=.8+.2*brown
	var shade:=Color(raw).lerp(Color(seared),brown).lerp(Color("341f1c"),charred)
	var top:=shade.to_html(false)
	var crust:=shade.darkened(.29).to_html(false)
	var glint:=shade.lightened(.37).to_html(false)
	var h:=.039
	var mark_width:=.05
	var mark_length:=.079
	if art=="tomato":
		_part("disk",Vector3.UP*.013,Vector3(.091,.013,.091),crust)
		_part("disk",Vector3.UP*.026,Vector3(.084,.002,.084),top)
		for i in 5:
			var a:=i*TAU/5.
			var p:=Vector3(.05*sin(a),.028,.05*cos(a))
			_part("pearl",p,Vector3(.026,.003,.017),crust,Vector3(0,a,0))
			_part("pearl",p+Vector3.UP*.004,Vector3(.009,.003,.005),"ffe497",Vector3(0,a,0))
	elif family=="Burger" or art in ["pancakes","omelet","quesadilla"]:
		h=.018 if art in ["smash","pancakes"] else .031
		mark_width=.07
		_part("disk",Vector3.UP*(h*.5),Vector3(.092,h*.5,.092),crust)
		_part("disk",Vector3.UP*(h*.97),Vector3(.09,.004,.09),top)
		for i in 29:
			var a:=i*2.383
			var p:=Vector3(sin(a)*.015*sqrt(i),h+.004,cos(a)*.015*sqrt(i))
			_part("pearl",p,Vector3(.004,.002,.005),glint if i%3==0 else crust)
	elif family in ["Fish","Tacos"] or art=="salmon-bowl":
		_part("box",Vector3.UP*.006,Vector3(.061,.006,.096),"393f4a")
		_part("box",Vector3.UP*.025,Vector3(.057,.015,.094),top)
		for i in 6:
			for side in [-1.,1.]:
				_part("box",Vector3(.026*side,.041,.03*(i-2.5)),Vector3(.028,.002,.002),glint,Vector3(0,side*.37,0))
	elif family in ["Chicken","Rice bowl"]:
		mark_length=.055
		_part("ball",Vector3(-.014,.023,-.033),Vector3(.072,.023,.07),top)
		_part("ball",Vector3(.009,.019,.027),Vector3(.059,.019,.079),top,Vector3(0,.23,0))
		_part("pearl",Vector3(.015,.042,-.029),Vector3(.008,.003,.033),glint)
	elif family in ["Skewer","Seafood","Vegetable"] or art=="pork-medallions":
		for side in [-1.,1.]:
			if family=="Skewer":_part("box",Vector3(.044*side,.015,0),Vector3(.004,.004,.115),"c7874b")
			for i in 3:
				var p:=Vector3(side*.044,.017,(i-1)*.061)
				_part("button",p,Vector3(.033,.017,.028),crust)
				_part("ball",p+Vector3.UP*.017,Vector3(.031,.006,.027),top)
				if family=="Skewer":_part("box",p+Vector3.FORWARD*.026,Vector3(.022,.014,.006),"65ab45" if i%2 else "c53725")
	elif family in ["Sandwich","Breakfast","Folded tortilla","Wrap"]:
		h=.034
		_part("box",Vector3.UP*.016,Vector3(.073,.016,.078),crust)
		_part("box",Vector3.UP*.033,Vector3(.069,.003,.074),top)
		for i in 8:_part("pearl",Vector3(.061*sin(i*4.),.036,.062*cos(i*3.)),Vector3(.007,.002,.005),glint)
	else:
		var w:=.063 if art in ["strip","filet"] else .078
		var length:=.068 if art=="filet" else .108
		mark_width=w*.76
		mark_length=length*.81
		h=.057 if art=="filet" else .039
		_part("disk",Vector3.UP*(h*.46),Vector3(w,h*.46,length),crust)
		_part("ball",Vector3.UP*(h*.82),Vector3(w,.009,length),top)
		_part("ball",Vector3(-w*.74,h*.75,-.009),Vector3(.014,.009,length*.63),glint,Vector3(0,.09,.27))
		for i in 7:
			_part("box",Vector3(.026*cos(i*.71),h*.82+.0085,.014*(i-3)),Vector3(.014,.001,.0015),glint,Vector3(0,-.36+.11*i,0))
		if family=="Lamb" or art=="pork-chop":
			_part("button",Vector3(-.045,.022,.078),Vector3(.011,.04,.011),"ffe3af",Vector3(1.47,.21,0))
	if action=="grill" and marks!="none":
		Mains.sear(self,Vector3.UP*(h+.006),mark_width,mark_length)
		if marks=="crosshatch":
			for i in 4:
				var x:=i/1.5-1.
				_part("box",Vector3(x*mark_width*.72,h+.006-.003*x*x,0),Vector3(.003,.0019,mark_length*(.84-.21*x*x)),"582819",Vector3(0,.26,0))
	if action=="baste":
		Mains.sear(self,Vector3.UP*(h+.005),.048,.082,4)
		var size:=lerpf(.021,.008,brown)
		_part("box",Vector3(.027,h+.015,.009),Vector3(.022,.008,size),"ffdb59",Vector3(0,.36,0))
		for i in 6:
			_part("pearl",Vector3(.027+.017*sin(i*4.),h+.024,.009+.007*cos(i)),Vector3(.003,.001,.004),"437935")
	var page:="rind"
	if family in ["Breakfast","Sandwich","Folded tortilla","Wrap"]:page="crumb"
	elif family=="Fish":page="scales"
	return _textured(key,page)
