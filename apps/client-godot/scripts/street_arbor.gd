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
