extends RefCounted
## Matching movable parts are cached separately from their carcass so every
## instance can open independently without rebuilding any mesh.
const Forms=preload("res://scripts/collection_lounge.gd")
const INK:="263445"
const OXIDE:="ac4538"
const COPPER:="d08250"
const FOREST:="286b61"
const ASH:="edc58f"
const OAK:="bc7842"
const TEAK:="804632"
const EBONY:="422536"
const CERULEAN:="315e83"
const MINT:="9cc7b1"
const BLUE:="6998b1"
const CREAM:="fff0d7"
const STEEL:="a7c1cd"
const BRASS:="e7b056"
const POWDER:="d8e6db"
const CYAN:="7fe1da"
const RED:="8b2939"
const FRONT:=Vector3(PI*.5,0,0)
const ACROSS:=Vector3(0,0,PI*.5)
const SIDES:=[-1.,1.]
const WARDROBES:={
	"louver-wardrobe":[FOREST,MINT,CREAM,"Louvered closet"],
	"locker-wardrobe":[INK,BLUE,STEEL,"Locker wardrobe"],
	"cane-wardrobe":[TEAK,OAK,ASH,"Cane wardrobe"],
	"arch-wardrobe":[INK,CERULEAN,BRASS,"Arch wardrobe"]
}
const DRESSERS:={
	"tool-dresser":[.941,INK,OXIDE,STEEL],
	"bobbin-dresser":[.977,OAK,ASH,FOREST],
	"waterfall-dresser":[.849,TEAK,"a05d39",BRASS],
	"apothecary-dresser":[1.124,EBONY,TEAK,BRASS]
}
const LIGHTS:={
	"log-nightstand":[Vector3(0,.767,0),"ffac6c"],
	"tripod-nightstand":[Vector3(.064,.841,-.035),"ffe5a7"],
	"stack-nightstand":[Vector3(0,.854,0),"a8e8ff"],
	"moon-nightstand":[Vector3(.037,.872,0),"ffcb83"]
}
# The dimensions are uniform multiples of the existing 16:9 tuner quad.
const DISPLAYS:={
	"tube-tv":[Vector3(-.074,.689,.222),.517],
	"easel-tv":[Vector3(0,1.072,.093),.97],
	"tower-tv":[Vector3(0,1.003,.084),1.131],
	"cinema-tv":[Vector3(0,1.223,.054),1.53]
}

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	if WARDROBES.has(id):_case(art,id,w,d)
	elif DRESSERS.has(id):_dresser(art,id,w,d)
	elif LIGHTS.has(id):_nightstand(art,id,w,d)
	elif DISPLAYS.has(id):_media(art,id,w,d)
	else:_desk(art,id,w,d)

static func mount(art,model:MeshInstance3D,id:String,w:float,d:float) -> void:
	if WARDROBES.has(id):
		model.set_meta("cabinet_name",WARDROBES[id][3])
		for side in [-1,1]:
			var door:=_panel(art,id,w,d,side)
			door.name="Hinge"+str(side)
			door.position=Vector3(side*.438,0,.211)
			model.add_child(door)
	elif DRESSERS.has(id):
		var drawer:=_panel(art,id,w,d,0)
		drawer.name="Drawer"
		model.add_child(drawer)
	elif LIGHTS.has(id):
		model.set_meta("light_point",LIGHTS[id][0])
		model.set_meta("light_tint",Color(LIGHTS[id][1]))
	elif DISPLAYS.has(id):
		model.set_meta("screen_center",DISPLAYS[id][0])
		model.set_meta("screen_scale",DISPLAYS[id][1])

static func panel_geometry(a,id:String,w:float,d:float,side:int) -> String:
	var key:=id+"-panel"+str(side)
	if not a.meshes.has(key):
		a._start()
		if side:_door(a,id,side)
		else:_drawer(a,id,w,d)
		a._finish(key)
	return key

static func _panel(a,id:String,w:float,d:float,side:int) -> MeshInstance3D:
	var key:=panel_geometry(a,id,w,d,side)
	var panel:=MeshInstance3D.new()
	panel.mesh=a.meshes[key]
	return panel

static func _arc(a,p:Vector3,r:Vector2,thick:float,depth:float,tint:String,start:=0.,span:=PI) -> void:
	var path:=PackedVector3Array()
	for i in 17:
		var angle:=start+span*i*.0625
		path.append(p+Vector3(r.x*cos(angle),r.y*sin(angle),0))
	Forms._band(a,path,Vector3.BACK*depth,thick,tint,tint)

static func _knob(a,p:Vector3,r:float,tint:String) -> void:
	a._part("button",p,Vector3(r,.009,r),tint,FRONT)
	a._part("button",p+Vector3.BACK*.011,Vector3(.48*r,.007,.48*r),INK,FRONT)

