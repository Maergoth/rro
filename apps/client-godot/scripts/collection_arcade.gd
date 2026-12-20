extends "res://scripts/parlor_art.gd"
## The play surfaces are shared with the standard games. Only their housing
## and trim change. Bake straight into HomeFurniture's surface on a cache miss.
const Forms=preload("res://scripts/collection_lounge.gd")
const SIDES:=[-1.,1.]
const FRONT:=Vector3(PI*.5,0,0)
const ASH:="e1b472"
const STEEL:="adbfcb"
const OXIDE:="a64135"
const JADE:="228477"
const INDIGO:="33355e"
const PAINT:={
	"barn":[WOOD,"39734e",ASH],
	"rail":["323847","175c84",OXIDE],
	"opal":["d6e5de","1a8b98","4f98b6"],
	"manor":["502640","912c47",BRASS],
	"pub":[WOOD,"23453e",ASH],
	"coach":["315d82","ebba48",IVORY],
	"porthole":["20485b",BRASS,TEAL],
	"marquee":[INDIGO,RED,"ffd966"],
	"pier":["19516d",ASH,IVORY],
	"ferry":[OXIDE,IVORY,"3f768f"],
	"reef":["12626a",MINT,"f97755"],
	"squid":["50376f",PINK,"9b84dc"]
}

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	var unit:=new()
	unit.surface=art.surface
	unit.parts=art.parts
	var line:=id.get_slice("-",0)
	match id.get_slice("-",1):
		"pool":unit._billiards(line,w,d)
		"darts":unit._stand(line,w,d)
		"pinball":unit._machine(line,w,d)

func _box(p:Vector3,size:Vector3,shade:String,angles:=Vector3.ZERO) -> void:
	_part("box",p,size*.5,shade,angles)

func _billiards(line:String,w:float,d:float) -> void:
	var base:String=PAINT[line][0]
	var felt:String=PAINT[line][1]
	var trim:String=PAINT[line][2]
	for side:float in SIDES:
		match line:
			"barn":
				var x:=side*.864
				for end:float in SIDES:
					Forms._rail(self,Vector3(x+.061*end,.057,.491*end),Vector3(x+.061*end,.537,-.47*end),.116,.126,WOOD)
				box(Vector3(x,.044,0),.232,.088,1.213,ASH)
				box(Vector3(x,.48,0),.261,.097,1.206,ASH)
				_part("button",Vector3(x+side*.127,.278,0),Vector3(.065,.015,.065),BRASS,Forms.X_AXIS)
			"rail":
				for end:float in SIDES:
					var p:=Vector3(side*.815,.264,.486*end)
					_part("rim",p,Vector3(.263,.853,.265),base,FRONT)
					disk(p,.058,.109,STEEL,true)
					for j in 6:box(p,.514,.025,.031,OXIDE,Vector3(0,0,PI*j/6.))
					box(p+Vector3.UP*.142,.103,.292,.079,base)
				box(Vector3(0,.261,.55*side),1.698,.037,.021,STEEL)
			"opal":
				var p:=Vector3(.661*side,.043,0)
				_part("disk",p,Vector3(.376,.043,.521),trim)
				_part("bowl",p+Vector3.UP*.132,Vector3(.224,.138,.384),base,Vector3(PI,0,0))
				_part("bowl",p+Vector3.UP*.341,Vector3(.319,.138,.434),base)
				_part("disk",p+Vector3.UP*.232,Vector3(.221,.024,.336),felt)
			"manor":
				for end:float in SIDES:
					var p:=Vector3(side*.931,0,end*.468)
					disk(p+Vector3.UP*.036,.152,.072,base)
					Forms._round(self,"orb",p+Vector3.UP*.132,Vector3(.129,.113,.129),trim)
					_part("bowl",p+Vector3.UP*.339,Vector3(.143,.143,.143),base)
					for y in [.218,.412,.473]:disk(p+Vector3.UP*y,.151,.038,trim)
	if line=="barn":box(Vector3(0,.264,0),1.865,.098,.124,ASH)
	box(Vector3(0,.509,0),2.281,.097,1.202,base)
	box(Vector3(0,.591,0),2.306,.129,1.289,base)
	box(Vector3(0,.657,0),2.345,.029,1.329,trim)
	box(Vector3(0,.703,0),w-.064,.081,d-.053,base)
	box(Vector3.UP*.747,2.331,.022,1.34,felt)
	for side:float in SIDES:
		for j in 3:
			for end:float in SIDES:
				var p:=Vector3(side*(.417+j*.249),.59,end*.648)
				if line=="rail":disk(p,.038,.023,BRASS,true)
				elif line=="opal":box(p,.067,.067,.023,trim,Vector3(0,0,.785))
				elif line=="manor":
					_part("rim",p,Vector3(.089,.118,.048),trim,FRONT)
					disk(p,.021,.022,trim,true)
				else:box(p,.019,.103,.029,trim)
	_pool_rails(ASH if line=="barn" else base,felt,STEEL if line=="rail" else BRASS)

