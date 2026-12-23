extends RefCounted
## All parts are baked into the shared furniture mesh. Lamp mounts are local
## to the fitting, so a rotated item lights the same point on its shade.
const CREAM:="ffefd1"
const ASH:="eac696"
const BRASS:="e5b456"
const HONEY:="c98947"
const WALNUT:="714032"
const NAVY:="214b66"
const SAGE:="719973"
const OCHRE:="e4a23d"
const TEAL:="196969"
const IRON:="26343d"
const SADDLE:="ac5839"
const INK:="383142"
const BLUSH:="e9a8ac"
const PLUM:="552b58"
const SILVER:="c0deea"
const INDIGO:="354a84"
const ICE:="78dfea"
const CLAY:="b6503e"
const TURQUOISE:="128683"

const WEAVES:={
	"harbor-runner":[NAVY,CREAM,"58bab7","e57047"],
	"orchard-weave":[SAGE,"fff1d4","a6c495","be4533"],
	"metro-rug":[TEAL,OCHRE,"ea754b",CREAM],
	"foundry-runner":[IRON,SADDLE,"e8ae66","758b8c"],
	"sakura-round":[INK,BLUSH,"ac5772",CREAM],
	"royale-carpet":[PLUM,BRASS,"803869","ffe4a9"],
	"glacier-weave":[INDIGO,ICE,"5984b7","f2ffff"],
	"solstice-round":[CLAY,TURQUOISE,BRASS,"ffe6a9"]
}

# Stitched motifs are flat triangles in normalized cloth coordinates. Layers
# keep edges clear of the backing without six box faces per thread.
class Weave:
	var surface:SurfaceTool
	var radius:Vector2

	func _init(tool:SurfaceTool,size:Vector2) -> void:
		surface=tool
		radius=size
		surface.set_normal(Vector3.UP)

	func point(p:Vector2,level:int) -> void:
		surface.add_vertex(Vector3(p.x*radius.x,.007+.00085*level,p.y*radius.y))

	func patch(level:int,color:String,points:Array) -> void:
		surface.set_color(Color(color))
		var a:Vector2=points[0]
		for i in range(1,points.size()-1):
			var b:Vector2=points[i]
			var c:Vector2=points[i+1]
			if (b-a).cross(c-a)<0.:
				point(c,level)
				point(b,level)
			else:
				point(b,level)
				point(c,level)
			point(a,level)

	func block(level:int,color:String,p:Vector2,r:Vector2) -> void:
		var v:=r*Vector2(1,-1)
		patch(level,color,[p-r,p+v,p+r,p-v])

	func link(level:int,color:String,a:Vector2,b:Vector2,width:float) -> void:
		var v:=(b-a).orthogonal().normalized()*width*.5
		patch(level,color,[a-v,b-v,b+v,a+v])

	func oval(level:int,color:String,p:Vector2,r:Vector2,n:=12,angle:=0.) -> void:
		var points:=[]
		for i in n:points.append(p+(Vector2.from_angle(i*TAU/n)*r).rotated(angle))
		patch(level,color,points)

	func star(level:int,color:String,p:Vector2,r:Vector2,n:int,inner:float,angle:=0.) -> void:
		for i in n:
			var a:=i*TAU/n+angle
			patch(level,color,[p,p+Vector2.from_angle(a-PI/n)*r*inner,
				p+Vector2.from_angle(a)*r,p+Vector2.from_angle(a+PI/n)*r*inner])

	func arc(level:int,color:String,p:Vector2,r:Vector2,ratio:float,start:float,span:float,n:int) -> void:
		var u:=Vector2.from_angle(start)*r
		for i in n:
			var v:=Vector2.from_angle(start+span*(i+1)/n)*r
			patch(level,color,[p+u,p+v,p+v*ratio,p+u*ratio])
			u=v