# Leave a pocket behind each jamb for the wardrobe's retracting doors.
# Hanger hooks, the forward rail and the lower label share the original pose.
static func _case(a,id:String,w:float,d:float) -> void:
	var wood:String=WARDROBES[id][0]
	var paint:String=WARDROBES[id][1]
	var trim:String=WARDROBES[id][2]
	if id=="locker-wardrobe":a._box(Vector3.UP*.064,Vector3(w-.074,.128,d-.051),INK)
	else:Forms._legs(a,.391,.159,.129,.021,wood,trim)
	a._box(Vector3(0,.988,-.217),Vector3(w-.043,1.765,.021),wood)
	a._box(Vector3.UP*.125,Vector3(w,.05,d),wood)
	a._box(Vector3.UP*1.899,Vector3(w,.068,d),wood)
	a._box(Vector3.UP*1.928,Vector3(w,.025,d),trim)
	for side:float in SIDES:
		a._box(Vector3(.456*side,.998,0),Vector3(.039,1.738,d-.012),wood)
		a._box(Vector3(.475*side,1.029,-.004),Vector3(.005,1.552,d-.101),paint)
		for y in [.157,1.844]:
			a._box(Vector3(.39*side,y,-.016),Vector3(.043,.021,.383),trim)
		a._box(Vector3(.343*side,1.46,0),Vector3(.041,.114,.044),trim)
	a._box(Vector3(0,.221,0),Vector3(.71,.16,.384),paint)
	a._box(Vector3(0,.218,.194),Vector3(.638,.136,.011),trim)
	a._box(Vector3(0,.218,.201),Vector3(.622,.119,.008),INK)
	a._part("disk",Vector3(0,1.43,0),Vector3(.011,.366,.011),BRASS,ACROSS)
	a._box(Vector3(0,1.519,-.014),Vector3(.749,.044,.392),paint)
	for side:float in SIDES:
		var p:=Vector3(side*.17,1.636,-.01)
		Forms._pad(a,p,Vector3(.309,.199,.31),OXIDE if side<0 else FOREST)
		Forms._pad(a,p+Vector3.UP*.088,Vector3(.321,.045,.324),CREAM)
		a._box(p+Vector3.BACK*.157,Vector3(.114,.056,.009),trim)
		a._box(p+Vector3.BACK*.164,Vector3(.073,.018,.006),wood)
	if id=="arch-wardrobe":
		var p:=Vector3(0,1.931,0)
		_arc(a,p,Vector2(.446,.258),.052,.38,paint)
		_arc(a,p+Vector3.BACK*.192,Vector2(.446,.258),.02,.014,trim)
		for i:int in range(1,10):
			var angle:=i*PI/10.
			var v:=Vector3(.445*cos(angle),.259*sin(angle),0)
			Forms._rod(a,p,p+v,.014,trim)
		_knob(a,p+Vector3.BACK*.007,.086,trim)
	elif id=="cane-wardrobe":
		for side:float in SIDES:
			a._part("ball",Vector3(.423*side,1.977,0),Vector3(.05,.064,.05),wood)
			a._part("disk",Vector3(.423*side,1.956,0),Vector3(.043,.014,.043),BRASS)
	elif id=="locker-wardrobe":
		for side:float in SIDES:
			for j in 6:a._box(Vector3(side*.477,1.47+j*.037,0),Vector3(.002,.017,.242),INK)

