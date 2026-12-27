extends SceneTree
## Reusable, indexed forecourt assembly. Dimensions are in street metres.
## One copy of each mesh across all branches, including the raised type.

const FRONT=Basis(Vector3.RIGHT,-PI*.5)
const BLUE="172b42d1"
const TRIM="f8e6c4d1"
const BRASS="f4b253d2"
const CHROME="bbbfbed2"
const STEEL="606b7bd2"
const BASE="16233ad3"
const RED="cc392dd1"
const TEAL="167e7bd1"
const CONCRETE="d2c0ab10"
const LAMP="ffda8100"

var positions:=PackedVector3Array()
var normals:=PackedVector3Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var distant:=PackedInt32Array()
var keep_outline:=true
var labels:=[]

func _initialize() -> void:
	var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	structure()
	store(file)
	file.store_32(distant.size())
	file.store_buffer(distant.to_byte_array())
	keep_outline=false
	hardware()
	store(file)
	file.store_string(JSON.stringify(labels))
	file.close()
	quit()

func store(file:FileAccess) -> void:
	print("Relay source ",positions.size()," vertices / ",indices.size()/3," triangles")
	file.store_32(positions.size())
	file.store_32(indices.size())
	for data in [positions,normals,colors,indices]:file.store_buffer(data.to_byte_array())
	positions.clear()
	normals.clear()
	colors.clear()
	indices.clear()

func vertex(p:Vector3,n:Vector3,c:Color) -> void:
	positions.append(p)
	normals.append(n)
	colors.append(c)

func triangle(a:int,b:int,c:int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)

# A rolled top and bottom return catch the light without rounding the flat faces.
func shell(p:Vector3,w:float,h:float,d:float,r:float,paint:String,axes:=Basis.IDENTITY,steps:=5) -> void:
	var color:=Color(paint).srgb_to_linear()
	var lip:=minf(.024,minf(r*.44,h*.27))
	var start:=positions.size()
	var count:=(steps+1)*4
	var up:=axes.y
	for corner in 4:
		var x:float=(w*.5-r)*(1 if corner==0 or corner==3 else -1)
		var z:float=(d*.5-r)*(1 if corner<2 else -1)
		var origin:=p+axes*Vector3(x,0,z)
		for i in steps+1:
			var a:float=(corner+float(i)/steps)*PI*.5
			var n:=axes*Vector3(cos(a),0,sin(a))
			var edge:=origin+n*r
			var rim:=edge-n*lip
			var high:=up*(h*.5)
			var flat:=high-up*lip
			var j:=positions.size()
			vertex(rim-high,-up,color)
			vertex(edge-flat,n,color)
			vertex(edge+flat,n,color)
			vertex(rim+high,up,color)
			var k:=start+(j-start+4)%(count*4)
			for side in 3:
				triangle(j+side,k+side,k+side+1)
				triangle(j+side,k+side+1,j+side+1)
			if j>start and k>start:
				triangle(start,k,j)
				triangle(start+3,j+3,k+3)
	# A second index buffer reuses the same baked normals, pigments and
	# full panel seams. Keep the eight tangents and omit subpixel fasteners.
	if not keep_outline or maxf(w,maxf(h,d))<.065:return
	var stride:=(steps+1)*4
	for corner in 4:
		var a:=start+stride*corner
		var b:=a+steps*4
		for j in [a,b]:
			var k:=b if j==a else start+stride*((corner+1)%4)
			for t in 3:
				distant.append_array([j+t,k+t,k+t+1,j+t,k+t+1,j+t+1])
			if j>start and k>start:
				distant.append_array([start,k,j,start+3,j+3,k+3])

func round_post(p:Vector3,r:float,h:float,tone:String,axes:=Basis.IDENTITY) -> void:
	shell(p,r*2.,h,r*2.,r*.997,tone,axes,2)

func letters(p:Vector3,word:String,width:float,tone:String,yaw:=PI) -> void:
	labels.append([p.x,p.y,p.z,word,width,tone,yaw])