static func _carpet(art,id:String,w:float,d:float,reverse:bool) -> void:
	var yarn:Array=WEAVES[id]
	var ground:String=yarn[1 if reverse else 0]
	var trim:String=yarn[0 if reverse else 1]
	var accent:String=yarn[2]
	var thread:String=yarn[3]
	var circular:=id.ends_with("-round")
	var half:=Vector2(w,d if circular else d-.1)*.5
	if circular:
		# A twenty-sided base cut through the outer stitched border.
		# The rolled binding now follows the full circumference at floor level.
		var surf:SurfaceTool=art.surface
		var first:=Vector3.RIGHT*half.x
		var path:=[Vector2(.994,.001),Vector2(1.,.004),Vector2(.998,.007),Vector2(.989,.009),Vector2(.981,.007)]
		for i in 96:
			var angle:=(i+1)*TAU/96.
			var last:=Vector3(half.x*cos(angle),0.,half.y*sin(angle))
			for j in 4:
				var low:Vector2=path[j]
				var high:Vector2=path[j+1]
				surf.set_color(Color(thread if j==1 and i%2==0 else trim))
				var n:Vector3=((first+last).normalized()*(high.y-low.y)+Vector3.UP*(low.x-high.x)*half.x).normalized()
				surf.set_normal(n)
				var a:=first*low.x+Vector3.UP*low.y
				var b:=last*low.x+Vector3.UP*low.y
				var c:=last*high.x+Vector3.UP*high.y
				var e:=first*high.x+Vector3.UP*high.y
				for p in [a,b,c,a,c,e]:surf.add_vertex(p)
			surf.set_color(Color(ground))
			surf.set_normal(Vector3.UP)
			for p in [first*.981,last*.981,Vector3.ZERO]:surf.add_vertex(p+Vector3.UP*.007)
			first=last
	else:
		art._box(Vector3(0,.004,0),Vector3(w,.006,d-.1),ground)
	var q:=Weave.new(art.surface,half)
	if circular:
		q.arc(1,trim,Vector2.ZERO,Vector2.ONE*.969,.976,0.,TAU,48)
		q.arc(1,accent,Vector2.ZERO,Vector2.ONE*.931,.927,0.,TAU,48)
		for i in 36:
			q.oval(2,thread,Vector2.from_angle(i*TAU/36.)*.894,Vector2(.026,.026),4)
	else:
		# Taper the fringe into the cloth. A second yarn catches the light
		# along each tie, both below the top of the backing.
		var knots:=ceili(w/.049)
		for side in [-1.,1.]:
			for i in knots:
				var x:=w*((i+.5)/knots-.5)
				var start:=Vector2(x,(d*.5-.058)*side)/half
				var end:=Vector2(x+.004*sin(i*2.),(d*.5-.003)*side)/half
				var u:=Vector2(.012/half.x,0)
				q.patch(-3,trim if i%4<2 else CREAM,[start-u,start+u,end+u*.8,end-u*.8])
				q.patch(-2,accent,[start-u*.43,start-u*.17,end-u*.17,end-u*.43])
		for i in 3:
			q.block(i+1,[trim,accent,ground][i],Vector2.ZERO,Vector2.ONE-Vector2.ONE*(.014+i*.018)/half)
		for side in [-1.,1.]:
			for i in 16:
				var x:=(i-7.5)*.107
				q.block(4,trim,Vector2(x,.916*side),Vector2(.031,.008))
	match id:
		"harbor-runner":
			for side in [-1.,1.]:
				for i in 3:
					q.block(4,accent if i==1 else trim,Vector2(0,(.756+i*.051)*side),Vector2(.76,.013))
			if reverse:
				# Admiralty anchor, rope eye, stock and pointed flukes.
				q.arc(4,trim,Vector2(0,-.51),Vector2(.21,.088),.61,0.,TAU,20)
				q.block(4,trim,Vector2(0,.056),Vector2(.064,.495))
				q.block(4,trim,Vector2(0,-.311),Vector2(.485,.032))
				q.arc(4,trim,Vector2(0,.156),Vector2(.67,.423),.836,.42,PI-.84,24)
				for side in [-1.,1.]:
					var p:=Vector2(.583*side,.345)
					q.patch(5,thread,[p+Vector2(-.21,.057),p+Vector2(.08*side,-.127),p+Vector2(.21,.057)])
					q.oval(5,thread,Vector2(.48*side,-.311),Vector2(.089,.036))
				for i in 7:q.link(5,accent,Vector2(-.11,.07*i-.209),Vector2(.11,.07*i-.16),.025)
			else:
				for i in 4:
					var k:=1. if i%2 else -1.
					var p:=Vector2(.064*k,(i-1.5)*.341)
					var body:=thread if i%3==0 else accent
					q.patch(4,body,[p-Vector2(.267*k,0),p-Vector2(.686*k,.115),p-Vector2(.686*k,-.115)])
					q.oval(5,body,p,Vector2(.45,.115))
					for j in 2:q.block(6,trim,p-Vector2((.088+j*.112)*k,0),Vector2(.034,.094))
					q.oval(6,ground,p+Vector2(.257*k,-.018),Vector2(.05,.021),8)
					for j in 2:q.oval(5,trim,p+Vector2((.54+j*.095)*k,-.05-j*.062),Vector2(.039,.016),8)
		"orchard-weave":
			if reverse:
				for i in 3:
					var y:=(i-1)*.538
					q.link(4,trim,Vector2(-.84,y),Vector2(.84,y),.034)
					for j in 7:
						var p:=Vector2((j-3)*.228,y)
						for k in [-1.,1.]:
							q.oval(5,accent if k<0 else trim,p+Vector2(.034,.128*k),Vector2(.119,.052),8,k*1.065)
						q.oval(6,thread,p,Vector2(.051,.069),8)
			else:
				for i in 9:
					var x:=(i-4)*.19
					for j in 7:
						var tone:=trim if i%2==0 and j%2==0 else accent
						if i%2==0 or j%2==0:q.block(4,tone,Vector2(x,(j-3)*.241),Vector2(.095,.1205))
				for i in 3:
					var p:=Vector2((i-1)*.537,.23 if i%2 else -.154)
					for k in [-1.,1.]:q.oval(5,thread,p+Vector2(.068*k,0),Vector2(.152,.242),16,-.17*k)
					q.link(6,WALNUT,p+Vector2(0,-.157),p+Vector2(-.04,-.361),.03)
					q.oval(7,TEAL,p+Vector2(.066,-.336),Vector2(.113,.061),8,-.497)
					q.oval(6,trim,p+Vector2(.135,-.083),Vector2(.026,.069),8,-.36)
		"metro-rug":
			if reverse:
				q.oval(4,thread,Vector2(.387,-.467),Vector2(.303,.303),32)
				for i in 10:
					var h:float=[4,6,3,7,5,2,4,3,5,6][i]*.16
					var x:=(i-4.5)*.175
					q.block(5,trim if i%3 else WALNUT,Vector2(x,.468-h*.5),Vector2(.0875,h*.5))
					for j in int(h/.16):
						q.block(6,accent if j%3 else thread,Vector2(x,.39-j*.16),Vector2(.048,.025))
					q.block(5,trim,Vector2(x,.698),Vector2(.0875,.156))
					for j in 3:q.block(6,thread,Vector2(x,.58+j*.11),Vector2(.068 if (i+j)%2 else .035,.012))
			else:
				for i in 3:
					for j in 3:
						var p:=Vector2(i-1,j-1)*.56
						var a:=(i*3+j)*PI*.5
						q.block(4,[thread,trim,accent][(i+j)%3],p,Vector2.ONE*.264)
						q.arc(5,ground,p,Vector2.ONE*.244,.46,a,PI,12)
						q.oval(5,[accent,thread,trim][(i+j)%3],p-Vector2.from_angle(a+PI*.5)*.122,Vector2.ONE*.103)
						q.oval(6,ground,p,Vector2.ONE*.051,4)
		"foundry-runner":
			for side in [-1.,1.]:
				for j in 13:
					q.oval(4,accent,Vector2(.783*side,(j-6)*.131),Vector2(.044,.022),8)
			if reverse:
				for i in 8:
					var p:=Vector2(0,(i-3.5)*.188+.156)
					for side in [-1.,1.]:
						q.patch(4,[trim,thread,accent,trim][i%4],[p,p+Vector2(.656*side,-.194),
							p+Vector2(.656*side,-.328),p+Vector2(0,-.134)])
			else:
				for i in 3:
					var p:=Vector2(.115 if i%2 else -.115,(i-1)*.528)
					var r:=Vector2(.566,.281)
					var metal:=accent if i%2 else trim
					q.star(4,metal,p,r,14,.724,PI/14. if i%2 else 0.)
					q.oval(5,metal,p,r*.824,28)
					q.oval(6,ground,p,r*.625,28)
					for j in 6:q.link(7,metal,p,p+Vector2.from_angle(j*TAU/6.)*r*.68,.055)
					q.oval(8,thread,p,r*.328,8)
					q.oval(9,ground,p,r*.157,8)
		"sakura-round":
			if reverse:
				for i in range(-2,3):
					for j in range(-2,3):
						var p:=Vector2(i,j)*.302
						if p.length()>.648:continue
						q.arc(4,trim,p,Vector2.ONE*.21,.86,0.,TAU,24)
						q.oval(5,thread,p,Vector2.ONE*.053,4)
			else:
				q.link(3,accent,Vector2(-.687,.468),Vector2(.035,.147),.065)
				for branch in [Vector2(-.421,-.459),Vector2(.13,-.599),Vector2(.636,-.165),Vector2(.392,.386)]:
					var p:Vector2=branch
					q.link(3,accent,Vector2(-.283,.274),p,.032)
					for i in 2:
						var center:=p if i==0 else p.lerp(Vector2(-.283,.274),.5)
						var r:=.082 if i else .146
						for j in 5:
							var a:=j*TAU/5.-.36
							q.oval(4,trim if not i else thread,center+Vector2.from_angle(a)*r*.713,Vector2(r*.681,r*.476),8,a)
						q.oval(5,BRASS,center,Vector2.ONE*r*.303,8)
		"royale-carpet":
			if reverse:
				for s in [-1.,1.]:
					for i in 5:
						var a:=Vector2(.839*s,.793-i*.131)
						q.link(4,accent,a,Vector2(.436*s,0),.035)
						q.link(4,accent,a*Vector2(1,-1),Vector2(.436*s,0),.035)
				for i in 4:q.oval(5+i,[trim,thread,accent,trim][i],Vector2.ZERO,Vector2(.585,.841)*(1.-.211*i),4)
				q.star(9,thread,Vector2.ZERO,Vector2(.193,.325),8,.28)
			else:
				for j in 4:
					for i in 4:
						var p:=Vector2((i-1.5)*.438,(j-1.5)*.429+.172)
						q.arc(4,trim,p,Vector2(.204,.35),.896,PI,PI,16)
						for k in 7:q.link(4,trim,p,p+Vector2.from_angle(PI+(k+1)*PI/8.)*Vector2(.193,.338),.016)
						q.oval(5,accent,p-Vector2(0,.078),Vector2(.074,.124))
						q.oval(6,thread,p-Vector2(0,.086),Vector2(.037,.073))
		"glacier-weave":
			if reverse:
				for i in 5:
					for j in 3:
						var p:=Vector2((i-2)*.344,(j-1)*.55)
						var r:=Vector2(.156,.256)
						q.star(4,trim if (i+j)%2 else accent,p,r,6,.523)
						q.star(5,thread,p,r*.671,6,.268)
						q.oval(6,trim,p,r*.206,6)
			else:
				q.oval(4,thread,Vector2(.395,-.48),Vector2(.182,.30),24)
				for i in 3:
					var p:=Vector2((i-1)*.46,-.803 if i==1 else -.423)
					var l:=Vector2(p.x-.42,.255)
					var r:=Vector2(p.x+.42,.255)
					var level:=5 if i!=1 else 7
					q.patch(level,accent,[l,p,Vector2(p.x,.255)])
					q.patch(level,trim,[Vector2(p.x,.255),p,r])
					q.patch(level+1,thread,[l.lerp(p,.674),p,r.lerp(p,.674)])
				for i in 6:
					var x:=.867-i*.095
					q.block(4,trim if i%2 else accent,Vector2(0,.333+i*.095),Vector2(x,.032))
					q.block(5,thread,Vector2(x*.445,.333+i*.095),Vector2(.133,.032))
				# Short wind-blown trails and snow glints in the open sky.
				for i in 7:
					var p:=Vector2(-.778+.047*i,-.542-.104*sin(i*.413))
					q.link(5,trim,p,p+Vector2(.029,-.016),.009)
				for p in [Vector2(-.34,-.68),Vector2(.76,-.628),Vector2(-.59,-.766)]:
					q.star(5,thread,p,Vector2(.031,.055),4,.31)
		"solstice-round":
			if reverse:
				q.arc(3,accent,Vector2.ZERO,Vector2.ONE*.623,.968,0.,TAU,48)
				for i in 12:
					var a:=i*TAU/12.
					var p:=Vector2.from_angle(a)*.609
					q.oval(4,thread,p,Vector2.ONE*.126,16)
					q.oval(5,ground,p+Vector2.from_angle(a)*.071,Vector2.ONE*.102,16)
					q.star(4,accent,Vector2.from_angle(a+PI/12.)*.762,Vector2.ONE*.06,4,.366)
				q.star(5,trim,Vector2.ZERO,Vector2.ONE*.382,8,.49)
				q.star(6,thread,Vector2.ZERO,Vector2.ONE*.258,8,.41,PI/8.)
			else:
				q.star(3,trim,Vector2.ZERO,Vector2.ONE*.842,16,.588)
				q.star(4,accent,Vector2.ZERO,Vector2.ONE*.786,16,.558,PI/16.)
				q.oval(5,ground,Vector2.ZERO,Vector2.ONE*.411,32)
				q.arc(6,thread,Vector2.ZERO,Vector2.ONE*.373,.91,0.,TAU,32)
				q.star(7,trim,Vector2.ZERO,Vector2.ONE*.308,8,.479)
				q.oval(8,accent,Vector2.ZERO,Vector2.ONE*.167,16)

