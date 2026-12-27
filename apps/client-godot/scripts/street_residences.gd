extends RefCounted
## Neighborhood houses the player passes in the street. No access to
## saved plans, furniture or occupants. The two shared profiles are built
## once, then all windows / roofs on each 40 m block are drawn together.
const Profile=preload("res://scripts/street_profile.gd")
const CREAM:="fff3de"
const FASCIA:="eee4d2"
const SLATE:="45566c"
const ROOFS:=["708196","5b728d","5e7484","77879c","895751","5c6876"]
# Reserved district material IDs. Keep these in sync with street_residences.gdshaderinc.
const PANE:=234 # tinted per-instance to 233 in unlit rooms
const PLASTER:="eb"
const STONE:="ec"
const ZINC:=237
const CLAPBOARD:="ee"
const SASH:=240 # tinted to 239 on the same dimmed instances
const DOOR_GLASS:="45606ef2"
const DOOR_DARK:="45606ef1"
const LIMEWASH:=["bc694f","efba72","f7b345","e2b592","f2d39e","c17553","f0c79f","9bacbd","d9c294","a6bcce"]
const METAL:=["596477","606f8b","626b80","596785","687997","845945"]
var relay_near:=false
static var sash:Mesh
static var hip:Mesh
static var framed_sash:Mesh
static var folded_roof:Mesh
var openings:=[]
var roofs:=[]

static func house_coat(style:int,region:String,wall:String) -> String:
	# The regional palette still supplies the wall on non-US streets.
	var paint:String=LIMEWASH[style] if region.begins_with("us-") else wall
	return paint+(CLAPBOARD if style in [1,2,7,9] else PLASTER)

static func foundation(style:int) -> String:
	return ["987768","b58669","a67057","877972"][style%4]+STONE

static func prepare_relay() -> void:
	if not framed_sash:framed_sash=window_mesh(true)
	if not folded_roof:folded_roof=roof_mesh(true)

func bake(root:Node3D,paint:ShaderMaterial) -> void:
	if relay_near and openings:prepare_relay()
	if openings:
		if not relay_near and not sash:sash=window_mesh()
		Profile.draw(root,paint,"Sashes",framed_sash if relay_near else sash,openings)
	if roofs:
		if not relay_near and not hip:hip=roof_mesh()
		Profile.draw(root,paint,"RoofPans",folded_roof if relay_near else hip,roofs)

