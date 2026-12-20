extends "check-home-facade.gd"
## Exercises real street batches. No scene simulation, windowed run or control capture.
const Details=preload("res://scripts/window_furniture.gd")
const Curb=preload("res://scripts/curb_snapshot.gd")

func settled(interior:Details) -> void:
	for i in 640:
		if not interior.pending:break
		await process_frame
	check(not interior.pending and not interior.is_processing(),"Window work did not settle "+str(interior.pending.size()))
	check(interior.get_child_count()>=interior.definitions.size(),"Missing furnished meshes")

func catalog() -> void:
	const PATH:="res://../../run/housing-test/furnished.json"
	if not FileAccess.file_exists(PATH):
		print("Run node tools/three/home-fixtures.mjs for the full furniture sweep")
		return
	var pieces: Array=JSON.parse_string(FileAccess.get_file_as_string(PATH)).furniture
	var room:=Details.new()
	root.add_child(room)
	var peak:=0
	for start in range(0,pieces.size(),24):
		var rows:=[]
		for item in pieces.slice(start,start+24):
			var row:=[item.id,2.,3.,90.,item.width,item.height]
			if item.family:
				row.append(item.category)
				check(Details.FAMILIES.get(item.category)==item.family,"Missing model family for "+item.id)
			rows.append(row)
		room.floors.clear()
		room.stage(Transform3D.IDENTITY,rows)
		room.set_near(true)
		check(room.pending.size()==rows.size(),"Skipped catalogue entries")
		for frame in 640:
			if not room.pending:break
			var before:=Time.get_ticks_usec()
			await process_frame
			peak=maxi(peak,Time.get_ticks_usec()-before)
		await settled(room)
		for item in pieces.slice(start,start+rows.size()):
			var design=room.loaded[item.id]
			check(not design.parts.is_empty() and design.parts[0][0].get_surface_count()>0,"Empty window design")
			# Compare the CPU worker route to the normal room builder, including
			# moving pieces. Catch both missing geometry and swaps of materials.
			var reference:=Details.Design.new()
			reference.bake(item)
			check(design.parts.size()==reference.parts.size(),"Missing panel for "+item.id)
			for part in mini(design.parts.size(),reference.parts.size()):
				var got:Array=design.parts[part][0].surface_get_arrays(0)
				var wanted:Array=reference.parts[part][0].surface_get_arrays(0)
				for field in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
					check(got[field]==wanted[field],"Changed room geometry or finish on "+item.id)
		room.set_near(false)
		check(not room.poses and not room.definitions and not room.loaded,"Inactive room kept instances")
	print("Window models ",pieces.size(),", slowest headless frame ",peak*.001," ms")
	room.free()

func run() -> void:
	if not configure_benchmark():return
	if "--close-while-loading" in OS.get_cmdline_user_args():
		# End the application without another frame to finish any mesh jobs.
		var active:=Details.new()
		root.add_child(active)
		active.stage(Transform3D.IDENTITY,[["dresser",1.,2.,0,2,1]])
		active.set_near(true)
		active._process(0.)
		check(Details.jobs.size()==1,"No in-flight design during shutdown")
		print("Close while loading ",errors)
		quit(0 if not errors else 1)
		return
	home.residential=true
	var shell:=snapshot()
	var key:=Street.Preparation.cell(home)
	var data:=fixture(12.)
	data.vehicle=""
	data.frontages={home.id:shell}
	var street:=make(data)
	await process_frame
	var building=locate(street)
	var inside:=building.get_node("WindowInterior") as Details
	check(inside.near and building.has_node("Glazing"),"No authorised window detail")
	await settled(inside)
	var proof:=Details.Furniture.new()
	var parent:=Node3D.new()
	var dresser:=proof.place(Details.Design.new(),parent,{"id":"dresser","width":2,"height":1})
	var copies:=0
	var front:=false
	for batch:MultiMeshInstance3D in inside.get_children():
		var item:String=batch.get_meta("definition")
		var mesh:=batch.multimesh.mesh
		check(batch.visibility_range_end<=44. and batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Unbounded window draw")
		if item=="dresser":
			var reference:Mesh=dresser.mesh if copies==0 else dresser.get_node("Drawer").mesh
			check(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==reference.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],"Different geometry through glass")
			copies+=1
		if item=="chair":
			front=true
			check(batch.multimesh.instance_count==2,"Duplicate chair was not batched")
	check(copies==2 and front,"Full dresser and chairs behind the actual glazing")
	check(not inside.find_children("*","Light3D",true,false) and not inside.find_children("*","CollisionObject3D",true,false),"Window spawned interactive simulation")
	parent.free()
	# The opposite restaurant's address list never replaces a detailed home.
	var entry:=Curb.new()
	var restaurant:={"id":"across","kind":"restaurant","x":170,"z":150,"facing":1}
	entry.capture(street,restaurant)
	var rows:=entry.row.filter(func(lot):return lot.id==home.id)
	check(rows.size()==1 and rows[0].get("snapshot",{})==shell,"Restaurant lost house plan on arrival")
	# Corners of the actual player interest square count. At two blocks the
	# static street shell is still retained, but the room must be released.
	var first:WeakRef=weakref(inside.loaded.dresser)
	street.position_2d=Vector2(key+Vector2i.ONE)*40.+Vector2(1.,1.)
	street.refresh_ring()
	check(inside.near and inside.get_child_count()>0,"Neighbour on diagonal disappeared")
	street.position_2d+=Vector2(40.,0.)
	street.refresh_ring()
	check(not inside.near and not inside.pending and not inside.get_child_count(),"Detail remained outside the player block ring")
	await process_frame
	check(not first.get_ref(),"Unused model still pinned")
	street.position_2d=Street.door(home)
	street.refresh_ring()
	building.hide()
	await process_frame
	check(not inside.is_processing() and not inside.loaded,"Hidden scene kept streaming")
	building.show()
	await settled(inside)
	inside.set_near(false)
	inside.set_near(true)
	await process_frame
	# Returning with the same address and a revoked key cannot reuse the old models.
	for level in shell.levels:
		for field in ["pieces","walls","stripes"]:level.erase(field)
	street.replace_front(home,"",shell)
	check(not is_instance_valid(inside) and not locate(street).has_node("WindowInterior") and not locate(street).has_node("Glazing"),"Private contents retained after rebuild")
	street.position_2d+=Vector2(240.,0.)
	street.refresh_ring()
	check(not street.batches.has(key),"Remote block not evicted")
	street.free()
	await process_frame
	await catalog()
	print("Window detail checks ",errors)
	quit(0 if not errors else 1)