static func _door(a,id:String,side:int) -> void:
	var wood:String=WARDROBES[id][0]
	var paint:String=WARDROBES[id][1]
	var trim:String=WARDROBES[id][2]
	var x:=-.217*side
	a._box(Vector3(x,1.,-.009),Vector3(.427,1.693,.024),paint)
	match id:
		"louver-wardrobe":
			for y in [.576,1.398]:
				a._box(Vector3(x,y,.003),Vector3(.359,.73,.008),FOREST)
				for j in 12:a._box(Vector3(x,y+.058*(j-5.5),.006),Vector3(.341,.046,.01),MINT,Vector3(.224,0,0))
			for y in [.185,.985,1.809]:a._box(Vector3(x,y,.003),Vector3(.419,.036,.018),trim)
		"locker-wardrobe":
			for y in [.286,1.651]:
				for j in 4:a._box(Vector3(x,y+j*.034,.004),Vector3(.256,.016,.007),INK)
			a._box(Vector3(x,1.411,.007),Vector3(.2,.095,.013),STEEL)
			a._box(Vector3(x,1.412,.013),Vector3(.172,.064,.006),CREAM)
			for j in 2:a._box(Vector3(x,1.419-j*.018,.016),Vector3(.102-j*.046,.006,.002),INK)
			for y in [.256,.967,1.726]:a._box(Vector3(-.023*side,y,.004),Vector3(.037,.088,.016),STEEL)
		"cane-wardrobe":
			a._box(Vector3(x,.994,.004),Vector3(.329,1.525,.008),wood)
			for j in 11:a._box(Vector3(x+.027*(j-5),.994,.009),Vector3(.019,1.485,.005),trim)
			for j in 24:a._box(Vector3(x,.304+j*.06,.011),Vector3(.31,.027,.005),"cb955b")
			for y in [.206,1.007,1.768]:a._box(Vector3(x,y,.009),Vector3(.393,.067,.011),wood)
		"arch-wardrobe":
			for i in 3:
				var r:=.164-i*.036
				_arc(a,Vector3(x,1.542,.007),Vector2(r,r*1.36),.012,.01,trim)
				for sx:float in SIDES:a._box(Vector3(x+r*sx,.893,.007),Vector3(.012,1.303,.01),trim)
			for j:int in range(-2,3):
				a._box(Vector3(x,.987+j*.186,.007),Vector3(.105,.105,.01),INK if j%2 else trim,Vector3(0,0,.785))
	var pull:=Vector3(-.382*side,.992,.008)
	a._box(pull,Vector3(.052,.202,.014),wood)
	a._box(pull+Vector3.BACK*.005,Vector3(.024,.14,.008),trim)


# All four top trays expose their own lining, folded shirts and handles.
# Only that tray is movable. The case and the lower fronts remain one mesh.
static func _drawer(a,id:String,w:float,d:float) -> void:
	var h:float=DRESSERS[id][0]
	var paint:String=DRESSERS[id][2]
	var y:=h-.157
	var tray:=w-.163
	a._box(Vector3(0,y-.086,-.009),Vector3(tray,.027,d-.091),OAK)
	a._box(Vector3(0,y-.007,-.181),Vector3(tray,.149,.022),TEAK)
	for side:float in SIDES:
		a._box(Vector3((tray*.5-.011)*side,y-.005,-.004),Vector3(.022,.153,.361),OAK)
	var count:=3 if w>1. else 2
	for i in count:
		var x:=(i-(count-1)*.5)*tray/count
		for j in 3:
			var p:=Vector3(x,y-.046+j*.047,.006)
			var cloth:String=[FOREST,CREAM,OXIDE,BLUE,ASH][i+j]
			Forms._pad(a,p,Vector3(.323,.054,.284),cloth)
			if j==2:
				Forms._pad(a,p+Vector3(0,.025,-.076),Vector3(.114,.012,.067),paint)
				for dx in [-.113,.113]:a._box(p+Vector3(dx,.027,0),Vector3(.017,.004,.227),CREAM)
	_front(a,id,0,y,w-.128,.21)

static func _front(a,id:String,x:float,y:float,w:float,h:float) -> void:
	var paint:String=DRESSERS[id][2]
	var trim:String=DRESSERS[id][3]
	var p:=Vector3(x,y,.177)
	a._box(p,Vector3(w,h,.032),paint)
	match id:
		"tool-dresser":
			a._box(p+Vector3(0,h*.28,.024),Vector3(w-.053,.027,.039),trim)
			a._box(p+Vector3(0,h*.28-.023,.017),Vector3(w-.066,.018,.024),INK)
		"bobbin-dresser":
			a._box(p+Vector3.BACK*.016,Vector3(w-.056,h-.049,.011),OAK)
			a._box(p+Vector3.BACK*.023,Vector3(w-.092,h-.073,.008),ASH)
			for side:float in SIDES:_knob(a,p+Vector3(w*.283*side,0,.031),.027,trim)
		"waterfall-dresser":
			var pull:=p+Vector3(0,h*.224,.027)
			for side:float in SIDES:
				a._box(pull+Vector3(w*.202*side,0,0),Vector3(.031,.029,.029),trim)
			Forms._pad(a,pull+Vector3.BACK*.014,Vector3(w*.43,.024,.014),trim)
		"apothecary-dresser":
			var n:=3 if w>.4 else 1
			for i in n:
				var label:=p+Vector3(w*((i+.5)/n-.5),.012,.019)
				a._box(label,Vector3(.132,.066,.008),trim)
				a._box(label+Vector3.BACK*.005,Vector3(.105,.042,.005),CREAM)
				a._box(label+Vector3(0,-.038,.012),Vector3(.12,.017,.026),BRASS)