# A fitted cream sash recessed 90 mm behind the casing, four separate
# reflections, a bevel around the reveal and a sloped projecting stone sill.
# Positive Z is out towards the street. All dimensions are in metres.
static func window_mesh(dressed:=false) -> ArrayMesh:
	var p:=Profile.new()
	var white:=Color(CREAM).srgb_to_linear()
	var edge:=Color("dacfc1").srgb_to_linear()
	var reveal:=Color("9c9994").srgb_to_linear()
	var seal:=Color("81786f").srgb_to_linear()
	var enamel:=Color("eee4ce").srgb_to_linear()
	var glass:=(PANE if dressed else 215)/255.
	if dressed:
		white.a=SASH/255.
		edge.a=SASH/255.
		reveal.a=SASH/255.
		seal.a=SASH/255.
		enamel.a=SASH/255.
	for i in 4:
		var v:=Vector2(1 if i<2 else -1,1 if i==0 or i==3 else -1)
		var next:=Vector2(v.y,-v.x)
		var n:=Vector3((v.x+next.x)*.5,(v.y+next.y)*.5,0.)
		var outer:=Vector3(.763,.904,0.)
		var inner:=Vector3(.658,.793,0.)
		var a:=Vector3(v.x,v.y,1.)
		var b:=Vector3(next.x,next.y,1.)
		var s:=a*outer
		var t:=b*outer
		var f:=a*inner+Vector3.BACK*.128
		var g:=b*inner+Vector3.BACK*.128
		var low:=Vector3(.617,.752,.024)
		var bevel:=Vector3(.632,.767,.109)
		p.quad(s,t,t+Vector3.BACK*.128,s+Vector3.BACK*.128,n,edge)
		p.quad(s+Vector3.BACK*.128,t+Vector3.BACK*.128,g,f,Vector3.BACK,white)
		p.quad(f,g,b*bevel,a*bevel,(Vector3.BACK-.74*n).normalized(),enamel)
		p.quad(a*bevel,b*bevel,b*low,a*low,(-n+Vector3.BACK*.18).normalized(),reveal)
		if dressed:
			# Stone surround, inset wooden stops and a bead proud of the casing.
			var wall:=Vector3(.8,.896,.006)
			var band:=Vector3(.759,.883,.055)
			p.quad(a*wall,b*wall,b*band,a*band,(n+.52*Vector3.BACK).normalized(),edge)
			var stop:=Vector3(.59,.725,.054)
			p.quad(a*low,b*low,b*stop,a*stop,(-n*.66+Vector3.BACK).normalized(),enamel)
			p.quad(a*stop,b*stop,b*stop-Vector3.BACK*.028,a*stop-Vector3.BACK*.028,-n,seal,true)
			var lip:=Vector3(.747,.886,.148)
			var inner_lip:=Vector3(.72,.859,.128)
			p.quad(s+Vector3.BACK*.128,t+Vector3.BACK*.128,b*lip,a*lip,(n+Vector3.BACK).normalized(),white,true)
			p.quad(a*lip,b*lip,b*inner_lip,a*inner_lip,(-n+Vector3.BACK).normalized(),enamel,true)
	# A warm interior can be lit independently of the glass's sky return.
	# Per-sash modulation changes the finish by one byte after batching.
	for x:float in [-1.,1.]:
		for y:float in [-1.,1.]:
			var top:=.755 if y>0. else .06
			var bottom:=.06 if y>0. else -.755
			var pane:int=p.vertices.size()
			var high:=Color("628496" if y>0. else "4b6473").srgb_to_linear()
			var low:=Color("455e6a" if y>0. else "374047").srgb_to_linear()
			var normal:=Vector3(x*.013,y*.038,1.).normalized()
			p.point(Vector3(.62*x,top,.026),normal,Color(high*.77,glass))
			p.point(Vector3(0.,top,.026),normal,Color(high,glass))
			p.point(Vector3(0.,bottom,.026),normal,Color(low,glass))
			p.point(Vector3(.62*x,bottom,.026),normal,Color(low*.84,glass))
			if x>0.:
				p.triangle(pane,pane+2,pane+1)
				p.triangle(pane,pane+3,pane+2)
			else:
				p.triangle(pane,pane+1,pane+2)
				p.triangle(pane,pane+2,pane+3)
	# Raised meeting rails, with returns catching light from either side.
	for axis in [Vector3.RIGHT,Vector3.UP]:
		var cross_axis:=Vector3.BACK.cross(axis)
		var rail:Vector3=axis*(.626 if axis.x else .758)
		var origin:=Vector3(0.,.06 if axis.x else 0.,.092 if axis.x else .081)
		var offset:Vector3=cross_axis*(.029 if axis.x else .023)
		p.quad(origin-rail-offset,origin+rail-offset,origin+rail+offset,origin-rail+offset,Vector3.BACK,enamel)
		for face:float in [-1.,1.]:
			var start:Vector3=origin+offset*face-rail
			p.quad(start,start+2.*rail,start+2.*rail-Vector3.BACK*.061,start-Vector3.BACK*.061,cross_axis*face,seal,true)
	for sign_y:float in [-1.,1.]:
		var up:=Vector3.UP*sign_y
		var end:=.244 if sign_y<0. else .165
		if dressed:end+=.061
		var rail:=Vector3.RIGHT*(.824 if sign_y<0. else .80)
		var outer:=up*.922
		var inner:=up*.822
		var lip:=Vector3.BACK*end
		if dressed:
			# Solid ends and a sloped return. The leading bevel meets both
			# end caps, instead of leaving a narrow opening from the sidewalk.
			var deck:=outer if sign_y>0. else inner
			var underside:=deck-Vector3.UP*.1
			var chamfer:=deck+lip-Vector3.UP*.012
			var crown:=deck+lip-Vector3.BACK*.023+Vector3.UP*.012
			var rim:=deck+Vector3.UP*.035
			p.quad(underside-rail,underside+rail,underside+rail+lip,underside-rail+lip,Vector3.DOWN,edge)
			p.quad(underside-rail+lip,underside+rail+lip,chamfer+rail,chamfer-rail,Vector3.BACK,white)
			p.quad(chamfer-rail,chamfer+rail,crown+rail,crown-rail,(Vector3.UP+Vector3.BACK).normalized(),white)
			p.quad(crown-rail,crown+rail,rim+rail,rim-rail,Vector3.UP,enamel)
			for sign_x:float in [-1.,1.]:
				var side:=rail*sign_x
				var normal:=side.normalized()
				p.quad(underside+side,underside+side+lip,chamfer+side,crown+side,normal,edge)
				var first:=p.point(underside+side,normal,edge)
				p.point(crown+side,normal,edge)
				p.point(rim+side,normal,edge)
				if sign_x>0.:p.triangle(first,first+1,first+2)
				else:p.triangle(first,first+2,first+1)
			continue
		p.quad(outer-rail,outer+rail,outer+rail+lip,outer-rail+lip,up,edge)
		p.quad(inner-rail,inner+rail,inner+rail+lip,inner-rail+lip,-up,white)
		p.quad(inner-rail+lip,inner+rail+lip,outer+rail+lip,outer-rail+lip,Vector3.BACK,white)
		for sign_x:float in [-1.,1.]:
			var side:=rail*sign_x
			p.quad(outer+side,outer+side+lip,inner+side+lip,inner+side,side.normalized(),edge,true)
	return p.finish(.036)

