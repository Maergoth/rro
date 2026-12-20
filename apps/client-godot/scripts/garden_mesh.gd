extends RefCounted
## Authored outlines in metres, with vertex-painted light, edge wear and contact
## shade. Build each shared mesh once. Brass, plants and soil have their own
## batch so the customer's paint can change without recolouring those details.
static var library:Dictionary={}
var tool:=SurfaceTool.new()
const COLD:=Color("526585")
const WARM:=Color("fff2c9")
const GOLD:=Color("e8ae61")
const BRONZE:=Color("835334")
const SOIL:=Color("503330")
const SHADE:=Color("154340")
const LEAF:=Color("609b54")
const TIP:=Color("c2d963")

static func mesh(id:String) -> Mesh:
	if not library.has(id):
		var sculpt:=new()
		sculpt.tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		sculpt.build(id)
		sculpt.tool.index()
		library[id]=sculpt.tool.commit()
	return library[id]

func build(id:String) -> void:
	match id:
		"outcrop":outcrop()
		"scree":scree()
		"pickets":pickets()
		"hardware":hardware()
		"turf":turf()
		"ceramic":ceramic()
		"mulch":mulch()
		"trunk":trunk()
		"frond":frond()
		"boxwood":boxwood()
		"bed":bed()
		"hedge":hedge()
		"amphora":amphora()
		"handles":handles()
		"lavender","roses","planter":flowers(id)

# The outlines run from +X towards +Z. Emit clockwise triangles and keep
# crisp plane breaks, including the bevels on the small props.
func tri(a:Vector3,b:Vector3,c:Vector3,x:Color,y:Color,z:Color) -> void:
	tool.set_normal((b-a).cross(c-a).normalized())
	tool.set_color(x.srgb_to_linear())
	tool.add_vertex(a)
	tool.set_color(z.srgb_to_linear())
	tool.add_vertex(c)
	tool.set_color(y.srgb_to_linear())
	tool.add_vertex(b)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,low:Color,high:Color) -> void:
	tri(a,b,c,low,low,high)
	tri(a,c,d,low,high,high)

func join(base:PackedVector3Array,top:PackedVector3Array,low:Color,high:Color) -> void:
	for i in base.size():
		var j:=(i+1)%base.size()
		quad(base[j],base[i],top[i],top[j],low,high)

func lid(ring:PackedVector3Array,center:Vector3,edge:Color,light:Color) -> void:
	for i in ring.size():
		tri(center,ring[(i+1)%ring.size()],ring[i],light,edge,edge)

func circle(at:Vector3,r:float,n:int) -> PackedVector3Array:
	var ring:=PackedVector3Array()
	for i in n:
		var a:=(i+.5)*TAU/n
		ring.append(at+Vector3(cos(a)*r,0,sin(a)*r))
	return ring

func lathe(path:Array,colors:Array,n:=12) -> void:
	var last:=PackedVector3Array()
	for i in path.size():
		var p:Vector2=path[i]
		var ring:=circle(Vector3.UP*p.y,p.x,n)
		if i:join(last,ring,colors[i-1],colors[i])
		last=ring

func rectangle(at:Vector3,x:float,z:float,cut:float) -> PackedVector3Array:
	# Half dimensions with a clipped corner on all four sides.
	var ring:=PackedVector3Array()
	for side in [1.,-1.]:
		ring.append(at+Vector3(x,0,-z+cut)*side)
		ring.append(at+Vector3(x,0,z-cut)*side)
		ring.append(at+Vector3(x-cut,0,z)*side)
		ring.append(at+Vector3(-x+cut,0,z)*side)
	return ring

func timber(at:Vector3,size:Vector3,cut:float,color:Color) -> void:
	var h:=size.y*.5
	var body:=rectangle(at-Vector3.UP*h,size.x*.5,size.z*.5,cut)
	var shoulder:=rectangle(at+Vector3.UP*(h-cut),size.x*.5,size.z*.5,cut)
	var cap:=rectangle(at+Vector3.UP*h,(size.x-cut)*.5,(size.z-cut)*.5,cut*.45)
	join(body,shoulder,color.darkened(.29),color)
	join(shoulder,cap,color,color.lightened(.24))
	lid(cap,at+Vector3.UP*h,color.lightened(.24),color)