const LIGHTS:={
	"harbor-beacon":[Vector3(0,.898,0),"ffc276"],
	"orchard-lamp":[Vector3(0,.986,0),"ffd894"],
	"metro-tulip":[Vector3(0,1.48,0),"ffe5a9"],
	"foundry-tripod":[Vector3(0,1.345,.156),"fff1ce"],
	"sakura-lantern":[Vector3(0,.694,0),"ffd2ba"],
	"royale-arc":[Vector3(.269,1.303,0),"ffcd79"],
	"glacier-crystal":[Vector3(0,1.435,0),"ace5ff"],
	"solstice-sundial":[Vector3(0,1.415,0),"ffbd6d"]
}

static func mount(_art,model:MeshInstance3D,id:String,_w:float,_d:float) -> void:
	if LIGHTS.has(id):
		model.set_meta("light_point",LIGHTS[id][0])
		model.set_meta("light_tint",Color(LIGHTS[id][1]))

static func _beam(art,a:Vector3,b:Vector3,width:float,tint:String,depth:=0.) -> void:
	var v:=b-a
	var angles:=Quaternion(Vector3.UP,v.normalized()).get_euler()
	art._box((a+b)*.5,Vector3(width,v.length(),depth if depth else width),tint,angles)

static func _radial(angle:float) -> Vector3:
	return Vector3(sin(angle),0,cos(angle))

static func _disc(art,p:Vector3,r:float,h:float,color:String) -> void:
	art._part("disk",p,Vector3(r,h*.5,r),color)

static func _post(art,p:Vector3,h:float,width:float,tint:String) -> void:
	art._part("button",p+Vector3.UP*h*.5,Vector3(width*.5,h*.5,width*.5),tint)

