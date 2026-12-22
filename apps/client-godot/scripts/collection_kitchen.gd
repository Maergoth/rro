extends RefCounted
## Each design is baked once by HomeFurniture. Everything is fixture-local,
## including the open sink well and the nozzle for the existing water effect.
const Water=preload("res://scripts/home_water.gd")
const NAVY:="214b66"
const OAK:="e5ba83"
const IVORY:="fff2d6"
const HONEY:="cc8644"
const SAGE:="719973"
const WALNUT:="77432f"
const OCHRE:="e4a23d"
const TEAL:="196969"
const IRON:="26343d"
const STEEL:="a9c1c8"
const SADDLE:="ac5839"
const INK:="383142"
const BLUSH:="e9a8ac"
const ASH:="edd3a9"
const PLUM:="552b58"
const GOLD:="e5b456"
const INDIGO:="354a84"
const SILVER:="c0deea"
const CYAN:="83e0ec"
const CLAY:="b6503e"
const JADE:="128683"
const BRASS:="dca05b"
const CHALK:="f9f8ee"
const FRONT:=Vector3(PI*.5,0,0)
const ACROSS:=Vector3(0,0,PI*.5)
const CASES:={"harbor":NAVY,"orchard":"47674f","metro":WALNUT,"foundry":IRON,
	"sakura":INK,"royale":"351837","glacier":INDIGO,"solstice":"813a32"}
const EDGES:={"harbor":NAVY,"orchard":"925129","metro":OCHRE,"foundry":"526872",
	"sakura":INK,"royale":GOLD,"glacier":CYAN,"solstice":BRASS}
const SLABS:={"metro":"e0e5cc","foundry":STEEL,"sakura":"514654",
	"royale":"f5e4d0","glacier":"def5f8","solstice":"eed2a0"}
const WELL:=Vector2(.59,.33)

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	var suite:=id.get_slice("-",0)
	match id.get_slice("-",1):
		"counter","sink","island":
			# Restore the placement margin on mating edges. Adjacent tops
			# share a 1 mm seam and the original maple counter's .875 height.
			_kitchen(art,suite,w+.043,d,id.ends_with("-sink"),id.ends_with("-island"))
		"vanity","stand":_vanity(art,suite,w,d)
		"trestle":_trestle(art,w,d)
		"oval":_oval(art,w,d)
		"banquet":_banquet(art,w,d)
		"facet":_octagon(art,w)
		"bistro":_tulip(art,w)
		"trunk":_trunk(art,w,d)
		"trolley":_trolley(art,w,d)
		"kotatsu":_kotatsu(art,w)
		"sun":_sundial(art,w)
		"table":_sling(art,w,d)

static func _beam(art,a:Vector3,b:Vector3,radius:float,tint:String,shape:="box") -> void:
	var span:=b-a
	var rotation:=Basis(Quaternion(Vector3.UP,span.normalized())).get_euler()
	art._part(shape,(a+b)*.5,Vector3(radius,span.length()*.5,radius),tint,rotation)

# Inlays on a vertical panel, or a horizontal tabletop. Keep the same
# clockwise winding when the panel is on the back of a freestanding island.
static func _triangle(art,a:Vector3,b:Vector3,c:Vector3,tint:String,outside:Vector3) -> void:
	var normal:=(c-a).cross(b-a).normalized()
	var flip:=normal.dot(outside)<0.
	art.surface.set_color(Color(tint))
	art.surface.set_normal(-normal if flip else normal)
	art.surface.add_vertex(a)
	art.surface.add_vertex(c if flip else b)
	art.surface.add_vertex(b if flip else c)

# Cut stone, flared legs and the four stitched panels of the kotatsu quilt.
# Profile components are lower/upper half-widths and elevations.
static func _facet_band(art,bottom:Vector2,top:Vector2,segments:int,colors:Array) -> void:
	var radius:=1./cos(PI/segments)
	for i in segments:
		var a:=Vector3.RIGHT.rotated(Vector3.UP,(i-.5)*TAU/segments)*radius
		var b:=Vector3.RIGHT.rotated(Vector3.UP,(i+.5)*TAU/segments)*radius
		var p:=a*bottom.x+Vector3.UP*bottom.y
		var q:=b*bottom.x+Vector3.UP*bottom.y
		var r:=a*top.x+Vector3.UP*top.y
		var s:=b*top.x+Vector3.UP*top.y
		var shade:String=colors[i%colors.size()]
		_triangle(art,p,r,s,shade,a+b)
		_triangle(art,p,s,q,shade,a+b)

static func _knob(art,at:Vector3,tint:String) -> void:
	var along:=Vector3.BACK*signf(at.z)
	art._part("button",at+along*.009,Vector3(.012,.009,.012),BRASS,FRONT)
	art._part("bowl",at+along*.022,Vector3(.023,.009,.023),tint,FRONT*signf(at.z))
	art._part("button",at+along*.031,Vector3(.012,.003,.012),BRASS,FRONT)

static func _sunburst(art,at:Vector3,radius:float,count:int,tint:String) -> void:
	var away:=Vector3.BACK*signf(at.z)
	for j in count:
		var axis:=Vector3.RIGHT.rotated(Vector3.BACK,(j+.5)*PI/count)
		var offset:=Vector3(-axis.y,axis.x,0)*radius*.075
		_triangle(art,at+axis*radius*.27+offset,at+axis*radius*.27-offset,at+axis*radius,tint,away)
	art._part("disk",at+away*.002,Vector3(radius*.26,.004,radius*.26),tint,FRONT)

static func _fan(art,at:Vector3,width:float,height:float) -> void:
	var away:=Vector3.BACK*signf(at.z)
	for i in range(-3,4):
		var rise:=height*(1.-.054*absi(i))
		var centre:=at+Vector3(i*width*.137,rise,0)
		var edge:=Vector3(width*.057,-height*.047,0)
		var opposite:=Vector3(-edge.x,edge.y,0)
		_triangle(art,at,centre+edge,centre,GOLD,away)
		_triangle(art,at,centre,centre+opposite,"ffd791",away)
	art._box(at+away*.003,Vector3(.065,.065,.009),GOLD,Vector3(0,0,PI*.25))

