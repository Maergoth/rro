extends "res://scripts/service_props.gd"
## One counter mesh, plus one small interchangeable insert per occupied well.
const SPACING:=.354

func counter() -> ArrayMesh:
	if meshes.has("steel"):return meshes.steel
	_start()
	for x in [-.661,.661]:
		for z in [-.17,.17]:
			_part("disk",Vector3(x,.34,z),Vector3(.03,.33,.03),"85999e")
			_part("disk",Vector3(x,.018,z),Vector3(.034,.017,.034),"25323b")
	_part("box",Vector3(0,.178,0),Vector3(.703,.016,.211),"91a2aa")
	_part("box",Vector3(0,.729,0),Vector3(.716,.131,.209),"798895")
	_part("box",Vector3(0,.825,0),Vector3(.743,.066,.234),"aabac3")
	_part("box",Vector3(0,.895,0),Vector3(.75,.013,.249),"e0e9eb")
	_part("box",Vector3(0,.832,.235),Vector3(.711,.041,.006),"243947")
	for i in 4:
		var x:=(i-1.5)*SPACING
		_part("box",Vector3(x,.912,0),Vector3(.17,.007,.214),"b1bdc4")
		_part("box",Vector3(x,.92,0),Vector3(.154,.004,.198),"415365")
		_part("box",Vector3(x,.925,0),Vector3(.137,.002,.179),"617988")
		for k in 2:
			_part("box",Vector3(x,.921,.206 if k else -.206),Vector3(.054,.006,.007),"e8eef2")
		_part("disk",Vector3(x-.094,.831,.25),Vector3(.027,.011,.027),"829fa9",Vector3(PI/2,0,0))
		_part("box",Vector3(x-.094,.845,.262),Vector3(.002,.01,.002),"faf0cf")
		for j in 6:
			_part("box",Vector3(x-.052+j*.021,.68,.21),Vector3(.005,.031,.002),"374e5b")
	return _finish("steel")

func holding_rail(columns:int,rise:float) -> ArrayMesh:
	var key:="rail/%d/%d"%[columns,roundi(rise*1000.)]
	if meshes.has(key):return meshes[key]
	_start()
	var w:=columns*.11
	# Two open runners and turned-up edges leave the work surface visible.
	for z in [-.055,.055]:
		_part("box",Vector3(0,-.008,z),Vector3(w,.008,.019),"798b94")
		_part("box",Vector3(0,-.003,z*1.39),Vector3(w,.009,.004),"d6e0df")
	for x in [w-.017,.017-w]:
		_part("box",Vector3(x,-rise*.5,-.065),Vector3(.009,rise*.5,.011),"566472")
		_part("box",Vector3(x,-rise,-.065),Vector3(.015,.006,.016),"374652")
		_part("box",Vector3(x,-.02,0),Vector3(.008,.006,.073),"b6c8ca")
		_part("box",Vector3(x,.005,0),Vector3(.005,.006,.069),"a0b3b9")
	return _textured(key,"steel")

func side_pan(side:String,amount:int) -> ArrayMesh:
	var key:="pan/%s/%d"%[side,amount]
	if meshes.has(key):return meshes[key]
	_start(true)
	_part("bowl",Vector3(0,.021,0),Vector3(.153,.021,.153),"344252")
	_part("rim",Vector3(0,.043,0),Vector3(.157,.16,.157),"95a5ad")
	for x in [-.151,.151]:
		_part("box",Vector3(x,.037,0),Vector3(.016,.007,.036),"535f66")
	food_part=true
	for i in amount:
		var angle:=TAU*i/amount
		var point:=Vector3(sin(angle),0.,cos(angle))*(.069 if amount>1 else 0.)
		Sides.serve(self,point+Vector3.UP*.042,Sides.slot(side),true)
	food_part=false
	return _finish(key)

func insert(side:String,amount:int,hot:bool) -> ArrayMesh:
	var visible_portions:=mini(amount,6)
	var key:="%s/%d/%s"%[side,visible_portions,hot]
	if meshes.has(key):return meshes[key]
	_start(true)
	_part("box",Vector3(.032,.831,.243),Vector3(.057,.008,.003),"ff7544" if hot else "64e6ff")
	food_part=true
	for j in visible_portions:
		var point:=Vector3((j%2-.5)*.128,.927,(floorf(j/2.)-1.)*.113)
		Sides.serve(self,point,Sides.slot(side),true)
	food_part=false
	return _finish(key)
