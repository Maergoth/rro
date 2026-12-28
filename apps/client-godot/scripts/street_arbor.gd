extends "res://scripts/street_profile.gd"
## One unit branch and one clump for a whole tree-lined block. All the
## leaves have real silhouettes, including in reflections and shadow maps.
## Leaves and bark use the original batch finish IDs. UV.y starts at 2 on
## the new clumps and 3 on branches to distinguish their detail coordinates.
var uv:=PackedVector2Array()
var middle:=PackedInt32Array()
var rng:=RandomNumberGenerator.new()

func surface(near_error:float,far_error:float) -> ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=faces
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{near_error:middle,far_error:distant})
	return mesh

# Slightly fluted bark, flared socket, new growth thinning towards the tip.
# Duplicate the last meridian so that the wrapped grain meets at the seam.
func bark() -> ArrayMesh:
	const N:=12
	const Y:=[-.5,-.431,-.28,.061,.32,.5]
	const R:=[.626,.532,.49,.438,.384,.401]
	const OCC:=[.55,.75,.93,1.,.96,.78]
	for j in Y.size():
		for i in N+1:
			var u:=float(i)/N
			var a:=u*TAU+sin(float(j)*1.02)*.119
			var r:=Vector3(cos(a),0.,sin(a))
			var rib:=cos(a*5.+.17*j)
			var waist:=Vector3(.108*sin(j*1.257),0.,.117*sin(j*1.257))
			var pos:=r*(float(R[j])+.048*rib)+waist+Vector3.UP*float(Y[j])
			var n:=(r+r.cross(Vector3.UP)*.224*sin(a*5.)+Vector3.UP*(.35 if j==0 else .097)).normalized()
			var value:float=OCC[j]*(.899+.10*rib)
			point(pos,n,Color(value,value*.993,.049+.91*value))
			uv.append(Vector2(u,3.5+Y[j]))
	# Close the tips where smaller limbs terminate inside a thin crown.
	point(Vector3.DOWN*.5,Vector3.DOWN,Color(.43,.42,.4))
	point(Vector3.UP*.5,Vector3.UP,Color(.79,.72,.61))
	uv.append_array([Vector2(.5,3.),Vector2(.5,4.)])
	branch_lod(faces,[0,1,2,3,4,5],1,N)
	branch_lod(middle,[0,2,3,5],1,N)
	branch_lod(distant,[0,2,5],2,N)
	return surface(.021,.056)

func branch_lod(buf:PackedInt32Array,levels:Array,stride:int,n:int) -> void:
	for j in range(1,levels.size()):
		for i in range(0,n,stride):
			var a:int=levels[j-1]*(n+1)+i
			var b:int=levels[j]*(n+1)+i
			buf.append_array([a,a+stride,b,b,a+stride,b+stride])
	var cap:int=vertices.size()-2
	var last:int=cap-(n+1)
	for i in range(0,n,stride):
		buf.append_array([cap,i+stride,i,cap+1,last+i,last+i+stride])

func core_point(pos:Vector3) -> int:
	var facing:=(pos+Vector3.UP*.071).normalized()
	var v:=clampf(.375+pos.y*.83+rng.randf_range(-.093,.13),.12,.62)
	uv.append(Vector2(-1.,2.5+pos.y))
	return point(pos,facing,Color(.68*v,.79*v,.182+.48*v))

func foil(buffer:PackedInt32Array,a:int,b:int,c:int) -> void:
	# Share lighting normals to suggest daylight filtering through the leaf.
	buffer.append_array([a,b,c,a,c,b])

# A slender taper crossed in two planes. The auxiliary leaves attach at
# different heights, letting light through between neighbouring shoots.
func shoot(knot:Vector3,axis:Vector3) -> void:
	var side:=axis.cross(Vector3.UP).normalized()
	var normal:=side.cross(axis).normalized()
	var start:int=vertices.size()
	for offset:Vector3 in [side,-side,normal,-normal,Vector3.ZERO]:
		point(knot+(offset*.0056 if offset!=Vector3.ZERO else axis),normal,Color(.26,.148,.105))
		uv.append(Vector2(-2.,2.5))
	for list:PackedInt32Array in [faces,middle]:
		foil(list,start,start+1,start+4)
		foil(list,start+2,start+3,start+4)
	var outward:=(axis*Vector3(1.,0.,1.)).normalized()
	var curl:=rng.randf_range(-.56,.52)
	var length:=rng.randf_range(.095,.155)
	for j in 4:
		var axis_turn:=rng.randf_range(-.21,.21)
		if j<3:axis_turn+=(-1. if j%2 else 1.)*(1.31-.175*j)+curl
		var dir:=outward.rotated(Vector3.UP,axis_turn)
		var reach:=length*rng.randf_range(.7,1.) if j<3 else length
		var lift:=reach*(.61*knot.y+.29*curl+rng.randf_range(-.93,.482))
		var width:=reach*rng.randf_range(.238,.367)
		blade(knot+axis*(.22+.26*j),dir*reach+Vector3.UP*lift,width,j,knot)