# z is the outer surface of the door. Its pulls and trim have a further
# 35 mm of clearance, even on both sides of an island.
static func _panel(art,suite:String,x:float,y:float,z:float,w:float,h:float) -> void:
	var p:=Vector3(x,y,z)
	var away:=Vector3.BACK*signf(z)
	var hand:=-signf(x)
	art._box(p-away*.012,Vector3(w,h,.024),CASES[suite])
	match suite:
		"harbor":
			art._box(p+away*.002,Vector3(w-.044,h-.048,.009),"376384")
			for j in 3:
				art._box(p+Vector3.UP*(h*.248+j*.033)+away*.007,Vector3(w-.044,.014 if j==1 else .029,.003),IVORY if j!=1 else OAK)
			var pull:=p+Vector3(w*.322*hand,h*.094,0)+away*.017
			art._part("ring",pull,Vector3(.04,.027,.04),BRASS,FRONT)
			art._part("button",pull+Vector3.UP*.037,Vector3(.016,.014,.016),GOLD,FRONT)
		"orchard":
			var bay:=(w-.063)/5.
			for i in 5:
				art._box(p+Vector3.RIGHT*((i-2)*bay)+away*.002,Vector3(bay-.006,h-.068,.009),SAGE)
			for s in [-1.,1.]:
				art._box(p+Vector3.UP*(h*.5-.019)*s+away*.006,Vector3(w,.038,.015),"9eb790")
				art._box(p+Vector3.RIGHT*(w*.5-.017)*s+away*.005,Vector3(.034,h-.076,.016),"9eb790")
			for slope:float in ([-1.,1.] if hand==0. else [hand]):
				var diagonal:=Vector3((w*.5-.042)*slope,h*.5-.047,0)
				_beam(art,p+away*.01-diagonal,p+away*.01+diagonal,.014,"b1c69b")
			_knob(art,p+Vector3(hand*w*.256,h*.333,0),IVORY)
		"metro":
			art._box(p+away*.002,Vector3(w-.018,h-.021,.014),TEAL)
			var latch:=p+Vector3(hand*(w*.5-.08),h*.26,0)+away*.018
			art._box(latch,Vector3(.088,.088,.024),OCHRE,Vector3(0,0,PI*.25))
			art._box(latch+away*.012,Vector3(.036,.036,.005),WALNUT,Vector3(0,0,PI*.25))
		"foundry":
			art._box(p+away*.002,Vector3(w-.044,h-.042,.008),"42575d")
			for j in 4:
				art._box(p+Vector3.UP*(-h*.299+.04*j)+away*.008,Vector3(w*.64,.021,.025),IRON,Vector3(.49*signf(z),0,0))
			for a in [-1.,1.]:
				for b in [-1.,1.]:
					art._part("button",p+Vector3(a*(w*.5-.047),b*(h*.5-.049),0)+away*.008,Vector3(.011,.006,.011),STEEL,FRONT)
			var loop:=p+Vector3.UP*h*.267
			art._box(loop+away*.025,Vector3(.162,.032,.012),SADDLE)
			for s in [-1.,1.]:
				art._box(loop+Vector3.RIGHT*.079*s+away*.017,Vector3(.016,.033,.027),SADDLE)
				art._part("button",loop+Vector3.RIGHT*.073*s+away*.03,Vector3(.008,.004,.008),STEEL,FRONT)
		"sakura":
			art._box(p+away*.003,Vector3(w-.05,h-.046,.007),BLUSH)
			for j in 5:
				art._box(p+Vector3.RIGHT*(w-.058)*.25*(j-2)+away*.009,Vector3(.012,h-.045,.011),ASH)
			for j in 4:
				art._box(p+Vector3.UP*(h-.051)/3.*(j-1.5)+away*.008,Vector3(w-.05,.014,.01),ASH)
			art._box(p+Vector3.RIGHT*hand*(w*.25-.013)+away*.021,Vector3(.021,h*.32,.021),INK)
		"royale":
			art._box(p+away*.003,Vector3(w-.044,h-.04,.009),GOLD)
			art._box(p+away*.008,Vector3(w-.066,h-.062,.007),PLUM)
			_fan(art,p-Vector3.UP*h*.319+away*.013,w-.082,h*.65)
			art._part("button",p+Vector3.UP*h*.378+away*.022,Vector3(.025,.011,.025),GOLD,FRONT)
		"glacier":
			# A raised peak catches light across four differently cut planes.
			var peak:=p+Vector3(hand*w*.22,h*.13,0)+away*.027
			var corners:=[Vector3(-1,1,0),Vector3(1,1,0),Vector3(1,-1,0),Vector3(-1,-1,0)]
			var half:=Vector3(w*.5-.016,h*.5-.014,0)
			for i in 4:
				_triangle(art,peak,p+corners[i]*half,p+corners[(i+1)%4]*half,[SILVER,"5185b2","5364a8","7cbccf"][i],away)
			# A folded aluminium finger pull with recessed end caps.
			var grip:=p+Vector3.UP*(h*.5-.031)+away*.022
			art._joint(grip,Vector3(w-.03,.018,.029),CYAN,.005)
			for s in [-1.,1.]:
				art._joint(grip+Vector3.RIGHT*(w*.5-.034)*s-away*.012,Vector3(.038,.028,.04),SILVER,.006)
		"solstice":
			art._box(p+away*.003,Vector3(w-.027,h-.029,.01),CLAY)
			art._box(p+away*.009,Vector3(w-.082,h-.084,.009),JADE)
			_sunburst(art,p-Vector3.UP*h*.119+away*.015,minf(h*.41,w*.39),9,GOLD)
			_knob(art,p+Vector3.UP*h*.345,BRASS)

