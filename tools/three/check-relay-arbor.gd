extends SceneTree
## Godot --headless --path apps/client-godot --script ../../tools/three/check-relay-arbor.gd
const Block=preload("res://scripts/commute_block.gd")
const Grove=Block.Grove
var failed:=false

func verify(ok:bool,label:String) -> void:
	if not ok:
		failed=true
		push_error(label)

func profile(wood:bool) -> int:
	var source:=Grove.Arbor.new()
	var mesh:=source.bark() if wood else source.crown()
	var label:="branch" if wood else "crown"
	var arrays:=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var coords:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	verify(mesh.get_surface_count()==1 and vertices.size()==coords.size(),label+" shared, mapped geometry")
	verify(source.faces.size()>source.middle.size() and source.middle.size()>source.distant.size(),label+" LODs")
	var budget:=[144,96,36] if wood else [2016,792,216]
	verify(source.faces.size()<=budget[0]*3 and source.middle.size()<=budget[1]*3 and source.distant.size()<=budget[2]*3,label+" triangle budget across LODs")
	for point in coords:
		verify(point.y>=(3. if wood else 2.),label+" uses local detail coordinates")
	for indices:PackedInt32Array in [source.faces,source.middle,source.distant]:
		verify(indices.size()%3==0,label+" triangle list")
		for i in range(0,indices.size(),3):
			var a:=vertices[indices[i]]
			var b:=vertices[indices[i+1]]
			var c:=vertices[indices[i+2]]
			var normal:=(c-a).cross(b-a)
			verify(normal.length_squared()>1e-12,label+" degenerate triangle")
			if wood:
				var outward:=(a+b+c)/3.
				if not (a.y==b.y and b.y==c.y):
					outward.y=0.
				verify(normal.dot(outward)>0.,label+" outward bark and cap winding")
			elif coords[indices[i]].x==-1.:
				verify(normal.dot(a+b+c)>0.,label+" outward winding")
			elif i%6==0:
				verify(indices[i]==indices[i+3] and indices[i+1]==indices[i+5] and indices[i+2]==indices[i+4],label+" visible on both sides")
	print(label," triangles ",source.faces.size()/3," / ",source.middle.size()/3," / ",source.distant.size()/3," bounds ",mesh.get_aabb())
	return floori(arrays[Mesh.ARRAY_INDEX].size()/3.)

func clearance(block:Block,crown_tris:int,limb_tris:int) -> void:
	var canopy:=block._foliage_mesh().get_aabb()
	var clearance_m:=INF
	var max_triangles:=0
	var min_height:=INF
	var max_height:=-INF
	# Include the tightest pruning and smallest trunk scale on each side.
	for k in 128:
		block._rng.seed=7703+k
		block._foliage.clear()
		block.branches.clear()
		var side:=1. if k%2 else -1.
		Grove.tree(block,0.,0.,1.04,"us-gulf-coast",.12,Vector2(side,0.))
		var peak:=0.
		for row in block._foliage:
			var bounds:AABB=row[0]*canopy
			peak=maxf(peak,bounds.end.y)
			clearance_m=minf(clearance_m,bounds.position.y)
		max_triangles=maxi(max_triangles,block._foliage.size()*crown_tris+block.branches.size()*limb_tris)
		min_height=minf(min_height,peak)
		max_height=maxf(max_height,peak)
	verify(clearance_m>2.,"Pruned canopies leave headroom on sidewalks")
	verify(max_height-min_height>.5,"Different tree forms even with a fixed trunk scale")
	verify(max_triangles<32000,"Avenue tree near triangle budget")
	print("Minimum sidewalk headroom %.2f m, canopy heights %.2f to %.2f m, near budget %d"%[clearance_m,min_height,max_height,max_triangles])
	for side:float in [-1.,1.]:
		block._foliage.clear()
		block.branches.clear()
		Grove.tree(block,11.47*side,1.27,1.45,"",.5,Vector2(0,1),side)
		for row in block._foliage:
			var bounds:AABB=row[0]*canopy
			if maxf(absf(bounds.position.x),absf(bounds.end.x))>14.:
				verify(bounds.position.y>=4.,"Overhanging branches keep the road clear")

func _initialize() -> void:
	for i in Grove.CROWN.size():
		var tones:Array=Grove.STREET[i] if i<3 else Grove.PALETTES[i]
		verify(Color.hex(Grove.CROWN[i])==Color(tones[2]),"Survey tint agrees with detailed tree palette %d"%i)
	var crown_tris:=profile(false)
	var limb_tris:=profile(true)
	var markers:=[]
	var survey:=Grove.Survey.new(func(pos,_span,_tint,_form):markers.append(pos))
	var rich:=Block.new()
	var started:=Time.get_ticks_usec()
	Grove.prepare()
	print("Relay trees shared preparation ms ",(Time.get_ticks_usec()-started)*.001)
	verify(rich._foliage_mesh()==Grove.canopy(),"Reuse baked profile")
	for region in ["us-mid-atlantic","ca-west","jp-east"]:
		markers.clear()
		rich.solids.clear()
		for b in [survey,rich]:
			b._rng.seed=3767
			for k in 8:
				Grove.verge(b,Vector2(k*8,10),1.,region,k%2==0)
				Grove.tree(b,-11.47,1.27,1.45,region,.5,Vector2(0,1),-1.)
		verify(markers.size()==16 and rich.solids.size()==8,region+" survey covers sign and verge trees")
		for i in rich.solids.size():
			verify(rich.solids[i].get_center().is_equal_approx(markers[i*2]),region+" preserve tree collision")
			verify(markers[i*2+1].is_equal_approx(Vector2(-11.47,1.27)),region+" preserve station planter")
		verify(survey._rng.state==rich._rng.state,region+" preserve lot randomization")
	clearance(rich,crown_tris,limb_tris)
	rich.free()
	quit(int(failed))
