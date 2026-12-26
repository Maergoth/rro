extends RefCounted
## Ultra keeps a fixed anchor plus nearby work lights, wall sconces
## and daylight beams. This path never depends on hardware ray queries.
const Raster=preload("res://scripts/fixture_shadow_maps.gd")
# Reserve one stable anchor and two overlap slots. All fixed sources also
# have a cached projection separate from the moving caster budget.
const MAPS:int=Raster.ACTIVE-1
const REACH:=14.
const WORKTOP:=.88
var active:Array[SpotLight3D]=[]
var preferred:Array[SpotLight3D]=[]
var last_eye:=Vector3.INF
var last_fade_eye:=Vector3.INF
var last_gaze:=Vector3.ZERO
var last_frame:=Transform3D.IDENTITY
var last_weather:=-1
var targets:={}
var fading:=false

func clear() -> void:
	Raster.clear(active)
	preferred.clear()
	targets.clear()
	fading=false
	last_eye=Vector3.INF

# Measure to the pool at counter height. Daylight comes through the
# opening at an angle and can illuminate a surface well inside the room.
static func _pool(light:SpotLight3D) -> Vector3:
	if light.has_meta("outward"):
		var axis:Vector3=-light.basis.z
		return light.position+axis*clampf((light.position.y-WORKTOP)/maxf(.01,-axis.y),0.,light.spot_range*.83)
	return Vector3(light.position.x,WORKTOP,light.position.z)

static func _blocked(eye:Vector2,point:Vector2,dividers:Array[Vector4]) -> bool:
	for wall in dividers:
		if Geometry2D.segment_intersects_segment(eye,point,Vector2(wall.x,wall.y),Vector2(wall.z,wall.w))!=null:return true
	return false

func _select(view,frame:Transform3D,eye:Vector3,gaze:Vector3) -> void:
	last_eye=eye
	last_gaze=gaze
	last_frame=frame
	last_weather=view.weather._stamp
	var local_eye:=frame.affine_inverse()*eye
	var origin:=Vector2(local_eye.x,local_eye.z)
	preferred.clear()
	var scores:Array[float]=[]
	var ahead:SpotLight3D
	var best:=INF
	for light:SpotLight3D in view.overhead+view.weather.windows:
		if light==view.shadow_owner or not light.visible or light.light_energy<=0.:continue
		var pool:=_pool(light)
		var delta:=frame*pool-eye
		var distance:=delta.length()
		if distance>=REACH:continue
		var facing:=gaze.dot(delta)/maxf(.01,distance)
		# A nearby pool can still light the counter from behind the player.
		var keep:=active.has(light)
		if distance>2.5 and facing<(.30 if keep else .42):continue
		var retain:=.67 if keep else 1.
		var weight:=lerpf(1.,.18,smoothstep(-.2,.84,facing))
		var score:=(delta.length_squared()+.25)*weight*retain/minf(1.,light.light_energy)
		var slot:=scores.bsearch(score)
		# In a dense kitchen several hoods can otherwise take every map.
		# Keep one for a visible surface farther along the sightline.
		var depth:=distance-10.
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
	if not view.prepared_room:view.fixed_shadows.ensure(view)
	# Legacy storefronts can scale the room to the lot. Measure in world
	# metres and project only the wall intersection test into floor space.
	var frame:Transform3D=view.room.global_transform
	var eye:=observer.global_position
	var gaze:Vector3=-observer.global_basis.z
	var moved:=last_eye.distance_squared_to(eye) if frame==last_frame else INF
	# Sway at a worktop should not reshuffle the atlas. Range fades still
	# track the eye every frame, and deliberate turns reselect in place.
	var first:=not last_eye.is_finite()
	if moved>.5*.5 or last_gaze.dot(gaze)<.985 or last_weather!=view.weather._stamp:
		_select(view,frame,eye,gaze)
		fading=true
	if not fading and eye==last_fade_eye:return
	last_fade_eye=eye
	targets.clear()
	for light in preferred:
		targets[light]=.82*(1.-smoothstep(.8*REACH,REACH,eye.distance_to(frame*_pool(light))))
	fading=Raster.advance(active,preferred,targets,MAPS+Raster.OVERLAP,dt,first)
	view.fixed_shadows.follow(active)
