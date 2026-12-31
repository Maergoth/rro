extends RefCounted
## The acceleration structure uses world metres, just like the room camera.
## Each consecutive triple of vertices has one linear RGB swatch.
## Alpha is a material identifier, never transparency.
const FLOOR:=1
const STEEL:=2
const GLASS:=3
const MIRROR:=4
const LAMP:=5
const Face=preload("res://scripts/face_hint.gd")
const FLOOR_FINISHES:={
	"quarry-tile":"a15839","white-hex":"cec8bd","slate-tile":"4c5559",
	"oak-plank":"976942","walnut-plank":"694731","terrazzo":"b3a994"
}
const WALL_TINT:={"stainless-kitchen":"b7c1c5","subway-tile":"dde2dd",
	"exposed-brick":"995747","oak-panel":"74432a","glass-partition":"90c5ce"}

class Batch:
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()

	func data() -> Dictionary:
		return {"vertices":vertices,"colors":colors}

	func plane(center:Vector3,u:Vector3,v:Vector3,tint:Color) -> void:
		var a:=center-u-v
		var b:=center+u-v
		var c:=center+u+v
		var d:=center-u+v
		vertices.append_array(PackedVector3Array([a,b,c,a,c,d]))
		colors.append(tint)
		colors.append(tint)

	func add(batch:Batch,pose:Transform3D) -> void:
		vertices.append_array(pose*batch.vertices)
		colors.append_array(batch.colors)

var _meshes:={}
var _residential:=false
var _last_meshes:={}
var _poses:={}
var _walls_and_fixtures:Batch
var _shelter:=PackedByteArray()
var _tables:={}
var _box:=PackedVector3Array()
var _round:=PackedVector3Array()

func _init() -> void:
	var cube:=BoxMesh.new()
	cube.size=Vector3.ONE
	_box=cube.get_faces()
	var globe:=SphereMesh.new()
	globe.radius=.5
	globe.height=1.
	globe.radial_segments=8
	globe.rings=3
	_round=globe.get_faces()

func _solid(out:Batch,pose:Transform3D,size:Vector3,tint:Color,curved:=false) -> void:
	var shape:=_round if curved else _box
	out.vertices.append_array(pose.scaled_local(size)*shape)
	var colors:=PackedColorArray()
	colors.resize(int(shape.size()/3.))
	colors.fill(tint)
	out.colors.append_array(colors)

func _floor(out:Batch,view) -> void:
	# One span per contiguous finish, independent of cell order and batching.
	var width:=roundi(view.map_size.x*2.)
	var depth:=roundi(view.map_size.y*2.)
	var cells:=PackedStringArray()
	cells.resize(width*depth)
	for cell in view.staged_cells:
		var i:=int(cell.y)*width+int(cell.x)
		if i>=0 and i<cells.size():cells[i]=cell.surfaceId
	for z in depth:
		var x:=0
		while x<width:
			var first:=x
			var finish:=cells[z*width+x]
			while x<width and finish==cells[z*width+x]:x+=1
			# The upstairs shell omits the open stairwell.
			if view.residential and finish.is_empty():continue
			var tint:=preload("res://scripts/finishes.gd").tint(finish,Color(FLOOR_FINISHES.get(finish,"514d48"))).srgb_to_linear()
			tint.a=FLOOR if FLOOR_FINISHES.has(finish) else 0
			out.plane(Vector3((x+first)*.25,0,z*.5+.25),Vector3.RIGHT*((x-first)*.25),Vector3.FORWARD*.25,tint)
	out.plane(Vector3(width*.25,view.WALL_HEIGHT,depth*.25),Vector3.RIGHT*(width*.25),
		Vector3.BACK*(depth*.25),Color(.68,.57,.43,0))