func _stand(line:String,w:float,d:float) -> void:
	var frame:String=PAINT[line][0]
	var paint:String=PAINT[line][1]
	var trim:String=PAINT[line][2]
	var center:=Vector3(0,1.461,-.102)
	match line:
		"pub":
			box(Vector3(0,.066,0),w,.132,d,frame)
			box(Vector3(0,.513,-.055),.802,.811,.218,frame)
			box(Vector3(0,.519,.057),.723,.735,.023,paint)
			for side:float in SIDES:
				letters(Vector3(.176*side,.749,.07),"301",.083,IVORY)
				for i in 5:box(Vector3(.176*side,.341+i*.062,.071),.204,.009,.008,trim)
			box(Vector3(0,.522,.073),.012,.629,.008,trim)
			box(center,.901,1.006,.155,frame)
			box(center+Vector3.UP*.519,w,.056,.246,trim)
		"coach":
			for side:float in SIDES:
				Forms._rail(self,Vector3(.39*side,.019,.071),Vector3(.142*side,.974,-.041),.068,.081,frame)
				box(Vector3(.39*side,.032,.016),.143,.064,.421,paint)
			box(Vector3(0,.423,.036),.613,.071,.053,paint)
			box(center,.913,.953,.17,frame)
			for i in 3:
				var y:=1.932+.044*i
				box(Vector3(0,y,-.101),.926-i*.157,.046,.201,paint if i%2 else frame)
		"porthole":
			_part("tumbler",Vector3.UP*.071,Vector3(.398,.071,.215),frame,Vector3(PI,0,0))
			disk(Vector3.UP*.538,.119,.859,frame)
			for y in [.163,.283,.775,.905]:disk(Vector3.UP*y,.146,.049,paint)
			disk(center,.471,.163,frame,true)
			box(Vector3(0,1.002,-.105),.177,.084,.111,frame)
			_part("rim",center+Vector3.BACK*.079,Vector3(.471,.357,.471),paint,FRONT)
			for i in 16:
				var a:=i*TAU/16.
				disk(center+Vector3(.448*sin(a),.448*cos(a),.097),.015,.022,frame,true)
		"marquee":
			for i in 4:box(Vector3(0,.036+.069*i,0),w-.114*i,.072,d-.052*i,frame if i%2 else paint)
			box(Vector3(0,.59,-.061),.491,.659,.23,frame)
			for i in 5:box(Vector3((i-2)*.093,.59,.062),.036,.599,.021,paint if i%2 else trim)
			box(center,w-.058,1.005,.15,frame)
			box(Vector3(0,2.028,-.051),w-.033,.161,.163,paint)
			letters(Vector3(0,2.035,.034),"DARTS",.099,IVORY,true)
			for side:float in SIDES:
				box(Vector3(.441*side,1.474,-.04),.07,1.05,.146,paint)
				for j in 10:disk(Vector3(.441*side,1.033+.109*j,.041),.026,.024,trim,true)
	box(Vector3(0,.941,-.021),w,.072,.369,frame)
	box(Vector3(0,.977,.071),w-.015,.018,.177,trim)
	disk(Vector3(0,1.461,-.021),.391,.041,DARK,true)
	_dart_face()

