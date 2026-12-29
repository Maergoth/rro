extends RefCounted
## The last eight metres stand over open water. Deck dimensions and the
## service side of the counter match the surveyed server coordinates.
const Art=preload("res://scripts/waterfront_art.gd")
const Tag=Art.Tag
const RAIL:String="223b49"+Tag.METAL
const WOOD:String="875841"+Tag.WOOD
const BRASS:String="cd9e5d"+Tag.METAL

static func position(site:Dictionary) -> Vector2:
	return Vector2(site.x,site.z)

static func outward(site:Dictionary) -> Vector2:
	return Vector2(site.dx,site.dz)

static func offset(site:Dictionary,p:Vector2) -> Vector2:
	var delta:=p-position(site)
	return Vector2(delta.x*site.dz-delta.y*site.dx,delta.x*site.dx+delta.y*site.dz)

static func deck(piers:Array,p:Vector2) -> Dictionary:
	for site:Dictionary in piers:
		var q:=offset(site,p)
		if absf(q.x)<3. and q.y>=9. and q.y<32.:return site
	return {}

static func install(ground,site:Dictionary) -> void:
	var at:=position(site)
	var front:=outward(site)
	var span:=front.abs()*19.+front.orthogonal().abs()*12.
	ground.add_pad(Rect2(at+front*14.-span,2.*span),site.level,9.)

static func post(b,x:float,z:float,lamp:bool) -> void:
	b._box(x,.044,z,.21,2.33,.21,WOOD)
	b._box(x,.199,z,.238,.196,.238,RAIL)
	b._box(x,1.146,z,.251,.105,.251,BRASS)
	if not lamp:return
	b._box(x,1.47,z,.078,.58,.078,RAIL)
	b._box(x,1.91,z,.226,.333,.226,Art.LAMP+Tag.LAMP)
	for y:float in [1.74,2.084]:b._box(x,y,z,.299,.064,.299,RAIL)
	for a:float in [-.11,.11]:
		for c:float in [-.11,.11]:b._box(x+a,1.91,z+c,.023,.326,.023,RAIL)

static func build(district,site:Dictionary):
	var frame:=Transform3D(Basis(Vector3.UP,atan2(site.dx,site.dz)),Vector3(site.x,0.,site.z))
	var b=district.make_block(site.level,site.id,frame)
	b._paint=district.paint.duplicate() as ShaderMaterial
	preload("res://scripts/outdoor_surfaces.gd").bind(b._paint)
	b._paint.set_shader_parameter("pier_frame",Vector4(site.x,site.z,site.dx,site.dz))
	b._paint.set_shader_parameter("service_level",site.level)
	district.ground.lighting.surfaces.append(b._paint)
	# A timber apron, framed underside, individually jointed planks and
	# capped piles carry the path directly out from the existing shore walk.
	b._box(0.,-.13,20.5,6.1,.31,23.,WOOD)
	var stain:=["bb8059","b77c57","b47a58","c18a64","b87e56"]
	for i in 92:b._box(0.,.047,9.125+i*.25,6.12,.059,.24,stain[(i*17+floori(i/9.))%5]+Tag.WOOD)
	for side:float in [-1.,1.]:
		b._box(side*2.88,.087,20.5,.106,.04,23.,BRASS)
		for h:float in [.45,.725,1.02]:b._box(side*3.,h,20.5,.069,.067,23.,RAIL)
		for i in 11:post(b,side*3.,9.+i*2.3,i%5==0)
		b.solids.append(Rect2(side*3.-.091,8.91,.182,23.18))
		# Keep cars behind the boardwalk's entrance without narrowing the foot path.
		b._box(side*.95,.384,8.7,.194,.768,.194,WOOD)
		b._box(side*.95,.7,8.7,.213,.086,.213,BRASS)
		b.solids.append(Rect2(side*.95-.11,8.59,.22,.22))
	for x:float in [-1.5,0.,1.5]:post(b,x,32.,false)
	for h:float in [.45,.725,1.02]:b._box(0.,h,32.,6.,.067,.069,RAIL)
	b.solids.append(Rect2(-3.,31.91,6.,.18))
	if site.pier==0:Art.shop(b,Vector2(-4.6,4.))
	elif site.pier==1:
		Art.heron(b,Vector2(-3.,5.))
		b.solids.append(Rect2(-3.32,4.68,.64,.64))
	else:
		Art.lanterns(b,Vector2(0.,22.))
		for x:float in [-6.92,6.92]:
			for z:float in [14.37,29.63]:b.solids.append(Rect2(x-.06,z-.06,.12,.12))
	b._box(3.98,1.622,5.,2.92,.82,.137,Art.TEAL+Tag.ENAMEL)
	b._box(3.98,2.06,5.,3.,.062,.157,BRASS)
	for x:float in [2.73,5.23]:
		b._box(x,.68,5.,.16,1.36,.16,WOOD)
		b.solids.append(Rect2(x-.08,4.92,.16,.16))
	Art.Lettering.label_3d(b,Vector3(3.98,1.7,4.922),PI,site.name.split(" · ")[0],Art.IVORY,.34,2.62)
	Art.Lettering.label_3d(b,Vector3(3.98,1.391,4.922),PI,"F I S H I N G   P I E R",Art.LAMP,.129,2.2)
	b._bake(b)
	district.ground.register_block(b)
	return b