func plate(at:Vector3,w:float,h:float,side:float,color:Color) -> void:
	# Raised ironwork with a forged bevel, open where it meets the wood.
	var x:=Vector3.RIGHT*w*side
	var y:=Vector3.UP*h
	var front:=at+Vector3.BACK*side*.009
	var edge:=PackedVector3Array([at-x-y,at+x-y,at+x+y,at-x+y])
	x*=.77
	y*=.91
	var cap:=PackedVector3Array([front-x-y,front+x-y,front+x+y,front-x+y])
	for i in 4:
		var j:=(i+1)%4
		quad(edge[i],edge[j],cap[j],cap[i],color.darkened(.35),color.lightened(.38))
	quad(cap[0],cap[1],cap[2],cap[3],color,color.lightened(.18))

func vane(base:Vector3,tip:Vector3,width:Vector3,crease:Vector3,color:Color,light:Color) -> void:
	# Folded leaf with a ridge catching the light and a deeper underside.
	var mid:=base.lerp(tip,.44)
	var fold:=mid+crease
	tri(base,mid+width,fold,color,color,light)
	tri(fold,mid+width,tip,light,color,light)
	tri(base,fold,mid-width,color,light,color.darkened(.2))
	tri(mid-width,fold,tip,color.darkened(.2),light,light)
	quad(base,mid-width,tip,mid+width,color.darkened(.42),color)

func sprig(at:Vector3,size:float,turn:float,count:int) -> void:
	for i in count:
		var ray:=Vector3(cos(i*2.4+turn),0,sin(i*2.4+turn))
		var tip:=at+size*(ray*(.86-.09*i)+Vector3.UP*(.46+.14*i))
		vane(at,tip,ray.cross(Vector3.UP)*size*.17,Vector3.UP*.12*size,SHADE.lerp(LEAF,.17*i),TIP)

func turf() -> void:
	# Sparse scuffs and bent blades. A whole patch uses one instance.
	for i in 7:
		var at:=Vector3(.26*sin(i*1.7),0,.25*cos(i*2.31))
		var ray:=Vector3(.083+.022*cos(i*3.),0,.052*sin(i*1.6))
		var width:=Vector3(-ray.z,0,ray.x)*.35
		var color:=Color("5b924f") if i%3 else Color("92b766")
		quad(at-ray,at+width,at+ray,at-width*.64,color,Color("75a959"))
		if i!=1 and i!=4:continue
		for j in 5:
			var d:=Vector3(cos(j*2.4),0,sin(j*2.4))
			var reach:=at+d*.046+Vector3.UP*(.032+.019*sin(j*4.+i))
			var root:=at+d*.016
			var edge:=Vector3.UP.cross(d)*.014
			tri(root-edge,root+edge,reach,Color("497947"),Color("608846"),Color("b1cd6e"))
			tri(root+edge,root-edge,reach,Color("496f42"),Color("497947"),Color("90b755"))

func outcrop() -> void:
	# The main block has an inclined crown, broken along its front-left
	# edge. Two shorter slabs step down in opposite directions.
	stone(Vector3(-.104,0,-.107),Vector3(.366,.576,.32),-.14,Color("e1edff"))
	stone(Vector3(.25,0,.081),Vector3(.222,.348,.244),1.35,Color("cedee7"))
	stone(Vector3(-.118,0,.262),Vector3(.286,.192,.187),2.95,Color("fff8dd"))