static func _dresser(a,id:String,w:float,d:float) -> void:
	var h:float=DRESSERS[id][0]
	var frame:String=DRESSERS[id][1]
	var trim:String=DRESSERS[id][3]
	var base:=.178 if id=="waterfall-dresser" else .119
	var rows:=5 if id=="tool-dresser" else 4 if id=="apothecary-dresser" else 2
	var cols:=3 if id=="apothecary-dresser" else 2 if id=="waterfall-dresser" else 1
	var step:=(h-.278-base)/rows
	var span:=(w-.118)/cols
	if id=="tool-dresser":
		for side:float in SIDES:
			for end:float in SIDES:
				var p:=Vector3(side*.382,.059,end*.147)
				a._part("disk",p,Vector3(.059,.036,.059),INK,FRONT)
				_knob(a,p+Vector3.BACK*end*.032,.029,STEEL)
				a._box(p+Vector3.UP*.043,Vector3(.048,.084,.037),STEEL)
	elif id=="apothecary-dresser":
		a._box(Vector3.UP*.051,Vector3(w-.044,.102,d-.033),TEAK)
		a._box(Vector3.UP*.111,Vector3(w,.046,d),EBONY)
	else:Forms._legs(a,w*.5-.084,.146,base+.016,.043,frame,trim)
	var middle:=(base+h)*.5
	a._box(Vector3(0,middle,-.207),Vector3(w-.062,h-base,.036),frame)
	a._box(Vector3(0,base,.003),Vector3(w-.029,.047,d-.05),frame)
	a._box(Vector3(0,h-.271,-.006),Vector3(w-.064,.024,d-.071),frame)
	a._box(Vector3(0,(base+h-.279)*.5,0),Vector3(w-.111,h-.279-base,.329),frame)
	for i in rows:
		for j in cols:
			_front(a,id,(j-(cols-1)*.5)*span,base+(i+.5)*step,span-.012,step-.015)
	for side:float in SIDES:
		var x:=(w*.5-.04)*side
		a._box(Vector3(x,middle-.024,0),Vector3(.067,h-base-.047,d-.034),frame)
		if id=="bobbin-dresser":
			Forms._rod(a,Vector3(x,base,.183),Vector3(x,h-.043,.183),.027,TEAK)
			for i in 8:
				Forms._round(a,"orb",Vector3(x,base+.054+i*.098,.183),Vector3(.039,.047,.039),ASH)
		elif id=="waterfall-dresser":
			Forms._pad(a,Vector3(x,middle+.018,0),Vector3(.08,h-base-.031,d-.002),frame)
			a._box(Vector3(x+side*.038,middle,-.112),Vector3(.004,h-base-.147,.012),trim)
		elif id=="tool-dresser":
			a._box(Vector3(x,middle,.211),Vector3(.047,h-base-.062,.026),STEEL)
	if id=="waterfall-dresser":
		Forms._pad(a,Vector3(0,h-.032,0),Vector3(w,.065,d),frame)
		for i in 2:a._volume(Vector3(-.41,h+.039*i,0),.164-i*.235,i)
		a._part("bowl",Vector3(.381,h+.052,0),Vector3(.152,.052,.134),BRASS)
		a._part("disk",Vector3(.381,h+.104,0),Vector3(.138,.004,.121),FOREST)
	else:
		a._box(Vector3(0,h-.026,0),Vector3(w,.052,d),frame)
		a._box(Vector3(0,h-.047,0),Vector3(w-.008,.016,d-.009),trim)
		if id=="tool-dresser":
			a._box(Vector3(0,h+.009,0),Vector3(w-.052,.018,d-.034),"475862")
			for j in 11:a._box(Vector3((j-5)*.079,h+.02,0),Vector3(.036,.005,.361),INK)
		elif id=="apothecary-dresser":
			for i in 3:
				var x:=.175*(i-1)
				var height:=.218 if i==1 else .141
				a._part("tumbler",Vector3(x,h+height*.5,0),Vector3(.079,height*.5,.079),[FOREST,OXIDE,BLUE][i])
				a._part("disk",Vector3(x,h+height,0),Vector3(.083,.018,.083),BRASS)
				a._part("button",Vector3(x,h+height+.025,0),Vector3(.023,.011,.023),EBONY)
		else:
			for i in 3:Forms._pad(a,Vector3(-.193,h+.027+i*.049,0),Vector3(.344,.057,.288),[FOREST,MINT,CREAM][i])