# A commercial lot can contain long stretches of unbuilt land. Use one
# plane per contiguous paving rectangle in its actual storey's world pose.
func _paving(out:Batch,size:Vector2i,cells:Array,pose:Transform3D) -> void:
	var surfaces:={}
	for cell:Dictionary in cells:
		if not surfaces.has(cell.surfaceId):surfaces[cell.surfaceId]={}
		surfaces[cell.surfaceId][Vector2i(cell.x,cell.y)]=true
	for finish:String in surfaces:
		var tint:=preload("res://scripts/finishes.gd").tint(finish,Color(FLOOR_FINISHES.get(finish,"514d48"))).srgb_to_linear()
		tint.a=FLOOR if FLOOR_FINISHES.has(finish) else 0
		for strip in preload("res://scripts/home_envelope.gd").strips(surfaces[finish],size):
			var mid:=Vector3(strip[0]+strip[2]*.5,0.,strip[1]+strip[3]*.5)*.5
			out.plane(pose*mid,pose.basis.x*(strip[2]*.25),-pose.basis.z*(strip[3]*.25),tint)

# The hardware pass shares the street's world coordinates. Pack a cell bit
# per floor so it can reject the garden and see the actual rooms at any
# district rotation or elevation. This is uploaded only with static geometry.
static func _site_mask(site,pose:Transform3D) -> PackedByteArray:
	var rows:=PackedFloat32Array()
	var inverse:=pose.affine_inverse()
	for i in 3:
		rows.append_array(PackedFloat32Array([inverse.basis.x[i],inverse.basis.y[i],inverse.basis.z[i],inverse.origin[i]]))
	var mask:=PackedInt32Array()
	var area:int=site.dimensions.x*site.dimensions.y
	mask.resize((area*(1+site.upper.size())+31)>>5)
	for i in 1+site.upper.size():
		var cover:Dictionary=site.roof if not i else site.upper[i-1].cover
		for tile:Vector2i in cover:
			var bit:int=i*area+tile.y*site.dimensions.x+tile.x
			mask[bit>>5]|=1<<(bit&31)
	var data:=rows.to_byte_array()
	data.append_array(mask.to_byte_array())
	return data

func _commercial(out:Batch,view) -> void:
	var site=view.commercial
	_shelter=_site_mask(site,view.room.global_transform)
	_paving(out,site.dimensions,view.staged_cells,view.room.global_transform)
	# The actual vaulted lids, deck strips and open staircases already have
	# the stairwell cut out. Never insert a rectangular roof behind them.
	for model:MeshInstance3D in site.shell:
		_mesh(out,model,model.global_transform,"shell/"+str(model.mesh.get_instance_id()))
	for level:Dictionary in site.upper:
		_paving(out,site.dimensions,level.cells,level.root.global_transform)
		_walls(out,view,level.spans,level.edges)
		for model:Node3D in level.fixtures:
			_model(out,model,model.global_transform,model.get_meta("model_key"))

func _walls(out:Batch,view,spans:Array,edges:Array) -> void:
	# Panels receive a new name when instanced or batched. Recover solid
	# wall finishes from the corresponding half-metre edge instead.
	var styles:={}
	for wall in edges:
		var x:=int(wall.x)*2+int(wall.edge=="east")*2+int(wall.edge in ["north","south"])
		var z:=int(wall.y)*2+int(wall.edge=="south")*2+int(wall.edge in ["west","east"])
		styles[Vector2i(x,z)]=wall.wallStyleId
	for span in spans:
		var node:Node3D=span[0]
		var pose:=node.global_transform
		if node.has_meta("cut_height"):
			pose.basis.y=Vector3.UP*float(node.get_meta("cut_height"))*view.wall_top()/.98
		# Imported doors and windows already have the correct opening,
		# including stretched lintels, narrow piers and arched headers.
		if node.get_child_count() and view.library.index.has(str(node.get_child(0).name)):
			_model(out,node,pose,str(node.get_child(0).name))
			continue
		var p:=node.position
		var across:bool=span[1].x==0.
		var point:=Vector2i(floori(p.x*2)*2+1 if across else roundi(p.x*4),
			roundi(p.z*4) if across else floori(p.z*2)*2+1)
		var style:String=styles.get(point,"")
		var tint:=preload("res://scripts/finishes.gd").tint(style,Color(WALL_TINT.get(style,"d2bfa6"))).srgb_to_linear()
		tint.a=STEEL if style=="stainless-kitchen" else GLASS if style=="glass-partition" else 0
		pose.basis.y=Vector3.UP
		pose.origin.y+=view.WALL_HEIGHT*.5
		_solid(out,pose,Vector3(.5,view.WALL_HEIGHT,.088),tint)