func structure() -> void:
	# The block's internal roof slab supplies the coarse bounce footprint.
	shell(Vector3(0,4.116,.37),19.62,.28,9.12,.39,BLUE)
	shell(Vector3(0,4.29,.37),19.68,.076,9.18,.412,BRASS)
	shell(Vector3(0,4.61,.37),19.63,.582,9.14,.4,RED)
	shell(Vector3(0,4.916,.37),19.65,.042,9.16,.405,BASE)
	shell(Vector3(0,4.99,.37),19.74,.119,9.25,.432,TRIM)
	for side:float in [-1.,1.]:
		var sign_x:=side*11.92
		var center:=Vector3(sign_x,3.515,-2.455)
		shell(Vector3(sign_x,.235,-.38),2.33,.47,5.35,.14,CONCRETE)
		shell(Vector3(sign_x,.465,-.38),2.31,.055,5.33,.131,"dfcab810")
		shell(Vector3(sign_x,.488,-.38),2.16,.036,5.18,.091,"59403420")
		shell(Vector3(sign_x,.555,-2.455),.48,.124,.461,.043,STEEL)
		shell(Vector3(sign_x,1.652,-2.455),.256,2.163,.261,.029,BLUE)
		shell(Vector3(sign_x,2.584,-2.455),.392,.146,.329,.04,BASE)
		shell(center,2.47,.297,1.93,.137,TRIM,FRONT)
		for s:float in [-1.,1.]:
			var turn:=PI if s<0. else 0.
			shell(center+Vector3.BACK*s*.15,2.352,.03,1.802,.093,STEEL,FRONT)
			shell(center+Vector3.BACK*s*.171,2.303,.028,1.756,.067,BLUE,FRONT)
			shell(center+Vector3(0,.036,s*.192),1.946,.025,.024,.009,TRIM,FRONT,1)
			letters(center+Vector3(0,.437,s*.202),"RELAY",1.846,"ffedc9d1",turn)
			letters(center+Vector3(0,-.366,s*.202),"GAS + EV",1.964,"ffac0fd1",turn)
		letters(Vector3(side*6.79,4.606,-4.217),"GAS + EV",2.76,TRIM)
	for x:float in [-7.4,0.,7.4]:
		var finish:=TEAL if x else RED
		shell(Vector3(x,.093,0),1.514,.186,6.19,.221,CONCRETE)
		shell(Vector3(x,.186,0),1.406,.038,6.08,.168,"99968d10")
		for s:float in [-1.,1.]:
			var z:=s*2.37
			shell(Vector3(x,2.427,z),.396,2.85,.435,.041,BLUE)
			shell(Vector3(x,.716,z),.526,1.058,.548,.052,finish)
			shell(Vector3(x,.245,z),.562,.107,.585,.05,BASE)
			shell(Vector3(x,1.235,z),.555,.103,.574,.049,TRIM)
			shell(Vector3(x,1.314,z),.441,.071,.48,.035,STEEL)
			shell(Vector3(x,3.662,z),.463,.098,.505,.038,BASE)
			shell(Vector3(x,3.854,z),.704,.343,.771,.068,CONCRETE)
			round_post(Vector3(x,.578,s*2.88),.096,.784,"ffae14d1")
			round_post(Vector3(x,.822,s*2.88),.097,.13,TRIM)
			round_post(Vector3(x,.234,s*2.88),.123,.066,BRASS)
			shell(Vector3(x,2.983,z+s*.222),.325,.044,.389,.035,"233a51d1",FRONT)
			letters(Vector3(x,2.983,z+s*.25),str(2+roundi(x/7.4)),.102,TRIM,PI if s<0. else 0.)
			for flank:float in [-1.,1.]:
				shell(Vector3(x+flank*.202,2.983,z),.389,.026,.314,.023,"233a51d1",Basis(Vector3.BACK,PI*.5))
				letters(Vector3(x+flank*.222,2.983,z),str(2+roundi(x/7.4)),.102,TRIM,flank*PI*.5)
		if x:pump(x,0.,-signf(x),TEAL)
		else:
			for s:float in [-1.,1.]:pump(x,s*.858,s,RED)