static func _lamp(art,id:String,w:float,d:float) -> void:
	var p:Vector3=LIGHTS[id][0]
	match id:
		"harbor-beacon":
			# A tapered lighthouse and lantern room on a coiled cable reel.
			for y in [.025,.54]:
				_disc(art,Vector3(0,y,0),.22,.05,ASH)
				_disc(art,Vector3(0,y,0),.222,.012,NAVY)
			_disc(art,Vector3(0,.28,0),.126,.47,NAVY)
			for i in 10:_disc(art,Vector3(0,.08+i*.047,0),.131,.032,CREAM if i%3 else ASH)
			art._part("bowl",Vector3(0,.676,0),Vector3(.131,.111,.131),CREAM,Vector3(PI,0,0))
			for i in 2:
				_disc(art,Vector3(0,.635+i*.081,0),.124-i*.016,.033,NAVY)
			_disc(art,p-Vector3.UP*.11,.141,.035,BRASS)
			art._begin_shade()
			_disc(art,p,.102,.199,"ffe1a4")
			art._end_shade()
			for i in 8:_post(art,p+_radial(i*TAU/8.)*.109-Vector3.UP*.106,.217,.016,NAVY)
			_disc(art,p+Vector3.UP*.104,.137,.022,BRASS)
			art._part("cone",p+Vector3.UP*.151,Vector3(.155,.046,.155),NAVY,Vector3(PI,0,0))
			art._part("pearl",p+Vector3.UP*.21,Vector3.ONE*.027,BRASS)
		"orchard-lamp":
			for side in [-1.,1.]:
				for z in [-.181,.181]:
					art._box(Vector3(side*.183,.279,z),Vector3(.048,.558,.048),HONEY)
				for i in 5:
					art._box(Vector3(side*.18,.31,(i-2)*.066),Vector3(.024,.438,.048),SAGE)
			art._box(Vector3(0,.106,0),Vector3(.37,.04,.383),HONEY)
			_stack(art,Vector3(0,.126,0),3,0)
			art._box(Vector3(0,.497,0),Vector3(.352,.112,.384),SAGE)
			art._box(Vector3(0,.5,.198),Vector3(.312,.092,.018),CREAM)
			art._part("pearl",Vector3(0,.5,.215),Vector3.ONE*.012,BRASS)
			art._box(Vector3(0,.568,0),Vector3(w,.046,d),HONEY)
			_disc(art,Vector3(0,.608,0),.079,.034,BRASS)
			art._part("ball",Vector3(0,.707,0),Vector3(.124,.106,.124),SAGE)
			_post(art,Vector3(0,.774,0),.136,.067,BRASS)
			art._begin_shade()
			art._part("tumbler",p,Vector3(.19,.122,.19),CREAM,Vector3(PI,0,0))
			art._end_shade()
			for i in 16:
				var u:=_radial(i*TAU/16.)
				_beam(art,p+u*.19-Vector3.UP*.12,p+u*.158+Vector3.UP*.12,.008,ASH)
			for side in [-1.,1.]:
				var radius:=.192 if side<0 else .16
				art._part("rim",p+Vector3.UP*.12*side,Vector3(radius,.128,radius),SAGE)
			art._part("ball",p,Vector3(.046,.072,.046),"fff8e3")
			_post(art,Vector3(.123,.734,0),.146,.005,BRASS)
			art._part("pearl",Vector3(.123,.734,0),Vector3.ONE*.018,BRASS)
		"metro-tulip":
			_disc(art,Vector3(0,.027,0),.187,.054,WALNUT)
			_disc(art,Vector3(0,.062,0),.128,.025,OCHRE)
			art._part("cone",Vector3(0,.145,0),Vector3(.105,.078,.105),TEAL,Vector3(PI,0,0))
			_post(art,Vector3(0,.177,0),1.049,.043,WALNUT)
			for i in 3:
				var u:=_radial(i*TAU/3.)
				var stem:=p+u*.122+Vector3.UP*((i-1)*.154-.106)
				var joint:=Vector3(0,.941+i*.128,0)
				_disc(art,joint,.035,.032,BRASS)
				_beam(art,joint,stem,.019,BRASS)
				var tint:String=[TEAL,OCHRE,"e7603d"][i]
				art._part("pearl",stem,Vector3.ONE*.034,WALNUT)
				art._part("bowl",stem+Vector3.UP*.077,Vector3(.093,.08,.093),tint)
				art._begin_shade()
				art._part("ball",stem+Vector3.UP*.15,Vector3.ONE*.079,CREAM)
				art._end_shade()
				art._part("rim",stem+Vector3.UP*.154,Vector3(.095,.071,.095),BRASS)
		"foundry-tripod":
			for i in 3:
				var u:=_radial(i*TAU/3.+PI/6.)
				var foot:=u*.202
				_post(art,foot,.064,.044,IRON)
				_beam(art,foot+Vector3.UP*.043,u*.038+Vector3.UP*1.104,.042,SADDLE)
				_beam(art,u*.122+Vector3.UP*.55,Vector3(0,.49,0),.016,IRON)
			_disc(art,Vector3(0,1.092,0),.089,.08,IRON)
			_post(art,Vector3(0,1.113,0),.09,.048,BRASS)
			art._box(Vector3(0,1.2,0),Vector3(.338,.032,.041),IRON)
			var center:=Vector3(0,1.38,0)
			var tilt:=Vector3(PI*.5+.22,0,0)
			var axis:=Basis.from_euler(tilt).y
			art._part("disk",center,Vector3(.139,.157,.139),IRON,tilt)
			for j in 4:
				art._part("disk",center+axis*(j*.039-.126),Vector3(.144,.008,.144),SADDLE,tilt)
			for side in [-1.,1.]:
				art._box(center+Vector3(side*.153,-.078,0),Vector3(.032,.219,.044),IRON)
				art._part("button",center+Vector3.RIGHT*side*.166,Vector3(.039,.016,.039),BRASS,Vector3(0,0,PI*.5))
			art._part("disk",p,Vector3(.15,.014,.15),SADDLE,tilt)
			art._begin_shade()
			art._part("ball",p+axis*.018,Vector3(.123,.033,.123),"fff3ca",tilt)
			art._end_shade()
			for i in 10:
				art._part("pearl",p+axis*.015+Basis.from_euler(tilt)*_radial(i*TAU/10.)*.135,Vector3.ONE*.009,SILVER)
		"sakura-lantern":
			art._begin_shade()
			art._box(p,Vector3(.301,1.083,.301),"ffe6c2")
			art._end_shade()
			for y in [.131,1.255]:
				art._box(Vector3(0,y,0),Vector3(.394,.046,.394),INK)
				art._box(Vector3(0,y+.027,0),Vector3(.342,.015,.342),ASH)
			for i in 4:
				var a:=i*PI*.5
				var u:=_radial(a)
				var v:=_radial(a+PI*.5)
				art._box((u+v)*.164+Vector3.UP*.648,Vector3(.034,1.296,.034),INK)
				for j in 8:
					art._box(u*.157+Vector3.UP*(.228+j*.133),Vector3(.313,.011,.013),ASH,Vector3(0,a,0))
				for side in [-1.,1.]:
					art._box(p+u*.157+v*.059*side,Vector3(.011,1.083,.014),INK,Vector3(0,a,0))
					art._box(p+u*.167+Vector3.UP*.265*side,Vector3(.171,.171,.012),BLUSH,Vector3(0,a,.785))
					art._box(p+u*.175+Vector3.UP*.265*side,Vector3(.094,.094,.007),CREAM,Vector3(0,a,.785))
					art._box(p+u*.181+Vector3.UP*.265*side,Vector3(.045,.045,.006),INK,Vector3(0,a,.785))
		"royale-arc":
			var foot:=Vector3(-.295,0,0)
			_disc(art,foot+Vector3.UP*.035,.172,.07,PLUM)
			_disc(art,foot+Vector3.UP*.079,.143,.021,BRASS)
			_post(art,foot+Vector3.UP*.078,1.442,.036,BRASS)
			_post(art,foot+Vector3.UP*.156,.91,.046,WALNUT)
			var start:=foot+Vector3.UP*1.517
			for j in 16:
				var a:=(j+1)*PI/16.
				var end:=Vector3(-.013-.282*cos(a),1.517+.292*sin(a),0)
				_beam(art,start,end,.026,BRASS)
				start=end
			_post(art,p+Vector3.UP*.135,.087,.028,BRASS)
			art._begin_shade()
			art._part("bowl",p+Vector3.UP*.037,Vector3(.195,.117,.195),PLUM,Vector3(PI,0,0))
			art._part("ball",p-Vector3.UP*.085,Vector3(.148,.068,.148),"ffe9a6")
			art._end_shade()
			for j in 12:
				var a:=j*TAU/12.
				for side in [-1.,1.]:
					_beam(art,p+_radial(a)*.196-Vector3.UP*.08,p+_radial(a+.255*side)*.134+Vector3.UP*.154,.011,BRASS)
			art._part("rim",p-Vector3.UP*.081,Vector3(.199,.184,.199),BRASS)
		"glacier-crystal":
			for j in 3:_disc(art,Vector3(0,.024+j*.04,0),.201-j*.042,.048,INDIGO if j%2==0 else SILVER)
			_post(art,Vector3(0,.108,0),1.142,.042,SILVER)
			art._begin_shade()
			_crystal(art,p,.124,.175)
			art._end_shade()
			for side in [-1.,1.]:
				_beam(art,Vector3(0,.181,0),Vector3(.058*side,.897,0),.022,INDIGO)
				_beam(art,Vector3(.058*side,.897,0),Vector3(0,1.209,0),.022,INDIGO)
				art._part("rim",p,Vector3(.219,.151,.219),SILVER,Vector3(PI*.5,side*.553,0))
				_disc(art,p+Vector3.UP*side*.19,.036,.063,INDIGO)
				art._part("pearl",p+Vector3(.16*side,.106,-.101*side),Vector3.ONE*.037,ICE)
			art._part("rim",p,Vector3(.216,.102,.216),INDIGO,Vector3(.28,0,-.25))
		"solstice-sundial":
			for i in 3:
				var u:=_radial(i*TAU/3.)
				_beam(art,u*.202+Vector3.UP*.001,u*.163+Vector3.UP*1.064,.036,BRASS)
				_disc(art,Vector3(0,.102+i*.459,0),.208,.053,CLAY)
				_disc(art,Vector3(0,.131+i*.459,0),.188,.012,TURQUOISE)
			_stack(art,Vector3(0,.137,0),3,3)
			_disc(art,Vector3(0,1.079,0),.096,.058,BRASS)
			_post(art,Vector3(0,1.106,0),.254,.039,TURQUOISE)
			art._part("rim",p,Vector3(.155,.216,.155),CLAY,Vector3(PI*.5,0,0))
			art._begin_shade()
			art._part("ball",p,Vector3(.137,.137,.083),"ffe291")
			art._end_shade()
			for i in 20:
				var u:=Vector3(cos(i*TAU/20.),sin(i*TAU/20.),0)
				_beam(art,p+u*.13,p+u*(.177 if i%2 else .212),.023,TURQUOISE if i%2 else BRASS,.036)