func _pigment(raw:Color,kind:String,srgb:bool) -> Color:
	var rgb:=raw.srgb_to_linear() if srgb else raw
	rgb.a=0.
	if kind=="Alloy":
		# Same linear swatches as the brushed steel shader. Exclude brass.
		var p:=Vector3(rgb.r,rgb.g,rgb.b)
		if p.distance_squared_to(Vector3(.49693,.53328,.55834))<.000144 or p.distance_squared_to(Vector3(.66539,.77582,.84687))<.000144:
			rgb.a=STEEL
		elif p.distance_squared_to(Vector3(.008,.078,.122))<.000144:rgb.a=GLASS
	elif kind=="Worktop" and raw.to_html(false) in ["a1b8bf","91a2aa","798895","aabac3","e0e9eb","b1bdc4","e8eef2"]:
		rgb.a=STEEL
	elif kind=="Glow":rgb.a=LAMP
	return rgb

func _surface(batch:Batch,mesh:Mesh,i:int) -> void:
	if mesh is ArrayMesh and mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:return
	var material:=mesh.surface_get_material(i)
	var name_key:=material.resource_name if material else ""
	# These thin transmitting shapes move with service. Treating them as
	# opaque blockers would leave a ghost in the empty well or blender.
	if name_key in ["Pressed glass","Cut ice"]:return
	var srgb:bool=name_key in ["Worktop","Barware"] or (material is BaseMaterial3D and material.vertex_color_is_srgb)
	var base:=Color(.4,.36,.32,0.)
	if material is BaseMaterial3D:base=Color(material.albedo_color.srgb_to_linear(),0.)
	var arrays:=mesh.surface_get_arrays(i)
	var finishes:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if name_key=="Barware" and arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	var tints:PackedColorArray=arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
	var palette:={}
	# Keep real silhouettes and large faces. Drop screws, bevels, stitching
	# and other details too small to contribute a stable secondary hit.
	var indexed:=not indices.is_empty()
	var threshold:=.000004 if name_key in ["Alloy","Worktop"] else .000036
	for j in range(0,indices.size() if indexed else points.size(),3):
		var idx:int=indices[j] if indexed else j
		var a:=points[idx]
		var b:=points[indices[j+1] if indexed else j+1]
		var c:=points[indices[j+2] if indexed else j+2]
		if (b-a).cross(c-a).length_squared()<threshold:continue
		batch.vertices.append(a)
		batch.vertices.append(b)
		batch.vertices.append(c)
		if tints.is_empty():
			batch.colors.append(base)
		else:
			var raw:=tints[idx]
			if not palette.has(raw):palette[raw]=_pigment(raw,name_key,srgb)
			var pigment:Color=palette[raw]
			# Barware packs roughness and metal in UV, independent of the
			# swatch. A blue enamel drawer can share a tint with a glass.
			if finishes:
				var finish:=finishes[idx]
				if finish.x<.16:pigment.a=GLASS
				elif finish.y>.45 and pigment.b>.22:pigment.a=STEEL
			batch.colors.append(pigment)

func _mesh(out:Batch,piece:MeshInstance3D,pose:Transform3D,key:String) -> void:
	if not piece.mesh:return
	if piece.mesh.get_aabb().size.length_squared()<.018:return
	var id:=str(piece.mesh.get_instance_id()) if _residential else key
	if not _meshes.has(id):
		var sample:Batch=_last_meshes.get(id)
		if not sample:
			sample=Batch.new()
			for i in piece.mesh.get_surface_count():_surface(sample,piece.mesh,i)
		_meshes[id]=sample
	out.add(_meshes[id],pose)

func _model(out:Batch,model:Node3D,pose:Transform3D,key:String) -> void:
	if model is MeshInstance3D:_mesh(out,model,pose,key)
	var inverse:=model.global_transform.affine_inverse()
	var transient:=model.get_node_or_null("InUse") if _residential else null
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if transient and (part==transient or transient.is_ancestor_of(part)):continue
		# The hardware pass treats triangles as opaque. Leave the transmitting
		# shell out, while retaining the lamp stand, ribs, cap and socket.
		if _residential and part.name=="Shade" and model.has_meta("shade_lit"):continue
		if part.mesh and part.visible:
			var local:=inverse*part.global_transform
			var part_key:=key+"/"+str(part.name)
			# All the new dining sets instance a shared loose chair.
			if key.begins_with("table-") and "_Chair" in part.name:
				part_key="chair/"+str(part.mesh.get_instance_id())
			_mesh(out,part,pose*local,part_key)

