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
	for f in directory.matches.size():
		directory.pick(f)
		for i in 6:
			var obj: Node3D=directory.actors[i][1]
			var v: Dictionary=directory.chosen.variants[i]
			check(obj.get_child_count()==v.pivots.size(),v.key)
			for node in obj.get_children():
				check(node is MeshInstance3D and node.name in v.pivots,v.key)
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
	check(variants==1512,"Supplier options")
	directory.free()
	print("Supplier variants ",variants,", grip checks ",contacts,", max palm error ",worst," m, errors ",errors)
	quit(int(errors!=0))