static func _triangle(art,a:Vector3,b:Vector3,c:Vector3,tint:String,two_sided:=false) -> void:
	var surface:SurfaceTool=art.surface
	var normal:=(c-a).cross(b-a).normalized()
	surface.set_color(Color(tint))
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	if two_sided:
		surface.set_normal(-normal)
		surface.add_vertex(c)
		surface.add_vertex(b)
		surface.add_vertex(a)

static func _crystal(art,p:Vector3,r:float,h:float) -> void:
	for i in 8:
		var a:=p+_radial(i*PI*.25)*r
		var b:=p+_radial((i+1)*PI*.25)*r
		_triangle(art,p+Vector3.UP*h,b,a,["ecffff",ICE,SILVER,"9eeff5"][i%4])
		_triangle(art,p-Vector3.UP*h,a,b,[ICE,"439bcb","6eb5e7",SILVER][i%4])

const BOOKS:=[TEAL,OCHRE,"c55b49",INDIGO,"85b6a2","975374","b54237",NAVY]

# Inlaid page edges and foil are only visible on the exposed face.
static func _inlay(art,p:Vector3,u:Vector3,v:Vector3,tint:String) -> void:
	_triangle(art,p-u-v,p-u+v,p+u+v,tint)
	_triangle(art,p-u-v,p+u+v,p+u-v,tint)

static func _stack(art,p:Vector3,count:int,first:int) -> void:
	for i in count:
		var spine:String=BOOKS[(first+i)%BOOKS.size()]
		var tilt:=Vector3(0,sin(first+i*3.6)*.114,0)
		var basis:=Basis.from_euler(tilt)
		var center:=p+Vector3.UP*(i+.5)*.047
		var w:=.287-.014*(i%3)
		art._box(center,Vector3(w-.012,.037,.172),CREAM,tilt)
		for k in [-1.,1.]:
			art._box(center+Vector3.UP*.021*k,Vector3(w,.005,.182),spine,tilt)
			_inlay(art,center+basis*Vector3(w*.356*k,0,.094),basis.x*.004,Vector3.UP*.0175,BRASS)
		art._box(center+basis.z*.087,Vector3(w,.044,.01),spine,tilt)
		_inlay(art,center+basis.z*.094,basis.x*w*.225,Vector3.UP*.007,ASH)

const HERBS:=[
	["216451","428854","76b854","acd365"], # mint
	["31594c","4e7968","7dab82","b7cf97"], # sage
	["184c3e","207254","419b68","80bd5b"], # tea
	["264c30","538541","8bb038","c1d95a"]  # basil
]
const SOIL:="4f372b"

# Fold each leaf down its midrib. Both sides are visible on the overhead
# shelves and apart from the stem each leaf takes just eight triangles.
static func _leaf(art,root:Vector3,tip:Vector3,width:float,tint:String) -> void:
	var vein:=tip-root
	var side:=Vector3(vein.z,0,-vein.x).normalized()*width
	var middle:=root+vein*.49
	var ridge:=middle+Vector3.UP*width*.55
	for k in [-1.,1.]:
		var edge:Vector3=middle+side*k
		_triangle(art,root,edge,ridge,tint,true)
		_triangle(art,ridge,edge,tip,tint,true)

static func _sprig(art,p:Vector3,r:float,h:float,kind:int,angle:float) -> void:
	var green:Array=HERBS[kind]
	var shoot:=_radial(angle)*r*.228+Vector3.UP*h
	_beam(art,p,p+shoot,.01,green[0])
	if kind in [1,2]:
		for j in 5:
			var tip:=p+_radial(angle+j*TAU/5.)*r*.88+Vector3.UP*h*(.31+.128*(j%2))
			_leaf(art,p+shoot*.07,tip,r*.241,green[j%3])
	for i in 14:
		var t:=i/14.
		var root:=p+shoot*(.145+t*.84)
		var extent:=r*(.908-t*.31)
		var tip:=root+_radial(angle+i*2.4)*extent+Vector3.UP*h*(.04+.245*t)
		_leaf(art,root,tip,extent*(.286 if kind in [1,2] else .404),green[mini(3,floori(i*.2)+i%2)])

static func _pot(art,base:Vector3,r:float,h:float,glaze:String,trim:String) -> void:
	art._part("bowl",base+Vector3.UP*h*.5,Vector3(r,h*.5,r),glaze)
	_disc(art,base+Vector3.UP*h*.91,r*1.047,h*.133,trim)
	_disc(art,base+Vector3.UP*h,r*.91,.009,SOIL)

