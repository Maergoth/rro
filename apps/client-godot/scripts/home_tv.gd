extends MeshInstance3D
## The tuner only reads the snapshots already on this client. No polling,
## off-camera video rendering or secondary 3D world for a room full of sets.
const UI=preload("res://scripts/atlas_ui.gd")
const REGIONS=preload("res://scripts/neighborhood.gd").CITIES
const NAVY:=Color("103142")
const PAPER:=Color("fff3d7")
const GOLD:=Color("ffc45a")
const GREEN:=Color("99ecce")
const SIZE:=Vector2i(768,432)
const RESCAN:=.26
var host
var feed:SubViewport
var canvas:Control
var channels:=["Weather","Reef"]
var station:=0
var spots:Array=[]
var center:Vector2
var first_frame:=0.
var seconds:=0.
var until_frame:=0.
var unseen:=0.
var connected:=false
var surveyed:=false
var roads:=preload("res://scripts/city_map_layers.gd").new()
var guide_index:=-1
var guide_roads:Array=[]
var bold:=UI.font(800)
var display:=UI.font(830,true)

func setup(owner_actions) -> void:
	host=owner_actions
	name="Screen"
	position=Vector3(0,.995,.044)
	var plane:=QuadMesh.new()
	plane.size=Vector2(1.222,.688)
	mesh=plane
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	connect_channels()
	hide()
	_process(0.)

func connect_channels() -> void:
	var current:String=channels[station]
	channels=[]
	spots.clear()
	connected=is_instance_valid(host.district)
	surveyed=connected and host.district.get("project") is Dictionary
	guide_index=-1
	if connected:
		channels.append("Weather")
		if surveyed:
			var district=host.district
			var here:=global_position
			center=Vector2(here.x,here.z)
			if not host.regional:
				var parcel:Dictionary=host.builder.draft.state.home.get("parcel",{})
				var lot:Dictionary=district.parcels.parcels.get(int(parcel.get("lot",-1)),{})
				if lot:center=Vector2(lot.sign[0],lot.sign[1])
			for walk:Dictionary in district.project.walks:
				if walk.get("restaurantId") and walk.get("built",true) and walk.access.path:
					var at:Array=walk.access.path[-1]
					spots.append({"id":walk.restaurantId,"name":walk.name,"x":at[0],"z":at[1]})
			# A single-venue itinerary may provide its room separately.
			var trip:Dictionary=district.trip
			if trip.get("restaurantId") and trip.get("room") and trip.access.path and not spots.any(func(p):return p.id==trip.restaurantId):
				var at:Array=trip.access.path[-1]
				spots.append({"id":trip.restaurantId,"name":trip.room.restaurant.name,"x":at[0],"z":at[1]})
		else:
			for place in host.district.places:
				if place.id==host.builder.draft.state.home.siteId:center=Vector2(place.x,place.z)
				elif place.kind=="restaurant":spots.append(place)
		spots.sort_custom(func(a,b):return offset(a).length_squared()<offset(b).length_squared())
		spots.resize(mini(12,spots.size()))
		if spots:channels.append("Dining")
	if host.pantry.get("recipes",[]):channels.append("Breakfast")
	channels.append("Reef")
	station=maxi(0,channels.find(current))

func offset(place:Dictionary) -> Vector2:
	return Vector2(place.x,place.z)-center

func tune(step:int) -> void:
	station=posmod(station+step,channels.size())
	first_frame=seconds
	until_frame=0.

func open_feed() -> void:
	feed=SubViewport.new()
	feed.disable_3d=true
	feed.size=SIZE
	feed.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(feed)
	canvas=Control.new()
	canvas.size=SIZE
	feed.add_child(canvas)
	canvas.draw.connect(render)
	var surface:=StandardMaterial3D.new()
	surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.albedo_texture=feed.get_texture()
	material_override=surface

