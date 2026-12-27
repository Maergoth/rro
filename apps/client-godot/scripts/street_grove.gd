extends RefCounted
## One instanced crown and one bark profile per street block. Build the
## indexed profiles once, preserving the separate planted yard silhouette.
static var leaf:Mesh
static var garden_leaf:Mesh
const Profile=preload("res://scripts/street_profile.gd")
const Arbor=preload("res://scripts/street_arbor.gd")
const Parking=preload("res://scripts/public_parking.gd")
static var timber:Mesh
static var folded:Mesh
static var fluted:Mesh

static func prepare_relay() -> void:
	if not folded:folded=Arbor.new().crown()
	if not fluted:fluted=Arbor.new().bark()

static func bake(root:Node3D,paint:ShaderMaterial,rows:Array,near_relay:=false) -> void:
	if near_relay:
		prepare_relay()
		Profile.draw(root,paint,"Branches",fluted,rows)
		return
	if not timber:timber=limb()
	Profile.draw(root,paint,"Branches",timber,rows)

static func limb() -> ArrayMesh:
	# Shared bark profile. Broader where it joins a parent, narrowing
	# towards the young wood. The upper two rings share a true tangent.
	var p:=Profile.new()
	for i in 8:
		var a:=TAU*i/8.
		var r:=Vector3(cos(a),0.,sin(a))
		var n:=(r+.09*Vector3.UP).normalized()
		p.point(r*.64+Vector3.DOWN*.5,n,Color(.53,.49,.49))
		p.point(r*.51+Vector3.DOWN*.31,n,Color(.83,.8,.81))
		p.point(r*.32+Vector3.UP*.5,n,Color.WHITE)
	for i in 8:
		var j:=i*3
		var k:=(j+3)%24
		for t in 2:
			p.triangle(j+t,k+t,k+t+1,true)
			p.triangle(j+t,k+t+1,j+t+1,true)
		p.distant.append_array([j,k,k+2,j,k+2,j+2])
	return p.finish(.024)

const PALETTES:=[
	["345845","437451","578b56","7ca550","a0bb5c"],
	["284741","326358","397562","518c6a","7ca962"],
	["3c553c","5c7945","779248","96ad53","b6c764"],
	["643e4f","a85b78","d87e8d","e698a2","ffc4b8"],
	["773e31","a45128","c9612f","df8839","ffb650"],
]
const STREET:=[
	["284731","437027","6e9935","92b135","c1ce4c"],
	["204235","2d6938","538644","75a643","acc64a"],
	["344d2c","5b8024","809b29","aabb39","d6d451"],
]