func stone(at:Vector3,scale:Vector3,turn:float,face:Color) -> void:
	var shape:=Basis(Vector3.UP,turn)*Basis.from_scale(scale)
	# Each column runs from the buried root to the light-catching shoulder
	# then the exposed top. Keep the beds irregular around the fracture.
	var corners:=[
		[Vector3(.88,0,-.35),Vector3(.97,.40,-.33),Vector3(.68,.75,-.22)],
		[Vector3(.94,0,.32),Vector3(.86,.48,.38),Vector3(.69,.68,.18)],
		[Vector3(.43,0,.88),Vector3(.47,.61,.82),Vector3(.31,.71,.53)],
		[Vector3(-.16,0,.96),Vector3(-.15,.52,.88),Vector3(-.12,.82,.45)],
		[Vector3(-.78,0,.63),Vector3(-.59,.66,.69),Vector3(-.39,.93,.20)],
		[Vector3(-.95,0,-.11),Vector3(-.84,.63,-.06),Vector3(-.61,.96,-.13)],
		[Vector3(-.55,0,-.86),Vector3(-.64,.57,-.72),Vector3(-.32,.99,-.53)],
		[Vector3(.25,0,-.97),Vector3(.19,.37,-.85),Vector3(.17,.84,-.63)]]
	var top:=PackedVector3Array()
	var center:=at+shape*Vector3(.08,.878,-.01)
	for i in corners.size():
		var one:Array=corners[i]
		var two:Array=corners[(i+1)%corners.size()]
		var a:Vector3=at+shape*one[0]
		var b:Vector3=at+shape*two[0]
		var c:Vector3=at+shape*one[1]
		var d:Vector3=at+shape*two[1]
		var e:Vector3=at+shape*one[2]
		var f:Vector3=at+shape*two[2]
		var base:=face.lerp(COLD,.89)
		var mid:=face.lerp(COLD,.22+.105*(i%3))
		# Broken mineral bands taper across adjacent faces. End the vein
		# at a real vertex so it reads at grazing angles without a decal.
		var left:=a.lerp(c,.75 if i%2 else .58)
		var right:=b.lerp(d,.58 if i%2 else .75)
		var seam:=left.lerp(c,.24 if i in [2,5] else .04)
		var tail:=right.lerp(d,.24 if i in [1,4] else .04)
		quad(b,a,left,right,base,mid)
		quad(right,left,seam,tail,mid.darkened(.19),face.lerp(WARM,.53))
		quad(tail,seam,c,d,mid.darkened(.15),mid.lightened(.15))
		quad(d,c,e,f,mid,face)
		top.append(e)
	lid(top,center,face.lerp(WARM,.19),face.lightened(.24))

func scree() -> void:
	for piece in [Vector3(-.36,.06,.106),Vector3(.045,.05,.389),Vector3(.165,.043,.35),Vector3(.358,.064,-.226),Vector3(-.403,.043,.194)]:
		var at:=Vector3(piece.x,0,piece.z)
		chip(at,piece.y,Color("c1b499"))
	sprig(Vector3(-.347,0,.18),.149,.32,5)
	sprig(Vector3(.168,0,.347),.126,1.1,4)
	sprig(Vector3(.366,0,-.192),.12,.6,4)

func chip(at:Vector3,r:float,tone:Color) -> void:
	lid(circle(at,r,5),at+Vector3(.26,.82,-.22)*r,tone.darkened(.48),tone)

func pickets() -> void:
	# A shallow arch across each span. Each picket is cut from one board,
	# with a shoulder chamfer and a narrower bevel down the painted sides.
	for i in 5:
		var x:=(i-2)*.198
		var h:=.998-absf(i-2)*.045
		var at:=Vector3(x,0,0)
		var base:=rectangle(at,.081,.049,.012)
		var shoulder:=rectangle(at+Vector3.UP*(h-.113),.081,.049,.012)
		var tip:=rectangle(at+Vector3.UP*h,.019,.042,.009)
		var dye:=Color("d4dbea") if i%2 else Color("ebedff")
		join(base,shoulder,COLD,dye)
		join(shoulder,tip,dye,Color.WHITE)
		lid(tip,at+Vector3.UP*h,WARM,Color.WHITE)
		# Brushed edges, knot scars and an unpainted sliver near the foot.
		for sign_z in [-1.,1.]:
			var z:float=sign_z*.0497
			var s:float=sign_z
			var score:=Vector3(x+.052*s,.065+.032*(i%3),z)
			tri(score,score+Vector3(.007*s,.14,0),score+Vector3(.003*s,.521,0),COLD,dye,Color.WHITE)
			var g:=Vector3(x-.052*s,.33+.041*sin(i),z)
			tri(g,g+Vector3(.008*s,.094,0),g+Vector3(-.003*s,.146,0),dye,COLD,dye)
			tri(g+Vector3(.015*s,.119,0),g+Vector3(.02*s,.137,0),g+Vector3(.008*s,.274,0),dye,COLD,dye)
	for y in [.255,.672]:
		timber(Vector3(0,y,-.082),Vector3(1.,.113,.081),.014,Color("c8cbdc"))

