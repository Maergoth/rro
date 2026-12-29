extends RefCounted
## One physical hand contact circle across all wheels. Spoke, rim and horn
## construction can change without breaking the driver's articulated grip.
const Trim=preload("res://scripts/car_trim.gd")
const INK=Color("111821")
const PAD=Color("2f3845")
var t:=Trim.new()

func build(parent:Node3D,material:ShaderMaterial,d) -> void:
	var style:String=d.wheel
	var metal:Color=d.chrome
	var rim:Color=d.rim
	var classic:bool=style in ["ring","banjo","drilled"]
	t.tube(Vector3(0,0,-.055),Vector3(0,0,-.02),.049,INK,28)
	t.rim(.189,.02,0.,rim,-PI,PI,80,16)
	if d.piping or d.wood:
		t.rim(.178,.0012,.0167,d.stitch)
	if d.sporting:
		t.rim(.189,.021,0.,d.accent,-.036,.036,4)
		if d.luxury:
			for a:float in [-.075,.075]:t.rim(.189,.0206,0.,metal,a-.01,a+.01,3)
	for side:float in [-1.,1.]:
		if d.sporting or d.luxury:
			t.rim(.185,.018,.005,PAD,side*1.19,side*1.90,16)
			for i in 15:
				var a:=side*(1.21+i*.046)
				t.rim(.171,.001,.017,d.stitch,a,a+.021,2,5)
	match style:
		"ring":
			t.rim(.127,.005,.024,metal,PI*.5,PI*1.5,40)
			for s:float in [-1.,1.]:
				t.tube(Vector3(s*.02,0,.008),Vector3(s*.19,.002,0),.014,metal)
				t.tube(Vector3(s*.03,0,.02),Vector3(s*.139,0,.023),.01,metal)
		"banjo":
			for a:float in [1.65,-1.65,PI]:
				t.place(Vector3.ZERO,0.,0.,a)
				for j in range(-2,3):
					t.tube(Vector3(.005*j,.037,0),Vector3(.008*j,.183,0),.0027,metal)
				t.plate(Vector3(0,.137,.005),.041,.011,.01,metal)
		"drilled":
			for a:float in [1.68,-1.68,PI]:
				t.place(Vector3.ZERO,0.,0.,a)
				t.plate(Vector3(0,.104,.008),.048,.164,.018,metal,.019)
				for j in 3:
					var at:=Vector3(0,.089+j*.032,.008)
					t.tube(at,at+Vector3.BACK*.002,.012-j*.002,INK,14)
		"bar","oval":
			var slim:=style=="oval"
			t.plate(Vector3(0,-.011,0),.373,.077 if slim else .056,.03,INK,.028)
			t.plate(Vector3(0,-.012,.004),.335,.04 if slim else .025,.012,d.trim,.019)
			if slim:t.plate(Vector3(0,-.022,.006),.316,.003,.006,Color(d.accent,0.))
		"cross":
			for a:float in [1.29,-1.29,2.37,-2.37]:
				t.place(Vector3.ZERO,0.,0.,a)
				t.plate(Vector3(0,.1,.003),.043,.172,.02,INK,.016)
				t.plate(Vector3(0,.117,.006),.021,.099,.009,d.trim,.009)
				t.plate(Vector3(0,.137,.008),.004,.042,.004,d.accent)
		_:
			for s:float in [-1.,1.]:
				t.place(Vector3(.109*s,-.021,0.),0.,0.,.21*s)
				t.plate(Vector3.ZERO,.152,.054,.034,INK,.018)
				t.plate(Vector3(0.,-.004,.005),.139,.044,.016,metal,.014)
				t.plate(Vector3(0.,.002,.009),.13,.034,.014,d.trim,.013)
				if style=="race":
					for j in 4:t.plate(Vector3(.025-j*.014,0,.011),.008,.023,.004,INK)
				elif d.sporting:
					for j in 4:t.plate(Vector3(s*.005,j*.005-.006,.01),.05,.002,.002,PAD)
				t.place(Vector3.ZERO)
				t.tube(Vector3(.046*s,-.041,-.01),Vector3(.018*s,-.184,-.01),.011,metal)
			if style!="fork":t.plate(Vector3(0.,-.112,0.),.039,.141,.031,d.trim,.019)
	t.place(Vector3.ZERO)
	if classic:
		t.tube(Vector3(0,0,-.023),Vector3(0,0,.024),.067,metal,48)
		t.tube(Vector3(0,0,.02),Vector3(0,0,.027),.058,d.leather,48)
		t.rim(.044,.002,.027,metal)
	elif style=="oval":
		t.plate(Vector3.ZERO,.205,.108,.043,metal,.054)
		t.plate(Vector3(0,0,.015),.195,.101,.021,d.leather,.05)
		t.plate(Vector3(0,0,.02),.158,.074,.007,INK,.037)
	else:
		var radius:=.019 if style in ["bar","race"] else .062
		var width:=.143 if style=="race" else .174
		t.plate(Vector3.ZERO,width,.13,.051,INK,radius)
		t.plate(Vector3(0,0,.008),width-.012,.12,.023,metal,radius)
		t.panel(Vector3(0,0,.023),Vector3(width-.021,.112,.02),d.trim if style=="race" else PAD,radius,.009,7)
		if style in ["cross","race"]:
			for x:float in [-.047,.047]:
				for y:float in [-.032,.032]:t.tube(Vector3(x,y,.023),Vector3(x,y,.027),.005,metal,6)
	var z:=.032
	t.rim(.032,.0018,z,metal)
	t.tube(Vector3(0,0,.014),Vector3(0,0,z),.03,INK,40)
	t.rim(.016,.002,z+.002,d.accent,-PI*.5,PI*.5,16)
	t.tube(Vector3(0,.021,z),Vector3(0,.021,z+.005),.003,d.accent)
	t.plate(Vector3(0,-.004,z+.004),.046,.004,.003,metal)
	t.plate(Vector3(0,-.011,z+.004),.026,.003,.003,metal)
	t.build(parent,material,"Steering")
