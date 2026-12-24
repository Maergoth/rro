extends RefCounted
## Ultra keeps one fixed restaurant light and shares three raster maps
## between work under the player's hands and the view down the aisle.
const MAPS:=3
const REACH:=14.
const WORKTOP:=.88
var active:Array[SpotLight3D]=[]
var preferred:Array[SpotLight3D]=[]
var last_eye:=Vector3.INF
var last_gaze:=Vector3.ZERO
var last_frame:=Transform3D.IDENTITY

func clear() -> void:
	for light in active:
		light.shadow_enabled=false
		light.shadow_opacity=1.
	active.clear()
	preferred.clear()
	last_eye=Vector3.INF

# These are all downlights. Measure from the camera to the centre of
# each pool at counter height, in the same frame as the room dividers.
static func _pool(light:SpotLight3D) -> Vector3:
	return Vector3(light.position.x,WORKTOP,light.position.z)

static func _blocked(eye:Vector2,point:Vector2,dividers:Array[Vector4]) -> bool:
	for wall in dividers:
		if Geometry2D.segment_intersects_segment(eye,point,Vector2(wall.x,wall.y),Vector2(wall.z,wall.w))!=null:return true
	return false

func _select(view,frame:Transform3D,eye:Vector3,gaze:Vector3) -> void:
	last_eye=eye
	last_gaze=gaze
	last_frame=frame
	var local_eye:=frame.affine_inverse()*eye
	var origin:=Vector2(local_eye.x,local_eye.z)
	preferred.clear()
	var scores:Array[float]=[]
	var ahead:SpotLight3D
	var best:=INF
	for light:SpotLight3D in view.shadow_candidates:
		if light==view.shadow_owner or not light.visible or light.light_energy<=0.:continue
		var pool:=_pool(light)
		var delta:=frame*pool-eye
		var distance:=delta.length()
		if distance>=REACH:continue
		var facing:=gaze.dot(delta)/maxf(.01,distance)
		# A nearby pool can still light the counter from behind the player.
		if distance>2.5 and facing<.42:continue
		var retain:=.8 if active.has(light) else 1.
		var weight:=lerpf(1.,.18,smoothstep(-.2,.84,facing))
		var score:=(delta.length_squared()+.25)*weight*retain
		var slot:=scores.bsearch(score)
		# In a dense kitchen several hoods can otherwise take every map.
		# Keep one for a visible surface farther along the sightline.
		var depth:=distance-8.
		var forward:=(1.+12.*(1.-facing)+.025*depth*depth)*retain if facing>.72 and distance>4. else INF
		if slot>=MAPS and forward>=best:continue
		if _blocked(origin,Vector2(pool.x,pool.z),view.street_sight.dividers):continue
		if forward<best:
			best=forward
			ahead=light
		if slot>=MAPS:continue
		scores.insert(slot,score)
		preferred.insert(slot,light)
		if scores.size()>MAPS:
			scores.pop_back()
			preferred.pop_back()
	if ahead and not preferred.has(ahead):preferred[MAPS-1]=ahead

func update(view,observer:Camera3D,dt:float) -> void:
	if not view.shadow_owner or not view.eye_view or not observer.is_inside_tree():return
	# Legacy storefronts can scale the room to the lot. Measure in world
	# metres and project only the wall intersection test into floor space.
	var frame:Transform3D=view.room.global_transform
	var eye:=observer.global_position
	var gaze:Vector3=-observer.global_basis.z
	var moved:=last_eye.distance_squared_to(eye) if frame==last_frame else INF
	if moved>.04 or last_gaze.dot(gaze)<.996:_select(view,frame,eye,gaze)
	# Snap on first entry or a camera cut. During a walk, fade out an
	# outgoing map before assigning its slot so the cap holds mid-turn.
	var step:=1. if moved>9. else dt*4.
	for i in range(active.size()-1,-1,-1):
		var light:=active[i]
		if preferred.has(light):continue
		light.shadow_opacity=move_toward(light.shadow_opacity,0.,step)
		if light.shadow_opacity<=0.:
			light.shadow_enabled=false
			light.shadow_opacity=1.
			active.remove_at(i)
	for light in preferred:
		if not active.has(light):
			if active.size()>=MAPS:continue
			active.append(light)
			light.shadow_opacity=0.
			light.shadow_enabled=true
		var target:=.82*(1.-smoothstep(.8*REACH,REACH,eye.distance_to(frame*_pool(light))))
		if not is_equal_approx(light.shadow_opacity,target):
			light.shadow_opacity=move_toward(light.shadow_opacity,target,step)