# Alternating oval leaves. Outer leaves fold at the midrib. Inner leaves
# keep the bend from stem to tip, giving more space to the silhouette.
func blade(root:Vector3,axis:Vector3,width:float,order:int,base:Vector3) -> void:
	var i:int=vertices.size()
	var heading:=(axis*Vector3(1.,0.,1.)).normalized()
	var across:=(heading.cross(Vector3.UP)+Vector3.UP*rng.randf_range(-.95,.95)).normalized()
	var face:=(across.cross(axis).normalized()+heading*.37+root*.61+Vector3.UP*.195).normalized()
	var exposure:=clampf(.689+root.y*.89+.048*order+rng.randf_range(-.193,.172),.323,1.)
	var hue:=Color(exposure*rng.randf_range(.724,1.),exposure,.201+exposure*.539)
	var split:=order>=2
	var stride:=3 if split else 2
	point(root,face,Color(hue*.486,1.))
	uv.append(Vector2(.5,2.))
	for t:float in [.327,.714]:
		var mid:=root+axis*t+Vector3.UP*width*(.687 if t<.5 else .512)
		var reach:=across*width*(1. if t<.5 else .794)
		var tilted:=face+heading*(t-.454)
		point(mid-reach,(tilted-across*.47).normalized(),Color(hue*.851,1.))
		uv.append(Vector2(0.,2.+t))
		if split:
			point(mid+Vector3.UP*width*.263,tilted.normalized(),hue)
			uv.append(Vector2(.5,2.+t))
		point(mid+reach,(tilted+across*.47).normalized(),Color(hue*.941,1.))
		uv.append(Vector2(1.,2.+t))
	var tip:=point(root+axis,(face+heading*.451).normalized(),hue)
	uv.append(Vector2(.5,3.))
	for j in stride-1:
		var k:=i+1+j
		foil(faces,i,k,k+1)
		foil(faces,k,k+stride,k+1)
		foil(faces,k+1,k+stride,k+stride+1)
		foil(faces,k+stride+1,k+stride,tip)
	if order<0:return # Downward facing leaves visible when walking underneath.
	foil(middle,i,i+1,tip)
	foil(middle,i,i+stride,tip)
	if order==3:
		# Collapse the entire shoot onto its outer silhouette at distance.
		# Keep it rooted in the crown when the stalk has become subpixel.
		var anchor:=point(base,face,Color(hue*.469,1.))
		uv.append(Vector2(.5,2.))
		foil(distant,anchor,i+1,tip)
		foil(distant,anchor,i+stride,tip)

func crown() -> ArrayMesh:
	const N:=9
	rng.seed=64071
	# The inner volume carries cool shade through dense thickets. Vary
	# the radius of whole shoots so the outline breaks up in groups.
	for j in 4:
		for i in N:
			var a:=TAU*i/N+.331*j
			var r:float=[.159,.25,.246,.163][j]*rng.randf_range(.791,1.082)
			var h:float=[-.137,-.061,.045,.156][j]+rng.randf_range(-.029,.047)
			core_point(Vector3(cos(a)*r,h,sin(a)*r))
	var base:=core_point(Vector3(-.019,-.196,.012))
	var tip:=core_point(Vector3(.019,.236,.049))
	for i in N:
		var k:=(i+1)%N
		triangle(base,k,i)
		triangle(tip,i+3*N,k+3*N)
		for j in 3:
			var start:=j*N
			# Split across the shorter diagonal of the staggered rings.
			triangle(start+i,start+k,start+i+N)
			triangle(start+k,start+k+N,start+i+N)
	middle.append_array(faces)
	for i in 4*N:
		var knot:Vector3=vertices[i]*.958
		var outward:Vector3=(knot*Vector3(1.,0.,1.)).normalized().rotated(Vector3.UP,rng.randf_range(-.61,.61))
		var reach:=rng.randf_range(.106,.184)
		var lift:float=reach*(knot.y*2.54+rng.randf_range(-.32,.641))
		shoot(knot,outward*reach+Vector3.UP*lift)
	# Leaves on the low side turn down over the shaded mass at the fork.
	# This last layer is visible only when close to the underside of a tree.
	for i in N:
		var axis:Vector3=vertices[base]-vertices[i]
		var tipward:=axis.rotated(Vector3.UP,rng.randf_range(-.75,.75))
		blade(vertices[i]+axis*.209,tipward+Vector3.DOWN*.088,.059,-1,vertices[base])
	return surface(.017,.044)

