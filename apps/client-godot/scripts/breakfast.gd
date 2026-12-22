extends "res://scripts/service_props.gd"
## One surface for a pan or a full setting. Keep only one copy of a recipe per room.
func serve(parent:Node3D,recipe:String,pan:bool,herbs:=false) -> void:
	var key:=recipe+str(pan)+str(herbs)
	var prop:=MeshInstance3D.new()
	parent.add_child(prop)
	if meshes.has(key):
		prop.mesh=meshes[key]
		return
	_start()
	if pan:
		_part("bowl",Vector3(0,.021,0),Vector3(.178,.024,.178),"28333f")
		_part("disk",Vector3(0,.046,0),Vector3(.165,.003,.165),"394350")
		_part("rim",Vector3(0,.052,0),Vector3(.178,.106,.178),"909ca2")
		var handle:=Vector3(0,0,-1.38)
		_part("disk",Vector3(.19,.052,0),Vector3(.017,.045,.017),"b8b5ac",handle)
		_part("tumbler",Vector3(.299,.073,0),Vector3(.021,.089,.024),"733c2b",handle)
		_part("disk",Vector3(.216,.057,0),Vector3(.019,.006,.021),"c69052",handle)
		_part("disk",Vector3(.38,.089,0),Vector3(.022,.006,.025),"c69052",handle)
		_part("ring",Vector3(.401,.093,0),Vector3(.022,.014,.02),"c69052",Vector3(0,0,.191))
	elif recipe=="coffee":
		_part("bowl",Vector3(0,.011,0),Vector3(.115,.008,.115),"f6ead2")
		_part("rim",Vector3(0,.02,0),Vector3(.11,.019,.11),"28756c")
		_part("tumbler",Vector3(0,.072,0),Vector3(.063,.054,.063),"246661")
		_part("ring",Vector3(.068,.08,0),Vector3(.033,.018,.037),"246661",Vector3(PI*.5,0,0))
		_part("disk",Vector3(0,.126,0),Vector3(.055,.001,.055),"652f20")
		for i in 4:
			_part("sphere",Vector3(0,.128,.012-i*.008),Vector3(.029-i*.004,.001,.005),"ebc995",Vector3(0,.24,0))
	else:
		_part("bowl",Vector3(0,.012,0),Vector3(.175,.012,.175),"f3eada")
		_part("rim",Vector3(0,.024,0),Vector3(.168,.014,.168),"29766a")
		_part("rim",Vector3(0,.025,0),Vector3(.151,.01,.151),"d3974e")
		_part("box",Vector3(-.222,.007,0),Vector3(.039,.007,.123),"247974")
		for ink in [-.115,.115]:
			_part("box",Vector3(-.222,.014,ink),Vector3(.039,.0008,.002),"b1e1cd")
		for x in [-.222,.206]:
			var h:=.02 if x<0 else .006
			_part("disk",Vector3(x,h,.033),Vector3(.009,.08,.005),"c8d1d3",Vector3(PI*.5,0,0))
			_part("box",Vector3(x,h,.098),Vector3(.009,.005,.004),"cca153")
		_part("box",Vector3(.198,.006,-.071),Vector3(.013,.003,.052),"dbe5e7")
		for i in 4:_part("box",Vector3(-.234+.008*i,.02,-.074),Vector3(.002,.003,.033),"dbe5e7")
		_part("box",Vector3(-.222,.02,-.041),Vector3(.015,.003,.015),"dbe5e7")
	var y:=.049 if pan else .024
	match recipe:
		"omelet":_omelet(y,herbs)
		"cakes","toast":
			for i in 3:
				var pos:=Vector3(i*.009,y+.015+.026*i,0)
				if recipe=="cakes":
					_part("disk",pos,Vector3(.109,.014,.109),"ffcc76")
					_part("disk",pos+Vector3.UP*.014,Vector3(.101,.001,.101),"b5602e")
				else:
					var tilt:=Vector3(0,.27*i,0)
					_part("box",pos,Vector3(.086,.014,.089),"b45732",tilt)
					_part("box",pos+Vector3.UP*.014,Vector3(.079,.001,.082),"f3b750",tilt)
			_part("box",Vector3(.023,y+.09,0),Vector3(.023,.009,.023),"fff4ad",Vector3(0,.27,0))
			if recipe=="cakes":
				for i in 8:_part("pearl",Vector3(.074*cos(i*.75),y+.096,.061*sin(i*.75)),Vector3(.016,.016,.016),"953e45" if i%3==0 else "3b446f")
		"skillet":
			for i in 32:
				var angle:=i*2.4
				var r:=.117*sqrt(i/32.)
				_part("box",Vector3(r*cos(angle),y+.024+cos(angle*2.)*.009,r*sin(angle)),Vector3(.023,.014,.02),["b94727","4d8348","984732","e4853c"][i%4],Vector3(.24,angle,.2))
	prop.mesh=_textured(key,"steel" if pan else "glazed" if recipe=="coffee" else "crumb")

func _omelet(y:float,herbs:bool) -> void:
	# Two folded lips around a softer centre. The garnish follows the arch
	# of the top half so it stays attached even at a grazing angle.
	var tilt:=Vector3(0,-.23,0)
	var turn:=Basis.from_euler(tilt)
	var bottom:=Vector3(0,y+.012,.002)
	var crown:=bottom+turn*Vector3(0,.018,-.008)
	_part("sphere",bottom,Vector3(.134,.017,.08),"e18a31",tilt)
	_part("sphere",bottom+Vector3.UP*.005,Vector3(.134,.016,.079),"ffc25b",tilt)
	_part("sphere",crown,Vector3(.133,.026,.081),"ffdb6e",tilt)
	for i in 10:
		var x:=(float(i)-4.5)*.021
		var edge:=bottom+turn*Vector3(x,.008,.069*sqrt(1.-x*x/.018))
		_part("pearl",edge,Vector3(.016,.008,.011),"f9ad4b" if i%3 else "ffe1a4")
	for i in 22:
		var angle:=i*2.4
		var r:=.83*sqrt((i+.5)/22.)
		var at:=crown+turn*Vector3(.13*r*cos(angle),.025*sqrt(1.-r*r),.079*r*sin(angle))
		var fleck:="e59737" if i%3 else "efaf4a"
		if herbs and i%3!=0:fleck="397139" if i%2 else "639440"
		_part("pearl",at,Vector3(.007,.0028,.0031),fleck,Vector3(0,angle,0))