# Four inclined planes with a standing seam every 52 cm. End the folds
# on the diagonal hip so the silhouette stays closed seen from above.
static func roof_mesh(dressed:=false) -> ArrayMesh:
	var p:=Profile.new()
	const HALF:=3.65
	const RISE:=1.31
	const RIDGE:=.17
	var metal:=Color(1.,1.,1.,(ZINC if dressed else 209)/255.)
	var seam:=Color(.77,.80,.84,209./255.)
	if dressed:seam=Color(.41,.46,.52,209./255.)
	for i in 4:
		var axis:=Basis(Vector3.UP,PI*.5*i)
		var across:=axis.x
		var out:=axis.z
		var corner:=out*HALF
		var ridge:=out*RIDGE+Vector3.UP*RISE
		var left:=corner-across*HALF
		var right:=corner+across*HALF
		var cap:=ridge+across*RIDGE
		var normal:=(Vector3.UP*(HALF-RIDGE)+out*RISE).normalized()
		p.quad(left,right,cap,ridge-across*RIDGE,normal,metal)
		p.quad(left,right,right-Vector3.UP*.079,left-Vector3.UP*.079,out,seam)
		# A continuous rolled hip cap at the joint of the two standing pans.
		var lip:=Vector3.UP*.059
		for edge:Vector3 in [out,across]:
			var offset:=edge*.072
			p.quad(right+lip,cap+lip,cap-offset+Vector3.UP*.012,right-offset+Vector3.UP*.012,
				(Vector3.UP-edge*.29).normalized(),seam if dressed else metal)
		for j:int in range(-6,7):
			var distance:=j*.52
			var t:=clampf((HALF-absf(distance)-.057)/(HALF-RIDGE),.02,1.)
			var origin:=corner+across*distance
			var end:=corner.lerp(ridge,t)+across*distance
			for side:float in [-1.,1.]:
				var lip_out:=across*side*.021
				var top:=Vector3.UP*.042
				p.quad(origin+lip_out,origin+top,end+top,end+lip_out,(normal*.46+side*across).normalized(),seam,true)
	var up:=Vector3.UP*RISE
	p.quad(up+Vector3(-RIDGE,0.,-RIDGE),up+Vector3(RIDGE,0.,-RIDGE),up+Vector3(RIDGE,0.,RIDGE),up+Vector3(-RIDGE,0.,RIDGE),Vector3.UP,metal)
	return p.finish(.029)

