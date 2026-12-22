extends "res://scripts/service_props.gd"
## One folded edition, with the same two sections as the readable copy.
static func deliver(parent:Node3D,door:Vector2,facing:float) -> Node3D:
	var art=load("res://scripts/daily_paper.gd").new()
	var sheet:=MeshInstance3D.new()
	sheet.name="MorningEdition"
	parent.add_child(sheet)
	sheet.mesh=art.fold()
	# Within reading range from both the threshold and the front walk.
	sheet.position=Vector3(door.x+.43*facing,.145,door.y+.6*facing)
	sheet.rotation.y=(PI if facing<0 else 0.)-.18
	sheet.visibility_range_end=30.
	var title:=Label3D.new()
	title.text="THE DAILY"
	title.pixel_size=.00083
	title.font_size=61
	title.modulate=Color("102836")
	title.outline_size=0
	title.rotation.x=-PI*.5
	title.position=Vector3(0,.022,-.102)
	sheet.add_child(title)
	return sheet

func fold() -> ArrayMesh:
	_start()
	for i in 5:
		_part("box",Vector3(0,i*.004,0),Vector3(.205,.002,.141),["cfbf9e","f9f5da"][i%2],Vector3(0,.011*i,0))
	_part("box",Vector3(0,.019,0),Vector3(.204,.002,.14),"fff6de")
	_part("disk",Vector3(-.203,.011,0),Vector3(.012,.14,.011),"eedab9",Vector3(PI/2,0,0))
	_part("box",Vector3(0,.022,-.068),Vector3(.19,.0006,.003),"226367")
	for side in [-1,1]:
		for row in 11:
			var w:=.083 if row%5!=4 else .069
			_part("box",Vector3(.094*side,.022,-.046+.015*row),Vector3(w,.0004,.003),"46555b")
	_part("box",Vector3(-.093,.023,-.009),Vector3(.084,.0004,.047),"207476")
	_part("disk",Vector3(-.13,.024,-.024),Vector3(.022,.001,.022),"fac465")
	for i in 6:
		var h:=.026+sin(i*1.8)*.013
		_part("box",Vector3(-.16+.026*i,.025,.038-h),Vector3(.011,.0005,h),"1a3849")
	for x in [-.186,.186]:
		_part("box",Vector3(x,.012,0),Vector3(.006,.012,.144),"d16b3f")
	return _textured("paper","paper")
