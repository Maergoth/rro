extends RefCounted
## The bath cross section also defines the animated waterline. Each model is
## baked once, including taps, individual feet, panels and inlays.
const FINISH={
	"brook-bath":[0.53,0.31,"f0e3c9","fcf2e4","86b6bc","panel"],
	"mint-bath":[0.61,1,"589f8d","fff6da","dba45f","feet"],
	"lido-bath":[0.55,0.34,"116375","d5f4e9","6ec4bb","tiles"],
	"timber-bath":[0.72,0.8,"ba6c38","efc481","434244","staves"],
	"haven-bath":[0.59,1,"3f516b","fff0cf","d7e1e5","feet"],
	"lily-bath":[0.62,1,"cb7f83","ffecd9","f6c885","fluted"],
	"graphite-bath":[0.57,0.63,"303742","687684","e8a175","slab"],
	"tide-bath":[0.66,0.39,"6c9eb7","f3fcff","e5ecef","spa"],
	"copper-bath":[0.71,0.94,"ad5034","fcdfb4","f3b965","studs"],
	"hinoki-bath":[0.78,1,"8d4b2b","ebaf62","edbf6f","staves"],
	"cenote-bath":[0.65,0.87,"0b525d","509c96","f8c264","spa"],
	"riviera-bath":[0.64,0.36,"643550","ffe1c7","fcbb71","tiles"],
	"swan-bath":[0.7,1,"483458","f4e5fd","ffd989","feet"],
	"aurora-bath":[0.73,0.79,"173548","d5fcf4","fbd67e","sunrise"]
}
const BRIGHT:="fff2ca"
const DARK:="2d3943"
const N:=48

static func point(r:Vector2,power:float,i:float,scale:float,y:float) -> Vector3:
	var t:=TAU*i/N
	var x:=cos(t)
	var z:=sin(t)
	return Vector3(r.x*scale*signf(x)*pow(absf(x),power),y,r.y*scale*signf(z)*pow(absf(z),power))

# Sweep from the underside up and over the rolled lip, then back down into the well.
static func _strip(art,r:Vector2,p:float,lo:Vector2,hi:Vector2,color:String,start:=0,end:=N) -> void:
	art.surface.set_color(Color(color))
	for i in range(start,end):
		var a:=point(r,p,i,lo.x,lo.y)
		var b:=point(r,p,i+1,lo.x,lo.y)
		var c:=point(r,p,i+1,hi.x,hi.y)
		var d:=point(r,p,i,hi.x,hi.y)
		art.surface.set_normal((d-a).cross(b-a).normalized() if lo.x>0 else Vector3.DOWN)
		if lo.x>0:
			art.surface.add_vertex(a)
			art.surface.add_vertex(b)
			art.surface.add_vertex(c)
		if hi.x>0:
			art.surface.add_vertex(a)
			art.surface.add_vertex(c)
			art.surface.add_vertex(d)