func pump(x:float,z:float,side:float,tone:String) -> void:
	shell(Vector3(x,.626,z),.676,.838,1.116,.091,tone)
	shell(Vector3(x,.27,z),.737,.168,1.17,.097,BASE)
	shell(Vector3(x,.355,z),.699,.027,1.124,.086,CHROME)
	shell(Vector3(x,1.46,z),.712,.882,1.16,.106,TRIM)
	shell(Vector3(x,1.025,z),.724,.035,1.174,.11,CHROME)
	shell(Vector3(x,1.972,z),.775,.226,1.216,.121,tone)
	shell(Vector3(x,1.869,z),.782,.033,1.222,.123,CHROME)
	# The approach has a repeater meter over a locked service hatch.
	for s:float in [-1.,1.]:
		letters(Vector3(x+s*.398,1.988,z),"EV" if x else "GAS",.19 if x else .292,TRIM,s*PI*.5)
	var across:=Basis(Vector3.BACK,PI*.5*side)
	# Machined lip and smoked glass over the active meter. Leave 3 mm
	# of clearance for the face text and return the corners into the case.
	shell(Vector3(x+side*.361,1.56,z),.449,.05,.802,.047,CHROME,across)
	shell(Vector3(x+side*.377,1.56,z),.406,.036,.766,.039,BASE,across)
	shell(Vector3(x+side*.396,1.587,z),.25,.017,.615,.023,"103857d4",across)
	shell(Vector3(x+side*.402,1.434,z),.018,.007,.531,.007,"57ecc3d4",across,2)
	shell(Vector3(x+side*.408,1.771,z),.028,.131,.792,.011,BLUE,across,2)
	shell(Vector3(x+side*.34,.68,z),.59,.052,.8,.049,BASE,across)
	shell(Vector3(x+side*.368,.68,z),.56,.039,.765,.039,tone,across)
	for end in [-1.,1.]:
		for h in [.468,.9,1.815]:
			round_post(Vector3(x+side*(.388 if h<1. else .358),h,z+end*.341),.013,.012,CHROME,across)
	shell(Vector3(x-side*.357,1.46,z),.52,.048,.736,.044,STEEL,across)
	shell(Vector3(x-side*.387,1.46,z),.48,.037,.709,.041,BASE,across)
	shell(Vector3(x-side*.409,1.489,z),.315,.018,.56,.027,"113454d4",across)
	shell(Vector3(x-side*.409,1.274,z),.032,.018,.5,.011,"57ecc3d4",across)
	shell(Vector3(x-side*.338,.678,z),.546,.018,.8,.04,BASE,across)
	shell(Vector3(x-side*.353,.678,z),.528,.019,.763,.037,tone,across)
	for i in 4:
		shell(Vector3(x-side*.366,.848-.084*i,z),.036,.023,.457,.012,BASE,across,2)
		shell(Vector3(x-side*.375,.864-.084*i,z),.018,.021,.463,.008,STEEL,across,2)
	# High-visibility hose guides and inspection caps.
	for edge:float in [-1.,1.]:
		for h in [.467,.899,1.78]:
			round_post(Vector3(x-side*.365,h,z+edge*.324),.014,.025,CHROME,across)

func market_counter() -> void:
	# Low plinth and customer-facing display. Keep the silhouette below
	# the clerk's face, even when the camera is near the door.
	var till:=Vector3(-1.16,1.14,13.977)
	shell(till+Vector3.UP*.057,.623,.114,.413,.047,BASE)
	shell(till+Vector3.UP*.116,.618,.024,.399,.046,STEEL)
	shell(till+Vector3.UP*.172,.188,.173,.177,.037,BLUE)
	shell(till+Vector3.UP*.325,.545,.093,.304,.037,BASE,FRONT)
	shell(till+Vector3(0,.325,-.046),.512,.014,.269,.024,STEEL,FRONT,2)
	shell(till+Vector3(0,.325,-.056),.483,.011,.239,.018,"103648d4",FRONT,2)
	shell(till+Vector3(.154,.24,-.063),.127,.005,.012,.005,BRASS,FRONT,1)
	shell(till+Vector3(-.072,.24,-.063),.288,.005,.012,.005,TEAL,FRONT,1)
	shell(till+Vector3(.092,.067,-.208),.293,.011,.022,.006,STEEL,FRONT,1)
	shell(till+Vector3(.092,.067,-.214),.265,.009,.008,.003,BASE,FRONT,1)
	round_post(till+Vector3(-.231,.067,-.208),.018,.016,TEAL,FRONT)
	# Lidded citrus pots on a folded enamel tray. Individual paper sleeves,
	# feet and lid rims sit in the same static batch as the other fittings.
	var tray:=Vector3(1.468,1.14,14.)
	shell(tray+Vector3.UP*.047,1.386,.094,.523,.053,TEAL)
	shell(tray+Vector3.UP*.096,1.395,.026,.539,.052,BRASS)
	shell(tray+Vector3.UP*.108,1.345,.017,.502,.044,BLUE)
	for j in 7:
		var jar:=tray+Vector3((j-3)*.181,.116,-.059+float(j%2)*.022)
		round_post(jar+Vector3.UP*.105,.079,.21,"ed8423d4" if j%3 else "df5b28d4")
		round_post(jar+Vector3.UP*.102,.081,.089,TRIM)
		round_post(jar+Vector3.UP*.205,.085,.027,TRIM)
		round_post(jar+Vector3.UP*.223,.069,.014,TRIM)
		round_post(jar+Vector3(0,.102,-.08),.034,.007,TEAL,FRONT)
		round_post(jar+Vector3(0,.102,-.085),.023,.006,BRASS,FRONT)