func hardware() -> void:
	# Domed brass nail heads on the face, dark straps on the back rails.
	for y in [.255,.672]:
		for i in 5:
			var at:=Vector3((i-2)*.198,y,.0499)
			for j in 6:
				var a:=j*TAU/6.
				var b:=(j+1)*TAU/6.
				tri(at+Vector3.BACK*.009,at+Vector3(cos(a),sin(a),0)*.017,at+Vector3(cos(b),sin(b),0)*.017,
					WARM,BRONZE,GOLD)
		for side in [-1.,1.]:
			plate(Vector3(side*.396,y,-.123),.028,.05,-1.,BRONZE)
			plate(Vector3(side*.396,y,-.1325),.014,.016,-1.,GOLD)

func ceramic() -> void:
	# Wide fired-clay lip, undercut, tapered flutes, and a hollow return
	# below the soil. The subtle belly catches a broad warm highlight.
	var body:=Color("d7e4fc")
	var rim:=Color("fff4db")
	lathe([Vector2(.208,0),Vector2(.242,.026),Vector2(.242,.061),Vector2(.225,.075),
		Vector2(.268,.132),Vector2(.292,.318),Vector2(.279,.355),Vector2(.284,.38),
		Vector2(.331,.391),Vector2(.346,.418),Vector2(.342,.452),Vector2(.323,.471),
		Vector2(.29,.471),Vector2(.274,.45),Vector2(.269,.401)],
		[COLD,body,body,COLD,body,Color.WHITE,body,COLD,COLD,body,rim,Color.WHITE,rim,body,COLD],16)

func mulch() -> void:
	lathe([Vector2(.227,.079),Vector2(.248,.092),Vector2(.249,.107)],[BRONZE,GOLD,WARM],16)
	lathe([Vector2(.289,.303),Vector2(.296,.315),Vector2(.288,.326)],[BRONZE,GOLD,WARM],16)
	for i in 8:
		var a:=i*TAU/8.
		var radial:=Vector3(cos(a),0,sin(a))
		var width:=radial.cross(Vector3.UP)*.052
		var low:=radial*.268+Vector3.UP*.148
		var high:=radial*.284+Vector3.UP*.285
		var middle:=low.lerp(high,.56)
		var boss:=middle+radial*.019
		tri(low,middle-width,boss,BRONZE,GOLD,GOLD)
		tri(middle-width,high,boss,GOLD,WARM,GOLD)
		tri(high,middle+width,boss,GOLD,BRONZE,WARM)
		tri(middle+width,low,boss,BRONZE,BRONZE,GOLD)
	var earth:=Vector3.UP*.424
	lid(circle(earth,.276,16),earth+Vector3.UP*.014,SOIL.darkened(.33),Color("86513b"))
	for i in 11:
		var at:=earth+Vector3(cos(i*2.4),.025,sin(i*2.4))*(.127+.05*(i%3))
		chip(at,.022+.01*(i%3),Color("ca9265") if i%3 else Color("796058"))
	sprig(earth+Vector3(.102,.007,.063),.124,.7,4)
	sprig(earth+Vector3(-.152,.007,-.06),.107,.19,4)

