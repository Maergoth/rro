extends "res://scripts/washstand.gd"
## Parts share the vanity's brushed alloy, glazed enamel and cloth maps.
## Separate only the portions which fall as guests use the shared stock.

func piece(parent:Node3D,key:String,at:Vector3) -> MeshInstance3D:
	if not meshes.has(key):
		_start()
		finish=Finish.ENAMEL
		match key:
			"Pump":_pump()
			"Liquid":
				_joint(Vector3(0,.057,0),Vector3(.026,.114,.006),"51d9c2",.002)
				_part("box",Vector3(0,.114,.001),Vector3(.011,.001,.003),"b6f9dc")
			"TowelTray":
				_joint(Vector3(0,.006,0),Vector3(.163,.012,.256),"165666",.006)
				for side:float in [-1.,1.]:
					_joint(Vector3(.077*side,.035,0),Vector3(.01,.064,.252),SEA,.005)
					_joint(Vector3(.077*side,.067,0),Vector3(.011,.003,.25),GOLD,.001)
				_joint(Vector3(0,.024,-.121),Vector3(.148,.033,.011),SEA,.004)
			"Towels":
				finish=Finish.CLOTH
				for i in 8:
					var bias:=(i%3-1)*.002
					var y:=.006+i*.012
					_joint(Vector3(bias,y,-bias),Vector3(.138,.012,.224),"f6f2dd" if i%2 else "cde2e1",.003)
					_part("box",Vector3(bias,y-.002,.112-bias),Vector3(.064,.001,.001),"92b7bb")
			"Holder":
				_joint(Vector3(0,-.07,-.034),Vector3(.194,.011,.121),"123b4a",.004)
				for side:float in [-1.,1.]:
					_joint(Vector3(side*.081,0.,-.05),Vector3(.011,.029,.113),SEA,.004)
					_part("button",Vector3(side*.081,0,0),Vector3(.02,.008,.02),GOLD,Vector3(0.,0.,PI*.5))
				_part("disk",Vector3.ZERO,Vector3(.011,.081,.011),"a9c1c8",Vector3(0.,0.,PI*.5))
				finish=Finish.PLAIN
				_part("disk",Vector3.ZERO,Vector3(.017,.064,.017),"b88453",Vector3(0.,0.,PI*.5))
			"Roll":
				finish=Finish.CLOTH
				_part("disk",Vector3.ZERO,Vector3(.059,.061,.059),"fcf8e5",Vector3(0.,0.,PI*.5))
				_joint(Vector3(0,-.021,.058),Vector3(.121,.062,.003),"f9fffa",.001)
				_part("box",Vector3(0,-.036,.0595),Vector3(.058,.0007,.0004),"bdcfca")
			"Splashes":_splashes()
		_finish(key)
	var item:=MeshInstance3D.new()
	item.name=key
	item.mesh=meshes[key]
	item.material_override=paint
	item.position=at
	parent.add_child(item)
	if key in ["Liquid","Splashes"]:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item

func _pump() -> void:
	_joint(Vector3(0,.075,0),Vector3(.095,.147,.081),SEA,.016)
	_joint(Vector3(0,.009,0),Vector3(.095,.018,.083),"133345",.006)
	_joint(Vector3(0,.076,.041),Vector3(.035,.124,.005),"103b44",.002)
	for i in 5:
		_part("box",Vector3(.025,.019+.028*i,.041),Vector3(.004,.001,.001),GOLD if not i else "e9f4da")
	_part("disk",Vector3(0,.15,0),Vector3(.027,.007,.027),GOLD)
	_part("disk",Vector3(0,.164,0),Vector3(.024,.008,.024),"133345")
	_part("button",Vector3(0,.184,0),Vector3(.008,.013,.008),"d5e2e5")
	_joint(Vector3(0,.2,.019),Vector3(.033,.014,.079),SEA,.005)
	_part("button",Vector3(0,.191,.052),Vector3(.006,.005,.006),GOLD)

func _splashes() -> void:
	# Scale from the centre of the solid front lip, clear of the bowl.
	finish=Finish.PLAIN
	for i in 4:
		var center:=Vector3(-.174+i*.113,.0006,.01*sin(5.*i))
		_part("ring",center,Vector3(.037,.004,.018),"aa9272")
		for j in 6:
			var p:=center+Vector3(.052*sin(j*4.8),.0004,.027*cos(j*3.65))
			_part("pearl",p,Vector3(.004+.001*j,.001,.004),"a67752" if i%2 else "ab9975")
