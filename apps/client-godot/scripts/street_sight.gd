extends RefCounted
## Exterior openings and opaque room dividers in floor coordinates. Keep the
## same quarter-metre centres and doorway recesses as the rendered panels.
var openings:Array[Vector4]=[]
var bands:Array[Vector2]=[]
var dividers:Array[Vector4]=[]
var _pose:=Transform3D.IDENTITY
var _projection:=Projection.IDENTITY
var _frame:=Transform3D.IDENTITY
var _extent:=Vector3.ZERO
var _cached:=false
var _visible:=true

static func _band(span:Dictionary) -> Vector2:
	# Sill and lintel from tools/art/building.mjs, rounded outwards.
	if span.get("solid",false):return Vector2.ZERO
	if span.get("glass",false):return Vector2(0.,1.)
	if span.get("window",false):return Vector2(.34,.89)
	if span.get("open",false):return Vector2(0.,.89)
	return Vector2(0.,1.)

func build(view,spans:Dictionary) -> void:
	_cached=false
	openings.clear()
	bands.clear()
	dividers.clear()
	var bounds:=Vector2i(view.map_size*4.)
	for axis:Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
		var outer:=Vector2i(axis.y,axis.x)
		var end:=bounds.x if axis.x else bounds.y
		for start:Vector2i in [Vector2i.ZERO,outer*bounds]:
			# An unbuilt edge is an opening too. A glass partition is
			# transparent even when its openingType is 'solid'.
			var i:=1
			while i<end:
				var at:=start+axis*i
				i+=2
				var band:=_band(spans.get(at,{}))
				if band==Vector2.ZERO:continue
				var last:=at
				while i<end and _band(spans.get(start+axis*i,{}))==band:
					last=start+axis*i
					i+=2
				var left:float=.25+view._edge_offset(spans,at,-axis*2) if spans.has(at) else .25
				var right:float=.25+view._edge_offset(spans,last,axis*2) if spans.has(last) else .25
				var a:=Vector2(at)*.25-Vector2(axis)*left
				var b:=Vector2(last)*.25+Vector2(axis)*right
				openings.append(Vector4(a.x,a.y,b.x,b.y))
				bands.append(band)
	for at:Vector2i in spans:
		if not spans[at].solid or at.x==0 or at.y==0 or at.x==bounds.x or at.y==bounds.y:continue
		var step:Vector2i=spans[at].axis
		if spans.get(at-step,{}).get("solid",false):continue
		var last:=at
		while spans.get(last+step,{}).get("solid",false):last+=step
		var axis:=Vector2(step)*.5
		var a:Vector2=Vector2(at)*.25-axis*(.25+view._edge_offset(spans,at,-step))
		var b:Vector2=Vector2(last)*.25+axis*(.25+view._edge_offset(spans,last,step))
		dividers.append(Vector4(a.x,a.y,b.x,b.y))

func can_see(camera:Camera3D,size:Vector2,height:float) -> bool:
	var pose:=camera.get_camera_transform()
	var projection:=camera.get_camera_projection()
	var frame:=Transform3D.IDENTITY
	if camera.get_parent() is Node3D:frame=(camera.get_parent() as Node3D).global_transform
	var extent:=Vector3(size.x,height,size.y)
	if _cached and pose==_pose and projection==_projection and frame==_frame and extent==_extent:return _visible
	_cached=true
	_pose=pose
	_projection=projection
	_frame=frame
	_extent=extent
	var local:=frame.affine_inverse()
	var eye_pos:=local*pose.origin
	var eye:=Vector2(eye_pos.x,eye_pos.z)
	_visible=not Rect2(Vector2.ZERO,size).grow(-.04).has_point(eye) or eye_pos.y>height
	if _visible or openings.is_empty():return _visible
	var planes:=camera.get_frustum()
	var inside:=pose.origin-pose.basis.z*lerpf(camera.near,camera.far,.5)
	for i in planes.size():
		if planes[i].is_point_over(inside):planes[i]=-planes[i]
		planes[i]=local*planes[i]
	for i in openings.size():
		var opening:=openings[i]
		var band:=bands[i]*height
		var a:=Vector2(opening.x,opening.y)
		var axis:=Vector2(opening.z,opening.w)-a
		var lo:=0.
		var hi:=axis.length()
		axis/=hi
		# Clip the full width, including narrow slivers at the screen edge.
		for plane:Plane in planes:
			var y:=band.x if plane.normal.y>0. else band.y
			var d:=plane.distance_to(Vector3(a.x,y,a.y))-.01
			var slope:=plane.normal.x*axis.x+plane.normal.z*axis.y
			if slope>.000001:hi=minf(hi,-d/slope)
			elif slope<-.000001:lo=maxf(lo,-d/slope)
			elif d>0.:hi=lo
			if lo>=hi:break
		if lo<hi and _unblocked(eye,a,axis,lo,hi):
			_visible=true
			break
	return _visible

func _unblocked(eye:Vector2,start:Vector2,axis:Vector2,lo:float,hi:float) -> bool:
	# Project each full-height wall onto the opening and subtract its span.
	# Unlike a centre ray this retains sight through off-centre doorways.
	var normal:=axis.orthogonal()
	var depth:=(start-eye).dot(normal)
	var offset:=(start-eye).dot(axis)
	var gaps:Array[Vector2]=[Vector2(lo+offset,hi+offset)]
	for wall in dividers:
		var a:=Vector2(wall.x,wall.y)-eye
		var b:=Vector2(wall.z,wall.w)-eye
		var da:=a.dot(normal)/depth
		var db:=b.dot(normal)/depth
		if maxf(da,db)<=0. or minf(da,db)>=1.:continue
		# An axis-aligned wall crossing the eye plane has a constant
		# lateral position. Its projection extends to the edge of the view.
		var x:=a.dot(axis)/maxf(.000001,da)
		var y:=b.dot(axis)/maxf(.000001,db)
		var left:=minf(x,y)
		var right:=maxf(x,y)
		for i in range(gaps.size()-1,-1,-1):
			var gap:=gaps[i]
			if right<=gap.x or left>=gap.y:continue
			if left>gap.x:
				gaps[i].y=left
				if right<gap.y:gaps.append(Vector2(right,gap.y))
			elif right<gap.y:gaps[i].x=right
			else:gaps.remove_at(i)
		if gaps.is_empty():return false
	return true
