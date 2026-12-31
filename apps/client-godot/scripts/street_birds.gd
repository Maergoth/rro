extends Node3D
const Animal=preload("res://scripts/street_animals.gd")
# A short flyover between long quiet intervals. No particles, independent
# cameras, physics bodies or network entities. Each bird banks into the turn.

const Tower=preload("res://scripts/city_tower.gd")
var pass_id:=-1
var origin:Vector2
var forward:Vector2
var altitude:float

# Survey only on a new flyover. Include the starting property which
# is omitted from ordinary sidewalk origins.
func clear_roofs(street) -> void:
	var tile:=Vector2i((origin/160.).floor())
	var nearby:Array=[street.trip.unit]
	for z in range(tile.y-1,tile.y+2):
		for x in range(tile.x-1,tile.x+2):
			nearby.append_array(street.origins.get(Vector2i(x,z),[]))
	for lot:Dictionary in nearby:
		if not lot.has("centerX") or int(lot.get("stories",0))<4:continue
		var center:=Vector2(lot.centerX,lot.centerZ)
		var delta:=center-origin
		var margin:=.5*Vector2(lot.width,lot.depth).length()
		if absf(forward.dot(delta))>96.+margin or absf(forward.cross(delta))>16.+margin:continue
		altitude=maxf(altitude,street.ground.height_at(center)+float(lot.stories)*Tower.H+6.)

func fly(now:float,at:Vector2,level:float,street=null) -> void:
	var cycle:=floori(now/64.)
	var t:=fposmod(now,64.)
	if t>14.:
		visible=false
		return
	if cycle!=pass_id:
		pass_id=cycle
		origin=at
		forward=Vector2.from_angle(float(hash(cycle)%628)*.01)
		altitude=level+23.+float(hash(cycle+1)%16)
		if street:clear_roofs(street)
		for i in range(get_child_count(),5):
			var bird:=Animal.form("swift",[[Vector3.ZERO,Vector3(.062,.062,.21),"394457"],
				[Vector3(0.,-.027,.054),Vector3(.057,.045,.134),"ded6b8"],
				[Vector3(0.,.012,.17),Vector3(.063,.067,.076),"34354a"]])
			bird.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(bird)
			for s in [-1.,1.]:
				var wing:=Animal.form("wing"+str(s),[[Vector3(.16*s,0.,-.032),Vector3(.183,.027,.1),"505969"],
					[Vector3(.384*s,.011,-.116),Vector3(.158,.02,.069),"282d43",-.099*s]])
				wing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bird.add_child(wing)
	visible=true
	for i in get_child_count():
		var bird:MeshInstance3D=get_child(i)
		bird.visible=i<2+hash(cycle+3)%4
		if not bird.visible:continue
		var fade:=1.-smoothstep(0.,1.2,t)*(1.-smoothstep(12.8,14.,t))
		if bird.transparency!=fade:
			bird.transparency=fade
			for wing:MeshInstance3D in bird.get_children():wing.transparency=fade
		var bend:=sin(t*.57+i*.18)
		var along:=(t-7.)*12.-float(i)*1.84
		var point:=origin+forward*along+forward.orthogonal()*(5.*bend+2.1*(i%2*2-1)*i)
		bird.position=Vector3(point.x,altitude+.47*i+sin(t*1.34+i),point.y)
		bird.rotation=Vector3(.08*cos(t*1.34+i),atan2(forward.x,forward.y)+.22*cos(t*.57+i*.18),-.28*bend)
		var stroke:=.14+.66*sin(t*24.+i)*smoothstep(-.12,.47,sin(t*1.7+i))
		bird.get_child(0).rotation.z=-stroke
		bird.get_child(1).rotation.z=stroke
