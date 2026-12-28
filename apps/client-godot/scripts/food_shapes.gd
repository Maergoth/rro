extends RefCounted
## Normalized profiles. A serving bakes these indexed templates into its one
## mesh, so a changing recipe doesn't add a draw call per slice or garnish.
const Meal=preload("res://scripts/meal_finish.gd")
const FINISH:={
	"ribeye":Meal.SEARED,"strip":Meal.SEARED,"chop":Meal.SEARED,"slice":Meal.SEARED,
	"filet":Meal.SEARED,"patty":Meal.SEARED,"cutlet":Meal.SEARED,"fillet":Meal.FLAKE,
	"toast":Meal.BAKED,"bun":Meal.BAKED,"sponge":Meal.BAKED,"fry":Meal.BAKED,
	"crust":Meal.BAKED,"pie":Meal.BAKED,"leaf":Meal.PRODUCE,"fruit":Meal.PRODUCE,
	"melt":Meal.GLAZE,"drizzle":Meal.GLAZE,"dice":Meal.BASE,"scorch":Meal.BASE
}
# Width in the XZ plane, relative height, and a warm edge / cool undercut.
const CUT:=[Vector3(.79,-1,.70),Vector3(.96,-.78,.83),Vector3(1,.14,.93),Vector3(.96,.75,1.04),Vector3(.83,.95,1.06),Vector3(.53,1.,1.)]
const SMALL:=[Vector3(.76,-1.,.74),Vector3(1.,-.55,.94),Vector3(.95,.58,1.03),Vector3(.75,1.,1.)]
const DOME:=[Vector3(.86,-1,.69),Vector3(.99,-.73,.86),Vector3(1.,-.18,.95),Vector3(.90,.43,1.03),Vector3(.64,.81,1.04),Vector3(.31,.98,1.)]
# Radius and height in metres, followed by the glaze colour. The service
# well stays at 31 mm for every existing recipe, hand pose and table prop.
const PORCELAIN:=[
	Vector3(.081,.003,0xa7b3be),Vector3(.089,.003,0xb5bfc0),
	Vector3(.093,.012,0xc2cacc),Vector3(.143,.028,0xe7dbcc),
	Vector3(.150,.034,0xf4e9d7),Vector3(.149,.039,0xfff5db),
	Vector3(.143,.040,0xfff5db),Vector3(.140,.039,0x2c6b70),
	Vector3(.137,.038,0x2c6b70),Vector3(.135,.037,0xfff5db),
	Vector3(.116,.031,0xebe2d8),Vector3(.105,.031,0xf1ece2)]
static var cache:={}

static func protein(id:String) -> String:
	match id:
		"strip","skirt","flat-iron","ham-steak","short-rib":return "strip"
		"filet","pork-medallions","scallops":return "filet"
		"pork-chop","pork-apple","lamb-chops":return "chop"
		"chicken-quarters","chicken-and-onions","chicken-skillet","jerk-chicken","chicken-burger":return "cutlet"
		_:return "ribeye"

static func _round(x:float,power:float) -> float:
	# Eliminate float noise at the four cardinal points of a superellipse.
	return 0. if absf(x)<.00001 else signf(x)*pow(absf(x),power)