static func _nightstand(a,id:String,w:float,d:float) -> void:
	var p:Vector3=LIGHTS[id][0]
	match id:
		"log-nightstand":
			a._part("tumbler",Vector3.UP*.254,Vector3(.189,.254,.19),TEAK,Vector3(PI,0,0))
			for i in 10:
				var t:=TAU*i/10.
				a._box(Vector3(.166*sin(t),.247,.166*cos(t)),Vector3(.073,.494,.032),"945536" if i%2 else OAK,Vector3(-.067,t,0))
			a._part("disk",Vector3.UP*.525,Vector3(.217,.033,.219),ASH)
			for r in [.119,.15,.183]:a._part("rim",Vector3.UP*.557,Vector3(r,.067,r),OAK)
			a._part("bowl",Vector3.UP*.667,Vector3(.099,.111,.099),CREAM,Vector3(PI,0,0))
			a._begin_shade()
			Forms._round(a,"orb",p,Vector3(.144,.072,.144),"ffde92")
			a._end_shade()
			Forms._round(a,"orb",p+Vector3.UP*.064,Vector3(.176,.104,.176),OXIDE)
			for i in 7:
				var t:=TAU*i/7.
				var dot:=p+Vector3(.126*sin(t),.131,.126*cos(t))
				Forms._round(a,"bead",dot,Vector3(.027,.011,.027),CREAM,Vector3(.578,t,0))
		"tripod-nightstand":
			for i in 3:
				var t:=TAU*i/3.
				var radial:=Vector3(sin(t),0,cos(t))
				Forms._rod(a,radial*.197+Vector3.UP*.003,radial*.107+Vector3.UP*.518,.016,INK)
			Forms._pad(a,Vector3.UP*.522,Vector3(w,.058,d),OAK)
			a._volume(Vector3(.018,.551,.076),-.143,0)
			var foot:=Vector3(-.097,.559,-.105)
			a._part("disk",foot,Vector3(.093,.016,.093),INK)
			Forms._rod(a,foot,foot+Vector3.UP*.399,.014,BRASS)
			Forms._rod(a,foot+Vector3.UP*.393,Vector3(.033,.967,-.061),.013,BRASS)
			a._part("bowl",p+Vector3(-.022,.066,-.021),Vector3(.114,.082,.111),FOREST,Vector3(2.808,0,.327))
			a._begin_shade()
			Forms._round(a,"orb",p,Vector3(.064,.071,.064),CREAM)
			a._end_shade()
		"stack-nightstand":
			for i in 3:
				var y:=.015+i*.23
				var x:=.042 if i%2 else -.042
				a._box(Vector3(x,y+.013,0),Vector3(.366,.056,d-.048),[CERULEAN,POWDER,INK][i])
				if i<2:
					for side:float in SIDES:a._box(Vector3(x+side*.154,y+.127,0),Vector3(.037,.183,d-.068),INK)
			a._volume(Vector3(.045,.287,0),.221,1)
			a._part("disk",Vector3.UP*.538,Vector3(.15,.046,.15),INK)
			Forms._rod(a,Vector3.UP*.576,p,.033,STEEL)
			a._begin_shade()
			for i in 3:
				var tilt:=Vector3(0,.213*i,0)
				Forms._pad(a,p+Vector3.UP*(i-1)*.097,Vector3(.286-i*.048,.101,.206),[BLUE,CYAN,POWDER][i],tilt)
			a._end_shade()
		"moon-nightstand":
			a._part("disk",Vector3.UP*.034,Vector3(.189,.034,.189),EBONY)
			a._part("tumbler",Vector3.UP*.277,Vector3(.172,.231,.173),RED)
			for i in 12:
				var t:=TAU*i/12.
				Forms._rod(a,Vector3(.161*sin(t),.055,.161*cos(t)),Vector3(.192*sin(t),.53,.192*cos(t)),.014,BRASS)
			a._part("disk",Vector3.UP*.536,Vector3(.224,.033,.224),EBONY)
			a._part("disk",Vector3.UP*.567,Vector3(.217,.007,.217),BRASS)
			a._part("disk",Vector3.UP*.61,Vector3(.118,.043,.118),EBONY)
			_arc(a,p+Vector3(-.04,0,0),Vector2(.185,.229),.035,.062,BRASS,.284,PI*1.56)
			Forms._rod(a,p+Vector3.RIGHT*.126,p-Vector3.RIGHT*.228,.011,BRASS)
			a._begin_shade()
			Forms._round(a,"orb",p,Vector3.ONE*.115,CREAM)
			a._end_shade()
			a._part("rim",p,Vector3(.142,.171,.142),OXIDE,Vector3(.49,0,.316))


static func _speaker(a,p:Vector3,height:float,span:float,frame:String,ring:String) -> void:
	Forms._pad(a,p,Vector3(span,height,.247),frame)
	for i in 3:
		var r:=span*(.24 if i==2 else .347)
		var center:=p+Vector3(0,(i-1)*height*.299,.124)
		a._part("disk",center,Vector3(r,.007,r),INK,FRONT)
		a._part("rim",center+Vector3.BACK*.008,Vector3(r,.065,r),ring,FRONT)
		a._part("button",center+Vector3.BACK*.014,Vector3(r*.439,.008,r*.439),ring,FRONT)