static func _layer(art,w:float,d:float,opening:Vector2,y:float,h:float,shade:String) -> void:
	if opening==Vector2.ZERO:art._joint(Vector3.UP*y,Vector3(w,h,d),shade,.004)
	else:art._counter_frame(y,Vector2(w,d),opening,h,shade)

static func _top(art,suite:String,w:float,d:float,hole:Vector2) -> void:
	_layer(art,w-.018,d-.018,hole,.826,.018,CASES[suite])
	_layer(art,w-.005,d-.005,hole,.837,.01,EDGES[suite])
	if suite in ["harbor","orchard"]:
		var shades:Array=["c79062","e5ba83","f1c993","dbad76",OAK] if suite=="harbor" else ["c57c43","e1a15c","d38b46","b87038","db9952"]
		# Use the same board widths on both sides of a counter-to-sink joint.
		var centre:=WELL.y if d<.5 else d*9./11.
		var boards:=4 if d<.5 else 9
		for s in [-1.,1.]:
			art._box(Vector3(0,.858,s*(d+centre)*.25),Vector3(w,.034,(d-centre)*.5),shades[0 if s<0 else 1])
		for j in boards:
			var z:=centre*((j+.5)/boards-.5)
			var shade:String=shades[(j+1)%5]
			if hole==Vector2.ZERO:
				art._box(Vector3(0,.858,z),Vector3(w,.034,centre/boards),shade)
			else:
				for s in [-1.,1.]:
					art._box(Vector3(s*(w+hole.x)*.25,.858,z),Vector3((w-hole.x)*.5,.034,centre/boards),shade)
		return
	_layer(art,w,d-.005 if suite=="foundry" else d,hole,.858,.034,SLABS[suite])
	if suite=="solstice":
		# Geometric border in the clay tiles, clear of the plate and faucet.
		var count:=roundi(w/.1)
		for i in count:
			var x:=w*((i+.5)/count-.5)
			for s in [-1.,1.]:
				if hole!=Vector2.ZERO and s<0. and absf(x)<.22:continue
				art._box(Vector3(x,.8755,s*(d*.5-.032)),Vector3(.034,.001,.034),JADE if i%2 else CLAY,Vector3(0,PI*.25,0))
	elif suite=="foundry":
		for s in [-1.,1.]:
			art._box(Vector3(0,.861,s*(d*.5-.005)),Vector3(w-.006,.012,.01),IRON)
	elif suite=="royale":
		for s in [-1.,1.]:
			art._box(Vector3(0,.8755,s*(d*.5-.011)),Vector3(w,.001,.008),GOLD)

static func _splayed_legs(art,w:float,d:float,h:float) -> void:
	for a in [-1.,1.]:
		for b in [-1.,1.]:
			var foot:=Vector3(a*(w*.5-.06),.025,b*(d*.5-.055))
			var neck:=Vector3(a*(w*.5-.13),h,b*(d*.5-.096))
			_beam(art,foot,neck,.038,WALNUT,"bowl")
			art._part("button",foot,Vector3(.029,.025,.029),OCHRE)

static func _kitchen(art,suite:String,w:float,d:float,sink:bool,island:bool) -> void:
	var opening:=WELL if sink else Vector2.ZERO
	_top(art,suite,w,d,opening)
	if island and suite=="foundry":
		_steel_rack(art,w,d)
		return
	var bottom:=.09
	var stock:String=CASES[suite]
	var width:=w-.043
	if suite=="metro":
		bottom=.178
		_splayed_legs(art,w,d,.21)
	elif suite=="foundry" or suite=="sakura":
		bottom=.136
		for s in [-1.,1.]:
			art._box(Vector3(s*(w*.5-.092),.068,0),Vector3(.074,.136,d-.095),stock)
			art._box(Vector3(s*(w*.5-.092),.038,0),Vector3(.079,.026,d-.09),STEEL if suite=="foundry" else ASH)
	elif island and suite=="harbor":
		# Breakfast overhang with a low slatted rack between the end posts.
		width=w-.54
		for a in [-1.,1.]:
			var x:float=(w*.5-.078)*a
			for b in [-1.,1.]:
				art._part("button",Vector3(x,.409,b*(d*.5-.079)),Vector3(.046,.409,.046),NAVY)
				for y in [.065,.194,.773]:
					art._part("button",Vector3(x,y,b*(d*.5-.079)),Vector3(.051,.018,.051),OAK)
			for i in 8:
				art._box(Vector3(a*(width*.5+.11),.145,(i-3.5)*.113),Vector3(.233,.036,.092),OAK)
			art._box(Vector3(x,.114,0),Vector3(.066,.057,d-.113),NAVY)
		art._box(Vector3.UP*.047,Vector3(width-.1,.094,d-.192),NAVY)
	else:
		art._box(Vector3.UP*.046,Vector3(width-.088,.092,d-.202),stock)
		art._box(Vector3.UP*.067,Vector3(width-.078,.021,d-.19),EDGES[suite])
	# The body ends below the drain. Only the thin frame above it has a hole.
	art._box(Vector3.UP*((bottom+.723)*.5),Vector3(width,.723-bottom,d-.114),stock)
	_layer(art,width,d-.114,opening,.771,.096,stock)
	if suite=="glacier":
		for s in [-1.,1.]:
			var x:float=(width*.5+.002)*s
			art._joint(Vector3(x,.453,0),Vector3(.012,.71,d-.129),"5374a7",.004)
			for i in 5:
				var z:float=(i-2)*(d-.171)*.208
				art._box(Vector3(x+s*.007,.453,z),Vector3(.005,.65,.014),INDIGO)
	if not island:
		art._box(Vector3(0,(bottom+.817)*.5,-d*.5+.037),Vector3(width,.817-bottom,.041),stock)
	var count:=4 if island and suite=="royale" else 3 if width>1.25 else 2
	var bay:=(width-.01)/count
	var apron:=sink and suite=="orchard"
	var upper:=.65 if apron else .805
	for side:float in ([-1.,1.] if island else [1.]):
		var face:=(d*.5-.035)*side
		for i in count:
			var x:=bay*(i-(count-1)*.5)
			_panel(art,suite,x,(upper+bottom)*.5,face,bay-.014,upper-bottom-.019)
	if apron:
		art._box(Vector3(0,.742,d*.5-.032),Vector3(.657,.173,.058),IVORY)
		for i in 14:
			art._box(Vector3((i-6.5)*.044,.743,d*.5-.006),Vector3(.023,.137,.011),CHALK)
	if island and suite in ["orchard","royale"]:
		for a in [-1.,1.]:
			var x:float=a*(w*.5-.024)
			if suite=="orchard":
				for b in [-1.,1.]:
					art._box(Vector3(x,.411,b*(d*.5-.087)),Vector3(.046,.822,.097),HONEY)
					_beam(art,Vector3(x,.12,-.334*b),Vector3(x,.78,.334*b),.021,"b1c69b")
			else:
				art._box(Vector3(x,.45,0),Vector3(.042,.705,d-.09),PLUM)
				for j in 11:
					art._box(Vector3(x+a*.019,.45,(j-5)*.079),Vector3(.009,.663,.018),GOLD)
	if sink:
		_basin(art,suite,WELL)
		if w>1.1:
			for s in [-1.,1.]:
				for i in 7:
					art._box(Vector3((.353+i*.05)*s,.877,0),Vector3(.013,.007,.26),EDGES[suite])

