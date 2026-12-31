extends RefCounted
## Secondary buildings in the middle of a block. Each has a survey-safe
## footprint, a solid perimeter, a masonry base, shaded windows, roof
## access, parapets and plant. No fabricated listings or private rooms.
const Lots=preload("res://scripts/city_infill.gd")
const Junction=preload("res://scripts/city_junction.gd")
const Lanterns=preload("res://scripts/city_lanterns.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const ZINC:="707880"+Tag.METAL
const INK:="354552"+Tag.METAL
const ALUMINIUM:="b8b7af"+Tag.BRUSHED
const BRONZE:="995a3e"+Tag.BRUSHED
const TONES:={
	"jp-kanto":["c9c6b9","81929d","a2a4a2","dbcbb9","988d87","567385"],
	"jp-kansai":["a17d6b","dfcdb6","abac9a","768183","af9585"],
	"gb-london":["996054","ccad84","b76f55","b9b0a0"],
	"gb-northwest":["944f45","af6748","b58763","80594e"],
	"fr-idf":["d5c6a3","e6d8c6","bfb5a9","ceb998"],
	"fr-provence":["e3c99d","d9956f","e5cfb3","cf9468"],
	"mx-central":["b7735a","cfa080","b7cdc2","d8c69d"],
	"mx-yucatan":["edbc82","94b1a1","d38466","ddd2ac"]}
const DEFAULTS:=["809196","c4b99e","b28061","c6c5bb","967269"]
const RANGE:=305.
var live:={}
var guards:={}
var focus:=Vector2.INF
var pending:Array[Vector2i]=[]
var stage:={}
var roofs:=0

func distance_to_page(k:Vector2i) -> float:
	var base:Vector2=Vector2(k)*Lots.SPAN
	return focus.distance_to(focus.clamp(base,base+Vector2.ONE*Lots.SPAN))

func release_guard(city,key:Vector2i) -> void:
	if not guards.has(key):return
	var guard=guards[key].block
	city.buildings.erase(guard)
	guard.queue_free()
	guards.erase(key)

# Publish the same bases in the immediate collision guard and the finished
# page. Wire spans and mast extensions reuse the lamp's original footprint.
static func fixtures(city,bounds:Rect2) -> Dictionary:
	var trees:Array[Vector4]=[]
	var services:=[]
	var survey=city.ground.survey
	var japan:bool=city.region.begins_with("jp-")
	var side:=-1 if japan or city.region.begins_with("gb-") else 1
	var posts:=Lanterns.layout(survey,bounds,trees,japan,services)
	if survey:
		for edge in survey.edges_near(bounds.get_center(),bounds.size.length()*.5+20.):
			for end in 2:
				if not bounds.grow(19.).has_point(survey.nodes[survey.edges[edge][end]]):continue
				var item:=Junction.approach(survey,edge,end,side)
				if item and bounds.has_point(item.p):
					item.side=side
					services.append(item)
	var solids:Array[Rect2]=[]
	for item:Dictionary in services:
		if item.has("group") or item.has("hydrant"):
			solids.append(Rect2(item.p-Vector2.ONE*.16,Vector2.ONE*.32))
	return {"trees":trees,"posts":posts,"services":services,"solids":solids}

func reserve(city,key:Vector2i) -> void:
	# Cars and walking use the same rectangles. On a tow, publish only
	# those rectangles up front. No roofs, materials or GPU upload here.
	if guards.has(key):return
	var bounds:=Rect2(Vector2(key)*Lots.SPAN,Vector2.ONE*Lots.SPAN)
	var plots:=Lots.footprints(city,key)
	var props:=fixtures(city,bounds)
	if not plots and not props.posts and not props.trees and not props.services:
		live[key]=null
		return
	var guard=city.make_block(0.,"service-guard/"+str(key))
	guard.city_bounds=bounds.grow(Lanterns.FOOT*.5)
	guard.solids.append_array(plots)
	guard.solids.append_array(props.solids)
	for post:Vector4 in props.posts+props.trees:
		var foot:Vector2=Vector2.ONE*Lanterns.FOOT
		guard.solids.append(Rect2(Vector2(post.x,post.y)-foot*.5,foot))
	guards[key]={"block":guard,"props":props}

func stream(city,at:Vector2,sliced:bool) -> void:
	var moved:=at.distance_to(focus)
	if moved>36.:
		focus=at
		pending.clear()
		for key:Vector2i in guards.keys():
			if distance_to_page(key)>=RANGE:release_guard(city,key)
		for key:Vector2i in live.keys():
			if distance_to_page(key)<RANGE+54.:continue
			if live[key]:
				var block=live[key]
				roofs-=int(block.get_meta("infill_count",0))
				city.buildings.erase(block)
				city.retire_visual(block)
			live.erase(key)
		# A large relocation must build the new collision neighbourhood
		# first, even if a previous page is still inside the distant ring.
		if stage and (distance_to_page(stage.key)>RANGE or moved>=100.):
			stage.block.cancel_upload()
			stage.block.queue_free()
			stage.clear()
		var center:=Vector2i((at/Lots.SPAN).floor())
		for z in range(center.y-2,center.y+3):
			for x in range(center.x-2,center.x+3):
				var key:=Vector2i(x,z)
				if live.has(key) or distance_to_page(key)>=RANGE:continue
				if sliced and distance_to_page(key)<73.:reserve(city,key)
				if not live.has(key) and key!=stage.get("key"):pending.append(key)
		pending.sort_custom(func(a,b):return distance_to_page(a)>distance_to_page(b))
	var budget:=Time.get_ticks_usec()+720 if sliced else 0
	while pending or stage:
		if not stage:
			var key:Vector2i=pending.pop_back()
			var plots:=Lots.footprints(city,key)
			var bounds:=Rect2(Vector2(key)*Lots.SPAN,Vector2.ONE*Lots.SPAN)
			var props:Dictionary=guards[key].props if guards.has(key) else fixtures(city,bounds)
			if plots or props.posts or props.trees or props.services:
				var block=city.make_block(0.,"service/"+str(key))
				block.city_bounds=bounds.grow(Lanterns.FOOT*.5)
				city.buildings.erase(block)
				block.set_meta("infill_count",plots.size())
				block.solids.append_array(props.solids)
				stage={"key":key,"block":block,"plots":plots,"i":0,"posts":props.posts.duplicate(),
					"trees":props.trees.duplicate(),"services":props.services.duplicate()}
			else:live[key]=null
		elif stage.i<stage.plots.size():
			build(city,stage.block,stage.plots[stage.i])
			stage.i+=1
		elif stage.posts:
			var post:Vector4=stage.posts.pop_back()
			var y:float=city.ground.height_at(Vector2(post.x,post.y))
			Lanterns.build(stage.block,post,y,city.region.begins_with("jp-"))
		elif stage.services:
			var item:Dictionary=stage.services.pop_back()
			if item.has("group"):
				Junction.build(stage.block,item,city.ground.height_at(item.p),city.region.begins_with("jp-"))
			else:Lanterns.utility(stage.block,city.ground,item)
		elif stage.trees:
			var tree:Vector4=stage.trees.pop_back()
			Lanterns.ginkgo(stage.block,tree,city.ground.height_at(Vector2(tree.x,tree.y)))
		else:
			var block=stage.block
			# The entire page shares one buffer. Hand it off only after
			# the last plot, then publish the draw, shadows and solids together.
			if stage.has("packing"):
				if not block.upload_ready(not sliced):return
			elif sliced and block.prepare_upload():
				stage.packing=true
				return
			block._bake(block)
			city.ground.register_block(block)
			release_guard(city,stage.key)
			city.buildings.append(block)
			roofs+=stage.plots.size()
			live[stage.key]=block
			stage.clear()
		if budget and Time.get_ticks_usec()>=budget:return

static func build(city,block,rect:Rect2) -> void:
	var rng:RandomNumberGenerator=block._rng
	var palette:Array=TONES.get(city.region,DEFAULTS)
	var japan:bool=city.region.begins_with("jp-")
	var modern:bool=japan or city.region.begins_with("ca-")
	var w:=rect.size.x
	var d:=rect.size.y
	var center:=rect.get_center()
	var x:=center.x
	var z:=center.y
	var ground:float=city.ground.height_at(center)
	var edge:=ground
	for p:Vector2 in [rect.position,rect.end,Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)]:
		var y:float=city.ground.height_at(p)
		edge=minf(edge,y)
		ground=maxf(ground,y)
	block.solids.append(rect)
	var low:=minf(w,d)<10.
	var levels:=rng.randi_range(2,4) if low else rng.randi_range(4,11 if modern else 6)
	var kind:=rng.randi_range(0,2) if modern else rng.randi_range(0,1)
	var paint:String=palette[rng.randi_range(0,palette.size()-1)]
	var facade:String=paint+["da","db","dc"][kind]
	var trim:=BRONZE if not modern and rng.randf()<.5 else ZINC
	var podium:=ground+3.45
	var height:=(levels-1)*3.05
	var top:=podium+height
	block._box(x,(edge+podium)*.5-.18,z,w-.18,podium-edge+.36,d-.18,INK)
	block._box(x,ground+1.69,z,w-.12,3.3,d-.12,"819294db")
	block._box(x,podium-.15,z,w,.3,d,trim)
	block._box(x,podium+height*.5,z,w-.24,height,d-.24,facade)
	# Deep corner piers, a sheltered lower gallery and a recessed roof.
	for s:float in [-1.,1.]:
		for r:float in [-1.,1.]:
			block._box(x+s*(w*.5-.26),(edge+top)*.5-.14,z+r*(d*.5-.26),.49,top-edge+.3,.49,paint+Tag.TILE)
		block._box(x,top+.22,z+s*(d*.5-.12),w,.51,.21,trim)
		block._box(x+s*(w*.5-.12),top+.22,z,.21,.51,d,trim)
		if kind!=2:
			block._box(x+s*w*.25,podium+height*.5,z,.28,height,d,paint+Tag.PAVING)
			block._box(x,podium+height*.5,z+s*d*.25,w,height,.28,paint+Tag.PAVING)
	block._box(x,top,z,w-.14,.17,d-.14,palette[rng.randi_range(0,palette.size()-1)]+Tag.GRAVEL)
	var plant_x:=x+w*rng.randf_range(-.19,.19)
	if japan:
		# Use a separate address seed. Moving a roof vent must never
		# change height or colour on the following building in this batch.
		roof_plant(block,rect,top,paint,posmod(hash(rect.position),65521))
		return
	var plant_z:=z-d*.2
	block._box(plant_x,top+1.22,plant_z,w*.43,2.41,d*.31,paint+Tag.TILE)
	block._box(plant_x,top+2.47,plant_z,w*.43+.21,.19,d*.31+.21,ALUMINIUM)
	for i in mini(5,int(w*.28)):
		var cx:=rect.position.x+1.7+i*2.23
		var cz:=z+d*.27
		block._box(cx,top+.56,cz,1.78,1.,2.25,ALUMINIUM)
		block._box(cx,top+1.09,cz,1.42,.08,1.84,INK)
		block._box(cx,top+1.15,cz,.12,.06,1.92,ZINC)