func window(at:Vector3,out:Vector3,width:float,lit:bool,height:=1.) -> void:
	var axes:=Basis(Vector3.UP.cross(out)*width,Vector3.UP*height,out)
	var tint:=Color(1.,1.,1.,1. if lit else 254./255.)
	openings.append([Transform3D(axes,at),tint])

func house(b,place:Dictionary,center:Vector3,inward:float,wall:String,trim:String) -> void:
	var x:=float(place.x)
	var side:=float(place.facing)
	var front:=center.z+side*3.38
	var levels:=clampi(int(place.stories),1,5)
	var apartment:=place.has("apartmentStories")
	var garage:bool=place.get("hasGarage",true)
	var lit:bool=place.get("lit",false)
	# Preserve the server's every-fifth-lot occupancy rule while a single
	# loaded street crosses dusk. The shader controls actual brightness.
	if relay_near:
		var address:=str(place.get("id","")).trim_prefix("lot-")
		var lot:=int(address) if address.is_valid_int() else floori(place.x/20.)
		lit=lot%5!=0
	var tone:=int(place.style)
	var roof:String=ROOFS[posmod(tone,ROOFS.size())]
	var top:=center.y
	var rise:=.53 if apartment else .88+.07*posmod(tone,4)
	if relay_near:
		roof=METAL[posmod(tone,METAL.size())]
		rise=.76 if apartment else 1.02+.067*posmod(tone,5)
	var axes:=Basis.from_scale(Vector3(1.,rise,1.))
	roofs.append([Transform3D(axes,center+Vector3.UP*.218),Color(roof).srgb_to_linear()])
	b._box(center.x,top+.063,center.z,7.24,.158,7.24,FASCIA)
	b._box(center.x,top-.111,center.z,6.89,.096,6.96,"b69d85")
	var stack:=center.x+inward*1.98
	var cap:=top+1.74*rise
	var chimney:=center.z-1.64*side
	if relay_near:
		# Stand the stack just inboard of the side wall, clear of the garage.
		stack=center.x-inward*2.05
		chimney=center.z+side*(1.44 if tone%2==0 else -.96)
		cap+=.246
		b._box(center.x,top-.214,center.z,6.81,.131,6.901,FASCIA)
		b._box(center.x,top-.026,center.z,7.306,.066,7.306,"d6c7ad")
		b._box(center.x,.472,center.z,6.844,.064,6.932,"dec7ac")
		b._box(stack,cap-.221,chimney,.698,.074,.674,"a98770"+STONE)
		b._box(stack,cap+.078,chimney,.61,.058,.556,"663a35")
		b._box(stack,(top+cap)*.5-.01,chimney,.651,cap-top-.02,.602,wall.left(6)+PLASTER)
	else:
		b._box(stack,top+.86*rise,chimney,.651,1.72*rise,.602,wall)
	b._box(stack,cap-.097,chimney,.684,.083,.633,CREAM)
	b._box(stack,cap,chimney,.746,.126,.704,"bf6043")
	# Continuous projecting corner boards and a two-step string course.
	for s:float in [-1.,1.]:
		for t:float in [-1.,1.]:
			b._box(center.x+3.307*s,top*.5,center.z+3.346*t,.164,top,.173,FASCIA)
	for level in levels:
		var y:=1.57+level*3.02
		if level:
			b._box(center.x,y-1.413,center.z,6.79,.23,6.87,FASCIA)
			b._box(center.x,y-1.293,center.z,6.979,.074,7.039,CREAM)
			if apartment:
				balcony(b,center.x,y-1.085,front,side,relay_near)
		if relay_near:y+=.185 if level else .08
		for j:int in [-1,0,1]:
			var on:=lit and (tone+j+level*3)%5!=0
			if level or j:
				var col:=center.x+j*2.119 if level else x+j*2.04
				if relay_near and apartment and j==0:
					# Glazed doors reach the landing instead of opening on a sill.
					window(Vector3(col,y-.103,front),Vector3.BACK*side,1.29,on,1.17)
				else:
					window(Vector3(col,y,front),Vector3.BACK*side,1.04 if relay_near and level else 1.,on)
			window(Vector3(center.x+j*2.087,y,center.z-side*3.38),Vector3.FORWARD*side,.97,on)
		for s:float in [-1.,1.]:
			if not level and garage and s==inward:continue
			for t:int in [-1,1]:
				window(Vector3(center.x+3.34*s,y,center.z+t*1.593),Vector3.RIGHT*s,1.,lit and (level+t+tone)%4!=0)
	if garage:
		var bay:=x+inward*5.
		b.garage(bay,center.z,side,inward,wall,trim,false)
		if relay_near:coach_trim(b,bay,center.z,side,inward,trim,tone)
	porch(b,x,front,side,trim,lit,tone if relay_near else -1)