func _facilities(out:Batch,view) -> void:
	# Use the actual extractor, shades and wall shelves. Avoid the hanging
	# bulbs themselves, which would block visibility rays at their endpoints.
	if is_instance_valid(view.interiors.high):
		var bodies:={}
		for key:String in view.interiors.meshes:
			if key in ["Extractor","Shelf"] or key.begins_with("Pendant-"):
				bodies[view.interiors.meshes[key]]=key
		for fixture in view.interiors.high.get_children():
			if fixture is MeshInstance3D and bodies.has(fixture.mesh):
				_mesh(out,fixture,fixture.global_transform,bodies[fixture.mesh])
	var cooler:Node3D=view.dressing.get_node_or_null("WalkIn")
	if cooler:
		for part in cooler.get_children():
			if part is MeshInstance3D and part.name.begins_with("InsulatedCabinet"):
				_mesh(out,part,part.global_transform,str(part.name))
	var wc:Node3D=view.dressing.get_node_or_null("Restroom")
	if not wc:return
	for part:MeshInstance3D in wc.find_children("*","MeshInstance3D",true,false):
		if not part.mesh is BoxMesh or not part.visible:continue
		if view.washroom.door.is_ancestor_of(part) or part.get_parent().name=="Panel":continue
		var material:=part.mesh.material as StandardMaterial3D
		if material and part.mesh.size.length_squared()>.15:
			_solid(out,part.global_transform,part.mesh.size,Color(material.albedo_color.srgb_to_linear(),0.))
	for pane:MeshInstance3D in view.mirrors.panes:
		var half:Vector2=pane.mesh.size*.5
		out.plane(pane.global_position,pane.global_basis.x*half.x,pane.global_basis.y*half.y,Color(.92,.96,1.,MIRROR))

func build(view) -> Dictionary:
	var out:=Batch.new()
	_residential=view.residential
	_meshes.clear()
	_tables.clear()
	_shelter=PackedByteArray()
	if view.commercial:_commercial(out,view)
	else:_floor(out,view)
	_walls(out,view,view.walls,view.draft.plan.walls if view.residential else view.reflections.layout.get("walls",[]))
	if view.residential:
		# Home furniture lives outside the shell. Use its actual scaled and
		# rotated silhouette. Exclude placement ghosts and short-lived effects.
		for item in view.draft.plan.objects:
			var piece:Node3D=view.furnishings.get_node_or_null(str(item.id))
			if not piece or not piece.visible:continue
			_model(out,piece,piece.global_transform,item.definitionId)
		if is_instance_valid(view.spiral):_mesh(out,view.spiral,view.spiral.global_transform,"stairs")
	for model:Node3D in view.placed.values():
		var key:String=model.get_meta("model_key")
		if view.library.index.get(key,{}).get("seats",[]).is_empty():
			_model(out,model,model.global_transform,key)
		else:
			var table:=Batch.new()
			_model(table,model,Transform3D.IDENTITY,key)
			_tables[model]={"batch":table,"pose":model.global_transform}
	if not view.residential:_facilities(out,view)
	# Mount luminous surfaces just above the emitter so a visibility ray
	# travelling to that lamp cannot intersect its own reflector.
	for light:SpotLight3D in view.overhead:
		var color:=light.light_color.srgb_to_linear()
		color.a=LAMP
		var half:=Vector2(.4,.105) if light.position.y>2.4 else Vector2(.088,.088)
		if view.residential:half=Vector2(.155,.155)
		out.plane(light.global_position+Vector3.UP*.014,Vector3.RIGHT*half.x,Vector3.BACK*half.y,color)
	if view.residential:
		# Moving a single chair shouldn't read back the meshes for an entire
		# house. Keep only samples still present in this floor's new layout.
		_last_meshes=_meshes
		_meshes={}
		return out.data()
	_meshes.clear()
	_walls_and_fixtures=out
	return _with_tables()