static func _steel_rack(art,w:float,d:float) -> void:
	for a in [-1.,1.]:
		var x:float=(w*.5-.063)*a
		for b in [-1.,1.]:
			var z:float=(d*.5-.055)*b
			art._box(Vector3(x,.411,z),Vector3(.077,.822,.077),IRON)
			art._box(Vector3(x,.025,z),Vector3(.098,.05,.098),"4b6271")
			for y in [.179,.762]:
				art._part("button",Vector3(x,y,z+b*.041),Vector3(.018,.006,.018),STEEL,FRONT)
		_beam(art,Vector3(x,.186,-.396),Vector3(x,.75,.396),.019,STEEL)
		art._box(Vector3(0,.755,a*(d*.5-.067)),Vector3(w-.18,.105,.062),IRON)
		art._box(Vector3(0,.751,a*(d*.5-.035)),Vector3(w-.214,.024,.012),SADDLE)
	for i in 9:
		art._box(Vector3(0,.19,(i-4)*.093),Vector3(w-.066,.038,.056),STEEL)
	for a in [-1.,1.]:
		art._box(Vector3(a*(w*.5-.063),.159,0),Vector3(.054,.04,d-.079),IRON)
		var x:float=.304*a
		var h:=.188 if a>0 else .286
		art._part("tumbler",Vector3(x,.209+h*.5,0),Vector3(.191,h*.5,.191),SADDLE)
		for b in [-1.,1.]:
			art._part("ring",Vector3(x+b*.197,.155+h,0),Vector3(.062,.108,.05),IRON)
		art._part("disk",Vector3(x,.213+h,0),Vector3(.197,.014,.197),STEEL)
		art._part("button",Vector3(x,.243+h,0),Vector3(.035,.022,.035),IRON)

static func _gooseneck(art,start:Vector3,end:Vector3,tint:String) -> void:
	# Sweep a single tube over the bowl. Both collars hide the open ends.
	var centre:=(start+end)*.5
	var radius:=(end.z-start.z)*.5
	art.surface.set_color(Color(tint))
	for step in 12:
		var a:=Vector3.FORWARD.rotated(Vector3.RIGHT,PI*step/12.)
		var b:=Vector3.FORWARD.rotated(Vector3.RIGHT,PI*(step+1)/12.)
		for j in 8:
			for k in [0,1,2,2,1,3]:
				var axis:=b if k>=2 else a
				var angle:=TAU*(j+int(k)%2)/8.
				var normal:=axis*cos(angle)+Vector3.RIGHT*sin(angle)
				art.surface.set_normal(normal)
				art.surface.add_vertex(centre+axis*radius+normal*.015)

static func _basin(art,suite:String,opening:Vector2,reach:=.197) -> void:
	var finish:String={"harbor":NAVY,"orchard":BRASS,"metro":WALNUT,"foundry":IRON,
		"sakura":INK,"royale":GOLD,"glacier":INDIGO,"solstice":BRASS,"porcelain":STEEL}[suite]
	var enamel:String={"foundry":"83a2b1","glacier":SILVER,"solstice":"f2cd96","harbor":"a2bec5"}.get(suite,CHALK)
	var inner:=opening-Vector2(.03,.026)
	art._counter_frame(.804,opening,inner,.145,enamel)
	art._counter_frame(.879,opening+Vector2(.02,.013),inner,.011,enamel)
	art._box(Vector3.UP*.727,Vector3(opening.x,.012,opening.y),"678796" if enamel!=CHALK else "becfd0")
	# The stream contacts the drain at .737 and the ripple expands to .115.
	var drain:=Vector3(Water.TAP.x,.735,Water.TAP.z)
	art._part("disk",drain,Vector3(.041,.002,.041),IRON)
	art._part("rim",drain,Vector3(.043,.024,.043),STEEL)
	for i in 3:
		art._box(drain+Vector3((i-1)*.018,.0022,0),Vector3(.005,.001,.056),STEEL)
	var base:=Vector3(0,.875,-reach)
	var head:Vector3=Water.TAP+Vector3.UP*.049
	var elbow:=Vector3(0,head.y,base.z)
	art._part("disk",base+Vector3.UP*.007,Vector3(.03,.015,.03),finish)
	_beam(art,base,elbow,.017,finish,"disk")
	if suite in ["orchard","harbor","royale","solstice","porcelain"]:
		_gooseneck(art,elbow,head,finish)
	else:
		art._box((elbow+head)*.5,Vector3(.043,.037,head.z-base.z+.043),finish)
		art._box((elbow+head)*.5+Vector3.UP*.019,Vector3(.022,.003,head.z-base.z),EDGES[suite])
	art._part("disk",Water.TAP+Vector3.UP*.026,Vector3(.022,.026,.022),finish)
	art._part("button",Water.TAP+Vector3.UP*.007,Vector3(.023,.004,.023),STEEL)
	for s in [-1.,1.]:
		var handle:Vector3=base+Vector3.RIGHT*s*.093
		art._part("button",handle+Vector3.UP*.026,Vector3(.022,.027,.022),finish)
		art._box(handle+Vector3(.017*s,.052,0),Vector3(.076,.015,.016),finish)
		art._part("button",handle+Vector3.UP*.06,Vector3(.009,.002,.009),"d84e40" if s<0 else "5186c1")