# Decorative closed bays only. The playable door and its exact opening
# are owned by the active home, never covered by a second panel.
func coach_trim(b,x:float,z:float,side:float,inward:float,trim:String,style:int) -> void:
	var facade:=z+3.26*side
	var ridge:=x+inward*.21
	b._box(ridge,2.911,z,3.408,.162,6.961,FASCIA)
	b._box(ridge,3.081,z,3.47,.065,7.022,SLATE)
	b._box(x,2.764,facade,3.42,.129,.191,CREAM)
	var base:=foundation(posmod(style,10))
	b._box(x+1.783*inward,.228,z,.146,.451,6.506,base)
	for s:float in [-1.,1.]:
		b._box(x+s*1.681,1.426,facade,.164,2.842,.163,FASCIA)
		b._box(x+s*1.681,.248,facade,.217,.513,.21,"bfaa92"+STONE)
		b._box(x+1.792*inward,1.43,z+s*3.163,.16,2.898,.186,FASCIA)
		window(Vector3(x+1.82*inward,1.621,z+s*1.451),Vector3.RIGHT*inward,.791,false)
	# Four glazed lites, broad folded sections and a central pull.
	for i in 4:
		var inset:=x+(i-1.5)*.778
		b._box(inset,2.17,facade,.741,.349,.064,"ccb99c")
		b._box(inset,2.17,facade+side*.035,.662,.266,.019,"36495cd6")
	for s:float in [-1.,1.]:
		b._box(x+s*.772,1.1,facade-side*.024,.039,1.67,.056,trim)
	b._box(x,.691,facade,.278,.066,.094,SLATE)
	b._box(x,.011,facade+side*.392,3.476,.034,.884,b.STONE)

static func balcony(b,x:float,y:float,z:float,side:float,dressed:=false) -> void:
	b._box(x,y,z+side*.36,5.54,.141,1.024,FASCIA)
	b._box(x,y+.961,z+side*.777,5.52,.078,.089,SLATE)
	b._box(x,y+.163,z+side*.777,5.52,.062,.084,SLATE)
	for i in 15:b._box(x+(i-7)*.39,y+.57,z+side*.777,.047,.835,.047,SLATE)
	if dressed:
		b._box(x,y+.078,z+side*.419,5.492,.045,.895,"bb9973")
		b._box(x,y+1.017,z+side*.777,5.564,.042,.105,"a97948d2")
		b._box(x+.084,y+1.017,z+side*.164,.046,.275,.074,"e0b87ad2")
	for s:float in [-1.,1.]:
		b._box(x+2.73*s,y+.961,z+side*.39,.084,.078,.78,SLATE)
		if dressed:
			var post:=x+2.73*s
			b._box(post,y+.54,z+side*.777,.085,.933,.085,SLATE)
			b._box(post,y+.531,z+side*.388,.05,.905,.053,SLATE)
			b._box(post,y+.163,z+side*.39,.082,.062,.778,SLATE)
			b._box(post,y-.179,z+side*.242,.098,.264,.423,FASCIA)