func trunk() -> void:
	# Alternating sheaths with a leaning axis and a flared root collar.
	var collar:=circle(Vector3.ZERO,.092,9)
	for i in 8:
		var y:=(i+1)/8.
		var tip:=Vector3(.031*sin(y*TAU),y,.026*sin(y*PI))
		var ridge:=circle(tip-Vector3.UP*.021,.075-y*.021,9)
		var neck:=circle(tip,.067-y*.022,9)
		join(collar,ridge,Color("684137"),Color("d59655"))
		join(ridge,neck,Color("deae68"),Color("54312b"))
		collar=neck
	lid(collar,Vector3.UP,BRONZE,GOLD)

func frond() -> void:
	# A bent spine with two ranks of separated, curling leaflets.
	for i in 7:
		var f:=float(i)/7.
		var next:=float(i+1)/7.
		var base:=Vector3(.61*f,.11*sin(PI*f)-.062*f,0)
		var end:=Vector3(.61*next,.11*sin(PI*next)-.062*next,0)
		var x:=Vector3.BACK*(.018-.011*f)
		quad(base-x,base+x,end+x,end-x,Color("74ab48"),TIP)
		for side in [-1.,1.]:
			var breadth:=.022+.09*sin(PI*f+.22)
			var tip:=base+Vector3(.134-.051*f,-.052-.055*f,side*breadth)
			var dir:=Vector3(.053,.013,-side*.026)
			vane(base,tip,-dir*side,Vector3.UP*(.013+.027*sin(f*PI)),Color("327b59"),Color("9fc753").lerp(TIP,f))

func boxwood() -> void:
	# Bevelled cedar shell with a projecting rim and recessed front panels.
	var base:=rectangle(Vector3.ZERO,.404,.233,.035)
	var foot:=rectangle(Vector3.UP*.061,.428,.25,.038)
	var body:=rectangle(Vector3.UP*.279,.454,.276,.033)
	join(base,foot,COLD,Color("bbc5da"))
	join(foot,body,Color("95a2b9"),Color("ecefff"))
	timber(Vector3(0,.064,0),Vector3(.894,.048,.536),.012,Color("bac4d3"))
	timber(Vector3(0,.304,0),Vector3(.973,.076,.6),.019,Color("d1deed"))
	for side in [-1.,1.]:
		for i in 3:
			var at:=Vector3(.268*(i-1),.173,.271*side)
			timber(at,Vector3(.242,.155,.035),.012,Color.WHITE)

func bed() -> void:
	var earth:=Vector3.UP*.344
	lid(rectangle(earth,.427,.244,.041),earth+Vector3.UP*.014,SOIL,Color("714937"))
	for side in [-1.,1.]:
		for post in [-1.,1.]:
			plate(Vector3(.4*post,.172,.277*side),.022,.103,side,BRONZE)
			for y in [.109,.241]:
				plate(Vector3(.4*post,y,.287*side),.011,.011,side,GOLD)
		for i in 4:
			sprig(Vector3((i-1.5)*.204,.346,.139*side),.148,.6*i+side,4)

func flowers(id:String) -> void:
	for i in 7:
		var base:=Vector3((i%4-1.5)*.201+.096*float(i>3),.347,.105 if i<4 else -.108)
		var rise:=.24+.094*sin(i*2.32)+(.105 if i>3 else 0.)
		var tip:=base+Vector3(.042*cos(i*5.),rise,-.044*sin(i))
		join(circle(base,.014,5),circle(tip,.008,5),SHADE,LEAF)
		sprig(base,.134+.039*float(i%2),i*1.731,4)
		if id=="lavender":
			for j in 4:
				var bud:=tip+Vector3(.016*sin(j*2.4),.035*j,.017*cos(j*2.4))
				var tint:=Color("9557cc").lerp(Color("dfacff"),.23*j)
				var rim:=circle(bud,.055-.006*j,5)
				lid(rim,bud+Vector3.UP*.062,tint,tint.lightened(.27))
				join(circle(bud-Vector3.UP*.032,.018,5),rim,Color("46236f"),tint)
			continue
		var rose:=id=="roses"
		var bloom:=Color("f0415b").lerp(Color("ff927a"),.34*(i%3)) if rose else Color("ffb334")
		for j in 7:
			var a:=TAU*j/7.+i*1.49
			var ray:=Vector3(cos(a),0,sin(a))
			var height:=.042+.019*sin(j*2.39) if rose else .01
			vane(tip,tip+ray*.103+Vector3.UP*height,ray.cross(Vector3.UP)*.043,
				Vector3.UP*.013,bloom.darkened(.22),bloom.lightened(.37))
		var center:=tip+Vector3.UP*.014
		lid(circle(center,.041,7),center+Vector3.UP*(.065 if rose else .027),Color("922d40") if rose else BRONZE,
			Color("ff8574") if rose else WARM)