static func _towels(art,p:Vector3,w:float,tint:String) -> void:
	for i in 3:
		var cloth:=tint if i!=1 else IVORY
		var pos:=p+Vector3(i*.006,.03+i*.06,0)
		art._box(pos,Vector3(w-i*.013,.059,.262),cloth)
		art._part("button",pos+Vector3.BACK*.131,Vector3(.03,w*.5-i*.0065,.03),cloth,ACROSS)
		for s in [-1.,1.]:
			art._box(pos+Vector3(w*.32*s,.029,.005),Vector3(.018,.003,.267),IVORY if i!=1 else tint)

static func _vanity(art,suite:String,w:float,d:float) -> void:
	if suite=="porcelain":
		var narrow:=Vector2(.354,WELL.y)
		art._part("disk",Vector3.UP*.029,Vector3(.168,.029,.159),CHALK)
		art._part("bowl",Vector3.UP*.109,Vector3(.153,.059,.144),"c6d4d7",Vector3(PI,0,0))
		art._part("tumbler",Vector3.UP*.368,Vector3(.115,.254,.118),CHALK)
		art._part("bowl",Vector3.UP*.642,Vector3(.159,.083,.166),CHALK)
		art._part("rim",Vector3.UP*.59,Vector3(.118,.085,.12),STEEL)
		art._box(Vector3.UP*.701,Vector3(w-.04,.046,d-.041),CHALK)
		_layer(art,w-.018,d-.018,narrow,.78,.122,CHALK)
		_layer(art,w,d,narrow,.857,.036,"e0eced")
		_basin(art,suite,narrow)
		return
	_top(art,suite,w,d,WELL)
	_layer(art,w-.05,d-.083,WELL,.763,.116,CASES[suite])
	var face:=d*.5-.035
	match suite:
		"metro":
			_splayed_legs(art,w,d,.362)
			art._box(Vector3(0,.518,-.019),Vector3(w-.052,.385,d-.11),WALNUT)
			for j in 2:
				var y:=.431+.188*j
				art._box(Vector3(0,y,face-.016),Vector3(w-.077,.169,.034),TEAL if j==0 else "26807c")
				for s in [-1.,1.]:
					art._box(Vector3(s*.058,y,face+.012),Vector3(.083,.025,.03),OCHRE,Vector3(0,0,.37*s))
		"sakura":
			for s in [-1.,1.]:
				art._box(Vector3((w*.5-.055)*s,.392,0),Vector3(.045,.784,d-.068),INK)
			art._box(Vector3.UP*.135,Vector3(w-.064,.042,d-.088),ASH)
			art._box(Vector3.UP*.588,Vector3(w-.122,.259,d-.127),INK)
			for s in [-1.,1.]:
				_panel(art,"sakura",s*.203,.585,face,.393,.227)
				_towels(art,Vector3(s*.193,.156,0),.31,BLUSH)
		"glacier":
			art._box(Vector3.UP*.03,Vector3(.553,.06,.352),INDIGO)
			art._box(Vector3.UP*.065,Vector3(.498,.021,.311),CYAN)
			for s in [-1.,1.]:
				_beam(art,Vector3(s*.118,.067,0),Vector3(s*.32,.694,0),.078,SILVER,"bowl")
			_facet_band(art,Vector2(.115,.063),Vector2(.073,.396),8,[INDIGO,"6684c3"])
			_facet_band(art,Vector2(.073,.396),Vector2(.136,.67),8,[SILVER,CYAN])
			art._box(Vector3.UP*.665,Vector3(w-.089,.108,d-.106),INDIGO)
		"solstice":
			art._box(Vector3.UP*.039,Vector3(w-.13,.078,d-.109),CLAY)
			art._box(Vector3.UP*.088,Vector3(w-.044,.033,d-.083),BRASS)
			art._box(Vector3.UP*.408,Vector3(.64,.612,d-.128),CLAY)
			for s in [-1.,1.]:
				_panel(art,"solstice",s*.155,.409,face,.303,.577)
				art._box(Vector3((w*.5-.051)*s,.408,0),Vector3(.051,.609,d-.099),JADE)
				art._box(Vector3(.495*s,.388,0),Vector3(.36,.026,d-.129),BRASS)
				_towels(art,Vector3(.48*s,.104,0),.261,JADE)
				_towels(art,Vector3(.48*s,.401,0),.261,CLAY)
	# A matching pump and a dish sit outside the bowl and the splash radius.
	var x:=w*.5-.104
	var trim:String=EDGES[suite]
	art._part("tumbler",Vector3(x,.94,-.107),Vector3(.047,.065,.047),CASES[suite])
	art._part("button",Vector3(x,1.019,-.107),Vector3(.022,.019,.022),trim)
	art._box(Vector3(x-.017,1.042,-.107),Vector3(.063,.011,.015),trim)
	art._part("tumbler",Vector3(-x,.887,.079),Vector3(.078,.012,.055),trim)
	art._part("tumbler",Vector3(-x,.908,.079),Vector3(.056,.012,.041),IVORY,Vector3(PI,0,0))
	_basin(art,suite,WELL)

