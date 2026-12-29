extends RefCounted
## Secondary buildings in the middle of a block. Each has a survey-safe
## footprint, a solid perimeter, a masonry base, shaded windows, roof
## access, parapets and plant. No fabricated listings or private rooms.
const Lots=preload("res://scripts/city_infill.gd")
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
var focus:=Vector2.INF
var pending:Array[Vector2i]=[]
var stage:={}
var roofs:=0

func distance_to_page(k:Vector2i) -> float:
	var base:Vector2=Vector2(k)*Lots.SPAN
	return focus.distance_to(focus.clamp(base,base+Vector2.ONE*Lots.SPAN))

func stream(city,at:Vector2,sliced:bool) -> void:
	var moved:=at.distance_to(focus)
	if moved>36.:
		focus=at
		pending.clear()
		for key:Vector2i in live.keys():
			if distance_to_page(key)<RANGE+54.:continue
			if live[key]:
				var block=live[key]
				roofs-=block.solids.size()
				city.buildings.erase(block)
				block.queue_free()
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
				if not live.has(key) and key!=stage.get("key") and distance_to_page(key)<RANGE:pending.append(key)
		pending.sort_custom(func(a,b):return distance_to_page(a)>distance_to_page(b))
	var budget:=Time.get_ticks_usec()+720 if sliced else 0
	# On a tow the sorted queue starts with the pages close enough to
	# affect the player. Leave the remaining blocks for the normal budget.
	var immediate:=sliced and moved>=100.
	while pending or stage:
		if not stage:
			if immediate and distance_to_page(pending.back())>36.:
				immediate=false
				if Time.get_ticks_usec()>=budget:return
			var key:Vector2i=pending.pop_back()
			var plots:=Lots.footprints(city,key)
			if plots:
				var block=city.make_block(0.,"service/"+str(key))
				block.city_bounds=Rect2(Vector2(key)*Lots.SPAN,Vector2.ONE*Lots.SPAN)
				city.buildings.erase(block)
				stage={"key":key,"block":block,"plots":plots,"i":0}
			else:live[key]=null
		elif stage.i<stage.plots.size():
			build(city,stage.block,stage.plots[stage.i])
			stage.i+=1
		else:
			var block=stage.block
			# The entire page shares one buffer. Hand it off only after
			# the last plot, then publish the draw, shadows and solids together.
			if stage.has("packing"):
				if not block.upload_ready(not sliced):return
			elif sliced and not immediate and block.prepare_upload():
				stage.packing=true
				return
			block._bake(block)
			city.ground.register_block(block)
			city.buildings.append(block)
			roofs+=block.solids.size()
			live[stage.key]=block
			stage.clear()
		if budget and not immediate and Time.get_ticks_usec()>=budget:return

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
	var plant_z:=z-d*.2
	block._box(plant_x,top+1.22,plant_z,w*.43,2.41,d*.31,paint+Tag.TILE)
	block._box(plant_x,top+2.47,plant_z,w*.43+.21,.19,d*.31+.21,ALUMINIUM)
	for i in mini(5,int(w*.28)):
		var cx:=rect.position.x+1.7+i*2.23
		var cz:=z+d*.27
		block._box(cx,top+.56,cz,1.78,1.,2.25,ALUMINIUM)
		block._box(cx,top+1.09,cz,1.42,.08,1.84,INK)
		block._box(cx,top+1.15,cz,.12,.06,1.92,ZINC)
	if japan and w>10.:
		for s:float in [-1.,1.]:
			block._box(x+s*(w*.5-.58),top+.79,z,.135,1.49,d*.76,ALUMINIUM)
			block._box(x+s*(w*.5-.59),top+1.45,z,.18,.15,d*.82,INK)