func hedge() -> void:
	# Shorn facets form a single hedge. The bright new growth breaks the
	# silhouette on the crown and on both faces of the planter.
	var root:=rectangle(Vector3.UP*.358,.369,.208,.085)
	var foot:=rectangle(Vector3.UP*.515,.459,.311,.101)
	var crown:=rectangle(Vector3(.006,.871,.021),.445,.303,.069)
	var clip:=rectangle(Vector3(.021,.955,.036),.355,.184,.074)
	join(root,foot,Color("132c32"),SHADE)
	join(foot,crown,SHADE,Color("44854f"))
	join(crown,clip,Color("529248"),Color("90b450"))
	lid(clip,Vector3(-.174,.987,.036),Color("78aa4e"),Color("b0bd63"))
	for side in [-1.,1.]:
		for i in 15:
			var h:=.538+i%3*.124
			var at:=Vector3(-.327+(i%5)*.157+.02*sin(i*5.),h,side*.319+.014)
			var tip:=at+Vector3(.043*cos(i*3.),.099+.032*sin(i),side*.039)
			vane(at,tip,Vector3.RIGHT*.051*side,Vector3.BACK*.041*side,SHADE,LEAF.lightened(.05*(i%3)))
		for i in 5:sprig(Vector3((i-2)*.166,.938,side*.153+.033),.092,.73*i,3)

func amphora() -> void:
	var body:=Color("ccdaf5")
	var mid:=Color("aabbcd")
	lathe([Vector2(.302,0),Vector2(.32,.074),Vector2(.29,.132),Vector2(.177,.159),
		Vector2(.114,.226),Vector2(.119,.299),Vector2(.238,.389),Vector2(.358,.622),
		Vector2(.367,.721),Vector2(.318,.823),Vector2(.188,.912),Vector2(.176,1.017),
		Vector2(.221,1.086),Vector2(.318,1.138),Vector2(.328,1.19),Vector2(.31,1.212),
		Vector2(.268,1.212),Vector2(.243,1.15),Vector2(.142,1.02)],
		[COLD,body,Color.WHITE,mid,COLD,body,COLD,Color.WHITE,body,Color.WHITE,mid,
			COLD,mid,body,Color.WHITE,WARM,WARM,COLD,Color("1f2739")],14)
	lid(circle(Vector3.UP*1.024,.151,14),Vector3.UP*1.017,COLD,Color("0e1f26"))

func handles() -> void:
	lathe([Vector2(.358,.638),Vector2(.369,.652),Vector2(.378,.697),Vector2(.365,.724)],
		[BRONZE,GOLD,BRONZE,GOLD],14)
	lathe([Vector2(.209,1.068),Vector2(.242,1.085),Vector2(.25,1.102)],[GOLD,WARM,BRONZE],14)
	for side in [-1.,1.]:
		var path:=[Vector3(.319,.744,0),Vector3(.431,.846,0),Vector3(.431,.994,0),
			Vector3(.348,1.047,0),Vector3(.155,1.008,0)]
		var last:=PackedVector3Array()
		for i in path.size():
			var p:Vector3=path[i]
			p.x*=side
			var angle:float=[-1.1,-.48,.39,1.2,1.64][i]*side
			var ring:=PackedVector3Array()
			for vertex in circle(Vector3.ZERO,.036,7):
				ring.append(p+vertex.rotated(Vector3.BACK,angle))
			if i:join(last,ring,BRONZE if i==1 else GOLD,WARM if i==3 else GOLD)
			last=ring