static func porch(b,x:float,z:float,side:float,trim:String,lit:bool,style:=-1) -> void:
	b._box(x,.053,z+side*.41,2.22,.108,.92,b.STONE)
	b._box(x,1.326,z+side*.065,1.71,2.608,.181,CREAM)
	b._box(x,1.34,z+side*.167,1.467,2.496,.062,trim)
	var pane:="45606ed7" if lit else "45606ed6"
	if style>=0:pane=DOOR_GLASS if lit else DOOR_DARK
	b._box(x,1.562,z+side*.21,1.19,1.527,.038,pane)
	b._box(x,1.91,z+side*.244,1.207,.059,.038,FASCIA)
	b._box(x,1.57,z+side*.241,.043,1.539,.032,FASCIA)
	if style<0:b._box(x+.637,1.092,z+side*.268,.055,.31,.068,"e3ac5b")
	b._box(x,2.714,z+side*.339,2.43,.177,.883,FASCIA)
	b._box(x,2.839,z+side*.342,2.565,.093,1.042,SLATE)
	if style>=0:
		b._box(x,.141,z+side*.387,1.689,.074,.523,"c0aa92"+STONE)
		b._box(x,2.786,z+side*.338,2.543,.052,.961,"af9175")
		b._box(x,2.914,z+side*.326,2.477,.073,.906,"556779d1")
		b._box(x,2.586,z+side*.446,.242,.056,.242,"b28753")
		b._box(x,2.553,z+side*.446,.175,.033,.175,"ffda81" if lit else "ffe6bc")
		# Stand the brass pull off the jamb and keep the glazing unobstructed.
		b._box(x+.678,1.083,z+side*.206,.081,.341,.024,"9f713ed2")
		for mount:float in [.967,1.199]:
			b._box(x+.678,mount,z+side*.251,.046,.044,.078,"cc914ed2")
		b._box(x+.678,1.083,z+side*.293,.032,.289,.033,"f8bf68d2")
		b._box(x,.352,z+side*.216,1.451,.16,.046,trim)
		b._box(x,.219,z+side*.218,1.373,.086,.048,"b58b57d2")
		for rail:float in [.799,2.322]:
			b._box(x,rail,z+side*.242,1.255,.061,.045,"dac29d")
		b._box(x,2.454,z+side*.187,1.219,.113,.068,trim)
	for s:float in [-1.,1.]:
		var pillar:=x+s*.951
		b._box(pillar,1.379,z+side*.611,.127,2.547,.128,CREAM)
		b._box(pillar,.266,z+side*.611,.22,.338,.229,FASCIA)
		b._box(pillar,2.523,z+side*.611,.219,.196,.214,FASCIA)
		if style>=0:
			b._box(pillar,.474,z+side*.611,.239,.061,.244,"dac5a7")
			b._box(pillar,2.409,z+side*.611,.237,.056,.243,"e3ceae")
			b._box(x+s*.601,1.564,z+side*.238,.042,1.543,.048,"dac29d")
		for i in 2:
			b._box(x+s*.315,.446+i*.213,z+side*.207,.539,.164,.048,trim)
	# Keep stems behind the lateral door clearances and away from the drive.
	for s:float in [-1.,1.]:
		if style>=0:
			var bed:=x+2.062*s
			var coping:="ba9a80"+STONE
			b._box(bed,.039,z+side*.251,1.851,.104,.545,"563b2a40")
			b._box(bed,.062,z+side*.551,1.967,.137,.066,coping)
			for edge:float in [-.954,.954]:
				b._box(bed+edge,.062,z+side*.252,.063,.137,.533,coping)
			for i in 3:
				var at:=x+s*(1.518+i*.603)
				var height:=.548+.087*posmod(style+i+int(s),3)
				var tone:String=["6d9323","8aaf34","577b29"][posmod(i+style,3)]
				b._crown(at,.08+height*.412,z+side*.285,.899,height,.621,tone)
			continue
		for i in 3:
			var at:=x+s*(1.491+i*.623)
			var height:=.451+.088*posmod(i+int(s),3)
			b._crown(at,.21,z+side*.323,.946,height,.746,["52732e","789334","6a892a"][i])