static func canopy(near_relay:=false) -> Mesh:
	if near_relay:
		prepare_relay()
		return folded
	if leaf:return leaf
	var p:=Profile.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=3372
	# Three staggered rings give every crown an opaque heart. Smooth
	# normals bend skyward at the tips and cool underneath the branches.
	for level in 3:
		for i in 8:
			var a:=i*TAU/8.+.27*level
			var radius:float=[.275,.396,.298][level]*rng.randf_range(.83,1.08)
			var at:=Vector3(cos(a)*radius,(level-1)*.236+rng.randf_range(-.069,.069),sin(a)*radius)
			var v:=clampf(.46+at.y*.96+rng.randf_range(-.087,.067),.21,.86)
			p.point(at,(at+Vector3.UP*.125).normalized(),Color(v*.9,v,.14+.72*v))
	var base:=p.point(Vector3(-.018,-.371,.016),Vector3.DOWN,Color(.17,.18,.29))
	var tip:=p.point(Vector3(.023,.407,.052),Vector3.UP,Color(.96,.94,.74))
	for i in 8:
		var k:=(i+1)%8
		p.triangle(base,k,i)
		p.triangle(tip,i+16,k+16)
		for offset:int in [0,8]:
			p.triangle(offset+i,offset+k,offset+k+8)
			p.triangle(offset+i,offset+k+8,offset+i+8)
	# Three leaves grow from each knot. The centre leaf carries the outer
	# contour at distance. Smaller side leaves overlap in the close mesh.
	for j in 16:
		var a:=TAU*j/8.+(.47 if j>=8 else .0)
		var radial:=Vector3(cos(a),0.,sin(a))
		var lateral:=radial.cross(Vector3.UP)
		var high:=j>=8
		var knot:Vector3=p.vertices[8+j]*.91
		for s:float in [-1.,0.,1.]:
			var direction:Vector3=(radial*.79+lateral*s*.559+Vector3.UP*(.45 if high else -.32)).normalized()
			var length:=rng.randf_range(.15,.206)
			var across:Vector3=(lateral+Vector3.UP*rng.randf_range(-.82,.82)).normalized()*length*.318
			var normal:Vector3=(radial*.638+Vector3.UP*(.91 if high else .29)+lateral*s*.53).normalized()
			var end:=knot+direction*length
			var center:=knot.lerp(end,.47)+Vector3.UP*.018
			var v:=rng.randf_range(.82,1.) if high else rng.randf_range(.56,.78)
			var hue:=Color(v,.94*v,.72*v)
			var first:=p.point(knot,normal,Color(hue*.53,1.))
			p.point(center-across,(normal-lateral*.41).normalized(),Color(hue*.85,1.))
			p.point(end,normal,hue)
			p.point(center+across,(normal+lateral*.41).normalized(),hue)
			# Thin leaves transmit light through both sides. Reuse the same
			# normals from underneath, with no blended quads or alpha sorting.
			for d:int in [1,3]:
				p.triangle(first,first+d,first+2,s!=0.)
				p.triangle(first,first+2,first+d,s!=0.)
	leaf=p.finish(.022)
	return leaf

static func cluster() -> Mesh:
	if garden_leaf:return garden_leaf
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:=[]
	var random:=RandomNumberGenerator.new()
	random.seed=3372
	# Offset each contour, leaving pointed leaf tips around the perimeter.
	for j in 3:
		var row:=PackedVector3Array()
		for i in 14:
			var angle:float=i*TAU/14.+j*.184
			var radius:float=[.334,.534,.361][j]*random.randf_range(.92,1.06)
			if i%2==1:radius*=.78
			var y:float=(j-1)*.257+random.randf_range(-.111,.111)
			row.append(Vector3(cos(angle)*radius,y,sin(angle)*radius))
		rings.append(row)
	for i in 14:
		var k:=(i+1)%14
		var points:=[Vector3(.012,-.45,.02),rings[0][k],rings[0][i],
			Vector3(.055,.506,-.028),rings[2][i],rings[2][k]]
		for j in 2:
			points.append_array([rings[j+1][i],rings[j][i],rings[j][k],
				rings[j+1][i],rings[j][k],rings[j+1][k]])
		for p:Vector3 in points:
			var value:=clampf(.73+p.y*.56+random.randf_range(-.087,.087),.33,1.)
			st.set_color(Color(value,value,.21+value*.74))
			st.set_normal((p+Vector3.UP*.119).normalized())
			st.add_vertex(p)
	garden_leaf=st.commit()
	return garden_leaf

static func palette(district:String,rng:RandomNumberGenerator) -> Array:
	if district.begins_with("jp-") and rng.randf()<.45:return PALETTES[3]
	if district.begins_with("ca-") and rng.randf()<.43:return PALETTES[4]
	return STREET[rng.randi_range(0,2)]