static func _band(art,r:Vector2,p:float,s:float,y:float,thickness:float,tint:String) -> void:
	_strip(art,r,p,Vector2(s-.018,y),Vector2(s,y+.006),tint)
	_strip(art,r,p,Vector2(s,y+.006),Vector2(s,y+thickness),tint)
	_strip(art,r,p,Vector2(s,y+thickness),Vector2(s-.018,y+thickness+.005),tint)

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	var finish:Array=FINISH[id]
	var h:float=finish[0]
	var p:float=finish[1]
	var body:String=finish[2]
	var glaze:String=finish[3]
	var metal:String=finish[4]
	var style:String=finish[5]
	var r:=Vector2(w,d)*.495
	var floating:=style=="feet"
	var slatted:=style=="staves"
	var b:=.149 if floating else .055
	var foot:=.66 if floating else (.90 if style in ["staves","tiles","panel","spa"] else .77)
	var a:=Vector2(foot,b+.057)
	var z:=Vector2(.964,h-.062)
	_strip(art,r,p,Vector2(0,b),Vector2(foot-.09,b),body)
	_strip(art,r,p,Vector2(foot-.09,b),a,body)
	if floating:
		for x in [-1,1]:
			for k in [-1,1]:
				var heel:=Vector3(x*r.x*.49,0,k*r.y*.39)
				var tilt:=Vector3(-k*.26,0,x*.22)
				art._part("ball",heel+Vector3(0,.047,0),Vector3(.068,.047,.061),metal)
				art._part("bowl",heel+Vector3(-x*.018,.122,-k*.018),Vector3(.049,.088,.048),metal,tilt)
				art._part("ball",heel+Vector3(-x*.032,.184,-k*.03),Vector3(.087,.049,.068),metal)
				for toe in [-.031,0.,.031]:
					art._part("pearl",heel+Vector3(toe,.028,k*.041),Vector3(.019,.026,.023),BRIGHT)
	else:
		_strip(art,r,p,Vector2(foot-.11,0),Vector2(foot-.11,b+.01),DARK)
		_band(art,r,p,foot-.096,.011,.026,metal)
	var panels:=style in ["panel","tiles","staves","fluted","sunrise"]
	if panels:
		var rows:=4 if style=="tiles" else 1
		for j in rows:
			var u:=a.lerp(z,float(j)/rows)
			var v:=a.lerp(z,float(j+1)/rows)
			var line:=v.lerp(u,.055 if rows>1 else .013)
			for i in N:
				var shade:=body
				if style=="tiles" and (i+2*j)%6 in [1,4]:shade=metal
				elif style=="sunrise" and (i%12 in [0,5,6,11]):shade="277c86"
				elif (i+j)%2:shade=Color(body).lightened(.068).to_html(false)
				_strip(art,r,p,u,line,shade,i,i+1)
				if not j and (style!="panel" or i%4==0):
					var from:=point(r,p,i,a.x,a.y)
					var to:=point(r,p,i,z.x,z.y)
					var size:=.018 if style=="fluted" else .005
					var tint:=metal if style in ["sunrise","panel"] else Color(body).darkened(.22).to_html(false)
					art._part("button",(from+to)*.5,Vector3(size,from.distance_to(to)*.5,size),tint,Basis(Quaternion(Vector3.UP,(to-from).normalized())).get_euler())
			_strip(art,r,p,line,v,glaze)
	else:_strip(art,r,p,a,z,body)
	for t in [.16,.87] if slatted or style in ["studs","sunrise"] else [.06]:
		var band:=a.lerp(z,t)
		_band(art,r,p,band.x+.014,band.y,.033 if slatted else .016,metal)
		if style in ["studs","sunrise"]:
			for i in range(0,N,2):
				art._part("pearl",point(r,p,i+1,band.x+.013,band.y+.012),Vector3.ONE*.013,BRIGHT)
	_strip(art,r,p,z,Vector2(.998,h-.04),body)
	_strip(art,r,p,Vector2(.998,h-.04),Vector2(1,h-.012),metal)
	_strip(art,r,p,Vector2(1,h-.012),Vector2(.984,h),BRIGHT)
	_strip(art,r,p,Vector2(.984,h),Vector2(.891,h),glaze)
	_strip(art,r,p,Vector2(.891,h),Vector2(.87,h-.023),glaze)
	var floor_y:=b+.084
	_strip(art,r,p,Vector2(.87,h-.023),Vector2(.63,floor_y+.025),glaze)
	_strip(art,r,p,Vector2(.63,floor_y+.025),Vector2(.59,floor_y),glaze)
	_strip(art,r,p,Vector2(.59,floor_y),Vector2(0,floor_y),glaze)
	var plug:=Vector3(.45*r.x,floor_y+.002,0)
	art._part("disk",plug,Vector3(.049,.003,.049),metal)
	art._part("button",plug+Vector3.UP*.004,Vector3(.027,.002,.027),DARK)
	for i in 5:
		art._part("button",plug+Vector3.UP*.007+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/5)*.018,Vector3(.004,.001,.004),BRIGHT)
	if style in ["spa","sunrise"]:
		for i in [6,9,15,18,30,33,39,42]:
			var jet:=point(r,p,i,.763,h*.727)
			var axis:=Vector3(-jet.x/r.x,0,-jet.z/r.y).normalized()
			var tilt:=Basis(Quaternion(Vector3.UP,axis)).get_euler()
			art._part("disk",jet,Vector3(.041,.027,.041),metal,tilt)
			art._part("button",jet+axis*.028,Vector3(.025,.005,.025),DARK,tilt)
	if style in ["spa","sunrise","slab"] or id=="swan-bath":
		art._soft(Vector3(-.883*r.x,h-.001,0),Vector3(.156,.094,r.y*.74),DARK if style=="slab" else body,Vector3(0,0,-.28))
		for k in [-1,1]:
			art._soft(Vector3(-.882*r.x,h+.002,r.y*.273*k),Vector3(.162,.097,.018),metal,Vector3(0,0,-.28))
	_taps(art,r,h,metal,style in ["slab","spa","sunrise","panel"])

static func _taps(art,r:Vector2,h:float,metal:String,square:bool) -> void:
	var at:=Vector3(.936*r.x,h,0)
	for side in [-1,1]:
		var base:=at+Vector3(-.018,0,side*.102)
		art._part("disk",base+Vector3.UP*.014,Vector3(.044,.015,.044),metal)
		art._part("button",base+Vector3.UP*.044,Vector3(.023,.024,.023),metal)
		art._soft(base+Vector3.UP*.073,Vector3(.087,.022,.024),metal)
		if not square:art._soft(base+Vector3.UP*.074,Vector3(.022,.025,.086),metal)
		art._part("disk",base+Vector3.UP*.089,Vector3(.012,.006,.012),"c04e36" if side<0 else "40859e")
	var length:=r.x*.396
	var reach:=at+Vector3(-length,.19,0)
	art._part("disk",at+Vector3.UP*.015,Vector3(.043,.016,.043),metal)
	if square:
		art._soft(at+Vector3.UP*.092,Vector3(.049,.19,.078),metal)
		art._soft(at+Vector3(-length*.5,.193,0),Vector3(length+.048,.036,.079),metal)
	else:
		art._part("disk",at+Vector3.UP*.108,Vector3(.022,.18,.022),metal)
		art._part("disk",at+Vector3(-length*.5,.19,0),Vector3(.019,length*.5,.019),metal,Vector3(0,0,PI*.5))
		for pos in [reach,at+Vector3.UP*.19]:
			art._part("ball",pos,Vector3.ONE*.025,metal)
	art._part("disk",reach-Vector3.UP*.02,Vector3(.027,.022,.027),metal)
	art._part("disk",reach-Vector3.UP*.044,Vector3(.019,.003,.019),DARK)

static func mount(_art,model:MeshInstance3D,id:String,w:float,d:float) -> void:
	var finish:Array=FINISH[id]
	model.set_meta("basin",{"r":Vector2(w,d)*.495,"height":float(finish[0]),"power":float(finish[1]),
		"base":.233 if finish[5]=="feet" else .139,"jets":finish[5] in ["spa","sunrise"]})