static func _trestle(art,w:float,d:float) -> void:
	# Twin crossed trestles, wedged through-tenons and breadboard ends.
	for s in [-1.,1.]:
		var x:float=w*.333*s
		art._joint(Vector3(x,.045,0),Vector3(.134,.09,d-.162),SAGE,.015)
		art._box(Vector3(x,.651,0),Vector3(.128,.089,d-.102),SAGE)
		for t in [-1.,1.]:
			_beam(art,Vector3(x+.035*t,.07,-.29*t),Vector3(x+.035*t,.646,.29*t),.044,SAGE)
			for y in [.079,.633]:
				var pin:=Vector3(x+.081*s,y,t*.272)
				art._part("button",pin,Vector3(.018,.012,.018),WALNUT,ACROSS)
			art._joint(Vector3(x,.086,t*(d*.5-.134)),Vector3(.145,.034,.092),HONEY,.009)
		art._part("button",Vector3(x+s*.077,.35,0),Vector3(.027,.015,.027),BRASS,ACROSS)
		art._box(Vector3(x+.104*s,.196,0),Vector3(.033,.156,.044),WALNUT,Vector3(0,0,.12*s))
		art._joint(Vector3((w*.5-.043)*s,.726,0),Vector3(.086,.064,d),HONEY)
		for j in 5:
			art._part("button",Vector3(s*(w*.5-.058),.754,d*(j-2)*.196),Vector3(.01,.004,.01),WALNUT)
	art._box(Vector3.UP*.196,Vector3(w*.81,.089,.09),HONEY)
	for j in 7:
		art._joint(Vector3(0,.726,d*(j-3)/7.),Vector3(w-.172,.064,d/7.),[HONEY,"d79756","e8ac68","d39855"][j%4],.003)

static func _oval(art,w:float,d:float) -> void:
	# A pair of opposing V frames under a thin elliptical walnut top.
	for s in [-1.,1.]:
		var centre:=Vector3(s*w*.207,.392,0)
		for t in [-1.,1.]:
			var foot:=Vector3(s*w*.34,.038,t*d*.314)
			var upper:=Vector3(s*w*.267,.701,t*d*.245)
			_beam(art,foot,centre,.041,WALNUT,"bowl")
			_beam(art,centre,upper,.041,TEAL)
			art._part("button",foot,Vector3(.031,.038,.031),OCHRE)
		art._part("button",centre,Vector3(.064,.073,.064),OCHRE,ACROSS)
	art._box(Vector3.UP*.392,Vector3(w*.409,.04,.047),WALNUT)
	art._part("disk",Vector3.UP*.695,Vector3(w*.423,.022,d*.405),TEAL)
	art._part("disk",Vector3.UP*.724,Vector3(w*.5,.017,d*.5),WALNUT)
	art._part("disk",Vector3.UP*.742,Vector3(w*.495,.004,d*.494),OCHRE)
	art._part("disk",Vector3.UP*.75,Vector3(w*.486,.006,d*.479),"a76143")
	for s in [-1.,1.]:
		for j in 3:
			var p:=Vector3((.49+j*.071)*s,.7568,0)
			_triangle(art,p+Vector3(.048*s,0,0),p+Vector3(-.016*s,0,.132-j*.03),p+Vector3(-.016*s,0,-.132+j*.03),OCHRE if j%2 else TEAL,Vector3.UP)

static func _banquet(art,w:float,d:float) -> void:
	for s in [-1.,1.]:
		var x:float=s*w*.266
		art._joint(Vector3(x,.035,0),Vector3(.354,.07,.695),WALNUT,.023)
		art._joint(Vector3(x,.081,0),Vector3(.306,.032,.64),GOLD,.012)
		art._joint(Vector3(x,.375,0),Vector3(.175,.57,.344),PLUM,.021)
		for j in 5:
			art._box(Vector3(x+(j-2)*.037,.368,0),Vector3(.014,.529,.353),GOLD)
		for side in [-1.,1.]:
			_beam(art,Vector3(x,.202,side*.118),Vector3(x,.645,side*.305),.04,WALNUT)
			_fan(art,Vector3(x,.16,side*.179),.157,.298)
		art._joint(Vector3(x,.641,0),Vector3(.272,.062,.694),GOLD,.014)
	art._joint(Vector3.UP*.686,Vector3(w-.063,.064,d-.071),WALNUT,.013)
	art._joint(Vector3.UP*.715,Vector3(w,.028,d),GOLD,.009)
	art._joint(Vector3.UP*.739,Vector3(w-.009,.026,d-.009),PLUM,.007)
	art._box(Vector3.UP*.751,Vector3(w-.069,.005,d-.069),GOLD)
	art._box(Vector3.UP*.754,Vector3(w-.087,.004,d-.087),"864d3e")
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			var corner:=Vector3((w*.5-.039)*s,.7569,(d*.5-.039)*t)
			for i in 5:
				var x:=Vector3(-s,0,0)
				var a:=x.rotated(Vector3.UP,-s*t*(i+.08)*PI*.1)
				var b:=x.rotated(Vector3.UP,-s*t*(i+.92)*PI*.1)
				_triangle(art,corner,corner+a*.246,corner+b*.246,GOLD,Vector3.UP)