# A lamp follows the building frontage. The trees on the cross street
# follow its own road mask, independently of those horizontal streets.
static func avenues(b,origin:Vector2,places:Array,district:String,sides:int,widened:bool,roads) -> void:
	var p:=origin+Vector2(20.,20.)
	var scenery:=places.all(func(lot):return lot.kind=="scenery")
	for side:float in [-1.,1.]:
		var avenue:bool=bool(sides&(8 if side<0 else 2))
		if not avenue and not scenery:continue
		var planted:=0
		for offset:float in [-9.,9.]:
			if places.any(func(lot):return lot.kind=="home" and (lot.x-p.x)*side>0. and (lot.z-p.y)*offset>0.):continue
			var at:=p+Vector2(side*(14.30 if widened else 14.93),offset)
			if avenue:
				if places.any(func(lot):return lot.kind in ["restaurant","parking"] and not Parking.nearby(lot,at).is_empty()):continue
			else:
				# Where this avenue ends, the undeveloped strip between two
				# rows of houses becomes a garden rather than an empty road.
				if not sides&(1 if offset<0. else 4):continue
				if not places.any(func(lot):return (lot.x-p.x)*side>0. and (lot.z-p.y)*offset>0.):continue
				at=p+Vector2(16.55*side,offset*1.27)
				if roads and (roads.water(at) or roads.contains(at,5.85)):continue
			verge(b,at,side,district,avenue)
			planted+=1
		if planted==2 and scenery and not places.is_empty():
			var mid:=p+Vector2(side*(14.3 if widened else 14.93),0.)
			if not avenue:mid.x=p.x+side*16.09
			if roads and (roads.water(mid) or (not avenue and roads.contains(mid,5.85))):continue
			verge(b,mid,side,district,avenue)

static func verge(b,at:Vector2,side:float,district:String,avenue:bool) -> void:
	var x:=at.x
	var z:=at.y
	if avenue:
		b._box(x,.051,z,.918,.11,1.49,b.INK)
		b._box(x,.113,z,.84,.025,1.39,"6a4833")
		if b.relay_trees:
			# A narrow metal collar and evergreen ground cover. Keep the
			# sidewalk, door openings and street parking entirely clear.
			for s:float in [-1.,1.]:
				b._box(x+.437*s,.122,z,.038,.043,1.49,"65635450")
				b._box(x,.122,z+.72*s,.84,.043,.046,"65635450")
				spray(b,Vector3(x+.061*s,.241,z+.437*s),Vector3(.641,.499,.552),s*.32,"93ae3e" if s<0 else "769736")
				spray(b,Vector3(x-.202*s,.186,z+.499*s),Vector3(.434,.319,.411),s*.426,"577b35")
	else:
		for s:float in [-1.,1.]:
			b._crown(x-.434*side,.235,z+.79*s,1.36,.867,1.236,"799533" if s<0. else "57802f")
	var scale:float=b._rng.randf_range(1.04,1.35) if avenue else b._rng.randf_range(1.2,1.58)
	tree(b,x,z,scale,district,.12 if avenue else 0.,Vector2(side if avenue else side*.14,0.))
	b.solids.append(Rect2(x-.19,z-.19,.38,.38))

static func branch(block,a:Vector3,b:Vector3,r:float,bark:Color) -> void:
	var arm:=b-a
	var axes:=Basis(Quaternion(Vector3.UP,arm.normalized()))*Basis.from_scale(Vector3(r,arm.length()+.07,r*.91))
	block.branches.append([Transform3D(axes,(a+b)*.5),bark])

static func spray(block,p:Vector3,size:Vector3,turn:float,tone:String) -> void:
	var axes:=Basis(Vector3.UP,turn)*Basis.from_scale(size)
	block._foliage.append([Transform3D(axes,p),tone])

