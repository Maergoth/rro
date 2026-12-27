extends "check-commute-street.gd"

const ORIGIN:=Vector2(160,160)
const DISTRICT:="us-mid-atlantic"
var sample:Street.Block

func district_lots() -> Array:
	var plots:=[]
	for i in 4:
		var b:=cafe.duplicate()
		b.x=170 if not i%2 else 190
		b.z=170 if i<2 else 190
		b.name=["Copper Kettle","Night Owl Noodles","",""][i]
		b.id="plot-"+str(i)
		b.style=[6,2,3,7][i]
		b.facing=-1 if i<2 else 1
		if i>=2:
			b.kind="scenery"
			b.stories=i+1
			b.lit=false
		plots.append(b)
	return plots

func bake(street:Street,places:Array,zoning:String) -> Street.Block:
	var b:=Street.Block.new()
	b.build(ORIGIN,places,street.paint,DISTRICT,"",zoning)
	return b

func bench(street:Street,zone:String,plots:Array) -> void:
	var times:=[]
	var geometry:=0
	var batches:=0
	for i in 33:
		var t:=Time.get_ticks_usec()
		var block:=bake(street,plots,zone)
		if i>2:times.append(Time.get_ticks_usec()-t)
		if i==32:
			for child in block.get_children():
				if child is MultiMeshInstance3D:
					geometry+=child.multimesh.instance_count
					batches+=1
		block.free()
	times.sort()
	print("District ",zone," median ",times[15]*.001," ms / p95 ",times[28]*.001," ms / ",geometry," pieces in ",batches," batches")

func replace(street:Street,plots:Array,zone:String) -> void:
	if is_instance_valid(sample):sample.free()
	if DisplayServer.get_name()!="headless":
		var im:=street.roads.mask.get_image()
		im.set_pixelv(Vector2i(4,4),Color(street.roads.KINDS.find(zone)/255.,0.,0.))
		street.roads.mask.update(im)
	sample=bake(street,plots,zone)
	street.district.add_child(sample)

func run() -> void:
	if not configure_benchmark():return
	var data:=fixture(13.)
	data.vehicle=""
	var street:=make(data)
	street.hud.hide()
	street.batches[Vector2i(4,4)].hide()
	bench(street,".",district_lots())
	var fake:=district_lots().slice(2)
	for zone in ["X","Y","W","P"]:
		bench(street,zone,fake)
		replace(street,fake,zone)
		check(not sample.solids.is_empty(),zone+" has obstacles")
		if zone in ["X","Y"]:
			for rect:Rect2 in sample.solids:
				var axis:=Vector2(1.,-1. if zone=="X" else 1.).normalized()
				var dist:=absf((rect.get_center()-ORIGIN-Vector2.ONE*20.).dot(axis))-rect.size.dot(axis.abs())*.5
				check(dist>6.,zone+" garden intrudes into diagonal")
		else:
			var contained:=false
			for rect:Rect2 in sample.solids:
				if rect.has_point(Vector2(180,180)):contained=true
			check(contained==(zone=="W"),zone+" basin restricted, promenade walkable")
		street.lens.look_at_from_position(Vector3(173,3.15,161.5),Vector3(182,1.35,177.))
		await shot("district-"+zone)
	replace(street,district_lots(),"X")
	var labels:=sample.get_children().filter(func(n):return n is Label3D).map(func(n):return n.text)
	check(labels.count("Copper Kettle")==1 and labels.count("Night Owl Noodles")==1,"Missing or duplicate restaurant signs "+str(labels))
	var seen:={}
	for column in 2:
		for finish in 10:
			var lots:=district_lots()
			var shop:Dictionary=lots[column]
			shop.name="Copper Kettle"
			shop.style=finish
			var form:=Street.Block.Architecture.profile(shop,DISTRICT)
			if seen.has(form):continue
			seen[form]=true
			replace(street,lots,".")
			var x:float=shop.x+(-2.78 if column else 2.78)
			street.lens.look_at_from_position(Vector3(x+4.5,2.33,155.55),Vector3(x,2.38,167))
			await shot("district-shop-"+str(form))
	check(seen.size()==6,"All commercial elevations")
	street.lens.look_at_from_position(Vector3(181.5,2.7,204.),Vector3(181.,4.8,192.8))
	await shot("district-upper")
	street.queue_free()
	await process_frame
	print("District checks ",errors)
	quit(0 if errors.is_empty() else 1)