static func _octagon(art,w:float) -> void:
	var r:=w*.5
	# A recessed foot, flanged collar around the two halves of the stem
	# and a separate mounting plate under the stone.
	var sections:=[Vector2(.246,0),Vector2(.246,.009),Vector2(.256,.014),Vector2(.256,.024),
		Vector2(.261,.029),Vector2(.261,.039),Vector2(.201,.099),Vector2(.194,.114),
		Vector2(.104,.396),Vector2(.117,.403),Vector2(.117,.416),Vector2(.109,.419),
		Vector2(.126,.435),Vector2(.126,.444),Vector2(.245,.666),Vector2(r-.05,.69),
		Vector2(r-.05,.701),Vector2(r-.031,.705),Vector2(r,.729),Vector2(r,.744),Vector2(r-.007,.75)]
	var shades:=[[NAVY],[SILVER],[INDIGO],[CYAN],[SILVER],[SILVER,"819fba"],[INDIGO],[INDIGO,"6294bb"],
		[INDIGO],[SILVER],[NAVY],[CYAN],[INDIGO],[SILVER,"81b3d3"],[INDIGO],[NAVY],[SILVER],[CYAN],[SILVER],["d3ebff"]]
	for i in sections.size()-1:
		_facet_band(art,sections[i],sections[i+1],8,shades[i])
	for i in 8:
		var a:=Vector3.RIGHT.rotated(Vector3.UP,(i-.5)*PI*.25)/cos(PI*.125)
		var b:=Vector3.RIGHT.rotated(Vector3.UP,(i+.5)*PI*.25)/cos(PI*.125)
		_triangle(art,Vector3.ZERO,a*.246,b*.246,INDIGO,Vector3.DOWN)
		var centre:=Vector3.UP*.75
		_triangle(art,centre,centre+a*(r-.007),centre+b*(r-.007),"e6f9fd",Vector3.UP)
		# Faceted glass inlays on the stem, cut to match the top.
		var axis:=(a+b)*.5
		# Four short steel braces seat into the underside of the rim.
		if i%2==0:
			var socket:=axis*.185+Vector3.UP*.557
			var joint:=axis*(r-.113)+Vector3.UP*.688
			_beam(art,socket,joint,.014,STEEL)
			_beam(art,socket.lerp(joint,.77),joint,.021,SILVER)
		var right:=axis.cross(Vector3.UP)
		var low:=axis*.194+Vector3.UP*.115
		var high:=axis*.105+Vector3.UP*.395
		var crest:=low.lerp(high,.44)+axis*.032
		var middle:=low.lerp(high,.52)
		for s in [-1.,1.]:
			_triangle(art,low,middle+right*.044*s,crest,CYAN if s<0 else SILVER,axis)
			_triangle(art,high,middle+right*.044*s,crest,SILVER if s<0 else "7196c6",axis)
		var p:=centre+a*(r-.028)+Vector3.UP*.001
		var q:=centre+b*(r-.028)+Vector3.UP*.001
		var inward:=((a+b)*.5)*-.076
		_triangle(art,p,q,(p+q)*.5+inward,CYAN if i%2 else INDIGO,Vector3.UP)

static func _tulip(art,w:float) -> void:
	var profile:=[Vector2(.276,.027),Vector2(.221,.05),Vector2(.131,.109),Vector2(.071,.18),
		Vector2(.048,.291),Vector2(.044,.491),Vector2(.069,.591),Vector2(.179,.694)]
	art._part("disk",Vector3.UP*.014,Vector3(.276,.014,.276),IRON)
	for i in profile.size()-1:
		_facet_band(art,profile[i],profile[i+1],20,[CHALK])
	art._part("disk",Vector3.UP*.688,Vector3(.19,.017,.19),"b6c7c8")
	art._part("disk",Vector3.UP*.712,Vector3(w*.49,.013,w*.49),"b94c35")
	art._part("disk",Vector3.UP*.735,Vector3(w*.5,.016,w*.5),CHALK)
	art._part("disk",Vector3.UP*.751,Vector3(w*.478,.004,w*.478),"e77854")

static func _trunk(art,w:float,d:float) -> void:
	# Brass corners, leather straps and a striped lid over a sea chest.
	art._box(Vector3.UP*.219,Vector3(w-.049,.306,d-.045),NAVY)
	art._box(Vector3.UP*.365,Vector3(w-.021,.03,d-.025),BRASS)
	art._box(Vector3.UP*.401,Vector3(w,.049,d-.006),OAK)
	for z in [-.13,.13]:
		art._box(Vector3(0,.426,z),Vector3(w,.002,.059),IVORY)
		art._box(Vector3(0,.427,z),Vector3(w,.002,.021),NAVY)
	for s in [-1.,1.]:
		var x:float=w*.345*s
		art._box(Vector3(x,.221,0),Vector3(.071,.313,d-.024),SADDLE)
		art._box(Vector3(x,.405,0),Vector3(.071,.047,d),SADDLE)
		for t in [-1.,1.]:
			art._part("bowl",Vector3(x,.046,t*(d*.5-.061)),Vector3(.046,.046,.046),WALNUT)
			art._box(Vector3(x,.33,t*(d*.5-.011)),Vector3(.083,.049,.016),BRASS)
			art._box(Vector3(x,.332,t*(d*.5-.003)),Vector3(.057,.026,.005),WALNUT)
			art._part("button",Vector3(x,.332,t*(d*.5-.003)),Vector3(.008,.003,.008),GOLD,FRONT)
			art._box(Vector3((w*.5-.036)*s,.101,(d*.5-.036)*t),Vector3(.064,.067,.062),BRASS)
		art._box(Vector3(0,.347,(d*.5-.01)*s),Vector3(.097,.123,.016),BRASS)
		art._part("button",Vector3(0,.337,(d*.5-.005)*s),Vector3(.016,.005,.016),IRON,FRONT)