static func tree(block,x:float,z:float,scale:float,district:String,bed:=0.,prune:=Vector2.ZERO,street_side:=0.) -> void:
	var rng:RandomNumberGenerator=block._rng
	var colors:=palette(district,rng)
	var rich:bool=block.relay_trees
	var base:=Vector3(x,bed,z)
	var narrow:=bed>.5 # Raised beds sit beside the showroom canopy.
	var turn:=rng.randf()*TAU
	var bias:=Vector3(prune.x,0.,prune.y)
	var lean:=Vector3(cos(turn),0.,sin(turn))*(.044 if narrow else .117)+bias*.16
	var fork:=base+(lean+Vector3.UP*2.11)*scale
	var thick:=.282*scale
	var pigment:String=block._pick(["67422e","806044","795138","574034"])
	var bark:=Color(Color(pigment).srgb_to_linear(),120./255.)
	branch(block,base,fork,thick,bark)
	if street_side:
		# Keep the canopy and sign clear on the inside. One mature bough
		# reaches over the walkway. It shares the existing two instancers.
		# The fixed points line up with the smaller twigs in the Relay bake.
		var rising:=base+Vector3(street_side*.864,5.618,-.938)
		var elbow:=base+Vector3(street_side*1.41,7.41,-1.85)
		var tip:=base+Vector3(street_side*3.92,5.05,-3.09)
		if rich:
			# The first baked shoot starts 36% along this arc. Bend the
			# supporting wood directly into that fork to open up the sky.
			rising+=Vector3(street_side*.299,-.117,-.154)
			elbow=elbow.lerp(tip,.36)
		branch(block,fork,rising,thick*.61,bark)
		branch(block,rising,elbow,thick*.502,bark)
		branch(block,elbow,tip,thick*.43,bark)
		for j in 5:
			var a:=j*1.47
			var bud:=tip+Vector3(cos(a)*.86,.69+.26*sin(a*2.),sin(a))
			if rich:bud+=Vector3(street_side*.321,.186+.103*cos(a),-.127)
			branch(block,tip,bud,thick*.3,bark)
			spray(block,bud,Vector3(1.614,1.658,1.472) if rich else Vector3(2.04,1.32,1.9),a,colors[1+j%3])
			spray(block,bud+Vector3.UP*.61,Vector3(2.23,1.18,1.79),a+.46,colors[3+j%2])
		if rich:
			# This outer leader curves over the small twigs at the top of
			# the tree and casts a broken shadow around the sign, leaving
			# the sight line to both faces clear at eye level.
			for j in 6:
				var root:=rising.lerp(elbow,.072+j*.163)
				var bud:=root+Vector3(street_side*.446*sin(j*2.35),-.081+.178*sin(j*1.49),-.21+.28*sin(j*2.71))
				branch(block,root,bud,thick*.189,bark)
				spray(block,bud,Vector3(1.624 if j%2==0 else 1.134,.943,1.17),j*1.29,colors[3+j%2])
			# Projecting, low sprays frame the road view from beneath the
			# canopy. Keep all the growth more than 4 m off the driveway.
			const HANGING:=[
				Vector3(-1.23,.42,.344),Vector3(-.838,.226,.39),Vector3(-.211,-.26,.14),
				Vector3(.588,-.711,-.224),Vector3(.311,-1.022,-.132),Vector3(-.043,-1.116,.18),
			]
			var lower:=tip
			for j in HANGING.size():
				var root:=elbow.lerp(tip,minf(.382+j*.287,1.)) if j<4 else lower
				var bud:Vector3=tip+HANGING[j]*Vector3(street_side,1.,1.)
				if j==3:lower=bud
				branch(block,root,bud,thick*(.161 if j<4 else .092),bark)
				spray(block,bud,Vector3(1.117,.974,.817),float(j),colors[3+j%2])
			# Evergreen ground cover fills the seams between the taller
			# flower clusters, well within the inset soil of each bed.
			for j in 8:
				var side:=1. if j%2==0 else -1.
				var seedling:=base+Vector3(street_side*(.45+.536*side),.124+.054*sin(j),-3.034+j*.466)
				spray(block,seedling,Vector3(.737,.444,.654),j*2.3,"85a52f" if j%3 else "558130")
			spray(block,base+Vector3(street_side*.345,.169,.564),Vector3(.793,.678,.662),1.94,"87ae39")
	for i in 3:
		var a:=turn+TAU*i/3.
		var root:=base+Vector3(cos(a),-.034,sin(a))*.232*scale
		branch(block,base.lerp(fork,.123),root,thick*.59,bark)
	var columnar:=narrow or colors==STREET[1] and rng.randf()<.58
	if rich:
		# Broadleaf streets lean gold on exposed tips, blue-green in
		# the hollows. Respect the original regional bloom and fall tones.
		if colors==STREET[0]:colors=["32503b","4d7848","799e42","a3b541","cdcd48"]
		elif colors==STREET[1]:colors=["23413a","3b7050","679544","89a837","bdc349"]
		elif colors==STREET[2]:colors=["354d2c","678036","86a036","aab447","d0c745"]
	if columnar and bias==Vector3.ZERO:
		# A columnar evergreen with broad, tiered lower boughs.
		branch(block,fork,fork+Vector3.UP*(2.68*scale),thick*.54,bark)
		for i in 5:
			var w:=(1.03-i*.118 if narrow else 2.37-i*.319)*scale
			var p:=fork+Vector3.UP*(.53+i*.542)*scale
			spray(block,p,Vector3(w,scale*(1.41+i*.073),w*(1.56 if narrow else .88)),0. if narrow else turn+i,colors[i])
		return
	# Keep the address RNG stream stable. Dressing an avenue conifer as
	# a pruned street tree must not move the next vacant lot's trunks.
	var before:=rng.state
	var spread:=rng.randf_range(.99,1.31)*scale
	var high:=fork+(Vector3.UP*rng.randf_range(1.98,2.52)-lean+bias*.48)*scale
	# Vary crown height, branching angles and leading direction together.
	# Use the tree's existing rotation so neighbouring addresses are stable.
	var rise:=sin(3.97*turn)
	if rich and not street_side:
		high+=Vector3(.231*cos(turn),.44*rise+.088,.36*sin(turn))*scale
		spread*=1.068-.122*rise
	branch(block,fork,high,thick*.72,bark)
	for j in 4:
		var angle:=turn+1.66*j
		if rich:angle+=.261*sin(turn*3.+j*1.63)
		var ray:=Vector3(cos(angle),0.,sin(angle))
		var joint:=fork.lerp(high,.024+j*.078)
		var aim:=ray+bias*maxf(0.,.37-ray.dot(bias)*.81)
		var end:=joint+aim*spread+Vector3.UP*rng.randf_range(.76,1.17)*scale
		if rich:
			end+=(aim*.287*cos(4.47*angle)+Vector3.UP*(.19+.23*sin(2.98*angle)+.178*rise))*scale
		var shoulder:=joint.lerp(end,.52)+Vector3.UP*.136*scale
		if rich:shoulder+=ray.cross(Vector3.UP)*.171*scale*sin(3.2*angle)
		branch(block,joint,shoulder,thick*.57,bark)
		branch(block,shoulder,end,thick*.357,bark)
		var span:=rng.randf_range(1.55,1.969)*spread
		if rich:
			var sideways:=ray.cross(Vector3.UP)
			var twig:=end.lerp(high,.364)+sideways*spread*(.796+.23*sin(4.*angle))
			branch(block,shoulder,twig,thick*.279,bark)
			if j%2==1:
				# Continue both inner shoots into the adjoining crowns so
				# the tips stay attached even in the more open silhouettes.
				var node:=fork.lerp(twig,.372)+sideways*.103*scale
				branch(block,base.lerp(fork,.93),node,thick*.389,bark)
				branch(block,node,twig,thick*.167,bark)
			spray(block,twig,Vector3(span*.668,span*.736,span*.641),angle+.69,colors[2+j%2])
			spray(block,end,Vector3(span,span*.852,span*.859),angle,colors[1+j%2])
			# Keep the outside of each crown a loose group of sprays and
			# let some of the secondary branches show through from below.
			var bud:=end+Vector3.UP*span*(.29+.087*rise)+aim*span*.113-sideways*span*.109
			branch(block,end,bud,thick*.164,bark)
			spray(block,bud,Vector3(span*.783,span*.748,span*.712),-angle,colors[3+j%2])
			continue
		spray(block,end,Vector3(span,span*.75,span*.91),angle,colors[1+j%2])
		var bud:=end+Vector3.UP*span*.313+aim*span*.116
		spray(block,bud,Vector3(span*.872,span*.674,span*.757),-angle,colors[2+j%2])
	var tip:=high+Vector3(-.22*spread,.69*scale,.26*spread)
	if rich:branch(block,high,tip,thick*.217,bark)
	spray(block,high,Vector3(spread*2.27,scale*2.14,spread*2.12),turn,colors[3])
	spray(block,tip,Vector3(spread*1.36,scale*1.04,spread*1.45),turn+.44,colors[4])
	if columnar:rng.state=before