# Joined tables slide during service. Keep the prepared triangles so a new
# seating plan never has to read all the original meshes back again.
func _with_tables() -> Dictionary:
	var out:=Batch.new()
	out.vertices=_walls_and_fixtures.vertices.duplicate()
	out.colors=_walls_and_fixtures.colors.duplicate()
	for model:Node3D in _tables:
		var table:Dictionary=_tables[model]
		table.pose=model.global_transform
		out.add(table.batch,table.pose)
	var data:=out.data()
	if _shelter:data.shelter=_shelter
	return data

func reposition() -> Dictionary:
	for model:Node3D in _tables:
		if model.global_transform!=_tables[model].pose:return _with_tables()
	return {}

func blinds(lowered:Dictionary) -> Dictionary:
	# One plane per covered bay in the moving door buffer. Zero triangles
	# clears the last blind without rebuilding the fixed house geometry.
	var out:=Batch.new()
	for bay:Vector2i in lowered:
		var along:=Vector3.RIGHT if bay.x%2 else Vector3.BACK
		out.plane(Vector3(bay.x*.25,1.565,bay.y*.25),along*.25,Vector3.UP*.715,
			Color(Color("dac59c").srgb_to_linear(),0.))
	return out.data()

func doors(view) -> Dictionary:
	var out:=Batch.new()
	# Read the actual moving leaf transforms. No closed panel remains in
	# the static geometry when someone opens a door.
	var teal:=Color(.013,.183,.196,0)
	if is_instance_valid(view.washroom.door):
		for leaf in view.washroom.door.get_children():
			_solid(out,leaf.global_transform.translated_local(Vector3.UP*1.086),Vector3(.045,2.17,.59),teal)
		for booth in view.washroom.cubicles:
			var panel:Node3D=booth.get_node("Panel")
			_solid(out,panel.global_transform.translated_local(Vector3.RIGHT*.45),Vector3(.9,1.868,.043),teal)
	if is_instance_valid(view.breaks.door):
		for leaf in view.breaks.door.get_children():
			if not leaf.visible:continue
			_solid(out,leaf.global_transform.translated_local(Vector3.UP*1.067),Vector3(.417,2.067,.071),Color(.29,.37,.41,STEEL))
	return out.data()

func _swatches(view,person:Dictionary) -> Array:
	var skin:=Color("c97f57")
	var top:=Color("315746")
	var hair:=Color("49342e")
	if person.get("style",{}).has("tone"):
		var style:Dictionary=person.style
		skin=Color(view.appearance.SKIN[style.tone])
		top=Color(style.primary if style.apron==2 else style.secondary)
		hair=skin if style.hair==10 else Color(style.hair_primary)
	elif "surfaces" in person.actor and person.actor.surfaces.has("person"):
		# Local and network players carry their chosen dyes on the dressed
		# instance. Reading them once avoids any GPU texture readback.
		var found:=false
		for layer:Array in person.actor.surfaces.person[1]:
			var channel:String=layer[1]
			if channel not in ["skin","hair","linen","chalk","denim"] and not channel.begins_with("cut_"):continue
			var color=layer[0].get_shader_parameter("pigment") if layer[0] is ShaderMaterial else layer[0].albedo_color
			if color is Color:
				if channel=="skin":skin=color
				elif channel=="hair":hair=color
				elif not found:
					top=color
					found=true
	return [Color(skin.srgb_to_linear(),0),Color(top.srgb_to_linear(),0),Color(hair.srgb_to_linear(),0)]

func _segment(out:Batch,a:Vector3,b:Vector3,width:float,depth:float,color:Color) -> void:
	var d:=b-a
	if d.length_squared()<.00001:return
	var y:=d.normalized()
	var x:=y.cross(Vector3.BACK if absf(y.z)<.99 else Vector3.UP).normalized()
	var basis:=Basis(x,y,x.cross(y))
	_solid(out,Transform3D(basis,(a+b)*.5),Vector3(width,d.length()+.034,depth),color)