static func _garden(art,id:String,w:float,d:float) -> void:
	match id:
		"orchard-mint":
			art._box(Vector3(0,.227,0),Vector3(w-.102,.254,d-.1),SOIL)
			for k in [-1.,1.]:
				for z in [-.171,.171]:
					art._box(Vector3(.427*k,.216,z),Vector3(.061,.432,.054),HONEY)
				for j in 4:
					art._box(Vector3(0,.119+j*.082,.194*k),Vector3(w-.04,.072,.028),SAGE if j<3 else ASH)
					art._box(Vector3(.421*k,.119+j*.082,0),Vector3(.031,.072,.35),ASH)
					for side in [-1.,1.]:
						art._part("pearl",Vector3(.425*side,.12+j*.082,.21*k),Vector3.ONE*.009,IRON)
			for j in 6:
				_sprig(art,Vector3((j-2.5)*.127,.35,.041 if j%2 else -.041),.143,.229+.047*(j%3),0,j*.873)
			art._box(Vector3(0,.246,.213),Vector3(.284,.126,.018),HONEY)
			art._box(Vector3(0,.246,.224),Vector3(.248,.096,.004),CREAM)
			for k in [-1.,1.]:
				art._box(Vector3(k*.036,.246,.226),Vector3(.084,.031,.003),SAGE,Vector3(0,0,k*.55))
		"foundry-sage":
			var tray:=Vector3(-.103,.389,0)
			for k in [-1.,1.]:
				for side in [-1.,1.]:
					var hub:=tray+Vector3(.429*side,-.2489,.187*k)
					art._part("ring",hub,Vector3(.151,.089,.151),IRON,Vector3(PI*.5,0,0))
					art._part("button",hub,Vector3(.043,.028,.043),BRASS,Vector3(PI*.5,0,0))
					art._box(hub+Vector3(0,.092,-.036*k),Vector3(.048,.223,.044),IRON)
					for j in 3:art._box(hub,Vector3(.211,.014,.016),SADDLE,Vector3(0,0,j*PI/3.))
				_beam(art,Vector3(.373,.428,.149*k),Vector3(.681,.764,.149*k),.035,IRON)
				art._box(tray+Vector3(.541*k,.106,0),Vector3(.035,.228,.407),IRON)
				art._box(tray+Vector3(0,.111,.19*k),Vector3(1.103,.228,.03),SADDLE)
				for j in 5:
					art._part("pearl",tray+Vector3((j-2)*.25,.115,.205*k),Vector3.ONE*.014,SILVER)
			art._box(Vector3(.685,.768,0),Vector3(.057,.051,.369),SADDLE)
			art._box(tray+Vector3.UP*.102,Vector3(1.061,.194,.374),SOIL)
			for y in [0.,.214]:art._box(tray+Vector3.UP*y,Vector3(1.14,.039,.421),IRON)
			art._box(tray+Vector3.UP*.237,Vector3(1.059,.015,.354),SOIL)
			for j in 6:_sprig(art,tray+Vector3((j-2.5)*.173,.236,0),.17,.261+.045*(j%3),1,j*1.239)
		"sakura-trellis":
			for k in [-1.,1.]:
				art._box(Vector3(.409*k,.035,0),Vector3(.099,.07,.443),INK)
				art._box(Vector3(.409*k,.753,-.119),Vector3(.059,1.476,.056),INK)
			for j in 6:
				art._box(Vector3((j-2.5)*.133,.815,-.132),Vector3(.022,1.242,.027),ASH)
			for j in 8:
				art._box(Vector3(0,.184+j*.183,-.125),Vector3(.824,.025,.024),ASH)
			art._box(Vector3(0,1.477,-.124),Vector3(w,.06,.103),INK)
			for j in 4:
				var p:=Vector3(-.204 if j%2 else .204,.197+j*.245,.052)
				art._box(p+Vector3(0,-.018,-.022),Vector3(.356,.036,.334),INK)
				_pot(art,p,.148,.186,BLUSH,INK)
				_sprig(art,p+Vector3.UP*.185,.135,.219,2,j*.734)
		"solstice-chives":
			_disc(art,Vector3(0,.046,0),.336,.092,TURQUOISE)
			_pot(art,Vector3(0,.087,0),.44,.358,CLAY,BRASS)
			_disc(art,Vector3(0,.42,0),.452,.027,TURQUOISE)
			for j in 16:
				var a:=j*TAU/16.
				_beam(art,_radial(a)*.318+Vector3.UP*.113,_radial(a+.154)*.433+Vector3.UP*.39,.03,TURQUOISE)
				_beam(art,_radial(a)*.318+Vector3.UP*.113,_radial(a-.154)*.433+Vector3.UP*.39,.018,BRASS)
			for j in 10:
				var p:=_radial(j*TAU/9.)*.283+Vector3.UP*.446
				if j==9:p=Vector3.UP*.446
				for i in 12:
					var h:=.248+.116*sin(i*8.21+j*.815)
					var tip:=p+_radial(i*2.4)*(.039 if i%4==0 else .117)+Vector3.UP*h
					_leaf(art,p,tip,.011,HERBS[2][1+i%3])
					if i%6==0:art._part("pearl",tip,Vector3(.033,.047,.033),"b280c5" if j%2 else "e199bf")
		"basil-pedestal":
			_disc(art,Vector3(0,.028,0),.201,.056,"487567")
			art._part("bowl",Vector3(0,.09,0),Vector3(.157,.039,.157),ASH,Vector3(PI,0,0))
			_post(art,Vector3(0,.114,0),.507,.162,CREAM)
			for j in 10:_post(art,_radial(j*TAU/10.)*.077+Vector3.UP*.145,.446,.023,ASH)
			_disc(art,Vector3(0,.627,0),.145,.069,ASH)
			_pot(art,Vector3(0,.658,0),.209,.249,"487567",OCHRE)
			for j in 5:_sprig(art,_radial(j*TAU/5.)*.06+Vector3.UP*.902,.143,.258+.068*(j%3),3,j*1.44)
		"thyme-barrel":
			_disc(art,Vector3(0,.18,0),.195,.36,SOIL)
			for j in 16:
				var a:=j*PI/8.
				art._box(_radial(a)*.198+Vector3.UP*.19,Vector3(.074,.38,.029),
					[WALNUT,HONEY,SADDLE][j%3],Vector3(0,a,0))
			for y in [.04,.128,.325]:_disc(art,Vector3(0,y,0),.219,.031,IRON)
			for j in 7:
				var a:=j*TAU/7.
				_sprig(art,_radial(a)*.089+Vector3.UP*.356,.099,.161+.039*(j%3),1,a)
		"herb-ladder":
			for k in [-1.,1.]:
				_beam(art,Vector3(k*.435,.011,.406),Vector3(k*.435,1.266,-.291),.044,WALNUT)
				_beam(art,Vector3(k*.435,.003,-.412),Vector3(k*.435,1.266,-.291),.043,WALNUT)
				art._part("button",Vector3(k*.433,1.248,-.291),Vector3(.056,.031,.056),BRASS,Vector3(0,0,PI*.5))
			for j in 3:
				var p:=Vector3(0,.208+j*.409,.307-j*.279)
				art._box(p,Vector3(.855,.198,.278),[TEAL,CLAY,OCHRE][j])
				art._box(p+Vector3.UP*.095,Vector3(.883,.028,.298),ASH)
				art._box(p+Vector3.UP*.111,Vector3(.783,.009,.242),SOIL)
				for i in 5:_sprig(art,p+Vector3((i-2)*.146,.111,0),.124,.191+.021*(i%2),j,i+j*2.15)
		"hanging-herbs":
			_disc(art,Vector3(0,.031,0),.209,.062,WALNUT)
			_disc(art,Vector3(0,.07,0),.193,.017,BRASS)
			var hook:=Vector3(-.188,1.503,0)
			_post(art,Vector3(-.188,.07,0),1.437,.031,IRON)
			for i in 10:
				var a:=(i+1)*PI/10.
				var end:=Vector3(-.087-.101*cos(a),1.503+.108*sin(a),0)
				_beam(art,hook,end,.019,IRON)
				hook=end
			art._part("rim",hook-Vector3.UP*.034,Vector3(.044,.087,.044),BRASS,Vector3(PI*.5,0,0))
			var p:=Vector3(.014,.697,0)
			_pot(art,p,.175,.196,"b76648",CREAM)
			for j in 5:
				var u:=_radial(j*TAU/5.)
				_beam(art,p+u*.174+Vector3.UP*.18,hook-Vector3.UP*.075,.009,HONEY)
				_sprig(art,p+u*.05+Vector3.UP*.193,.113,.214,0,j*1.13)
				_beam(art,p+u*.102+Vector3.UP*.211,p+u*.173+Vector3.UP*.204,.008,SAGE)
				_beam(art,p+u*.173+Vector3.UP*.204,p+u*.158-Vector3.UP*.25,.008,SAGE)
				for i in 6:
					var root:=p+u*(.173-i*.002)+Vector3.UP*(.202-i*.079)
					_leaf(art,root,root+Vector3.DOWN*.088+u.rotated(Vector3.UP,-1.11 if i%2 else 1.11)*.056,.034,HERBS[0][1+i%3])