static func _media(a,id:String,w:float,d:float) -> void:
	var p:Vector3=DISPLAYS[id][0]
	var zoom:float=DISPLAYS[id][1]
	var trim:=INK
	match id:
		"tube-tv":
			trim=EBONY
			Forms._legs(a,.387,.161,.457,.076,TEAK,BRASS)
			Forms._pad(a,Vector3(0,p.y,-.028),Vector3(w,.549,.388),OAK)
			a._box(Vector3(0,p.y,.151),Vector3(w-.055,.465,.057),TEAK)
			for i in 9:
				a._box(Vector3(.364,.509+.021*i,.182),Vector3(.113,.01,.014),EBONY)
			for y in [.748,.848]:
				var dial:=Vector3(.364,y,.187)
				a._part("disk",dial,Vector3(.043,.017,.043),BRASS,FRONT)
				a._box(dial+Vector3.BACK*.019,Vector3(.012,.056,.008),INK,Vector3(0,0,.562))
			a._part("bowl",Vector3(0,.986,-.074),Vector3(.124,.028,.088),EBONY,Vector3(PI,0,0))
			for side:float in SIDES:
				var end:=Vector3(.309*side,1.344,-.127)
				Forms._rod(a,Vector3(0,.996,-.074),end,.009,STEEL)
				Forms._round(a,"bead",end,Vector3.ONE*.019,EBONY)
		"easel-tv":
			trim=ASH
			for side:float in SIDES:
				Forms._rail(a,Vector3(side*.514,.013,.143),Vector3(side*.146,1.529,-.069),.072,.058,OAK)
				Forms._rod(a,Vector3(side*.381,.57,.069),Vector3(0,.57,-.13),.013,INK)
				a._joint(Vector3(side*.514,.019,.143),Vector3(.096,.038,.084),EBONY)
				a._joint(Vector3(side*.514,.042,.143),Vector3(.088,.013,.076),BRASS,.004)
				_knob(a,Vector3(side*.377,.566,.112),.026,BRASS)
			Forms._rail(a,Vector3(0,.003,-.194),Vector3(0,1.51,-.069),.097,.062,OAK)
			a._joint(Vector3(0,.019,-.19),Vector3(.112,.038,.076),EBONY)
			a._joint(Vector3(0,.676,.017),Vector3(w-.131,.071,.245),ASH,.012)
			a._joint(Vector3(0,1.427,-.073),Vector3(.864,.092,.104),TEAK)
			a._joint(Vector3(0,1.503,.006),Vector3(.317,.095,.14),OAK,.012)
			# A shallow speaker rail is carried by the easel shelf. Keep
			# the animated screen and its original frame unobstructed.
			a._joint(Vector3(0,.676,.133),Vector3(w-.209,.049,.034),EBONY)
			for side:float in SIDES:
				for i in 14:
					a._box(Vector3(side*(.214+.024*i),.676,.151),Vector3(.013,.023,.004),INK)
				a._box(Vector3(side*.594,.676,.152),Vector3(.006,.034,.008),BRASS)
			for side:float in SIDES:_knob(a,Vector3(.095*side,1.508,.082),.021,BRASS)
		"tower-tv":
			a._box(Vector3.UP*.048,Vector3(w-.157,.096,d-.082),INK)
			a._box(Vector3.UP*.098,Vector3(w,.04,d),TEAK)
			for side:float in SIDES:
				_speaker(a,Vector3(.852*side,.683,.046),1.145,.227,EBONY,COPPER)
				a._box(Vector3(.694*side,.253,-.003),Vector3(.046,.309,d-.047),TEAK)
				a._box(Vector3(.343*side,.253,-.012),Vector3(.037,.309,d-.084),TEAK)
				for i in 6:
					a._box(Vector3(side*(.418+.036*i),.222,.023),Vector3(.029,.209,.256),[CERULEAN,OXIDE,CREAM,INK][i%4])
			a._box(Vector3(0,.187,0),Vector3(.632,.139,.311),INK)
			a._box(Vector3(0,.198,.158),Vector3(.279,.052,.009),FOREST)
			for i in 8:a._box(Vector3((i-3.5)*.028,.196,.163),Vector3(.013,.026,.004),CYAN)
			a._box(Vector3(0,.396,0),Vector3(1.467,.046,d),TEAK)
			a._box(Vector3(0,.509,-.029),Vector3(.236,.218,.104),INK)
		"cinema-tv":
			trim=EBONY
			a._box(Vector3.UP*.091,Vector3(w,.182,d),EBONY)
			a._box(Vector3.UP*.165,Vector3(w,.021,d),BRASS)
			a._box(Vector3(0,1.015,-.122),Vector3(w-.054,1.802,.126),RED)
			a._box(Vector3(0,1.929,-.062),Vector3(w,.189,.291),EBONY)
			for side:float in SIDES:
				for i in 4:
					var x:=side*(1.019+.054*i)
					Forms._pad(a,Vector3(x,1.008,.063-.019*(i%2)),Vector3(.091,1.768,.144),RED if i%2 else OXIDE)
				a._box(Vector3(side*1.109,.871,.134),Vector3(.229,.058,.033),BRASS)
				Forms._rod(a,Vector3(side*1.051,.859,.148),Vector3(side*1.056,.588,.16),.009,BRASS)
				a._part("bowl",Vector3(side*1.056,.582,.16),Vector3(.034,.041,.034),BRASS,Vector3(PI,0,0))
			for i in 9:
				Forms._round(a,"orb",Vector3((i-4)*.258,1.876,.067),Vector3(.168,.098,.082),RED)
			a._box(Vector3(0,.414,-.029),Vector3(1.802,.214,.079),INK)
			for i in 21:a._box(Vector3((i-10)*.077,.414,.014),Vector3(.041,.146,.019),EBONY)
	var width:=1.222*zoom
	var height:=.688*zoom
	a._joint(p-Vector3.BACK*.047,Vector3(width+.079,height+.079,.074),trim,.015)
	a._box(p-Vector3.BACK*.011,Vector3(width+.017,height+.017,.014),"0e1a23")
	a._box(p+Vector3(0,-height*.5-.021,-.008),Vector3(.068,.008,.009),BRASS if id=="tube-tv" else CYAN)