func _skeleton(out:Batch,actor,dyes:Array) -> void:
	var rig:Skeleton3D=actor.rig
	var origin:=rig.global_transform
	var skull:=Face.head_pose(actor)
	var head:Vector3=skull*Face.SKULL
	var hip:=origin*rig.get_bone_global_pose(actor.bind.Pelvis[0]).origin
	var neck:=origin*rig.get_bone_global_pose(actor.bind.Head[0]).origin
	var body:Basis=actor.global_basis.orthonormalized()
	_solid(out,Transform3D(skull.basis,head),Face.RADII*2.,dyes[0],true)
	_solid(out,Transform3D(skull.basis,head+skull.basis*Vector3(0,.057,-.025)),Vector3(.198,.177,.215),dyes[2],true)
	# A standing torso follows the actor's facing. Each limb segment takes
	# its endpoints from the live rig, including walking and seated poses.
	var up:Vector3=(neck-hip).normalized()
	var back:=body.x.cross(up).normalized()
	var torso:=Basis(up.cross(back),up,back)
	_solid(out,Transform3D(torso,(hip+neck)*.5),Vector3(.346,hip.distance_to(neck)+.06,.22),dyes[1],true)
	var legs:=Color(.044,.044,.065,0)
	for side in ["_L","_R"]:
		var shoulder:=origin*rig.get_bone_global_pose(actor.bind["UpperArm"+side][0]).origin
		var elbow:=origin*rig.get_bone_global_pose(actor.bind["Forearm"+side][0]).origin
		var hand:=origin*rig.get_bone_global_pose(actor.bind["Hand"+side][0]).origin
		var thigh:=origin*rig.get_bone_global_pose(actor.bind["Thigh"+side][0]).origin
		var knee:=origin*rig.get_bone_global_pose(actor.bind["Shin"+side][0]).origin
		var foot:=origin*rig.get_bone_global_pose(actor.bind["Foot"+side][0]).origin
		_segment(out,shoulder,elbow,.103,.103,dyes[1])
		_segment(out,elbow,hand+(hand-elbow)*.32,.074,.074,dyes[0])
		_segment(out,thigh,knee,.126,.136,legs)
		_segment(out,knee,foot,.103,.103,legs)

func _far_person(dyes:Array,seated:bool) -> Batch:
	var sample:=Batch.new()
	var shift:=.305 if seated else 0.
	_solid(sample,Transform3D(Basis.IDENTITY,Vector3.UP*(1.3-shift)),Vector3(.18,.237,.204),dyes[0])
	_solid(sample,Transform3D(Basis.IDENTITY,Vector3.UP*(.928-shift)),Vector3(.376,.504,.2),dyes[1])
	_solid(sample,Transform3D(Basis.IDENTITY,Vector3(0.,.345-shift*.5,.192 if seated else 0.)),
		Vector3(.215,.69-shift,.164),Color(.05,.043,.052,0))
	return sample

func actors(view) -> Dictionary:
	var out:=Batch.new()
	var eye:Vector3=view.lens.global_position
	var live:={}
	for people:Dictionary in [view.actors,view.coworkers.crew,view.diners.guests]:
		for person:Dictionary in people.values():
			var actor:Node3D=person.actor
			if not is_instance_valid(actor):continue
			var distance:=actor.global_position.distance_squared_to(eye)
			var id:=actor.get_instance_id()
			# Avoid rebuilding the moving acceleration structure at a
			# different size each time a foot crosses a detail boundary.
			if distance>169. or (distance>144. and not _poses.has(id)):continue
			var seated:bool=person.get("sit",0.)>.5
			var cache:Dictionary=_poses.get(id,{})
			if cache.is_empty() or cache.seated!=seated:
				var dyes:=_swatches(view,person)
				cache={"dyes":dyes,"seated":seated,"far":_far_person(dyes,seated)}
			live[id]=cache
			var detailed:bool=distance<(20.25 if cache.get("detailed",false) else 16.)
			cache.detailed=detailed
			if detailed and "rig" in actor and actor.get("rig"):
				_skeleton(out,actor,cache.dyes)
			else:
				var pose:=actor.global_transform
				if cache.get("pose")!=pose:
					cache.pose=pose
					cache.points=pose.orthonormalized()*cache.far.vertices
				out.vertices.append_array(cache.points)
				out.colors.append_array(cache.far.colors)
	_poses=live
	return out.data()
