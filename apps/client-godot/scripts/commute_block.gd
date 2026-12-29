extends "res://scripts/scenery.gd"
## A streamed block owns its parcels, doors and the distance representations
## of each home. The nearest permitted parcel can show its full room in place.
const UI=preload("res://scripts/atlas_ui.gd")
const Windows=preload("res://scripts/street_windows.gd")
const Grove=preload("res://scripts/street_grove.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Architecture=preload("res://scripts/district_architecture.gd")
const Lot=preload("res://scripts/dealer_lot.gd")
const Waterfront=preload("res://scripts/waterfront_art.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Relay=preload("res://scripts/relay_station.gd")
const Clinic=preload("res://scripts/clinic.gd")
var station
var dealer_lot:Lot
const PAINT=["ad5c49","e7a158","809eb4","d6af89","f4d4a1","b56c50","d5a585","968a8e","ccc4a1","94aa9e"]
const SIGN=["134e52","ab3b3a","224b63","825047","346759","953f36","315371","743e57","4d503f","1c5369"]
const TILES=["823f38","4f6170","654942","314861","486577"]
const LIGHT="ffda81"+Tag.LAMP
const DARK="243b45"+Tag.METAL
const WHITE="fff2d7"
const GLASS="40606c"+Tag.CLEAR

# The two masonry styles keep their courses when recolored. Regional
# stucco and limewash use the plain fine plaster page.
static func wall_coat(style:int,pigment:String,region:String="") -> String:
	if region.begins_with("mx-") or region=="fr-provence" or region.begins_with("jp-"):return pigment
	return pigment+Tag.BRICK if style in [0,5] else pigment

var solids:Array[Rect2]=[]
# Ordinary parcels and groves are static until replaced. They supply
# world bounds to reject distant collision checks before rotating the body.
var city_bounds:=Rect2()
var lamp_points:Array[Vector2]=[]
var seats:Array[Vector3]=[] # x, z and outward direction on the x axis
var house_doors:Dictionary={}
const Apartment=preload("res://scripts/apartment_stairs.gd")
var apartments_by_id:Dictionary={}
var properties:Dictionary={}
var cores:Array[AABB]=[]
const Shop=preload("res://scripts/restaurant_front.gd")
var shops:Dictionary={}

func reveal(id:String,live:bool,indoors:=false) -> void:
	var art:=properties.get(id) as Node3D
	if not art:return
	for layer in ["Shell","Glazing","GroundProxy","GroundGlass","GarageDoor","WindowInterior"]:
		var piece:=art.get_node_or_null(layer) as Node3D
		if piece:piece.visible=not indoors and (layer not in ["GroundProxy","GroundGlass","GarageDoor"] or not live)
	var door:=art.get_node_or_null("FrontDoor") as Node3D
	if door:door.visible=not live and not indoors
	var contents:=art.get_node_or_null("WindowInterior") as Facade.Contents
	if contents:contents.show_ground(live)

var windows:Windows
var interiors:Array[Facade.Contents]=[]
var residences:=Architecture.Residences.new()

func window_detail(nearby:bool) -> void:
	for interior in interiors:interior.set_near(nearby)
	if nearby:
		for id in apartments_by_id:apartments_by_id[id].plaques(self)

const Exterior=preload("res://scripts/exterior_art.gd")

func glimpse(place:Dictionary,center:Vector3,normal:Vector3,w:float,h:float,slot:int) -> void:
	if place.kind!="home" and place.kind!="restaurant":return
	if not windows:windows=Windows.new()
	windows.pane(place,center,normal,w,h,slot)

func _foliage_mesh() -> Mesh:
	return Grove.canopy()

func _bake(root:Node3D) -> void:
	super._bake(root)
	residences.bake(root,_paint)
	if cores:mount_occluder(root)
	if windows:
		windows.bake(root,_paint)
		windows=null

# One static occluder per occupied block. The eight corners of each core
# lie safely INSIDE its solid mesh. Keep glass, enterable buildings, props,
# awnings, garage openings and user-built walls entirely out of this list.
func mount_occluder(root:Node3D) -> void:
	const FACES:=[0,1,3,0,3,2,4,6,7,4,7,5,0,4,5,0,5,1,2,3,7,2,7,6,0,2,6,0,6,4,1,5,7,1,7,3]
	var vertices:=PackedVector3Array()
	var indices:=PackedInt32Array()
	for core in cores:
		var offset:=vertices.size()
		for i in 8:vertices.append(core.get_endpoint(i))
		for i in FACES:indices.append(offset+i)
	var data:=ArrayOccluder3D.new()
	data.set_arrays(vertices,indices)
	var instance:=OccluderInstance3D.new()
	instance.occluder=data
	root.add_child(instance)

# Each entry builds one parcel, frontage or final batch. The street can
# spend a bounded slice on distant lots without changing the draw order,
# collision surfaces or random choices made for a synchronous build.
var parts:Array[Callable]=[]

func assemble() -> void:
	var part:Callable=parts.pop_front()
	part.call()

func build(origin:Vector2,places:Array,surface:ShaderMaterial,district:String,inside_id:="",zoning:=".",roads=null,sliced:=false) -> void:
	set_process(false)
	_paint=surface
	_rng.seed=hash([origin,district])
	var pier:=-1
	for place in places:
		if place.kind in ["fuel","clinic"]:
			_paint=surface.duplicate() as ShaderMaterial
			Surfaces.bind(_paint)
			var location:=Vector3(place.x,place.z,1.)
			_paint.set_shader_parameter("clinic" if place.kind=="clinic" else "relay",location)
			facade(place,district)
			_bake(self)
			return
		if place.kind=="fishing":
			pier=int(place.pier)
			Parking.build(self,place)
			break
		if place.kind=="dealer":
			_paint=surface.duplicate() as ShaderMaterial
			Surfaces.bind(_paint)
			_paint.set_shader_parameter("showroom",Vector3(origin.x+20.,origin.y,1.))
			dealer_lot=Lot.new()
			add_child(dealer_lot)
			dealer_lot.build(self,origin+Vector2(20.,0.),place.get("branchName","Motor Row"))
			# Anchor the showroom to the avenue with the same local species
			# in the existing planter beds. Keep the central sight line clear.
			for s in [-1.,1.]:
				for n in [0,2]:
					Grove.tree(self,origin.x+20.+12.43*s,origin.y+8.95+n*6.97,1.14,district,.604)
			_bake(self)
			return
	var sides:int=roads.sides_at(Vector2i(origin/40.)) if roads else 15
	# Only the three named piers have a walled-in marina. Open water uses
	# the surveyed coastline. Keep its bridges open at either end.
	if roads and zoning=="W" and pier<0:
		riverbank(origin,district,sides,roads)
		_bake(self)
		return
	var special:=pier>=0 or (zoning in ["W","P","X","Y"] and places.all(func(place):return place.kind=="scenery"))
	if special:
		if roads and zoning=="P" and _rng.randi_range(0,5)>0:
			# Leave room between natural groves for a continuous walking trail.
			for direction in [Vector2(1,1),Vector2(1,-1),Vector2(-1,1),Vector2(-1,-1)]:
				green_space(origin+Vector2.ONE*20.+direction*_rng.randf_range(6.1,9.1),district)
		else:
			open_space(origin,district,"W" if pier>=0 else zoning,pier)
	else:
		var occupied:={}
		# One core, roof and yard per address. Each tenant still gets a
		# separate shell, lock, visibility layer and saved furnishings.
		var units:={}
		for lot in places:
			if not lot.has("apartmentStories") or not lot.has("snapshot"):continue
			var site:=Vector2(lot.x,lot.z)
			if not units.has(site):units[site]=[]
			units[site].append(int(lot.apartmentFloor))
		for place in places:
			# Retain the persisted shell selection but only put a shopfront
			# on an actual street. No building may obstruct a bend or river.
			if place.kind=="scenery":
				if not (sides&(1 if place.facing<0 else 4)):continue
				if roads and roads.water(Vector2(place.x,place.z)):continue
			var address:=Vector2(place.x,place.z)
			parts.append(parcel.bind(place,district,inside_id,occupied,units.get(address,[]),sliced))
		parts.append(landscape.bind(origin,occupied,district,roads))
	parts.append(avenue.bind(origin,places,district,sides,special,roads))
	parts.append(_bake.bind(self))
	if not sliced:
		while parts:assemble()

func parcel(place:Dictionary,district:String,inside_id:String,occupied:Dictionary,units:Array,sliced:bool) -> void:
	var address:=Vector2(place.x,place.z)
	if place.has("apartmentStories") and units.size()>1:
		place=place.merged({"sharedFloors":units,"flatOnly":occupied.has(address)})
	if sliced and place.kind=="home" and place.has("snapshot"):
		var steps:Array[Callable]=[]
		custom_property(place,steps)
		steps.append(finish_parcel.bind(place,inside_id,occupied))
		parts=steps+parts
		return
	if place.has("snapshot") or not inside_id or place.get("id","")!=inside_id:facade(place,district)
	finish_parcel(place,inside_id,occupied)

func finish_parcel(place:Dictionary,inside_id:String,occupied:Dictionary) -> void:
	if inside_id and place.get("id","")==inside_id:reveal(inside_id,true,true)
	occupied[Vector2(place.x,place.z)]=true
	if place.kind=="restaurant":
		for cell in Parking.lots(place):occupied[cell]=true
	if place.has("parcelShape"):extra_grounds(place,occupied)

func landscape(origin:Vector2,occupied:Dictionary,district:String,roads) -> void:
	for x in [10.,30.]:
		for z in [10.,30.]:
			var plot:=origin+Vector2(x,z)
			if not occupied.has(plot) and (not roads or not roads.water(plot)):
				green_space(plot+Vector2(3. if x==10. else -3.,2. if z==10. else -2.),district)

func avenue(origin:Vector2,places:Array,district:String,sides:int,special:bool,roads) -> void:
	var widened:bool=roads!=null and roads.widened(Vector2i((origin/40.).floor()))
	for side:int in [-1,1]:
		var p:=origin+Vector2(20.,20.)
		if not (sides&(1 if side<0 else 4)):continue
		var z:=p.y+(14.55 if widened else 15.45)*side
		# A double frontage can put the opening directly behind the
		# mid-block lamp. Move the post and its light to the clear side.
		for lot in places:
			if lot.kind!="home" or lot.facing!=side or not Facade.custom(lot):continue
			var bay:=custom_bay(lot)
			if absf(bay.x-p.x)<2.5:
				p.x+=4. if bay.x<=p.x else -4.
				break
		_box(p.x,1.98,z,.12,3.96,.12,INK)
		_box(p.x,.36,z,.27,.72,.27,DARK)
		_box(p.x,3.99,z+side*.49,.12,.16,1.14,DARK)
		_box(p.x,3.94,z+side*1.15,.59,.15,.66,INK)
		_box(p.x,3.84,z+side*1.15,.51,.08,.61,LIGHT)
		lamp_points.append(Vector2(p.x,z+side*1.15))
		solids.append(Rect2(p.x-.14,z-.14,.28,.28))
	if not special:Grove.avenues(self,origin,places,district,sides,widened,roads)

func riverbank(origin:Vector2,region:String,sides:int,roads) -> void:
	var center:=origin+Vector2.ONE*20.
	for i in 4:
		var out:Vector2=[Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT][i]
		var tangent:=out.orthogonal()
		var edge:=center+out*13.84
		if sides&(1<<i) and roads.water(edge-out*1.9):
			# Stone coping and two brass rails on the water side of a bridge.
			var low:=20. if roads.through(edge-tangent*20.) else 13.
			var high:=20. if roads.through(edge+tangent*20.) else 13.
			var length:=tangent.abs()*(low+high)
			edge+=tangent*(high-low)*.5
			solids.append(Rect2(edge-length*.5-Vector2.ONE*.11,length+Vector2.ONE*.22))
			_box(edge.x,.104,edge.y,length.x+.22,.21,length.y+.22,STONE)
			for h in [.58,1.02]:_box(edge.x,h,edge.y,length.x+.08,.07,length.y+.08,"c49550"+Tag.METAL)
			_box(edge.x,.977,edge.y,length.x+.092,.034,length.y+.092,INK)
			_box(edge.x,.218,edge.y,length.x+.233,.042,length.y+.233,"b8bda7"+Tag.PAVING)
			var count:=ceili((low+high)/2.)
			for j in count:
				var post:=edge+tangent*((j+.5)/count-.5)*(low+high)
				_box(post.x,.59,post.y,.114,.98,.114,INK)
				_box(post.x,1.11,post.y,.175,.097,.175,"d7b87b"+Tag.METAL)
				_box(post.x,.28,post.y,.182,.129,.182,DARK)
				_box(post.x,.364,post.y,.146,.039,.146,"c49550"+Tag.METAL)
				if j==(count>>1):
					# Fluted lantern piers repeat at span seams. The warm
					# insert reuses the existing emissive street-light batch.
					_box(post.x,.72,post.y,.38,1.12,.38,STONE)
					_box(post.x,1.31,post.y,.44,.105,.44,"b8bda7"+Tag.PAVING)
					_box(post.x,1.45,post.y,.29,.17,.29,DARK)
					_box(post.x,1.77,post.y,.222,.49,.222,LIGHT)
					_box(post.x,2.04,post.y,.36,.085,.36,INK)
					_box(post.x,2.113,post.y,.26,.069,.26,"c49550"+Tag.METAL)
					for sx in [-1.,1.]:
						for sy in [-1.,1.]:_box(post.x+.113*sx,1.77,post.y+.113*sy,.036,.49,.036,DARK)
		var tree:Vector2=center+out*9.+tangent*_rng.randf_range(-6.,6.)
		if not roads.water(tree) and not roads.contains(tree,8.):
			Grove.tree(self,tree.x,tree.y,_rng.randf_range(.88,1.3),region)
			solids.append(Rect2(tree-Vector2.ONE*.2,Vector2.ONE*.4))

# Town squares, surveyed bends and the three named marinas share batched art.
func open_space(origin:Vector2,region:String,zone:String,pier:=-1) -> void:
	var p:=origin+Vector2(20,20)
	if zone=="W":
		quays(p)
		if pier>=0:Waterfront.build(self,origin,pier)
		for side in [-1.,1.]:
			for end in [-1.,1.]:
				if pier>=0 and side>0. or pier==0 and side<0. and end<0.:continue
				var tree:=p+Vector2(side*11.5,end*8.)
				Grove.tree(self,tree.x,tree.y,1.16,region)
				solids.append(Rect2(tree-Vector2(.21,.21),Vector2(.42,.42)))
			bench(p+Vector2(side*10.7,0.),side)
	elif zone=="P":
		# Walkable central promenade. Hills stay inside the walled beds,
		# leaving flat approaches to the seats and crossings on four sides.
		_box(p.x,.007,p.y,26.8,.022,26.8,"a8a38c"+Tag.PAVING)
		for i in range(-6,7):
			_box(p.x+i*2.,.019,p.y,1.961,.017,5.82,STONE)
			if absi(i)>1:_box(p.x,.019,p.y+i*2.,5.82,.017,1.961,STONE)
		for s in [-1.,1.]:
			for t in [-1.,1.]:
				var bed:=p+Vector2(s*8.22,t*8.22)
				var h:float=_rng.randf_range(.86,1.98)
				_box(bed.x,.147,bed.y,10.03,.3,10.03,STONE)
				_box(bed.x,.309,bed.y,10.16,.097,10.16,CREAM)
				_box(bed.x,.365,bed.y,9.86,.08,9.86,"71894b"+Tag.LAWN)
				solids.append(Rect2(bed-Vector2.ONE*5.08,Vector2.ONE*10.16))
				_crown(bed.x,.31,bed.y,9.18,h*2.,8.84,"85a856")
				_crown(bed.x+s*2.14,.29,bed.y-t*1.52,4.81,1.16*h,5.07,"96ae5c")
				Grove.tree(self,bed.x,bed.y,_rng.randf_range(1.18,1.58),region,.42)
				Grove.tree(self,bed.x+2.71*s,bed.y+t*2.94,.91,region,.41)
				flowers(bed-Vector2(s*3.71,t*2.),.47,_pick(["ec8963","ffd463","ec97b8","faebd2"]))
			bench(p+Vector2(s*2.74,s*8.),s)
	else:
		for s in [-1.,1.]:
			var bed:=p+Vector2(9.*s,(-9. if zone=="X" else 9.)*s)
			_box(bed.x,.132,bed.y,6.14,.28,6.14,STONE)
			_box(bed.x,.285,bed.y,6.22,.091,6.22,CREAM)
			_box(bed.x,.343,bed.y,5.95,.069,5.95,"658349"+Tag.LAWN)
			solids.append(Rect2(bed-Vector2.ONE*3.11,Vector2.ONE*6.22))
			Grove.tree(self,bed.x,bed.y,1.42,region,.36)
			_crown(bed.x,.376,bed.y,5.54,.43,4.87,"90aa4e")
			flowers(bed+Vector2(s*1.88,0.),.414,_pick(["eb9a7b","ffc659","ef8cba"]))
			bench(bed+Vector2(s*3.58,0.),s)

func flowers(p:Vector2,y:float,accent:String) -> void:
	for i in 6:
		var x:float=p.x+_rng.randf_range(-.35,.35)
		var z:=p.y+(i-2.5)*.58
		_crown(x,y+.31,z,1.26,.93,1.13,_pick(LEAVES))
		for j in 3:_crown(x+(j-1)*.27,y+.64,z+_rng.randf_range(-.3,.3),.336,.314,.337,accent)

func bench(p:Vector2,side:float) -> void:
	solids.append(Rect2(p-Vector2(.29,1.12),Vector2(.58,2.24)))
	for j in [-1.,1.]:
		seats.append(Vector3(p.x,p.y+.53*j,-side))
		_box(p.x,.213,p.y+.81*j,.39,.426,.1,DARK)
		_box(p.x+.231*side,.54,p.y+.81*j,.066,.82,.1,DARK)
	for i in 4:
		_box(p.x+(i-1.5)*.127,.448,p.y,.114,.074,2.28,WOOD)
		_box(p.x+.197*side,.56+i*.119,p.y,.058,.097,2.26,WOOD)

func quays(p:Vector2) -> void:
	# A protected basin beneath the two road bridges. The rails and
	# parapets match the edges of the single swept collision rectangle.
	solids.append(Rect2(p-Vector2(7.17,13.29),Vector2(14.34,26.58)))
	# The fourth color component selects local ripples in the block shader.
	_box(p.x,.009,p.y,14.2,.024,26.5,"28767de0")
	for s in [-1.,1.]:
		var x:float=p.x+s*7.03
		var end:float=p.y+s*13.12
		_box(p.x,.22,end,14.4,.46,.31,"918a78"+Tag.PAVING)
		_box(x,.161,p.y,.29,.33,26.2,"918a78"+Tag.PAVING)
		_box(x,.346,p.y,.38,.079,26.1,STONE)
		_box(x+s*1.53,.005,p.y,2.89,.029,26.32,"938b7c"+Tag.PAVING)
		for slab in 13:_box(x+s*1.53,.019,p.y+(slab-6)*2.02,2.8,.021,1.982,STONE)
		for i in 3:
			_box(x,.47+i*.287,p.y,.062,.055,26.25,DARK)
			_box(p.x,.58+i*.238,end,14.12,.058,.069,DARK)
		for n in 13:
			var z:=p.y+(n-6)*2.18
			_box(x,.692,z,.112,.89,.112,DARK)
			_box(x,1.153,z,.131,.063,.131,"cf9462"+Tag.METAL)
			if n%4==0:
				_box(x,.97,z,.18,1.89,.18,INK)
				_box(x,1.89,z,.329,.491,.329,LIGHT)
				_box(x,2.17,z,.421,.11,.421,DARK)
		for n in 7:_box(p.x+(n-3)*1.76,.789,end,.111,.64,.111,DARK)
		# Moored dinghy with a tapered bow, seats, rub rails and fenders.
		var berth:=p+Vector2(s*5.87,s*3.53)
		var paint:String=("29506e" if s>0 else "93463b")+Tag.ENAMEL
		var stern:float=berth.y+s*1.66
		_box(berth.x,.123,berth.y+s*.326,1.38,.211,2.64,paint)
		_box(berth.x,.227,berth.y+s*.326,1.25,.045,2.62,WOOD)
		_box(berth.x,.272,stern,1.37,.424,.119,paint)
		_box(berth.x,.485,stern,1.43,.075,.148,WHITE)
		for k in 5:_box(berth.x,.209,berth.y-s*(1.07+.17*k),1.17-k*.22,.087,.169,WOOD)
		for d in [-1.,1.]:
			_box(berth.x+d*.672,.272,berth.y+s*.33,.11,.422,2.68,paint)
			_box(berth.x+d*.672,.489,berth.y+s*.33,.16,.069,2.71,WHITE)
			var axis:=Basis(Vector3.UP,.621*s*d)
			var at:=Vector3(berth.x+d*.357,.3,berth.y-s*1.426)
			_boxes.append([Transform3D(axis*Basis.from_scale(Vector3(.114,.492,1.068)),at),paint])
			_boxes.append([Transform3D(axis*Basis.from_scale(Vector3(.153,.075,1.09)),at+Vector3.UP*.224),WHITE])
			_box(berth.x,.381,berth.y+.69*d,1.31,.082,.3,WOOD)
			_box(berth.x+s*.87,.282,berth.y+1.13*d,.19,.51,.185,INK)

# A garden replaces the ordinary vacant-lot trees on each attached square.
# Keep the six-metre public strip free, even after a garage swap. The studio
# and streamed block use the same deterministic geometry and collision data.
func extra_grounds(place:Dictionary,occupied:Dictionary) -> void:
	var start:=Vector2(place.x,place.z)
	var inward:=Vector2(1. if fposmod(start.x,40.)<20. else -1.,-float(place.facing))
	var home:=start+inward*3.
	var original_seed:int=_rng.seed
	var old:int=_rng.state
	var design:String="lawn" if Facade.custom(place) else place.exterior.get("grounds","lawn")
	for offset:Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
		if (place.parcelShape=="wide" and offset.y) or (place.parcelShape=="deep" and offset.x):continue
		if place.parcelShape=="corner" and offset==Vector2.ONE:continue
		occupied[start+inward*offset*20.]=true
		if design=="lawn" and place.has("snapshot"):continue
		var center:=home+inward*offset*14.
		_rng.seed=hash([place.id,center])
		_box(center.x,.002,center.y,14.,.02,14.,"6d9c56"+Tag.LAWN)
		for n in 6:
			_box(center.x-5.5+n*2.2,.014,center.y,1.1,.008,13.36,"72a45b"+Tag.LAWN)
		if design=="lawn":continue
		for s in [-1.,1.]:
			var side:=center+Vector2(3.8*s,0.)
			if design=="orchard":
				for t in [-1.,1.]:
					var trunk:=side+Vector2(0.,3.56*t)
					Grove.tree(self,trunk.x,trunk.y,.86,"",.02)
					solids.append(Rect2(trunk-Vector2.ONE*.2,Vector2.ONE*.4))
					for i in 7:
						var angle:float=i*TAU/7.
						_crown(trunk.x+1.18*sin(angle),2.53+.18*cos(angle*3.),trunk.y+1.18*cos(angle),.21,.23,.21,"de7137")
			elif design=="flowers":
				for t in [-1.,1.]:
					var bed:=center+Vector2(s*2.95,t*2.95)
					_box(bed.x,.157,bed.y,3.6,.315,4.2,WOOD)
					_box(bed.x,.316,bed.y,3.42,.033,4.03,"704a38"+Tag.GRAVEL)
					solids.append(Rect2(bed-Vector2(1.8,2.1),Vector2(3.6,4.2)))
					for n in [-1,1]:
						flowers(bed+Vector2(.69*n,0.),.33,_pick(["eb7f7f","fed482","ffedcc","cf88cc"]))
			elif design=="terrace":
				bench(side-Vector2(s*1.67,0.),s)
				for t in [-1.,1.]:
					var post:=center+Vector2(2.89*s,2.89*t)
					_box(post.x,1.49,post.y,.19,2.98,.19,WOOD)
					solids.append(Rect2(post-Vector2.ONE*.11,Vector2.ONE*.22))
				_box(side.x-.91*s,3.,side.y,.21,.28,6.74,WOOD)
		if design=="terrace":
			for n in 10:
				_box(center.x,.043,center.y+(n-4.5)*.668,6.68,.061,.655,STONE)
				_box(center.x,3.21,center.y+(n-4.5)*.666,6.8,.16,.212,CREAM)
			_box(center.x,.451,center.y,.29,.88,.29,WOOD)
			_box(center.x,.898,center.y,1.68,.11,2.33,WOOD)
			solids.append(Rect2(center-Vector2(.84,1.165),Vector2(1.68,2.33)))
	_rng.seed=original_seed
	_rng.state=old

func green_space(center:Vector2,region:String) -> void:
	Grove.green_space(self,center,region)

# Keep the street address at the doorway. A parcel is wider towards
# the middle of the block, leaving the cross street and sidewalk clear.
func facade(place:Dictionary,region:String) -> void:
	if place.kind=="parking":
		Parking.build(self,place)
		return
	if place.kind in ["fuel","clinic"]:
		station=Relay.new() if place.kind=="fuel" else Clinic.new()
		add_child(station)
		station.build(self,place)
		return
	# A city court occupies a separate surveyed parcel. The legacy rear
	# stripes and signposts would land inside a full-scale dining room.
	if place.kind in ["restaurant","fishing"] and not place.has("cityEnvelope"):Parking.build(self,place)
	if place.kind=="fishing":
		# The restaurant across the street builds only the facing row.
		open_space(Vector2(place.x-10.,place.z-10.),region,"W",int(place.pier))
		return
	if place.kind=="dealer":
		Lot.frontage(self,place.x,place.z-3.03,place.get("branchName","Motor Row"))
		return
	if place.kind=="restaurant" and place.get("buildWidth",0)>0 and place.get("buildHeight",0)>0:
		var shop:=Shop.new()
		add_child(shop)
		shop.build_shop(self,place)
		shops[place.id]=shop
		return
	if place.has("snapshot") or place.get("exterior",{}):
		custom_property(place)
		return
	var x:=float(place.x)
	var z:=float(place.z)
	var inward:=1. if fposmod(x,40.)<20. else -1.
	var side:=float(place.facing)
	var home:bool=place.kind=="home" or place.get("dwelling",place.has("listingId"))
	var apartments:=place.has("apartmentStories")
	var eatery:bool=place.kind=="restaurant"
	var style:=posmod(int(place.style),PAINT.size())
	var wall:String=PAINT[style]
	var trim:String=SIGN[style]+(Tag.WOOD if home else Tag.ENAMEL)
	var roof:String=TILES[style%TILES.size()]+(Tag.METAL if apartments else Tag.SLATE)
	if region.begins_with("mx-") or region=="fr-provence":
		wall=["efa956","f5cf96","dd7556","ebc7a2","a5cbbe"][style%5]
	elif region.begins_with("jp-"):
		wall=["efd5a6","d7ded8","8c918f","dac2aa","d4b28b"][style%5]
	elif region.begins_with("gb-"):
		wall=["ab5643","d2ae89","b6634a","bd724e","a08474"][style%5]
	var levels:=clampi(int(place.stories),1,5)
	var top:=levels*3.02+.53
	var center:=x+inward*(.16 if home else 2.78)
	var width:=6.68 if home else 12.28
	var depth:=6.76
	if apartments and home and place.kind=="scenery":
		# A vacant studio/loft has the same footing as its walk-through
		# plan. Keep its stair rooted at the surveyed front door even
		# before anyone asks to see the inside.
		var loft:bool=place.get("listingId","loft" if int(place.style)%2 else "studio")=="loft"
		width=7. if loft else 6.
		depth=4.5 if loft else 4.
		top=int(place.apartmentStories)*Facade.STOREY+Facade.FLOOR+.12
		var threshold:=Vector2(x+Facade.entry_offset(place),z+side*Facade.FRONT)
		center=threshold.x-side*Facade.ENTRY_SHIFT
		z=threshold.y-side*depth*.5
		var stair:=Apartment.new(place,threshold)
		apartments_by_id[place.id]=stair
		stair.build(self,0)
	var front:=z+side*3.38
	solids.append(Rect2(center-width*.5,z-depth*.5,width,depth))
	var plinth:=trim
	if home and place.kind=="scenery":
		wall=Architecture.Residences.house_coat(style,region,wall)
		plinth=Architecture.Residences.foundation(style)
	else:wall=wall_coat(style,wall,region)
	_box(center,top*.5,z,width,top,depth,wall)
	if place.kind=="scenery":
		cores.append(AABB(Vector3(center-width*.5,0.,z-depth*.5),Vector3(width,top,depth)).grow(-.14))
	_box(center,.23,z,width+.07,.46,depth+.07,plinth)
	_box(center,top,z,width+.33,.19,depth+.32,WHITE)
	var glass:String=LIGHT if place.get("lit",false) else GLASS
	var design:Architecture
	if home and place.kind=="scenery":
		# No live rooms or private geometry in an unoccupied property.
		residences.house(self,place,Vector3(center,top,z),inward,wall,trim,width,depth)
		return
	if home:
		if apartments:
			_box(center,top+.09,z,width+.24,.23,7.01,trim)
			for level in range(1,levels):
				var ledge:float=level*3.02+.57
				_box(center,ledge,front+side*.36,width*.77,.15,.94,trim)
				_box(center,ledge+.87,front+side*.79,width*.77,.075,.085,roof)
				for rail in 15:
					_box(center+(rail-7)*width*.054,ledge+.46,front+side*.79,.042,.86,.05,roof)
		else:
			for i in [-1,1]:
				_box(center+width*.25*i,top+width*.078,z,width*.53,.17,7.21,roof,.302*i)
			for i in 9:
				_box(center,top+width*.016*(i+.5),front,width*(.99-i*.105),width*.017,.035,wall)
			_box(center+width*.28,top+.66,z,.68,1.97,.62,wall)
			_box(center+width*.28,top+1.67,z,.75,.13,.70,trim)
	else:
		design=Architecture.new(self,place,region,Vector3(center,top,front),inward,wall,trim,glass)
		design.skyline()
	# Windows and cornices wrap the sides visible on the cross street.
	if place.kind=="scenery":
		# Vacant lots and open bays expose the backs of the next row.
		# Keep those service elevations in the existing static batch.
		var rear:=z-side*3.38
		var flank:=center+inward*(width*.5+.04)
		for j in [-1.,1.]:
			_box(center+j*width*.456,top*.5,rear-side*.088,.119,top,.116,trim)
		for floor_index in levels:
			var y:=1.65+floor_index*3.02
			for j in [-1.,0.,1.]:
				var wx:float=center+j*width*.292
				_box(wx,y,rear-side*.05,1.93,1.75,.13,WHITE)
				_box(wx,y,rear-side*.127,1.75,1.57,.061,glass)
				_box(wx,y,rear-side*.173,.073,1.57,.037,trim)
				_box(wx,y-.906,rear-side*.137,2.03,.105,.34,trim)
			for j in [-1.,1.]:
				_box(flank,y,z+j*1.54,.133,1.73,1.62,WHITE)
				_box(flank+inward*.086,y,z+j*1.54,.047,1.57,1.46,glass)
				_box(flank+inward*.119,y+.34,z+j*1.54,.051,.064,1.47,trim)
			if floor_index>0 and style%2==0:
				_box(center,y-.93,rear-side*.39,2.43,.127,.82,WHITE)
				_box(center,y-.19,rear-side*.73,2.37,.067,.066,trim)
				for j in 6:_box(center-1.14+j*.456,y-.56,rear-side*.73,.05,.74,.05,trim)
	for level in levels:
		var y:=level*3.02+1.55
		var flank:=center-inward*(width*.5+.04)
		for j in [-1,1]:
			_box(flank,y,z+j*1.66,.11,1.78,1.56,WHITE)
			_box(flank-inward*.073,y,z+j*1.66,.051,1.59,1.39,glass)
			_box(flank-inward*.107,y+.21,z+j*1.66,.05,.074,1.41,trim)
			if level==0:
				glimpse(place,Vector3(flank-inward*.0985,y,z+j*1.66),Vector3.LEFT*inward,1.39,1.59,4 if j<0 else 5)
		if level>0:
			_box(center,y-1.50,z,width+.15,.11,6.92,WHITE)
			if home:
				for i in [-1.,0.,1.]:window(center+i*width/3.,y,front,side,1.31,glass,trim)
			else:design.upper(y,level)
	if home:
		for d in [-1,1]:window(x+2.08*d,1.59,front,side,1.26,glass,trim,place,0 if d<0 else 1)
		if place.get("hasGarage",true):garage(x+inward*5.,z,side,inward,wall,trim,place.get("mine",false))
		_box(x,2.74,front+side*.38,2.25,.18,.83,roof)
	else:
		design.fascia(place)
	# The door's exact location is used both for arrivals and entry tests.
	_box(x,1.29,front+side*.06,1.64,2.58,.16,WHITE)
	_box(x,1.22,front+side*.154,1.46,2.44,.06,trim)
	_box(x,1.52,front+side*.20,1.14,1.47,.05,GLASS if home else glass)
	_box(x,1.91,front+side*.234,1.27,.08,.032,trim)
	_box(x+.61,1.05,front+side*.251,.067,.41,.071,"e9ac50"+Tag.METAL)
	_box(x,.051,front+side*.37,1.89,.103,.77,STONE)
	if eatery or home:
		_box(x-.96,1.99,front+side*.11,.23,.49,.22,DARK)
		_box(x-.96,1.99,front+side*.14,.25,.39,.24,LIGHT)

static func custom_bay(place:Dictionary) -> Vector2:
	var opening:Dictionary=place.get("snapshot",place).get("garage",{})
	if opening.is_empty():return Vector2.INF
	var frame:=Facade.to_street(place,Facade.plot_size(place),0,door_offset(place),place.get("exterior",{}))
	var center:=frame*Vector3(opening.x*.5+opening.get("width",8)*.25,0.,opening.y*.5-opening.get("depth",14)*.25)
	return Vector2(center.x,center.z)

static func door_offset(place:Dictionary) -> float:
	if place.get("kind")=="restaurant" and place.get("buildWidth",0)>0 and place.get("buildHeight",0)>0:
		return Shop.plan(place).door.x-place.x
	if place.has("snapshot") or place.has("residential"):return Facade.entry_offset(place)
	var inward:=1. if fposmod(place.x,40.)<20. else -1.
	if not place.get("exterior",{}):return 0.
	return inward*(1.1 if place.kind=="home" else 2.42)

func custom_property(place:Dictionary,jobs=null) -> void:
	var art:=Exterior.new()
	art.surface=_paint
	add_child(art)
	var flip:=Facade.frontage_direction(place)!=float(place.facing)
	var address:=place.merged({"street":true,"flipPlan":flip},true)
	if jobs!=null:
		art.stage_property(address,jobs)
		jobs.append(position_property.bind(place,art))
	else:
		art.setup(address)
		position_property(place,art)

func position_property(place:Dictionary,art:Exterior) -> void:
	var house:bool=place.kind=="home"
	var inward:=Facade.frontage_direction(place)
	var side:=float(place.facing)
	var planned:=place.has("snapshot")
	var interior:=art.get_node_or_null("WindowInterior") as Facade.Contents
	if interior:interiors.append(interior)
	var horizontal:=inward if house else side*.96
	var door_x:float=Facade.PORCH+Facade.YARD_ORIGIN.x-Facade.expansion(place).x+Facade.ENTRY_SHIFT*inward*side if planned else 6.6 if house else 6.
	var origin:=Vector3(float(place.x)+door_offset(place)-horizontal*door_x,0.,float(place.z)+side*(Facade.FRONT if planned else 2.67))
	art.transform=Transform3D(Basis.from_scale(Vector3(horizontal,1.,side)),origin)
	if art.has_meta("porch_light"):
		# Anchor the two diffusers to the actual, possibly mirrored and
		# quarter-turned porch. Never repaint the district's shared material.
		var lamp:Vector3=transform*art.transform*art.get_meta("porch_light")
		var axis:=basis.z*side
		var direction:=axis.z if absf(axis.z)>.5 else 2.*axis.x
		var garage:=Vector4.ZERO
		if place.get("hasGarage",false):
			var bay_center:Vector3=transform*art.transform*Facade.GARAGE_LAMP
			garage=Vector4(bay_center.x,bay_center.y,bay_center.z,Facade.GARAGE_POST)
		art.light_porch(Vector4(lamp.x,lamp.y,lamp.z,direction),garage)
	var custom:=planned and Facade.custom(place)
	if custom:
		var span:=Facade.plot_size(place)
		var room:=Facade.to_street(place,span,0,door_offset(place),art.address.exterior)
		art.transform=room*Facade.plan_frame(art.address,span).affine_inverse()
		build_site_solids(place,room,span)
	for i in art.panes.size():
		var pane:Transform3D=art.transform*art.panes[i]
		glimpse(place,pane*Vector3(0.,0.,.5),pane.basis.z.normalized(),pane.basis.x.length(),pane.basis.y.length(),i)
	if planned:
		art.address.snapshot=place.snapshot.duplicate(true)
		properties[place.id]=art
		if not custom and not place.get("flatOnly",false):
			var rect:Rect2=art.get_meta("footprint")
			solids.append(Rect2(Vector2(origin.x,origin.z)+rect.position*Vector2(inward,side),rect.size*Vector2(inward,side)).abs())
		if art.doors:
			var entrances:Dictionary=house_doors.get(place.id,{})
			for key:Vector2i in art.doors:
				var frame:Transform3D=art.transform*art.doors[key]
				var normal:=Vector2(frame.basis.z.x,frame.basis.z.z).normalized()
				var center:=Vector2(frame.origin.x,frame.origin.z)
				entrances[key]=Transform2D(Vector2(frame.basis.x.x,frame.basis.x.z),normal,center)
			house_doors[place.id]=entrances
			if place.has("apartmentStories") and not place.get("flatOnly",false):
				var key:=Vector2i(2,floori(place.snapshot.width*.5))
				if entrances.has(key):
					var stair:=Apartment.new(place,entrances[key].origin)
					apartments_by_id[place.id]=stair
					stair.build(self,place.snapshot.levels.size(),place.get("sharedFloors",[]))
		var bay:=Vector2(origin.x+inward*(Facade.PORCH+Facade.YARD_ORIGIN.x+Facade.DRIVE),origin.z-Facade.BAY_DEPTH*side)
		if not custom and place.get("hasGarage",true):
			if place.mine:
				for s in [-1,1]:solids.append(Rect2(bay+Vector2(Facade.GARAGE_POST*s-Facade.GARAGE_WALL*.5,-2.99),Vector2(Facade.GARAGE_WALL,5.98)))
				solids.append(Rect2(bay+Vector2(-Facade.GARAGE_HALF,-2.94*side-.07),Vector2(2.*Facade.GARAGE_HALF,.14)))
			else:solids.append(Rect2(bay-Vector2(Facade.GARAGE_HALF,2.99),Vector2(2.*Facade.GARAGE_HALF,5.98)))
	else:
		var left:=minf(origin.x+(1.8 if house else 0.)*horizontal,origin.x+12.*horizontal)
		solids.append(Rect2(left,place.z-2.67,10.2 if house else 11.52,5.34))
	for item in place.get("exterior",{}).get("objects",[]):
		if not art.visible_prop(item):continue
		var factor:=.8 if house else .96
		var x:float=place.x+door_offset(place)+(item.x-5.5)*(inward if house else side)*factor
		var z:float=origin.z+side*(item.y+.5)*.61
		if planned:
			var center:Vector3=art.transform*art.placed_prop(item).origin
			x=center.x
			z=center.z
		solids.append(Rect2(x-.30,z-.20,.6,.40))

# The plot boundary is not a wall. Merge only continuous panels, so walking
# and driving use the same opening on both mirrored and extended parcels.
func build_site_solids(place:Dictionary,room:Transform3D,span:Vector2i) -> void:
	var floor_plan:Dictionary=place.snapshot.levels[0]
	var bounds:=Transform2D(Vector2(room.basis.x.x*.5,0.),Vector2(0.,room.basis.z.z*.5),Vector2(room.origin.x,room.origin.z))
	var gaps:Array=floor_plan.get("gaps",[])
	for side in 4:
		var along:=Vector2.DOWN if side%2 else Vector2.RIGHT
		var edge:=Vector2(span.x if side==1 else 0,span.y if side==2 else 0)
		var length:=span.y if side%2 else span.x
		var first:=0
		for gap in gaps:
			if int(gap[0])!=side:continue
			if first<int(gap[1]):site_panel(bounds,edge+along*first,along*(int(gap[1])-first))
			first=int(gap[1])+int(gap[2])
		if first<length:site_panel(bounds,edge+along*first,along*(length-first))
	for wall in floor_plan.get("shell",[]):
		site_panel(bounds,Vector2(wall[0],wall[1]),Vector2(wall[2],wall[3]))
		if wall[4]=="door":
			inset_entries(place.id,bounds,span.x,wall,floor_plan.get("cover",[]))
	var bay:Dictionary=place.snapshot.get("garage",{})
	if bay and not place.get("mine",false):
		# The closed door and reserved space are private even before the
		# owner finishes the side and rear walls around the car.
		site_panel(bounds,Vector2(bay.x,bay.y),Vector2(bay.get("width",8),-bay.get("depth",14)))

# The saved shell merges adjacent openings. Match each half-metre segment
# to its covered tile, including north and west doors with reversed normals.
func inset_entries(id:String,bounds:Transform2D,width:int,wall:Array,cover:Array) -> void:
	var along:=Vector2i.RIGHT if wall[2] else Vector2i.DOWN
	var step:=Vector2i.DOWN if wall[2] else Vector2i.RIGHT
	for i in int(wall[2]+wall[3]):
		var tile:=Vector2i(wall[0],wall[1])+along*i
		var before:=false
		var after:=false
		for strip in cover:
			var rectangle:=Rect2i(strip[0],strip[1],strip[2],strip[3])
			before=before or rectangle.has_point(tile-step)
			after=after or rectangle.has_point(tile)
		if before==after:continue
		var key:=preload("res://scripts/home_envelope.gd").inset_key(width,tile-step if before else tile,step if before else -step)
		var normal:=bounds.basis_xform(Vector2(step if before else -step)).normalized()
		var center:=bounds*(Vector2(tile)+.5*Vector2(along))
		if not house_doors.has(id):house_doors[id]={}
		house_doors[id][key]=Transform2D(bounds.basis_xform(Vector2(along)),normal,center)

func site_panel(bounds:Transform2D,start:Vector2,span:Vector2) -> void:
	solids.append(Rect2(bounds*start,bounds.basis_xform(span)).abs().grow(.065))

func window(x:float,y:float,z:float,side:float,w:float,glass:String,trim:String,place:Dictionary={},slot:=0) -> void:
	_box(x,y,z+side*.061,w+.14,1.89,.125,WHITE)
	_box(x,y,z+side*.13,w,1.75,.055,glass)
	_box(x,y,z+side*.17,.064,1.78,.047,trim)
	_box(x,y+.32,z+side*.17,w,.066,.045,trim)
	_box(x,y-.94,z+side*.117,w+.25,.105,.31,WHITE)
	if place:glimpse(place,Vector3(x,y,z+side*.1575),Vector3.BACK*side,w,1.75,slot)

func garage(x:float,z:float,side:float,inward:float,wall:String,trim:String,open:bool) -> void:
	for i in [-1,1]:
		_box(x+i*1.73,1.46,z,.18,2.92,6.42,wall)
	# The house wall ends 1.5 m from the centre of the bay. Stop the
	# flashing there and keep each fascia proud of the 6.76 m wall.
	var outer:=1.92
	var inner:=1.50
	_box(x+inward*(outer-inner)*.5,2.94,z,outer+inner,.26,6.90,trim)
	_box(x,1.43,z-side*3.13,3.51,2.84,.18,DARK)
	_box(x,-.02,z+.36*side,3.38,.056,7.41,"374953"+Tag.PAVING)
	if not open:
		_box(x,1.45,z+side*3.12,3.38,2.84,.18,trim)
		for i in 6:_box(x,.23+i*.43,z+side*3.22,3.34,.04,.04,DARK)
	else:
		for i in [-1,1]:_box(x+1.41*i,.013,z+side*4.5,.064,.013,2.81,WHITE)
		_box(x,2.78,z+side*1.74,1.87,.064,.21,LIGHT)
	if open:
		for s in [-1,1]:solids.append(Rect2(x+1.73*s-.09,z-3.21,.18,6.42))
		solids.append(Rect2(x-1.755,z-side*3.13-.09,3.51,.18))
	else:solids.append(Rect2(x-1.82,z-3.21,3.64,6.42))

func signboard(title:String,p:Vector3,side:float) -> void:
	var lettering:=Label3D.new()
	lettering.position=p
	lettering.rotation.y=PI if side<0. else 0.
	lettering.text=title
	lettering.font=UI.font(810,true)
	lettering.font_size=74
	lettering.outline_size=0
	lettering.modulate=Color(WHITE)
	lettering.pixel_size=minf(.007,10.9/maxf(1.,lettering.font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,74).x))
	lettering.visibility_range_end=52.
	add_child(lettering)