static func roof_plant(block,rect:Rect2,top:float,paint:String,key:int) -> void:
	var w:=rect.size.x
	var d:=rect.size.y
	var x:=rect.get_center().x
	var z:=rect.get_center().y
	var side:=1. if key&4 else -1.
	var end:=1. if key&8 else -1.
	var az:=z+end*d*.225
	var deck:=top+.085
	var tone:=paint+Tag.TILE
	match key%4:
		0:
			# Two connected sheet-metal access sheds with a screened intake.
			var cx:=x+side*w*.18
			var span:=w*.35
			block._box(cx,deck+1.42,az,span,2.84,d*.31,tone)
			block._box(cx,deck+2.91,az,span+.24,.15,d*.31+.25,ZINC)
			block._box(x-side*w*.18,deck+.84,az,w*.37,1.68,d*.23,ALUMINIUM)
			block._box(x-side*w*.18,deck+1.71,az,w*.32,.07,d*.19,INK)
			for i in 3:
				block._box(x-side*w*.18,deck+1.79,az+(i-1)*d*.053,w*.335,.11,.16,ZINC)
		1:
			# A long raised clerestory on a dark curb, split into panes.
			var span:=w*.72
			block._box(x,deck+.64,az,span,1.28,d*.275,INK)
			block._box(x,deck+1.33,az,span+.1,.12,d*.275+.12,ALUMINIUM)
			block._box(x,deck+1.43,az,span-.24,.12,d*.275-.27,"46647f"+Tag.CLEAR)
			for i in 4:
				block._box(x+(i-1.5)*span*.23,deck+1.52,az,.105,.082,d*.275,ALUMINIUM)
		2:
			# A stair head to one side, conduits to the outside intake.
			var cx:=x+side*w*.23
			block._box(cx,deck+1.62,az,w*.28,3.24,d*.31,tone)
			block._box(cx,deck+3.32,az,w*.28+.21,.17,d*.31+.22,BRONZE)
			block._box(x-side*w*.27,deck+.75,az,w*.22,1.5,d*.29,ZINC)
			block._box(x-side*w*.27,deck+1.53,az,w*.18,.07,d*.23,INK)
			for i in [-1,1]:
				block._box(x-side*w*.03,deck+.42,az+i*.28,w*.27,.25,.24,ALUMINIUM)
		3:
			# A pair of louvred cooling towers on a shared steel bed.
			block._box(x,deck+.24,az,w*.72,.48,d*.34,ZINC)
			for i in [-1,1]:
				var cx:float=x+i*w*.18
				block._box(cx,deck+1.13,az,w*.295,1.32,d*.28,ALUMINIUM)
				block._box(cx,deck+1.83,az,w*.26,.13,d*.235,INK)
				block._box(cx,deck+1.93,az,w*.28,.09,.15,ZINC)
	# Banks leave a maintenance aisle and never overhang the parapet.
	var count:=mini(4,1+int(w*.19))
	var cz:=z-end*d*.244
	var start:=x+side*(w*.5-1.64)
	for i in count:
		var cx:=start-side*i*2.12
		block._box(cx,deck+.48,cz,1.69,.94,1.91,ZINC)
		block._box(cx,deck+.98,cz,1.42,.12,1.59,INK)
		block._box(cx,deck+1.06,cz,.144,.066,1.64,ALUMINIUM)