# Book positions include the thickness of their bindings. The same tilted
# local frame is used for the boards, page blocks and embossed spines.
static func _books(art,p:Vector3,span:float,first:int,angle:=0.) -> void:
	var count:=maxi(1,roundi(span/.074))
	var pitch:=span/count
	var tilt:=Vector3(0,0,angle)
	var basis:=Basis.from_euler(tilt)
	for i in count:
		var n:=i+first
		var h:=.217+.043*sin(n*2.741)
		var depth:=.18+.021*cos(n*2.57)
		var center:=p+basis*Vector3((i-(count-1)*.5)*pitch,h*.5,0)
		var face:=center+Vector3.BACK*(depth*.5+.002)
		var cover:String=BOOKS[n%BOOKS.size()]
		art._box(center,Vector3(pitch-.003,h,depth),cover,tilt)
		_inlay(art,center+basis.y*(h*.5+.001),basis.x*(pitch-.016)*.5,Vector3.FORWARD*(depth-.019)*.5,CREAM)
		_inlay(art,face+basis.y*h*.204,basis.x*(pitch-.019)*.5,basis.y*.006,BRASS if n%3 else CREAM)
		if n%3!=1:_inlay(art,face-basis.y*h*.289,basis.x*(pitch-.01)*.5,basis.y*.0035,ASH)

