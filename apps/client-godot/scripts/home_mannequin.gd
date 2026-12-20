extends RefCounted
## Smooth, featureless form for temporary home poses. The regular rig supplies
## the neck, lower arms and hands. Both builds share the same joint sockets.
const HALF:=16
const N:=HALF*2
static var forms:Dictionary={}
var surface:=SurfaceTool.new()
var joints:Dictionary
var count:=0

static func fit(actor,broad:bool) -> void:
	if not forms.has(broad):
		var sculpt:=new()
		forms[broad]=sculpt._build(actor,broad)
	var body:=MeshInstance3D.new()
	body.name="Mannequin"
	body.mesh=forms[broad]
	body.skin=actor.rig.create_skin_from_rest_transforms()
	body.skeleton=NodePath("..")
	# Reuse this person's actual matte skin material, including lighting and dye.
	for entry in actor.surfaces.person[1]:
		if entry[1]=="skin":
			body.material_override=entry[0]
			break
	actor.rig.add_child(body)

func _vertex(point:Vector3,a:String,b:String,t:float) -> int:
	surface.set_bones(PackedInt32Array([joints[a][0],joints[b][0],0,0]))
	surface.set_weights(PackedFloat32Array([1.-t,t,0.,0.]))
	surface.add_vertex(point)
	count+=1
	return count-1

func _join(low:PackedInt32Array,high:PackedInt32Array) -> void:
	for i in low.size():
		var k:=(i+1)%N
		for idx in [low[i],high[i],low[k],low[k],high[i],high[k]]:surface.add_index(idx)

func _row(center:Vector3,width:Vector3,depth:Vector3,a:String,b:String,t:float) -> PackedInt32Array:
	var row:=PackedInt32Array()
	for i in N:
		var angle:=TAU*i/N
		row.append(_vertex(center+width*sin(angle)+depth*cos(angle),a,b,t))
	return row

func _build(actor,broad:bool) -> ArrayMesh:
	joints=actor.bind
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first:=PackedInt32Array()
	var prev:=PackedInt32Array()
	# Height, half width, half depth, forward shift. One uninterrupted contour.
	for p in [[.813,.159,.096,0.],[.857,.166,.106,0.],[.91,.163,.111,0.],
		[.973,.149,.107,0.],[1.063,.126,.091,0.],[1.13,.125,.09,0.],
		[1.207,.139,.098,.002],[1.29,.155,.105,.003],[1.354,.166,.099,.002],
		[1.393,.178,.088,0.],[1.419,.169,.078,0.],[1.438,.14,.07,0.],
		[1.456,.077,.058,.002],[1.465,.046,.046,.003],[1.482,.036,.038,0.]]:
		var y:float=p[0]
		var build:=smoothstep(.94,1.35,y)*(1.-smoothstep(1.42,1.465,y)) if broad else 0.
		var row:=_row(Vector3(0,y,p[3]),Vector3.RIGHT*p[1]*(1.+.147*build),
			Vector3.BACK*p[2]*(1.-.12*build),"Pelvis","Spine",smoothstep(1.06,1.23,y))
		if prev.is_empty():first=row
		else:_join(prev,row)
		prev=row
	# Both leg loops share a bridge and the outside vertices of the hip ring.
	var bridge:=PackedInt32Array([first[HALF]])
	for i in range(1,HALF):
		var u:float=2.*i/N
		bridge.append(_vertex(Vector3(0,.813-.036*sin(PI*u),-.096*cos(PI*u)),"Pelvis","Pelvis",0.))
	bridge.append(first[0])
	for s in [-1,1]:
		var side:="_R" if s<0 else "_L"
		var thigh:="Thigh"+side
		var shin:="Shin"+side
		var foot:="Foot"+side
		var ankle:Vector3=actor.rests[foot].origin
		var knee:Vector3=actor.rests[shin].origin
		prev.clear()
		for p in [[.003,.038,.086,.053],[.013,.049,.109,.056],[.033,.053,.118,.057],
			[.053,.05,.108,.05],[.074,.044,.077,.025],[.099,.04,.047,.005],[.129,.037,.039,0.],
			[.193,.04,.043,0.],[.29,.054,.055,-.006],[.359,.061,.064,-.009],[.409,.055,.057,0.],
			[.46,.054,.056,.004],[.522,.06,.064,0.],[.627,.072,.078,0.],[.733,.079,.087,0.],[.771,.08,.089,0.]]:
			var y:float=p[0]
			var center:=ankle.lerp(knee,smoothstep(.1,.463,y)).lerp(actor.rests[thigh].origin,smoothstep(.46,.82,y))
			center.y=y
			center.z+=p[3]
			var a:=foot if y<.3 else shin if y<.63 else thigh
			var b:=shin if y<.3 else thigh if y<.63 else "Pelvis"
			var t:=smoothstep(.107,.195,y) if y<.3 else smoothstep(.406,.524,y) if y<.63 else smoothstep(.67,.813,y)
			var row:=_row(center,Vector3.RIGHT*p[1],Vector3.BACK*p[2],a,b,t)
			if prev.is_empty():
				var sole:=_vertex(center-Vector3.UP*.003,foot,foot,0.)
				for i in N:
					for idx in [sole,row[i],row[(i+1)%N]]:surface.add_index(idx)
			else:_join(prev,row)
			prev=row
		var top:=PackedInt32Array()
		for i in N:
			if i<HALF:top.append(first[i] if s>0 else bridge[HALF-i])
			else:top.append(bridge[i-HALF] if s>0 else first[i])
		_join(prev,top)
		# Continue from the exposed elbow, rotating with the existing arm IK.
		var arm:="UpperArm"+side
		var shoulder:Vector3=actor.rests[arm].origin
		var axis:Vector3=actor.rests["Forearm"+side].origin-shoulder
		var depth:=axis.cross(Vector3.RIGHT).normalized()
		var width:=depth.cross(axis).normalized()
		prev.clear()
		for p in [[.717,.042],[.686,.046],[.56,.049],[.35,.055],[.18,.061],[.055,.063],[-.045,.058],[-.121,.042],[-.159,.022],[-.17,.001]]:
			var r:float=p[1]*(1.+.085*(1.-smoothstep(.03,.67,p[0])) if broad else 1.)
			var row:=_row(shoulder+axis*p[0],width*r,depth*r,arm,arm,0.)
			_join(prev,row)
			prev=row
	surface.generate_normals()
	return surface.commit()