func hardware() -> void:
	market_counter()
	for side:float in [-1.,1.]:
		var end:=side*11.92
		# Flush storm grates at the downhill end of both drives. Kept
		# with small fittings so the slots retire before they shimmer.
		var drain:=Vector3(side*3.7,.016,-3.52)
		shell(drain,1.514,.015,.278,.033,STEEL,Basis.IDENTITY,2)
		shell(drain+Vector3.UP*.007,1.454,.006,.224,.022,BASE,Basis.IDENTITY,1)
		for bar in 25:
			shell(drain+Vector3(.058*(bar-12),.012,0),.027,.008,.223,.005,STEEL,Basis.IDENTITY,1)
		for a in [-1.,1.]:
			for v in [-1.,1.]:
				for h in [4.4,4.83]:
					round_post(Vector3(side*9.145+a*.057,h,.37+4.575*v),.018,.016,CHROME,FRONT)
				round_post(Vector3(end+a*1.166,3.515+v*.834,-2.608),.021,.017,CHROME,FRONT)
		for u in [-1.,1.]:
			for v in [-1.,1.]:
				round_post(Vector3(end+u*.181,.637,-2.455+v*.163),.029,.043,CHROME)
				round_post(Vector3(end+u*1.091,3.515+v*.815,-2.648),.024,.021,CHROME,FRONT)
				round_post(Vector3(side*9.83,4.61+v*.207,.37+u*3.95),.025,.022,CHROME,Basis(Vector3.BACK,PI*.5))
		for x:float in [-7.4,0.,7.4]:
			var z:=side*2.37
			for h in [.35,1.113,1.317,3.661]:
				for a in [-1.,1.]:
					var inset:=.202 if h>1.2 else .262
					round_post(Vector3(x+a*inset*.78,h,z+side*(inset+.029)),.016,.023,CHROME,FRONT)
					round_post(Vector3(x+a*(inset+.01),h,z-side*inset*.73),.016,.021,CHROME,Basis(Vector3.BACK,PI*.5))
			for u in [-1.,1.]:
				for v in [-1.,1.]:round_post(Vector3(x+u*.113,2.983+.156*v,z+side*.247),.013,.016,CHROME,FRONT)
		for i in 3:
			round_post(Vector3(side*8.55,3.977,-2.86+i*3.21),.177,.039,STEEL)
			round_post(Vector3(side*8.55,3.95,-2.86+i*3.21),.122,.029,LAMP)
		# Pendant fixtures behind each bank of glass. At the till the
		# shades are above sight lines between the customer and clerk.
		for u:float in [1.03,2.98,5.17]:
			var pos:=Vector3(u*side,3.064,13.14 if u<2. else 11.341)
			round_post(pos,.014,.536,BASE)
			round_post(pos-Vector3.UP*.229,.047,.099,BRASS)
			for j in 5:round_post(pos-Vector3.UP*(.284+j*.027),.078+j*.023,.038,BLUE if j<4 else BRASS)
			round_post(pos-Vector3.UP*.413,.134,.029,LAMP)
		for d:float in [12.68,18.9]:
			for tier in 4:
				var h:=.365+tier*.475
				var seed:=int(tier+side*2.+d)
				if seed%3==0:
					for j in 14:
						var bottle:=Vector3(4.38*side+(j-6.5)*.178,h,d-.182)
						var tint:String=["d4772cd4","bc4235d4","5d842ed4","62bcb5d4"][(j/4+tier)%4]
						round_post(bottle+Vector3.UP*.122,.075,.239,tint)
						round_post(bottle+Vector3.UP*.123,.077,.111,TRIM)
						round_post(bottle+Vector3.UP*.255,.052,.057,tint)
						round_post(bottle+Vector3.UP*.302,.031,.068,TRIM)
				else:
					# Crimped packets on the front shelves, cartons behind.
					for j in 10:
						var tint:String=["a3352bd5","0c746dd5","ec9235d5","92ab41d5","633f2ed5"][(j/3+seed)%5]
						var packet:=Vector3(4.38*side+(j-4.5)*.251,h,d-.178)
						var width:=.204 if tier%2 else .221
						var rise:=.249+.036*((j/3+seed)%3)
						shell(packet+Vector3.UP*rise*.5,width,rise,.23,.023,tint,Basis.IDENTITY,1)
						shell(packet+Vector3.UP*rise,width+.008,.028,.209,.01,TRIM if tier==1 else BRASS,Basis.IDENTITY,1)
						var mark:=packet+Vector3(0,rise*.61,-.119)
						shell(mark,.133,.009,.072,.015,TRIM,FRONT,1)
						shell(mark-Vector3.UP*.068,.098,.009,.016,.005,BRASS,FRONT,1)
