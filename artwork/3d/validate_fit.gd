extends SceneTree
## Verify every loadout against one persistent rig. Emit real joint transforms
## and valid part pairs for the Blender triangle intersection test.
const Wardrobe=preload("res://wardrobe.gd")
const Look=preload("res://appearance.gd")
const INDEX="res://wardrobe/index.json"
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, message: String) -> void:
	if not ok:
		errors+=1
		if errors<10:push_error(message)

func raw(path: String, _style: int) -> Node3D:
	var loader:=GLTFDocument.new()
	var state:=GLTFState.new()
	require(loader.append_from_file(path,state)==OK,path)
	return loader.generate_scene(state)

func joints(skel: Skeleton3D) -> Dictionary:
	var result:={}
	for i in skel.get_bone_count():
		var delta:=skel.get_bone_global_pose(i)*skel.get_bone_global_rest(i).affine_inverse()
		require(delta.is_finite(),"Invalid pose")
		var m:=delta.basis
		var p:=delta.origin
		result[skel.get_bone_name(i)]=[m.x.x,m.y.x,m.z.x,p.x,m.x.y,m.y.y,m.z.y,p.y,m.x.z,m.y.z,m.z.z,p.z]
	return result

func run() -> void:
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	require(spec.heads==Wardrobe.HEADS and spec.hair==Wardrobe.HAIR,"Creator index mismatch")
	require(Look.valid(JSON.parse_string(JSON.stringify(Look.DEFAULT))),"Save did not round-trip")
	require(not Look.valid({"head":20}),"Invalid save accepted")
	for id in spec.parts:
		require(FileAccess.get_sha256(Wardrobe.PATH%id)==spec.parts[id].sha256,id+" checksum")
	var actor:=Wardrobe.new()
	root.add_child(actor)
	actor.setup(raw)
	var rig:=actor.rig
	require(actor.grips.size()==2,"Missing hand grip morph")
	var old: Dictionary=Look.DEFAULT.duplicate()
	old.erase("hair_primary")
	old.erase("hair_secondary")
	old.hair_color=3
	old["size"]=1.16
	var restored:=Look.restore(old)
	require(restored.hair_primary==Look.HAIR[3] and not restored.has("size"),"Migrate existing saves")
	for carrying in [false,true]:
		actor.carrying=carrying
		actor.pose(1,0.)
		var start: Array=[]
		for i in rig.get_bone_count():start.append(rig.get_bone_global_pose(i))
		for sample in 129:
			var t:=sample/128.
			actor.pose(1,t*TAU)
			for suffix in ["_R","_L"]:
				var phase:=fposmod(t+(.5 if suffix=="_L" else 0.),1.)
				var foot:=rig.get_bone_global_pose(rig.find_bone("Foot"+suffix))
				if phase>.107 and phase<.405:
					require(absf(foot.origin.z-(Wardrobe.STANCE*.5-phase)*Wardrobe.STRIDE)<.0003,"Foot slides")
					require(absf(foot.origin.y-.106)<.0003,"Foot off floor")
			if carrying:
				var tilt: Basis=rig.get_bone_global_pose(rig.find_bone("Hand_R")).basis*actor.rests.Hand_R.basis.inverse()
				require(tilt.y.distance_to(Vector3.UP)<.0001,"Spilled tray")
			require(absf(rig.get_bone_pose_scale(rig.find_bone("Head")).x*1.16-1.5)<.0001,"Head scale")
		for i in rig.get_bone_count():require(start[i].is_equal_approx(rig.get_bone_global_pose(i)),"Walk loop")

	var distinct:={}
	var pairs:=[{},{}]
	var swaps:=0
	for top in 3:
		for apron in 3:
			for legs in 2:
				for shoes in 2:
					for preset in 16:
						var mask:=preset
						var ids:=Wardrobe.resolve(top,apron,legs,shoes,bool(mask&1),bool(mask&2),bool(mask&4),bool(mask&8))
						require(actor.equip(ids),"Bad garment")
						swaps+=1
						distinct[",".join(ids)]=true
						require(actor.rig==rig and actor.find_children("*","Skeleton3D",true,false).size()==1,"Second skeleton")
						require(actor.active.size()==ids.size(),"Leaked part")
						require(("bib" in ids)!=((Wardrobe.TOPS[top]+"_front") in ids),"Duplicate or missing front")
						require(("towel" in ids)==(apron!=2 and bool(mask&4)),"Floating towel")
						require((Wardrobe.BOTTOMS[legs]+"_upper" in ids)==(apron==2),"Missing upper trouser")
						var count:=0
						for id in ids:
							count+=int(spec.parts[id].meshes)
							require(id in actor.active,id)
							for other in ids:
								if id<other:pairs[int(actor.carrying)][id+" "+other]=true
						var meshes:=actor.find_children("*","MeshInstance3D",true,false)
						require(meshes.size()==count,"Wrong mesh count")
						for m in meshes:
							require(m.get_node(m.skeleton)==rig and m.skin!=null,"Lost bone binding")
						actor.pose(swaps%3,swaps*.13)
	var combinations:=0
	for head in Wardrobe.HEADS.size():
		for cut in Look.LIMITS.hair:
			var look: Dictionary=Look.DEFAULT.duplicate()
			look.head=head
			look.hair=cut
			look.beard=combinations%5
			look.tone=combinations%Look.SKIN.size()
			look.hair_primary=Look.HAIR[combinations%Look.HAIR.size()]
			look.hair_secondary="ea8577"
			look.primary="9a4b23"
			look.secondary="4b8fbd"
			look.broad=bool(combinations%2)
			look.top=combinations%3
			look.apron=floori((combinations%9)/3.)
			look.legs=combinations%2
			look.shoes=1-look.legs
			var ids:=Wardrobe.outfit(look)
			require(actor.equip(ids),"Head and hairstyle")
			actor.style(look)
			var skin_color:=Color(Look.SKIN[look.tone])
			var colored:=false
			for id in ids:
				for entry in actor.surfaces[id][1]:
					if entry[1]=="skin":
						require(entry[0].albedo_color.is_equal_approx(skin_color),"Skin mismatch in "+id)
						colored=true
					if entry[1] in ["apron","bistro"]:require(entry[0].albedo_color.is_equal_approx(Color(look.primary)),"Apron dye")
					if entry[1]=="lace":require(entry[0].albedo_color.is_equal_approx(Color(look.secondary)),"Secondary dye")
				for m in actor.surfaces[id][0]:
					if id in Wardrobe.TOPS or id=="bib":
						var idx: int=m.find_blend_shape_by_name("Broad")
						require(idx>=0 and m.get_blend_shape_value(idx)==float(look.broad),"Frame fit "+id)
			require(colored,"Missing skin")
			combinations+=1
	# Expand the clothing pairs by independent face and hair slots.
	for group in pairs:
		for pair in group.keys():
			var fields: PackedStringArray=pair.split(" ")
			var left: Array=Wardrobe.HEADS if fields[0]=="ines" else Wardrobe.HAIR if fields[0]=="hair" else [fields[0]]
			var right: Array=Wardrobe.HEADS if fields[1]=="ines" else Wardrobe.HAIR if fields[1]=="hair" else [fields[1]]
			for a in left:
				for b in right:group[(a+" "+b) if a<b else (b+" "+a)]=true
	var snapshots:=[]
	for tray in [false,true]:
		require(actor.equip(Wardrobe.resolve(0,0,0,0,true,true,true,tray)),"Tray")
		for motion in 3:
			var samples: Array=[[0.],[],[PI/4,PI/2,3*PI/4,PI]][motion]
			if motion==1:
				for i in 32:samples.append(i*TAU/32.)
			for t in samples:
				actor.pose(motion,t)
				snapshots.append({"tray":tray,"motion":motion,"time":t,"scale":Look.HEAD_SIZE,"bones":joints(rig)})
		for w in [.25,.5,.75]:
			for t in [0.,PI*.5,PI,PI*1.5]:
				actor.pose(1,t,w)
				snapshots.append({"tray":tray,"motion":1,"time":t,"weight":w,"scale":Look.HEAD_SIZE,"bones":joints(rig)})
	require(swaps==576 and distinct.size()==480 and combinations==420,"Unexpected option count")
	require(actor.loaded.size()+1==spec.parts.size(),"Unused garment")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--poses="):
			var file:=FileAccess.open(arg.trim_prefix("--poses="),FileAccess.WRITE)
			if file:
				file.store_string(JSON.stringify({"pairs":[pairs[0].keys(),pairs[1].keys()],"poses":snapshots},"",true,true))
				file.close()
			else:require(false,"Could not write poses")
	print(JSON.stringify({"swaps":swaps,"outfits":distinct.size(),"headHairTests":combinations,"parts":spec.parts.size(),"poses":snapshots.size(),"errors":errors}))
	actor.free()
	quit(int(errors>0))
