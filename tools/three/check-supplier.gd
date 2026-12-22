extends SceneTree
## Exercise imported geometry and the same subviewport path the client uses.
var errors:=0
func check(ok: bool, why: String) -> void:
	if ok:return
	if errors<10:push_error(why)
	errors+=1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var directory=load("res://runtime3d/supplier.gd").new()
	root.add_child(directory)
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
	directory.free()
	print("Supplier variants ",variants,", grip checks ",contacts,", max palm error ",worst," m, errors ",errors)
	quit(int(errors!=0))