# The local computer opens the same resident notes on every workstation.
# A common screen and keyboard keep the controls readable across sizes.
static func _monitor(a,p:Vector3,w:float,frame:String,accent:String,desktop:=true) -> void:
	var h:=w*.574
	if desktop:
		Forms._pad(a,p+Vector3(0,.021,0),Vector3(w*.467,.043,.177),frame)
		a._box(p+Vector3(0,.113,-.016),Vector3(.078,.206,.063),frame)
	if not desktop:a._box(p+Vector3(0,.022,.013),Vector3(w*.859,.038,.051),frame)
	var center:=p+Vector3(0,h*.5+(.151 if desktop else .027),.008)
	Forms._pad(a,center,Vector3(w,.063,h),frame,FRONT)
	a._box(center+Vector3.BACK*.033,Vector3(w*.936,h*.888,.01),INK)
	a._box(center+Vector3(-.312*w,0,.041),Vector3(w*.258,h*.754,.006),accent)
	for i in 5:
		var length:=w*(.327+.103*sin(i*3.915))
		a._box(center+Vector3(-w*.124+length*.5,(2-i)*h*.134,.04),Vector3(length,h*.036,.006),accent if i%2 else POWDER)
	for i in 3:a._box(center+Vector3(-.317*w,i*h*.114,.046),Vector3(w*.158,h*.037,.006),CREAM)

static func _keyboard(a,p:Vector3,w:float,base:String,keys:String) -> void:
	Forms._pad(a,p+Vector3.UP*.016,Vector3(w,.033,.182),base)
	for i:int in range(-4,5):
		for j in 3:
			a._box(p+Vector3(i*w*.102,.036,-.064+j*.037),Vector3(w*.083,.011,.028),keys)
	a._box(p+Vector3(0,.036,.051),Vector3(w*.502,.011,.033),keys)