# One instanced tree on the horizon. A narrow trunk supports four lower
# limbs and an offset leader. The profile uses the same 0..1 vertical
# ratios as the detailed fork, limb clusters and final shoot.
func silhouette() -> ArrayMesh:
	# Pigment R distinguishes bark and foliage, G carries the self-shadow
	# within a lobe. The worker supplies the individual tree's species.
	const N:=6
	rng.seed=64071
	for i in N:
		var angle:=TAU*i/N
		var radial:=Vector3(cos(angle),0.,sin(angle))
		point(radial*.042+Vector3.DOWN*.5,radial,Color(0.,.68,0.))
		point(radial*.026+Vector3.UP*.022,radial,Color(0.,.92,0.))
	for i in N:
		var a:=i*2
		var b:=(a+2)%(2*N)
		triangle(a,b,b+1)
		triangle(a,b+1,a+1)
	# Reuse the same fork and trunk until perspective makes the fork
	# subpixel. Further out all five lobes keep their outer circumference.
	distant=faces.duplicate()
	for j in 5:
		var angle:=j*1.642+.26*sin(j*1.63)
		var center:=Vector3(cos(angle)*.257,.137+.041*sin(angle*2.81),sin(angle)*.257)
		var radius:=Vector3(.238,.167,.225)
		if j==4:
			center=Vector3(-.027,.317,.045)
			radius=Vector3(.278,.183,.249)
		else:
			# A fork connects each lower lobe to the trunk below it.
			var root:=Vector3.DOWN*.126
			var side:=(center-root).cross(Vector3.UP).normalized()
			var first:int=vertices.size()
			for i in 3:
				var turn:=TAU*i/3.
				var n:=(cos(turn)*side+sin(turn)*Vector3.UP).normalized()
				point(root+n*.023,n,Color(0.,.96,0.))
				point(center+n*.013,n,Color(0.,.71,0.))
			for i in 3:
				var a:int=first+i*2
				var b:int=first+(i*2+2)%6
				triangle(a,b,b+1,true)
				triangle(a,b+1,a+1,true)
		var base:=point(center-Vector3.UP*radius.y,Vector3.DOWN,Color(1.,.55,0.))
		var tip:=point(center+Vector3.UP*radius.y,Vector3.UP,Color.WHITE)
		# Broken, staggered contours carry the colour of whole sprays once
		# their individual leaves and twigs are smaller than a pixel.
		for h in 3:
			for i in N:
				var a:=angle+.432+TAU*i/N+.39*h
				var r:float=[.711,1.,.763][h]*rng.randf_range(.832,1.083)
				var y:float=(h-1)*.596+rng.randf_range(-.144,.118)
				var radial:=Vector3(cos(a)*r,y,sin(a)*r)
				var value:=clampf(.879+.223*y+rng.randf_range(-.137,.113),.46,1.)
				point(center+radial*radius,(radial+Vector3.UP*.19).normalized(),Color(1.,value,0.))
		# Keep three staggered contours in the middle band and the full
		# six-point equator at the horizon. Both preserve the exact tips.
		for i in N:
			var a:=base+2+i
			var b:=base+2+(i+1)%N
			distant.append_array([base,b+N,a+N,tip,a+N,b+N])
			triangle(base,b,a,true)
			triangle(tip,a+2*N,b+2*N,true)
			for h in 2:
				triangle(a,b,a+N,true)
				triangle(b,b+N,a+N,true)
				a+=N
				b+=N
		# A handful of bent, solid leaf clusters break up each contour
		# at the edge of the active ring. They reuse the lobe's contact
		# vertices and collapse to subpixel size on the distant profile.
		for i in N:
			var k:=base+2+(1+i%2)*N+i
			var n:Vector3=normals[k]
			var along:=(Vector3(n.x,0.,n.z)+Vector3.UP*rng.randf_range(-.6,.67)).normalized()
			var side:=along.cross(Vector3.UP).normalized()
			var length:=rng.randf_range(.037,.082)
			var start:Vector3=vertices[k]
			var mid:=start+along*length*.58+Vector3.UP*.019
			var face:=(n+Vector3.UP*.636).normalized()
			var a:=point(mid-side*.029,(face-side*.61).normalized(),Color(1.,.85,0.))
			var b:=point(start+along*length,face,Color(1.,1.,0.))
			var c:=point(mid+side*.026,(face+side*.61).normalized(),Color(1.,.938,0.))
			foil(faces,k,a,b)
			foil(faces,k,b,c)
	var mesh:=ArrayMesh.new()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=faces
	arrays[Mesh.ARRAY_COLOR]=colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.45:distant})
	return mesh