func in_view() -> bool:
	if not host.view.eye_view or not host.builder.is_visible_in_tree() or not get_parent().is_visible_in_tree():return false
	var eye:Camera3D=host.builder.camera if host.regional else host.view.lens
	var ray:=global_position-eye.global_position
	if ray.length_squared()>64. or global_basis.z.dot(ray)>=0. or not eye.is_position_in_frustum(global_position):return false
	var origin:Vector3=host.view.room.to_local(eye.global_position)
	var local:Vector3=host.view.room.to_local(global_position)-origin
	return host.view._obstruction(origin,local.normalized())>local.length()

func _process(dt:float) -> void:
	seconds+=dt
	until_frame-=dt
	if until_frame>0.:return
	if not in_view():
		until_frame=RESCAN
		unseen+=RESCAN
		if unseen>2. and feed:
			hide()
			material_override=null
			feed.queue_free()
			feed=null
		return
	unseen=0.
	until_frame=.06
	if connected!=is_instance_valid(host.district) or host.pantry.has("recipes")!=channels.has("Breakfast"):
		connect_channels()
	if not feed:open_feed()
	show()
	feed.render_target_update_mode=SubViewport.UPDATE_ONCE
	canvas.queue_redraw()

func title(text:String,x:float,y:float,size:int,color:Color,width:=710.,headline:=false) -> void:
	var font:Font=display if headline else bold
	var extent:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if extent>width:size=floori(size*width/extent)
	canvas.draw_string(font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func render() -> void:
	var elapsed:=seconds-first_frame
	var index:=floori(elapsed/6.)
	match channels[station]:
		"Weather":weather()
		"Dining":dining(index%spots.size())
		"Breakfast":breakfast(host.pantry.recipes[index%host.pantry.recipes.size()])
		"Reef":reef()
	if channels[station]!="Reef" or elapsed<2.:
		canvas.draw_rect(Rect2(0,0,768,62),NAVY)
		title("CH %02d"%[station+1],28,42,26,GOLD)
		title(channels[station].to_upper(),136,42,25,PAPER)
		if connected:
			var region:String=REGIONS.get(host.district.region,"") if surveyed else host.district.hud.region
			title(region,480,42,25,GREEN,256.)

func weather() -> void:
	var sky:ShaderMaterial=host.district.exterior.sky.sky_material if surveyed else host.district.lens.environment.sky.sky_material
	var day:float=sky.get_shader_parameter("daylight")
	var cloud:float=sky.get_shader_parameter("cloud")
	var rain:float=sky.get_shader_parameter("rain")
	var zenith:Color=sky.get_shader_parameter("zenith")
	var horizon:Color=sky.get_shader_parameter("horizon")
	for i in 63:canvas.draw_rect(Rect2(0,62+i*4,768,4),zenith.lerp(horizon,i/62.))
	canvas.draw_circle(Vector2(600,158),56,PAPER.lerp(GOLD,day))
	if day<.25:
		canvas.draw_circle(Vector2(577,142),48,zenith.lerp(horizon,.29))
		for i in 28:canvas.draw_circle(Vector2(i*47%769,78+i*73%164),1.+sin(seconds+i),PAPER)
	for i in ceili(cloud*8.):
		var pt:=Vector2(fposmod(i*193.+seconds*17.,1010.)-127,107+i*57%120)
		for j in 5:canvas.draw_circle(pt+Vector2(j*33-66,-sin(j*.78)*16.),28.+sin(j*.78)*16.,horizon.lightened(.22))
	for i in 18:
		var h:=34+i*43%106
		canvas.draw_rect(Rect2(i*44,305-h,46,h+4),NAVY.lightened(.09*(i%3)))
		for j in floori(h/25.):
			canvas.draw_rect(Rect2(i*44+8,316-h+j*25,10+(i%2)*14,11),GOLD.lerp(NAVY,.68*day))
	for i in ceili(82.*rain):
		var p:=Vector2(i*73%769,80.+fposmod(i*127.+seconds*315.,227.))
		canvas.draw_line(p,p+Vector2(-3,11),Color("c0dff6"),2.)
	canvas.draw_rect(Rect2(0,304,768,128),NAVY)
	var forecast:="Rain" if rain>.015 else "Overcast" if cloud>.8 else "Partly cloudy" if cloud>.17 else "Clear skies"
	title(forecast,28,388,54,PAPER,424.,true)
	title("%d%% cloud cover"%roundi(cloud*100.),492,358,26,GREEN,255.)
	if surveyed:title("As of "+str(host.district.clock.localTime),492,397,23,PAPER)
	else:
		var hour:float=host.district.activity.hour
		title("As of %02d:%02d"%[int(hour),int(hour*60.)%60],492,397,23,PAPER)

func dining(index:int) -> void:
	var site:Dictionary=spots[index]
	var delta:=offset(site)
	canvas.draw_rect(Rect2(0,62,768,370),Color("25505e"))
	var focus:=Vector2(384,181)
	var scale_factor:=minf(1.,94./maxf(1.,delta.length()))
	var a:=focus-delta*scale_factor
	var b:=focus+delta*scale_factor
	if surveyed:
		# The guide shares the phone's real road segments. Query once per
		# six-second slide without allocating a second full terrain map.
		if guide_index!=index:
			guide_index=index
			var ground=host.district.ground
			guide_roads=roads.visible_roads({"ground":ground,"streets":ground.survey},center+delta*.5,204./scale_factor)
		canvas.draw_set_transform(a-center*2.*scale_factor,0.,Vector2.ONE*2.*scale_factor)
		for layer in guide_roads.size():
			if guide_roads[layer]:
				canvas.draw_multiline(guide_roads[layer],Color("487782") if layer==0 else Color("8bb2b2"),(1. if layer==0 else 2.)/scale_factor)
		canvas.draw_set_transform(Vector2.ZERO)
	else:
		# The street grid passes through multiples of 40 m. Draw only major
		# roads as the camera pulls back for a restaurant across the district.
		var pitch:=80.*scale_factor
		while pitch<36.:pitch*=2.
		var origin:=a-center*(2.*scale_factor)
		var extent:Vector2=host.district.extent*(2.*scale_factor)
		var clip:=Rect2(origin,extent).intersection(Rect2(0,62,768,238))
		var x:=clip.position.x+fposmod(origin.x-clip.position.x,pitch)
		var y:=clip.position.y+fposmod(origin.y-clip.position.y,pitch)
		while x<clip.end.x:
			canvas.draw_line(Vector2(x,clip.position.y),Vector2(x,clip.end.y),NAVY,6.)
			x+=pitch
		while y<clip.end.y:
			canvas.draw_line(Vector2(clip.position.x,y),Vector2(clip.end.x,y),NAVY,6.)
			y+=pitch
	canvas.draw_dashed_line(a,b,Color("fed489"),4.,10.)
	for place in spots:
		var pt:=a+offset(place)*(scale_factor*2.)
		if Rect2(10,77,748,213).has_point(pt):canvas.draw_circle(pt,6,GREEN)
	canvas.draw_circle(a,12,PAPER)
	canvas.draw_circle(a,6,NAVY)
	canvas.draw_circle(b,27.+8.*sin(seconds*4.),Color("ffc45a59"))
	canvas.draw_circle(b,16,GOLD)
	canvas.draw_circle(b,6,NAVY)
	canvas.draw_rect(Rect2(0,300,768,132),NAVY)
	title(site.name,28,363,48,PAPER,706.,true)
	title("%d m from home   ·   %d / %d"%[roundi(delta.length()),index+1,spots.size()],28,406,25,GREEN)

func breakfast(recipe:Dictionary) -> void:
	canvas.draw_rect(Rect2(0,62,768,370),Color("6b3934"))
	title(recipe.name,32,154,51,PAPER,410.,true)
	var row:=0
	for ingredient in recipe.uses:
		var label:String=ingredient
		for item in host.pantry.catalog:
			if item.key==ingredient:label=item.name
		var stocked:bool=host.pantry.lots.any(func(lot):return lot.key==ingredient)
		canvas.draw_circle(Vector2(47,206+row*43),9,GREEN if stocked else GOLD)
		title(label if stocked else label+"  ·  Buy",69,215+row*43,26,PAPER,328.)
		row+=1
	title("Base   +%d rested XP"%recipe.xp,32,396,25,GOLD)
	var at:=Vector2(587,252)
	canvas.draw_circle(at+Vector2(0,12),142,Color("472724"))
	canvas.draw_circle(at,142,PAPER)
	canvas.draw_arc(at,132,0,TAU,72,Color("308583"),5.,true)
	canvas.draw_circle(at,111,Color("e7d3b7"))
	var food:=at+Vector2.RIGHT.rotated(seconds)*4.
	if recipe.id=="omelet":
		for i in 4:
			var garnish:=food+Vector2(46*cos(i*1.3),-54+i*9)
			canvas.draw_circle(garnish,18,Color("be4332"))
			canvas.draw_circle(garnish-Vector2(3,5),5,Color("ed9674"))
		canvas.draw_arc(food,51,-.4,PI-.4,40,Color("eda238"),99.,true)
		canvas.draw_arc(food-Vector2(0,8),51,-.4,PI-.4,40,Color("ffd14d"),99.,true)
		for i in 12:canvas.draw_circle(food+Vector2(i*17%137-62,19+i*11%41),5,Color("4f8652"))
	elif recipe.id=="cakes":
		for i in 3:
			canvas.draw_circle(food-Vector2(0,i*12),85,Color("a75931"))
			canvas.draw_circle(food-Vector2(0,i*12+6),85,Color("e9a450"))
		canvas.draw_rect(Rect2(food-Vector2(21,47),Vector2(42,34)),GOLD)
		for i in 9:canvas.draw_circle(food+Vector2(sin(1.2*i)*62,i*13-64),10,Color("465281") if i%2 else Color("ae433c"))
	elif recipe.id=="toast":
		for i in 3:canvas.draw_rect(Rect2(food+Vector2(-81+i*22,-52-i*11),Vector2(119,142)),Color("c86c3e").lightened(i*.12))
		for i in 5:canvas.draw_circle(food+Vector2(i*24-44,-20),16,Color("ac5426"))
		canvas.draw_rect(Rect2(food-Vector2(21,35),Vector2(42,34)),GOLD)
	else:
		for i in 45:
			var bite:=food+Vector2.RIGHT.rotated(i*2.4)*sqrt(i)*13.
			canvas.draw_circle(bite,21,[Color("587c39"),Color("a44026"),Color("955433")][i%3])
			canvas.draw_circle(bite+Vector2(0,-5),16,[Color("81a647"),Color("ed6145"),Color("b66d48")][i%3])

func reef() -> void:
	for i in 72:canvas.draw_rect(Rect2(0,i*6,768,6),Color("209aa4").lerp(Color("132953"),i/72.))
	for i in 29:
		var x:=float(i*89%778)
		var h:=64+i*31%107
		var line:=PackedVector2Array()
		for j in 10:line.append(Vector2(x+sin(seconds*1.25+i+j*.53)*j*1.7,436-h*j*.11))
		canvas.draw_polyline(line,Color("13635f") if i%2 else Color("2c9584"),11.,true)
		var bubble:=Vector2(x+sin(seconds+i)*9.,436.-fposmod(seconds*47.+i*317.,453.))
		canvas.draw_arc(bubble,3.+i%5,0,TAU,16,Color("92e3ec83"),1.6,true)
	for i in 8:
		var dir:=1. if i%2 else -1.
		var at:=Vector2(fposmod(i*347.+seconds*dir*(42.+i*6.),1010.)-120.,68+i*43%247+22*sin(seconds*1.5+i))
		var size:=.5+.11*i
		canvas.draw_set_transform(at,.11*sin(seconds*3.+i),Vector2(size*dir,size*.68))
		var tint:Color=[GOLD,Color("f48568"),GREEN][i%3]
		var tail:=sin(seconds*8.+i)*8.
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-29,0),Vector2(-66,tail-27),Vector2(-62,tail+25)]),tint.darkened(.15))
		canvas.draw_circle(Vector2.ZERO,43,tint)
		canvas.draw_arc(Vector2(-62,0),60,-.67,.67,28,PAPER,12.,true)
		canvas.draw_circle(Vector2(21,-7),8,NAVY)
		canvas.draw_circle(Vector2(23,-10),3,PAPER)
	canvas.draw_set_transform(Vector2.ZERO)
