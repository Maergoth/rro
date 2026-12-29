extends SceneTree
const City=preload("res://scripts/city_neighborhood.gd")
const Survey=preload("res://scripts/city_survey.gd")
const Props=preload("res://scripts/city_properties.gd")
const Tower=Props.Tower
const Street=Tower.Street
const UNIT:=AABB(-Vector3.ONE*.5,Vector3.ONE)

func _initialize() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_FACADES")))
	for project:Dictionary in data.fixtures:district(project,data.studio)
	print("Verified tower frontages")
	quit()

func district(project:Dictionary,studio:Dictionary) -> void:
	var city:=City.new()
	city.add_child(city.sun)
	city.region=project.region
	var jp:=city.region.begins_with("jp-")
	city.daylight_setup()
	assert(city.paint.shader.get_shader_uniform_list().any(func(p):return p.name=="street_exhibits"))
	var art:Texture2D=city.paint.get_shader_parameter("street_exhibits")
	var signage:Texture2D=city.paint.get_shader_parameter("street_blades")
	if jp:
		assert(art and art.get_size()==Vector2(2048,1024))
		assert(art.get_image().get_mipmap_count()==11)
		assert(signage and signage.get_size()==Vector2(1024,1024))
		assert(signage.get_image().get_mipmap_count()==10)
	else:assert(not art and not signage)
	var survey:=Survey.new()
	survey.setup({"nodes":[],"edges":[],"water":[]},{"outlets":[],"waterBeyondM":640})
	survey.frontage(project,{},40.)
	var cursor:=0
	var designs:={}
	var names:={}
	var profiles:={}
	var cases:={}
	var combinations:={}
	var faces:={}
	var boxes:=0
	var solids:=0
	for site:Dictionary in project.ordinary:
		var lot:=Props.Frontage.local_lot(site)
		var place:=city.parcels.make_place(city,lot,studio,1,false)
		place.sharedFloors=[]
		place.landing=0
		var block:=City.Block.new()
		Tower.build(block,lot,place)
		if site.address in ["6 Takada Station Avenue","18 Haruno Crossing Way","17 Shiro Way"]:
			print(site.address," driving shell ",block._boxes.size())
		var stair:Tower.Stair=block.apartments_by_id[site.id]
		for side:float in [-1.,1.]:
			var number:=block.get_node_or_null("StreetNumberLeft" if side<0. else "StreetNumberRight") as Label3D
			if not jp:
				assert(not number)
				continue
			assert(number and number.text==site.address.get_slice(" ",0))
			assert(number.position.y>2.58 and not number.double_sided)
			assert(number.basis.z.x*side*stair.facing>.99)
			assert(number.font.get_string_size(number.text,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x*number.pixel_size<.75)
		boxes+=block._boxes.size()
		solids+=block.solids.size()
		var kind:=Street.design(site.id)
		var panel:=Street.exhibit(site.id)
		designs[kind]=true
		cases[panel]=true
		combinations[Vector2i(kind,panel)]=true
		faces[Vector2i(int(site.get("lateral",false)),int(site.facing))]=true
		# Verify the survey light positions against the actual eaves in the
		# block, including the off-centre door and the quarter-turn rotation.
		while survey.paving[cursor+1].y!=-2.:cursor+=2
		var profile:=survey.paving[cursor+1]
		var axis:=survey.paving[cursor]
		cursor+=2
		var origin:=Vector2(axis.x,axis.y)
		var back:=origin.direction_to(Vector2(axis.z,axis.w))
		var entry:=stair.point(0.,Tower.FACE)
		if site.get("lateral",false):entry=Vector2(entry.y,-entry.x)
		if jp:
			assert(absf(profile.z-back.cross(entry-origin))<.004)
			assert(absf(profile.w-back.dot(entry-origin))<.004)
		else:assert(profile.w==0. and profile.z==0.)
		# The stair foot and existing 22 cm mullion end at 1.79 m.
		# Keep a clear 1.51 m lane all the way to the landing.
		var walk:=AABB(Vector3(1.80,.09,1.76),Vector3(1.51,2.08,Tower.FACE+.64-1.76))
		var displays:=0
		var portals:=0
		var blades:=0
		var liners:=0
		var mailboxes:=0
		var plinths:=0
		var lanterns:=0
		var entry_width:float=lot.width*.5-.16+(lot.centerX-stair.origin.x)*lot.facing
		for row:Array in block._boxes:
			var bounds:AABB=row[0]*UNIT
			var middle:=bounds.get_center()
			var at:=stair.local(Vector2(middle.x,middle.z))
			bounds.position=Vector3(at.x,middle.y-Tower.Facade.FLOOR,at.y)-bounds.size*.5
			assert(not walk.intersects(bounds),site.address+" blocked passage "+str(bounds))
			var tag:String=row[1]
			if tag in Street.LANTERNS:
				assert(jp and tag==Street.LANTERNS[kind])
				assert(absf(at.x)<.001 and absf(at.y-Tower.FACE)<.001)
				assert(is_equal_approx(row[0].basis.x.length(),3.13))
				assert(absf(bounds.position.y)<.001 and absf(bounds.end.y-stair.levels*Tower.H)<.001)
				assert(bounds.position.z>Tower.Stair.END+.045)
				assert(is_equal_approx(bounds.size.y/stair.levels,2.*Tower.Stair.RISE))
				lanterns+=1
			if tag in Street.PLINTHS:
				assert(jp and tag==Street.PLINTHS[kind])
				assert(bounds.position.x>3.51 and bounds.end.x<entry_width+.005)
				assert(bounds.end.z<Tower.FACE+.25 and bounds.end.y<Tower.H)
				plinths+=1
			if tag==Tower.MAIL:
				var count:=roundi(bounds.size.x/.245)
				assert(count in [1,2,3,4] and bounds.position.x>3.32)
				assert(bounds.position.y>.57 and bounds.end.y<1.86)
				mailboxes+=count
			if tag.ends_with("fe"):
				assert(absf(bounds.get_center().x)-bounds.size.x*.5>stair.HALF)
				assert(bounds.position.y>=-0.001 and bounds.end.y<=stair.levels*Tower.H+.001)
				if bounds.position.x>0.:assert(bounds.position.y>=Tower.H-.001)
				liners+=1
			if tag.ends_with(Street.LIGHTBOX):portals+=1
			if tag.right(2) in Street.PLATES:
				assert(tag.ends_with(Street.PLATES[Street.building_name(site.address)]))
				assert(bounds.position.y>=2.99 and bounds.end.y<=stair.levels*Tower.H)
				assert(bounds.end.x< -1.59 and bounds.end.z<Tower.FACE+1.58)
				var dims:Vector3=row[0].basis.get_scale().abs()
				assert(is_equal_approx(dims.y,maxf(dims.x,dims.z)*8.))
				names[tag]=true
				profiles[bounds.size.x>bounds.size.z]=true
				blades+=1
			if not tag in Street.EXHIBITS:continue
			displays+=1
			assert(tag==Street.EXHIBITS[panel])
			assert(bounds.end.x< -1.59 and bounds.end.y<Tower.H)
			assert(absf(at.x+profile.z-(profile.z-1.59-profile.x+.41)*.5)<.004)
		assert(displays==int(jp) and portals==int(jp) and blades==int(jp) and liners==2)
		assert(lanterns==int(jp))
		assert(plinths==((2 if entry_width>=5.30 else 1) if jp and entry_width>4.5 else 0))
		assert(mailboxes==(mini(stair.levels-1,20) if entry_width>4.5 else 0))
		block.free()
	if project.region=="jp-kanto":
		assert(names.size()==8 and profiles.size()==2)
		var adjacent:={}
		for i in [18,22,23,24,25]:
			adjacent[Street.building_name(str(i)+" Haruno Crossing Way")]=true
		assert(adjacent.size()==5)
		assert(designs.size()==4 and cases.size()==4 and faces.size()==4 and combinations.size()>=12)
		assert(boxes<project.ordinary.size()*425,"Excessive Tokyo street geometry")
	print(city.region," towers ",project.ordinary.size()," shell boxes ",boxes," solids ",solids," combinations ",combinations.size() if jp else 0)
	city.free()
