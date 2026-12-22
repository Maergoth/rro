extends SceneTree
## Exercise imported geometry and the same subviewport path the client uses.
const VehicleArt=preload("res://scripts/vehicle_art.gd")
const Render=preload("res://runtime3d/look_render.gd")
var errors:=0
func check(ok: bool, why: String) -> void:
	if ok:return
	if errors<10:push_error(why)
	errors+=1

func _initialize() -> void:
	run.call_deferred()

func check_finish(renderer:Render,code:String,index:int,obj:Node3D,v:Dictionary) -> void:
	var paint:ShaderMaterial=obj.get_child(0).get_active_material(0)
	var gloss:float=paint.get_shader_parameter("clear_coat")
	var premium:=code in ["O253","O257"]
	var rainbow:bool=paint.get_shader_parameter("rainbow")
	check(rainbow==(premium and index==5),v.key+" exclusive iridescence")
	if premium and index==4:check(gloss==0. and not rainbow,v.key+" matte has no coat")
	elif premium:check(gloss>=.8 and gloss<=1.,v.key+" polished Altair")
	elif code>="O260":check(gloss>0. and gloss<.1,v.key+" entry paint stays satin at all rarities")
	else:check(gloss>0. and gloss<=.66,v.key+" restrained lacquer")
	check(paint.get_shader_parameter("has_normals"),v.key+" mapped paint and tyres")
	for part in obj.get_children():
		check(part.get_active_material(0)==paint,v.key+" shared body and wheel material")
	var street:=VehicleArt.instance(renderer,code,index)
	check(street.get_child_count()==1 and renderer.contours.size()==1,v.key+" only the selected vehicle")
	var road_paint:ShaderMaterial=street.get_child(0).get_child(0).get_active_material(0)
	check(road_paint==renderer.contours.back() and road_paint!=paint,v.key+" isolated brake lights")
	check(road_paint.get_shader_parameter("clear_coat")==gloss and road_paint.get_shader_parameter("rainbow")==rainbow,v.key+" street matches showroom")
	renderer.contours.clear()
	street.free()

func run() -> void:
	var directory=load("res://runtime3d/supplier.gd").new()
	root.add_child(directory)
	var renderer:=Render.new()
	renderer.shaders()
	var finishes:=0
	var contacts:=0
	var worst:=0.
	var variants:=0
	var mapped:=0
	for f in directory.matches.size():
		directory.pick(f)
		var id:String=directory.chosen.id
		var hinge:String={"chest-freezer":"lid","ice-machine":"lid","pizza-oven":"drop",
			"changing-station":"drop","upright-freezer":"door","parking-barrier":"gate"}.get(id,"")
		if hinge:
			directory.clock=0.
			directory._process(PI/2.6)
			for entry in directory.actors:
				var panel:Node3D=entry[1].get_node_or_null(hinge)
				check(panel!=null and panel.rotation.length()>.95,id+" opens about "+hinge)
			directory.paused=true
			directory._process(.5)
			directory.paused=false
			directory._process(PI/2.6)
			for entry in directory.actors:
				var panel:Node3D=entry[1].get_node_or_null(hinge)
				check(panel!=null and panel.rotation.length()<.001,id+" returns flush after pause")
		for i in 6:
			var obj: Node3D=directory.actors[i][1]
			var v: Dictionary=directory.chosen.variants[i]
			check(obj.get_child_count()==v.pivots.size(),v.key)
			for node in obj.get_children():
				check(node is MeshInstance3D and node.name in v.pivots,v.key)
			if directory.chosen.bay=="personal" or (directory.chosen.code>="O003" and directory.chosen.code<="O010"):
				check_finish(renderer,directory.chosen.code,i,obj,v)
				finishes+=1
			if directory.chosen.code<="O252":
				var paint:ShaderMaterial=obj.get_child(0).get_active_material(0)
				var coachwork:bool=directory.chosen.code>="O003" and directory.chosen.code<="O010"
				var detail:Texture2D=paint.get_shader_parameter("coat_map" if coachwork else "detail_map") if paint else null
				check(detail!=null and detail.get_width()==384 and (coachwork or paint.get_shader_parameter("grain_strength")>0.),v.key+" has stock detail")
				if detail:mapped+=1
			variants+=1
			if v.has("shaft") or directory.chosen.id in ["scrub-sponge","scouring-pad","cleaning-cloth"]:
				directory.single=true
				directory.variation=i
				directory.refresh()
				for j in 32:
					directory.clock=TAU*j/32./2.7
					directory.contact(obj)
					worst=maxf(worst,directory.error_metres)
					check(directory.error_metres<.003,v.key+" palm drift "+str(directory.error_metres))
					contacts+=1
				directory.single=false
	check(variants==1584,"Supplier options")
	check(mapped==1512,"Stock surface maps")
	check(finishes==120,"Personal cars, commercial fleet and display vehicles")
	renderer.free()
	directory.free()
	print("Supplier variants ",variants,", finishes ",finishes,", grip checks ",contacts,", max palm error ",worst," m, errors ",errors)
	quit(int(errors!=0))