static func _trolley(art,w:float,d:float) -> void:
	# Axles and wheels live entirely under the steel rim of the cart.
	for s in [-1.,1.]:
		var x:float=(w*.5-.168)*s
		art._part("disk",Vector3(x,.085,0),Vector3(.016,d*.468,.016),STEEL,FRONT)
		for t in [-1.,1.]:
			var hub:=Vector3(x,.085,t*(d*.5-.051))
			art._part("disk",hub,Vector3(.085,.028,.085),IRON,FRONT)
			art._part("disk",hub,Vector3(.056,.032,.056),SADDLE,FRONT)
			art._part("button",hub,Vector3(.021,.038,.021),STEEL,FRONT)
			art._box(Vector3(x,.245,t*(d*.5-.102)),Vector3(.065,.298,.061),IRON)
		art._box(Vector3(x,.173,0),Vector3(.087,.026,d-.172),STEEL)
		art._box(Vector3(x,.377,0),Vector3(.071,.055,d-.042),IRON)
		art._box(Vector3(0,.387,(d*.5-.017)*s),Vector3(w,.073,.028),IRON)
		for i in 7:
			art._part("button",Vector3((i-3)*w*.148,.39,(d*.5-.004)*s),Vector3(.012,.004,.012),STEEL,FRONT)
	for i in 5:
		art._box(Vector3(0,.199,(i-2)*.052),Vector3(w-.202,.024,.029),IRON)
		art._box(Vector3(0,.421,(i-2)*(d-.062)/5.),Vector3(w,.048,(d-.062)/5.),[SADDLE,"c5744e","924831"][i%3])

static func _fold(r:float,u:float,t:float) -> Vector3:
	var extent:=r-.018-.078*t
	# Gather each segment at the top and bottom welt and let its
	# belly hang away from the frame between the seam lines.
	return Vector3((u*2.-1.)*extent,.106+.222*t,extent+(.5-.5*cos(TAU*7.*u))*.015*sin(PI*t))

static func _kotatsu(art,w:float) -> void:
	var r:=w*.5
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			art._box(Vector3(.289*s,.157,.289*t),Vector3(.067,.314,.067),INK)
	_facet_band(art,Vector2(r,.048),Vector2(r-.012,.086),4,[INK])
	_facet_band(art,Vector2(r-.012,.086),Vector2(r-.018,.106),4,[ASH])
	if not art.snapshot_only:art.surface.set_uv(Vector2(art.Finish.CLOTH,0))
	for side in 4:
		var basis:=Basis(Vector3.UP,side*PI*.5)
		var tint:=BLUSH if side%2==0 else "de959e"
		for j in 4:
			for k in 28:
				var a:=basis*_fold(r,k/28.,j*.25)
				var b:=basis*_fold(r,(k+1)/28.,j*.25)
				var c:=basis*_fold(r,(k+1)/28.,(j+1)*.25)
				var d:=basis*_fold(r,k/28.,(j+1)*.25)
				_triangle(art,a,b,c,tint,basis.z)
				_triangle(art,a,c,d,tint,basis.z)
		for i in 7:
			var u:=(i+.5)/7.
			var p:=basis*_fold(r,u,.5)+basis.z*.002
			var high:=basis*_fold(r,u,.75)+basis.z*.002
			var low:=basis*_fold(r,u,.25)+basis.z*.002
			for s in [-1.,1.]:
				var edge:=basis*_fold(r,u+s/28.,.5)+basis.z*.002
				_triangle(art,p,edge,high,IVORY if s<0 else INK,basis.z)
				_triangle(art,p,low,edge,IVORY if s<0 else INK,basis.z)
	art._joint(Vector3.UP*.318,Vector3(w-.177,.038,w-.177),INK)
	art._joint(Vector3.UP*.353,Vector3(w-.139,.043,w-.139),ASH,.012)
	for s in [-1.,1.]:
		art._box(Vector3(.337*s,.375,0),Vector3(.009,.002,.683),INK)
		art._box(Vector3(0,.375,.337*s),Vector3(.666,.002,.009),INK)

static func _sundial(art,w:float) -> void:
	art._part("disk",Vector3.UP*.021,Vector3(.337,.021,.337),CLAY)
	art._part("rim",Vector3.UP*.04,Vector3(.335,.14,.335),BRASS)
	for i in 16:
		var point:=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/16.)
		var other:=point.rotated(Vector3.UP,TAU/16.)
		_beam(art,point*.306+Vector3.UP*.039,other*.36+Vector3.UP*.359,.012,BRASS,"button")
	art._part("disk",Vector3.UP*.361,Vector3(w*.452,.025,w*.452),CLAY)
	art._part("disk",Vector3.UP*.387,Vector3(w*.5,.015,w*.5),BRASS)
	art._part("disk",Vector3.UP*.403,Vector3(w*.48,.004,w*.48),JADE)
	var centre:=Vector3.UP*.4078
	for i in 16:
		var ray:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/16.)
		var a:=ray.rotated(Vector3.UP,-PI/16.)
		var b:=ray.rotated(Vector3.UP,PI/16.)
		_triangle(art,centre+a*.205,centre+ray*.43,centre+b*.205,GOLD if i%2 else IVORY,Vector3.UP)
	art._part("disk",centre,Vector3(.221,.001,.221),CLAY)
	art._part("rim",centre+Vector3.UP*.001,Vector3(.223,.018,.223),GOLD)

static func _sling(art,w:float,d:float) -> void:
	# A canvas magazine cradle tensioned between the two scissor frames.
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			var z:float=s*(d*.5-.06)+t*.021
			_beam(art,Vector3(.362*t,.019,z),Vector3(-.314*t,.411,z),.021,WALNUT)
			art._box(Vector3(.36*t,.011,z),Vector3(.073,.022,.05),IRON)
		art._part("button",Vector3(.02,.219,s*(d*.5-.018)),Vector3(.023,.014,.023),BRASS,FRONT)
		art._box(Vector3(.115*s,.223,0),Vector3(.17,.015,.239),SADDLE,Vector3(0,0,.89*s))
		art._part("button",Vector3(.168*s,.285,0),Vector3(.015,.187,.015),WALNUT,FRONT)
	art._box(Vector3.UP*.162,Vector3(.132,.015,.239),SADDLE)
	art._box(Vector3(.048,.234,0),Vector3(.164,.028,.195),IVORY,Vector3(0,0,.875))
	art._box(Vector3(.033,.246,0),Vector3(.176,.01,.201),TEAL,Vector3(0,0,.875))
	art._box(Vector3.UP*.408,Vector3(w-.02,.028,d-.011),WALNUT)
	art._box(Vector3.UP*.435,Vector3(w,.031,d),OAK)