static func _desk(a,id:String,w:float,d:float) -> void:
	const TOP:=.753
	var slab:=INK if id=="broadcast-desk" else TEAK if id=="rolltop-desk" else ASH
	a._box(Vector3(0,TOP-.032,0),Vector3(w,.064,d),slab)
	match id:
		"sawhorse-desk":
			for side:float in SIDES:
				var x:=side*.565
				for end:float in SIDES:
					Forms._rail(a,Vector3(x,.013,end*.418),Vector3(x,.691,end*.079),.074,.059,INK)
				a._box(Vector3(x,.305,0),Vector3(.062,.056,.559),INK)
				a._box(Vector3(x,.677,0),Vector3(.137,.049,d-.074),TEAK)
			_monitor(a,Vector3(-.102,TOP,-.075),.49,STEEL,FOREST,false)
			_keyboard(a,Vector3(-.102,TOP,.052),.485,STEEL,INK)
			Forms._pad(a,Vector3(-.102,.768,.19),Vector3(.476,.029,.105),STEEL)
			a._box(Vector3(-.102,.785,.191),Vector3(.156,.006,.078),BLUE)
			for i in 2:a._volume(Vector3(.414,TOP+.039*i,.107),.159*i,i)
			a._part("tumbler",Vector3(.432,.832,-.268),Vector3(.077,.079,.077),FOREST)
			for i in 5:
				Forms._rod(a,Vector3(.432,.786,-.268),Vector3(.432+.028*(i-2),1.001+.054*cos(i),-.268+.062*sin(i)),.009,[OXIDE,ASH,INK][i%3])
		"studio-desk":
			for side:float in SIDES:
				var x:=side*.37
				a._box(Vector3(x,.027,0),Vector3(.104,.054,.859),CERULEAN)
				a._box(Vector3(x,.371,0),Vector3(.082,.696,.144),STEEL)
				a._box(Vector3(x,.511,0),Vector3(.091,.362,.158),CERULEAN)
				a._box(Vector3(x,.669,0),Vector3(.137,.085,.761),INK)
			_monitor(a,Vector3(0,TOP,-.265),.633,CERULEAN,MINT)
			var p:=Vector3(-.058,.821,.165)
			var tilt:=Vector3(.303,0,0)
			var basis:=Basis.from_euler(tilt)
			a._box(p,Vector3(.583,.042,.363),INK,tilt)
			a._box(p+basis.y*.023,Vector3(.529,.005,.314),POWDER,tilt)
			for i in 6:a._box(p+basis*Vector3(-.054,.027,(i-3)*.039),Vector3(.321,.004,.007),BLUE,tilt)
			Forms._rod(a,Vector3(.319,.765,.041),Vector3(.285,.765,.288),.013,INK)
		"rolltop-desk":
			for side:float in SIDES:
				var x:=side*.543
				a._box(Vector3(x,.349,0),Vector3(.317,.698,d-.106),EBONY)
				for j in 3:
					a._box(Vector3(x,.163+j*.205,.428),Vector3(.289,.196,.049),TEAK)
					_knob(a,Vector3(x,.17+j*.205,.457),.036,BRASS)
				var path:=PackedVector3Array([Vector3(side*.672,.741,.316),Vector3(side*.672,.869,.312),
					Vector3(side*.672,1.068,-.052),Vector3(side*.672,1.427,-.117),Vector3(side*.672,1.534,-.276),Vector3(side*.672,1.557,-.449)])
				Forms._band(a,path,Vector3.RIGHT*.067,.076,OAK,TEAK)
			a._box(Vector3(0,1.143,-.419),Vector3(w-.034,.812,.059),TEAK)
			a._box(Vector3(0,1.546,-.291),Vector3(w,.044,.367),OAK)
			for j in 4:a._box(Vector3(0,1.413+j*.032,-.136),Vector3(w-.11,.029,.033),OAK if j%2 else TEAK)
			_monitor(a,Vector3(0,TOP,-.098),.691,CREAM,"579b7d")
			_keyboard(a,Vector3(0,TOP,.182),.493,CREAM,OAK)
			for i in 4:a._volume(Vector3(.49,TOP+i*.039,-.108),0.,i%3)
		"broadcast-desk":
			for side:float in SIDES:
				var x:=side*.816
				for end:float in SIDES:
					Forms._rail(a,Vector3(x,.019,.393*end),Vector3(x,.686,-.312*end),.083,.054,INK)
				a._box(Vector3(x,.037,0),Vector3(.099,.074,.881),CERULEAN)
				a._box(Vector3(x,.668,0),Vector3(.103,.071,.862),INK)
				_speaker(a,Vector3(x,.934,-.218),.367,.166,INK,CYAN)
				_monitor(a,Vector3(side*.329,TOP,-.213),.645,INK,CYAN if side<0 else OXIDE)
			a._box(Vector3(0,.724,.474),Vector3(w-.067,.009,.007),CYAN)
			_keyboard(a,Vector3(0,TOP,.191),.544,INK,STEEL)
			Forms._pad(a,Vector3(.467,.762,.162),Vector3(.262,.018,.319),CERULEAN)
			Forms._round(a,"orb",Vector3(.467,.795,.132),Vector3(.061,.044,.099),INK)
			var arm:=Vector3(-.873,.761,.269)
			var elbow:=Vector3(-.613,1.283,.208)
			var mic:=Vector3(-.351,1.152,.154)
			a._part("disk",arm,Vector3(.063,.029,.063),CERULEAN)
			Forms._rod(a,arm,elbow,.019,INK)
			Forms._rod(a,elbow,mic,.019,INK)
			Forms._round(a,"orb",mic,Vector3(.048,.097,.047),INK,Vector3(0,0,.344))
			Forms._round(a,"bead",elbow,Vector3.ONE*.043,OXIDE)