static func _outline(kind:String,a:float) -> Vector2:
	var x:=cos(a)
	var z:=sin(a)
	var wave:=.04*sin(3.*a+.42)+.026*cos(5.*a-.63)
	match kind:
		"ribeye":return Vector2(x*(.91+.13*z)+.075*cos(2.*a),_round(z,.83))*(1.+wave)
		"cutlet":return Vector2(x*(.85-.31*z)+.15*z*z-.08,z)*(1.+wave)
		"strip":return Vector2(_round(x,.61)*(.90-.14*z)+.11*sin(z*3.),_round(z,.53))*(1.+.5*wave)
		"chop":return Vector2(x*(1.-.18*z)-.18*z*z,z*(.91+.15*x))*(1.+wave)
		"fillet":return Vector2(_round(x,.53)*(.83-.23*z)+.085*sin(z*3.),_round(z,.39))*(1.+.5*wave)
		"filet","fruit":return Vector2(x,z)*(1.+.55*wave)
		"patty":return Vector2(x,z)*(1.+wave+.027*sin(11.*a))
		"leaf":return Vector2(x*(.89+.22*z),z)*(1.+.12*cos(7.*a)+wave)
		"toast":return Vector2(_round(x,.38)*(.94+.095*cos(4.*z)),_round(z,.36)-.046*cos(x*5.))*(1.+.41*wave)
		"pie":return Vector2(_round(x,.34)*(.57+.42*_round(z,.34)),_round(z,.34)*(.99-.18*x*x))
		"slice":return Vector2(_round(x,.67),_round(z,.43))*(1.+wave)
		"fry","scorch","drizzle":return Vector2(_round(x,.39),_round(z,.48))*(1.+wave)
		"dice","melt","sponge":return Vector2(_round(x,.38),_round(z,.38))*(1.+wave)
		"bun","crust":return Vector2(x,z)*(1.+wave*.49)
	return Vector2(x,z)

static func template(kind:String) -> Array:
	if cache.has(kind):return cache[kind]
	var minor:=kind in ["fry","dice","scorch","drizzle"]
	var sections:=8 if minor else 32 if kind=="patty" else 24
	var rings:Array=SMALL if minor else DOME if kind=="bun" else CUT
	if kind=="porcelain":rings=PORCELAIN
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tones:=PackedColorArray()
	var indices:=PackedInt32Array()
	for row:Vector3 in rings:
		for i in sections:
			var angle:=TAU*i/sections
			if kind=="porcelain":
				vertices.append(Vector3(cos(angle)*row.x,row.y,sin(angle)*row.x))
				tones.append(Color.hex((int(row.z)<<8)|255))
				continue
			var p:=_outline(kind,angle)*row.x
			var y:=row.y
			if kind=="leaf":y=y*.34+.48*p.x*p.x+.24*sin(angle*5.)*row.x
			elif kind=="melt":y=y*.74-.54*maxf(0.,p.length_squared()-.78)
			elif kind=="drizzle" or kind=="fry":y=y*.81+.15*sin(3.*p.y)
			else:y+=.032*sin(angle*5.)*row.x
			vertices.append(Vector3(p.x,y,p.y))
			var value:=row.z+.023*sin(angle*3.4+row.x*3.)
			tones.append(Color(value*(1.+.025*y),value,value*(1.-.04*y)))
	var last:=(rings.size()-1)*sections
	for j in rings.size():
		for i in sections:
			var k:=j*sections+i
			var next:=j*sections+(i+1)%sections
			var along:=vertices[next]-vertices[j*sections+(i+sections-1)%sections]
			var up:=vertices[mini(last+i,k+sections)]-vertices[maxi(i,k-sections)]
			normals.append(Vector3.DOWN if j==0 else Vector3.UP if k>=last else up.cross(along).normalized())
			if k<last:indices.append_array(PackedInt32Array([k,next,k+sections,next,next+sections,k+sections]))
	for cap in 2:
		var center:=vertices.size()
		var thickness:=.34 if kind=="leaf" else .74 if kind=="melt" else .81 if kind in ["drizzle","fry"] else 1.
		var height:float=thickness if cap else -thickness
		if kind=="porcelain":height=rings[-1 if cap else 0].y
		vertices.append(Vector3.UP*height)
		normals.append(Vector3.UP if cap else Vector3.DOWN)
		if kind=="porcelain":tones.append(tones[last if cap else 0])
		else:tones.append(Color.WHITE if cap else Color("acb0b7"))
		var offset:=last if cap else 0
		for i in sections:
			var next:=(i+1)%sections
			indices.append_array(PackedInt32Array([center,offset+(i if cap else next),offset+(next if cap else i)]))
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_COLOR]=tones
	data[Mesh.ARRAY_INDEX]=indices
	cache[kind]=data
	return data
