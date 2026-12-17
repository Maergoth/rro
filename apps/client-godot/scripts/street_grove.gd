extends RefCounted
## All foliage on a block still shares one MultiMesh. Irregular lobes, a
## shaded underside and taller centres give each species a distinct profile.
static var leaf:Mesh
const PALETTES:=[
	["345845","437451","578b56","7ca550","a0bb5c"],
	["284741","326358","397562","518c6a","7ca962"],
	["3c553c","5c7945","779248","96ad53","b6c764"],
	["643e4f","a85b78","d87e8d","e698a2","ffc4b8"],
	["773e31","a45128","c9612f","df8839","ffb650"],
]

static func cluster() -> Mesh:
	if leaf:return leaf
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
	leaf=st.commit()
	return leaf

static func palette(district:String,rng:RandomNumberGenerator) -> Array:
	if district.begins_with("jp-") and rng.randf()<.45:return PALETTES[3]
	if district.begins_with("ca-") and rng.randf()<.43:return PALETTES[4]
	return PALETTES[rng.randi_range(0,2)]

static func branch(block,a:Vector3,b:Vector3,r:float,bark:String) -> void:
	var arm:=b-a
	var axes:=Basis(Quaternion(Vector3.UP,arm.normalized()))*Basis.from_scale(Vector3(r,arm.length()+.07,r*.91))
	block._boxes.append([Transform3D(axes,(a+b)*.5),bark])

static func tree(block,x:float,z:float,scale:float,district:String,bed:=0.) -> void:
	var rng:RandomNumberGenerator=block._rng
	var colors:=palette(district,rng)
	var base:=Vector3(x,bed,z)
	var narrow:=bed>.5 # Raised beds sit beside the showroom canopy.
	var turn:=rng.randf()*TAU
	var lean:=Vector3(cos(turn),0.,sin(turn))*(.044 if narrow else .16)
	var fork:=base+(lean+Vector3.UP*1.89)*scale
	var thick:=.212*scale
	var bark:String=block._pick(["644638","715543","74523d","57463b"])
	branch(block,base,fork,thick,bark)
	branch(block,base,base+Vector3.UP*scale*.41,thick*1.36,"483931")
	if narrow or colors==PALETTES[1] and rng.randf()<.58:
		# A columnar evergreen with broad, tiered lower boughs.
		branch(block,fork,fork+Vector3.UP*(2.68*scale),thick*.54,bark)
		for i in 5:
			var w:=(1.03-i*.118 if narrow else 2.37-i*.319)*scale
			var p:=fork+Vector3.UP*(.53+i*.542)*scale
			block._crown(p.x,p.y,p.z,w,scale*(1.32+i*.073),w*(1.56 if narrow else .88),colors[i])
		return
	var spread:=rng.randf_range(.86,1.26)*scale
	var high:=fork+(Vector3.UP*rng.randf_range(1.74,2.37)-lean)*scale
	branch(block,fork,high,thick*.67,bark)
	for j in 4:
		var angle:=turn+TAU*j/4.
		var ray:=Vector3(cos(angle),0.,sin(angle))
		var joint:=fork+Vector3.UP*(.26+j*.143)*scale
		var end:=joint+ray*spread+Vector3.UP*rng.randf_range(.53,1.05)*scale
		branch(block,fork.lerp(joint,.77),end,thick*.467,bark)
		var span:=rng.randf_range(1.42,1.91)*spread
		block._crown(end.x,end.y,end.z,span,span*.77,span*.89,colors[1+j%2])
		var bud:=end+Vector3.UP*span*.28+ray*span*.14
		block._crown(bud.x,bud.y,bud.z,span*.71,span*.57,span*.73,colors[2+j%2])
	block._crown(high.x,high.y,high.z,spread*2.28,scale*2.19,spread*2.12,colors[3])
	block._crown(high.x-.22*spread,high.y+.75*scale,high.z+.28*spread,spread*1.27,scale*.91,spread*1.45,colors[4])
