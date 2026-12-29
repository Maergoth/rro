extends RefCounted
## Capture the live service meshes, never a clean-room substitute. The
## cutout excludes the surroundings, which also respond to the ray pass.
const Video=preload("res://scripts/video_settings.gd")
const Meal=preload("res://scripts/meal_finish.gd")

static func sample(room,area:Rect2i) -> PackedByteArray:
	for i in 6:await RenderingServer.frame_post_draw
	var image:Image=room.viewport_3d.get_texture().get_image().get_region(area)
	image.convert(Image.FORMAT_RGBA8)
	return image.get_data()

static func delta(a:PackedByteArray,b:PackedByteArray,i:int) -> int:
	return absi(a[i]-b[i])+absi(a[i+1]-b[i+1])+absi(a[i+2]-b[i+2])

static func compare(parent,mesh:MeshInstance3D,key:String,prior:Dictionary={}) -> void:
	var room=parent.room
	var aabb:=mesh.get_aabb()
	var center:Vector3=mesh.global_transform*aabb.get_center()
	assert(mesh.is_visible_in_tree() and not room.lens.is_position_behind(center))
	var point:Vector2=room.lens.unproject_position(center)
	assert(Rect2i(Vector2i.ZERO,parent.Output).has_point(Vector2i(point)))
	if not parent.rendered:return
	# Compare only pixels where removing the carried object or ice made a
	# visible difference. Keep both the camera and the overhead lamps still.
	var area:=Rect2i(Vector2i(point)-Vector2i(170,160),Vector2i(340,320))
	area=area.intersection(Rect2i(Vector2i.ZERO,parent.Output))
	var original:=await sample(room,area)
	mesh.hide()
	var empty:=await sample(room,area)
	mesh.show()
	var restored:=await sample(room,area)
	var lighting:PackedByteArray
	if parent.ray:
		# Isolate reflection rays while preserving direct and bounce light.
		# The actual menu would also change the screen-space fallback.
		var mode:int=Video.values.reflections
		var count:int=room.hardware.effect.dispatches
		Video.values.reflections=0
		room.hardware.update(room,.016)
		lighting=await sample(room,area)
		assert(room.hardware.effect.mask==1 and room.hardware.effect.dispatches>count)
		Video.values.reflections=mode
		room.hardware.update(room,.016)
	var pixels:=0
	var changed:=0
	var moving:=0
	var mask:=PackedByteArray()
	mask.resize(original.size()>>2)
	for i in range(0,original.size(),4):
		if delta(original,empty,i)<30 or delta(original,restored,i)>3:continue
		pixels+=1
		mask[i>>2]=1
		if parent.ray and delta(original,lighting,i)>6:changed+=1
		if prior and prior.mask[i>>2] and delta(prior.image,original,i)>6:moving+=1
	print("Service pixels ",key," covered ",pixels," RT delta ",changed," motion delta ",moving)
	assert(pixels>100)
	if parent.ray:
		# The centre of the bin is frosted under clear ice. A bright RT
		# streak here is a leak from below. The polished lip is outside it.
		if key.begins_with("ice"):assert(changed<.001*pixels)
		else:assert(changed>50)
	if prior:assert(moving>100)
	prior.image=original
	prior.mask=mask

static func ice(parent,counter:Node3D) -> void:
	var chips:=counter.get_node("IceCubes") as MeshInstance3D
	assert(chips.visible and chips.get_active_material(0).transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED)
	var focus:=chips.global_transform*chips.get_aabb().get_center()
	for side in [-1,1]:
		var eye:=focus+counter.global_basis*Vector3(side*.24,.55,.34)
		var key:="ice-left" if side<0 else "ice-right"
		parent.room.lens.look_at_from_position(eye,focus)
		await parent.capture(key,eye,focus)
		await compare(parent,chips,key)

static func carried(parent,worker:Dictionary,kind:String) -> void:
	var room=parent.room
	var tray:Node3D=worker.serving
	var item:=tray.get_child(0) as MeshInstance3D
	var uv:PackedVector2Array=item.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var finish:=Meal.CERAMIC if kind=="plate" else Meal.CHILLED
	var found:=false
	for tag in uv:
		if roundi(tag.y)==finish:
			found=true
			break
	assert(found)
	var was_visible:bool=worker.actor.visible
	var before:Transform3D=worker.actor.transform
	worker.actor.hide()
	var prior:={}
	for i in 3:
		var eye:=Vector3(19.5+i,1.62,4.)
		var focus:=eye+Vector3(-1.,-.48 if kind=="plate" else -.24,0.)
		worker.actor.position=Vector3(eye.x,0.,eye.z)
		worker.actor.rotation.y=-PI*.5
		room.lens.look_at_from_position(eye,focus)
		room.serving_trays.pose(room,worker)
		assert(tray.get_parent()==room.lens)
		var key:=kind+"-"+str(i)
		await parent.capture(key,eye,focus)
		await compare(parent,item,key,prior)
	worker.actor.transform=before
	worker.actor.visible=was_visible
	room.serving_trays.pose(room,worker)