static func _library(art,id:String,w:float,d:float) -> void:
	match id:
		"harbor-skiff":
			# A beached skiff with a striped transom, curved gunwales and
			# a small ship's wheel in the bow.
			art._box(Vector3(0,.051,0),Vector3(.83,.102,.434),NAVY)
			art._box(Vector3(0,.087,0),Vector3(.845,.018,.439),ASH)
			var profile:=[Vector2(.374,.09),Vector2(.436,.54),Vector2(.422,1.135),
				Vector2(.374,1.43),Vector2(.241,1.706),Vector2(0,1.911)]
			for k in [-1.,1.]:
				for j in profile.size()-1:
					var a:=Vector3(profile[j].x*k,profile[j].y,0)
					var b:=Vector3(profile[j+1].x*k,profile[j+1].y,0)
					_beam(art,a,b,.043,NAVY,.386)
					_beam(art,a+Vector3.BACK*.195,b+Vector3.BACK*.195,.049,ASH,.017)
			for i in 20:
				var y:=.143+i*.088
				var width:=.758 if y<1.411 else (.758-(y-1.411)*1.46)
				art._box(Vector3(0,y,-.171),Vector3(width,.089,.023),CREAM if i%3 else NAVY)
			for i in 5:
				var y:=.139+i*.313
				var span:float=[.763,.842,.862,.839,.783][i]
				art._box(Vector3(0,y,0),Vector3(span,.036,.372),ASH)
				if i==4:continue
				if i==2:
					_stack(art,Vector3(-.19,y+.018,0),4,2)
					_books(art,Vector3(.16,y+.018,.047),.318,3)
				else:_books(art,Vector3(0,y+.018,.047),span-.087,4*i)
			var p:=Vector3(0,1.578,-.134)
			art._part("rim",p,Vector3(.133,.173,.133),HONEY,Vector3(PI*.5,0,0))
			for j in 4:art._box(p,Vector3(.337,.016,.018),HONEY,Vector3(0,0,j*PI*.25))
			art._part("button",p,Vector3(.04,.041,.04),BRASS,Vector3(PI*.5,0,0))
		"metro-steps":
			for k in [-1.,1.]:
				for z in [-.162,.162]:
					_beam(art,Vector3(.661*k,.009,z),Vector3(.599*k,.17,z),.047,WALNUT)
			art._box(Vector3(0,.165,0),Vector3(w,.054,d),WALNUT)
			for j in 3:
				var x:=(j-1)*.466
				var h:=(2+j)*.318
				var shade:String=[TEAL,OCHRE,WALNUT][j]
				art._box(Vector3(x,.18+h*.5,-.172),Vector3(.46,h,.031),shade)
				for side in [-1.,1.]:art._box(Vector3(x+.217*side,.18+h*.5,0),Vector3(.03,h,.376),WALNUT)
				for i in 2+j:
					var y:=.192+.318*i
					art._box(Vector3(x,y+.299,0),Vector3(.464,.038,.398),shade)
					if i==0:
						art._box(Vector3(x,y+.141,.017),Vector3(.386,.254,.327),shade)
						art._box(Vector3(x,y+.144,.188),Vector3(.156,.021,.039),BRASS)
					elif i==2:_stack(art,Vector3(x,y,0),5,j*2)
					else:_books(art,Vector3(x,y,.046),.362,j*3+i)
		"royale-arch":
			art._box(Vector3(0,.069,0),Vector3(w-.012,.138,d-.012),WALNUT)
			art._box(Vector3(0,.093,0),Vector3(w,.019,d),BRASS)
			art._box(Vector3(0,.818,-.181),Vector3(.836,1.392,.023),PLUM)
			for k in [-1.,1.]:
				art._box(Vector3(.423*k,.819,0),Vector3(.083,1.386,.402),PLUM)
				for j in 3:art._box(Vector3((.394+j*.03)*k,.819,.202),Vector3(.011,1.383,.014),BRASS)
			for i in 5:
				var y:=.16+i*.338
				art._box(Vector3(0,y,0),Vector3(.817,.044,.394),WALNUT)
				art._box(Vector3(0,y,.199),Vector3(.777,.012,.008),BRASS)
				if i==4:continue
				var x:=.18 if i%2 else -.18
				_stack(art,Vector3(x,y+.022,.024),4+i%3,i*2)
				_books(art,Vector3(-x,y+.022,.056),.338,2*i+3)
			var p:=Vector3(0,1.512,0)
			for j in 16:
				var a:=Vector3(cos(j*PI/16.),sin(j*PI/16.),0)*.424
				var b:=Vector3(cos((j+1)*PI/16.),sin((j+1)*PI/16.),0)*.424
				_beam(art,p+a,p+b,.081,PLUM,.402)
				_beam(art,p+a+Vector3.BACK*.201,p+b+Vector3.BACK*.201,.025,BRASS,.019)
				_triangle(art,p,p+b,p+a,PLUM,true)
				if j>0:_beam(art,p+Vector3.BACK*.031,p+a+Vector3.BACK*.031,.015,BRASS)
			art._part("ball",p+Vector3.BACK*.051,Vector3(.112,.11,.047),BRASS)
		"glacier-globe":
			art._box(Vector3(0,.06,0),Vector3(w,.12,d),INDIGO)
			for j in 3:
				var x:=(j-1)*.47
				var tiers:=3 if j==1 else 5
				var h:=tiers*.314
				for k in [-1.,1.]:
					art._box(Vector3(x+k*.218,.114+h*.5,0),Vector3(.032,h,.394),INDIGO)
					art._box(Vector3(x+k*.218,.114+h*.5,.2),Vector3(.029,h,.012),ICE)
				for i in tiers:
					var y:=.12+i*.314
					art._box(Vector3(x,y+.296,0),Vector3(.465,.036,.418),SILVER)
					if (j+i)%2:
						_stack(art,Vector3(x,y,0),3+i%3,i+j)
					else:_books(art,Vector3(x,y,.064),.359,i+j*3)
				if j!=1:_crystal(art,Vector3(x,.163+h,.093),.074,.071)
			var p:=Vector3(0,1.347,0)
			_disc(art,Vector3(0,1.089,0),.126,.054,INDIGO)
			_disc(art,Vector3(0,1.135,0),.048,.074,SILVER)
			art._part("ball",p,Vector3.ONE*.164,INDIGO)
			art._part("rim",p,Vector3(.201,.164,.201),SILVER,Vector3(PI*.5,0,0))
			art._part("rim",p,Vector3(.17,.081,.17),SILVER,Vector3(.1,0,.336))
			_beam(art,p-Vector3(.065,.187,0),p+Vector3(.065,.187,0),.016,ICE)
			for j in 10:
				var a:=j*2.399
				var u:=_radial(a)
				var b:=sin(a*1.23)*.843
				var center:=p+(u*cos(b)+Vector3.UP*sin(b))*.147
				art._part("pearl",center,Vector3(.055,.066,.024),ICE if j%3 else SILVER,Vector3(-b,a,.278*j))
		"cookbook-rack":
			for k in [-1.,1.]:
				art._box(Vector3(k*.423,.039,0),Vector3(.068,.078,d),WALNUT)
				_beam(art,Vector3(k*.423,.072,.151),Vector3(k*.423,1.177,-.152),.051,HONEY)
				art._box(Vector3(k*.423,.592,-.164),Vector3(.042,1.096,.053),WALNUT)
			for j in 3:
				var shelf:=Vector3(0,.158+j*.349,.126-j*.095)
				art._box(shelf,Vector3(w,.032,.172),WALNUT)
				art._box(shelf+Vector3(0,.084,.078),Vector3(w-.035,.021,.019),HONEY)
				art._box(shelf+Vector3(0,.154,-.077),Vector3(w-.094,.277,.026),ASH)
				for i in 3:
					var p:=shelf+Vector3((i-1)*.258,.163,0)
					var cover:String=BOOKS[(j*3+i)%BOOKS.size()]
					art._box(p,Vector3(.221,.29,.052),cover)
					art._box(p+Vector3.UP*.145,Vector3(.204,.002,.034),CREAM)
					art._box(p+Vector3(-.091,0,.027),Vector3(.01,.282,.004),BRASS)
					for k in 2:art._box(p+Vector3(0,.114-.029*k,.028),Vector3(.148-.051*k,.014,.004),CREAM)
					art._part("button",p+Vector3(0,-.018,.028),Vector3(.064,.003,.064),CREAM,Vector3(PI*.5,0,0))
					art._part("pearl",p+Vector3(0,-.017,.033),Vector3(.039,.035,.014),[CLAY,OCHRE,TEAL][i])
					art._box(p+Vector3(.011,.023,.039),Vector3(.014,.033,.008),SAGE,Vector3(0,0,-.62))
		"folio-tower":
			art._box(Vector3(0,.046,0),Vector3(w,.092,d),IRON)
			art._box(Vector3(0,.879,-.158),Vector3(.113,1.603,.062),SADDLE)
			for i in 7:
				var p:=Vector3(.04 if i%2 else -.04,.158+i*.245,0)
				art._box(p,Vector3(.352,.028,.346),IRON)
				art._box(p+Vector3.BACK*.173,Vector3(.351,.023,.009),BRASS)
				_stack(art,p+Vector3.UP*.014,3+i%2,i*2)
		"book-tree":
			art._box(Vector3(0,.054,0),Vector3(w,.108,d),"315954")
			art._box(Vector3(0,.902,0),Vector3(.092,1.672,.277),WALNUT)
			for j in 8:
				var k:=1. if j%2 else -1.
				var angle:=.369*k
				var p:=Vector3(.213*k,.232+j*.198,0)
				art._box(p,Vector3(.442,.044,.304),HONEY,Vector3(0,0,angle))
				_books(art,p+Basis(Vector3.BACK,angle)*Vector3(.059*k,.022,.029),.278,3*j,angle)
				_beam(art,Vector3(0,p.y-.16,.11),p+Vector3(k*.052,0,.11),.034,WALNUT)
			art._part("pearl",Vector3(0,1.755,0),Vector3(.076,.085,.076),"407c53")
		"index-bureau":
			art._box(Vector3(0,.069,0),Vector3(w,.138,d),WALNUT)
			art._box(Vector3(0,.396,0),Vector3(w-.032,.528,d-.08),IRON)
			for i in 5:
				for j in 3:
					var p:=Vector3((i-2)*.274,.228+.169*j,.191)
					art._box(p,Vector3(.258,.154,.026),HONEY if (i+j)%3 else SADDLE)
					art._box(p+Vector3(0,.012,.015),Vector3(.132,.071,.01),WALNUT)
					art._box(p+Vector3(0,.012,.021),Vector3(.115,.056,.005),CREAM)
					art._box(p+Vector3(0,-.025,.029),Vector3(.118,.014,.016),BRASS)
			art._box(Vector3(0,1.17,-.174),Vector3(w-.053,1.038,.03),WALNUT)
			for x in [-.677,0.,.677]:
				art._box(Vector3(x,1.17,0),Vector3(.047,1.033,.398),HONEY)
			for j in 4:
				var y:=.677+.332*j
				art._box(Vector3(0,y,0),Vector3(w,.042,d-.018),WALNUT)
				art._box(Vector3(0,y,.222),Vector3(w-.009,.012,.011),BRASS)
				if j==3:continue
				_books(art,Vector3(-.334,y+.021,.062),.574,j*3)
				_books(art,Vector3(.184,y+.021,.062),.241,j*5)
				_stack(art,Vector3(.478,y+.021,.021),3+j,j+1)

static func build(art,id:String,w:float,d:float,reverse:bool) -> void:
	if id in WEAVES:_carpet(art,id,w,d,reverse)
	elif id in LIGHTS:_lamp(art,id,w,d)
	elif id in ["orchard-mint","foundry-sage","sakura-trellis","solstice-chives","basil-pedestal","thyme-barrel","herb-ladder","hanging-herbs"]:
		_garden(art,id,w,d)
	else:_library(art,id,w,d)