func _machine(line:String,w:float,d:float) -> void:
	var base:String=PAINT[line][0]
	var trim:String=PAINT[line][1]
	var art:String=PAINT[line][2]
	for side:float in SIDES:
		for end:float in SIDES:
			var p:=Vector3(side*.333,0,end*.545)
			match line:
				"pier":
					disk(p+Vector3.UP*.347,.076,.694,WOOD)
					for j in 4:disk(p+Vector3.UP*(.184+j*.047),.084,.029,trim)
				"ferry":
					box(p+Vector3.UP*.317,.124,.634,.164,base)
					box(p+Vector3.UP*.047,.167,.094,.197,EDGE)
				"reef":
					var stem:=p+Vector3.UP*.235
					disk(p+Vector3.UP*.039,.101,.078,base)
					Forms._rod(self,p,stem,.048,base)
					Forms._rod(self,stem,p+Vector3(-.188*side,.651,0),.041,trim)
					Forms._rod(self,stem,p+Vector3(0,.638,-.27*end),.044,art)
				"squid":
					var path:=PackedVector3Array([p+Vector3(-.178*side,.051,0),p+Vector3.UP*.037,
						p+Vector3(.05*side,.148,0),p+Vector3(0,.304,0),p+Vector3(-.121*side,.457,0),p+Vector3(-.128*side,.657,0)])
					Forms._band(self,path,Vector3.BACK*.116,.076,base,art)
					for j in range(1,5):disk(path[j]+Vector3.BACK*end*.057,.025,.019,trim,true)
		var x:=side*.431
		box(Vector3(x,.986,0),.043,.066,d-.048,trim)
		_part("disk",Vector3(x,.891,.511),Vector3(.036,.024,.036),RED,Forms.X_AXIS)
		box(Vector3(x,1.473,-.493),.034,.674,.075,art)
		for j in 5:
			var p:=Vector3(x,.79,(j-2)*.224)
			if line=="ferry":
				_part("disk",p,Vector3(.076,.016,.076),trim,Forms.X_AXIS)
				_part("disk",p+Vector3.RIGHT*side*.017,Vector3(.057,.009,.057),art,Forms.X_AXIS)
			else:box(p,.029,.178,.104,trim if j%2 else art,Vector3(.51,0,0))
	if line=="ferry":
		box(Vector3(0,.407,0),.65,.496,1.014,base)
		box(Vector3(0,.259,0),.69,.087,1.115,trim)
	box(Vector3(0,.793,-.027),.858,.336,1.351,base)
	box(Vector3(0,.641,-.027),.864,.034,1.361,trim)
	box(Vector3(0,.782,.659),.341,.237,.032,DARK)
	for x in [-.078,.078]:
		box(Vector3(x,.819,.686),.063,.088,.029,RED)
		box(Vector3(x,.824,.704),.009,.045,.012,DARK)
	disk(Vector3(.341,.85,.682),.042,.078,BRASS,true)
	box(Vector3(0,1.39,-.588),w-.016,.865,.221,base)
	box(Vector3(0,1.794,-.546),w-.003,.057,.241,trim)
	_harbor()
	_playfield()
	if line=="squid":
		for side:float in SIDES:
			var p:=Vector3(side*.122,1.839,-.528)
			Forms._round(self,"orb",p,Vector3(.091,.092,.078),art)
			disk(p+Vector3.BACK*.067,.056,.029,IVORY,true)
			disk(p+Vector3.BACK*.084,.037,.013,base,true)
	elif line=="reef":
		for i in 9:
			var p:=Vector3((i-4)*.099,1.828,-.521)
			Forms._round(self,"bead",p,Vector3(.057,.081+.024*sin(i*1.716),.051),art if i%2 else trim)
	elif line=="pier":
		for i in 9:disk(Vector3((i-4)*.096,1.795,-.417),.022,.025,IVORY,true)
	else:
		for side:float in SIDES:
			var p:=Vector3(.259*side,1.856,-.582)
			disk(p,.086,.147,base)
			disk(p+Vector3.UP*.054,.097,.049,trim)
