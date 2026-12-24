extends RefCounted
const Shapes=preload("res://scripts/food_shapes.gd")
## The same one-piece mesh is shown wherever the prepared dish travels.
const DONENESS:={"rare":"d95d54","medium-rare":"d57562","medium":"ba6c50","medium-well":"8e5138","well-done":"703919"}

static func sear(art,p:Vector3,w:float,length:float,n:=5) -> void:
	for i in n:
		var z:float=float(i)*2./(n-1)-1.
		art._part("scorch",p+Vector3(0,.0006-.001*z*z,z*length*.72),Vector3(w*(1.-.3*z*z),.0019,.003),"582819",Vector3(0,.26,0))

# Curl the segments around a common spine. The same tail folds over a
# cocktail glass or lies flat against the heat on a garlic shrimp skewer.
static func shrimp(art,p:Vector3,axes:Basis,size:float,tint:String,marked:=false) -> void:
	for i in 6:
		var angle:=.58*i-1.23
		var radius:=.011-.00096*i
		var spot:=Vector3(.018*cos(angle),0,.018*sin(angle))
		var color:=Color(tint).lightened(.26 if i%2==0 else .04).to_html(false)
		var turn:=(axes*Basis(Vector3.UP,-angle)).get_euler()
		art._part("pearl",p+axes*spot*size,Vector3(radius,radius,.009)*size,color,turn)
		if marked and i in [1,3]:
			var line:=spot+Vector3.UP*(radius-.0006)
			art._part("scorch",p+axes*line*size,Vector3(radius*.79,.0016,.002)*size,"74311d",turn)
	for side in [-1.,1.]:
		var turn:=(axes*Basis(Vector3.UP,-.12+.53*side)).get_euler()
		var tip:=Vector3(-.011,.001,.019+.004*side)
		art._part("leaf",p+axes*tip*size,Vector3(.012,.005,.006)*size,Color(tint).darkened(.16).to_html(false),turn)

static func citrus(art,p:Vector3,angle:=.48) -> void:
	var a:=Vector3(.16,angle,.07)
	art._part("disk",p,Vector3(.026,.004,.026),"f8aa24",a)
	art._part("disk",p+Vector3.UP*.003,Vector3(.022,.002,.022),"fff69b",a)
	for k in 3:art._part("box",p+Vector3.UP*.006,Vector3(.02,.001,.001),"fffce2",Vector3(.15,k*1.047,.1))

# The tapered tail and curved lines of muscle stay registered on the skin
# both on the stove and on the finished plate.
static func fish_cut(art,p:Vector3,tint:String,seam:String,skin:="454453") -> void:
	art._part("fillet",p+Vector3.UP*.006,Vector3(.06,.006,.095),skin)
	art._part("fillet",p+Vector3.UP*.027,Vector3(.058,.018,.093),tint)
	for i in 7:
		var span:=.023-.00175*i
		for side in [-1.,1.]:
			var edge:float=side*span*.86+.004*sin((i-3)*.72)
			var center:=Vector3(edge,.045,.021*(i-3))
			art._part("drizzle",p+center,Vector3(span,.0016,.0016),seam,Vector3(0,side*.46,0))

static func steak(art,p:Vector3,id:String,w:float,length:float,h:float,center:String,tint:String) -> void:
	var kind:=Shapes.protein(id)
	art._part(kind,p+Vector3.UP*(h*.47),Vector3(w,h*.47,length),center)
	art._part(kind,p+Vector3.UP*(h*.83),Vector3(w*1.012,h*.17,length*1.012),tint)
	if kind in ["cutlet","chop"]:return
	var cap:=Color(tint).lerp(Color("ffe8be"),.56).to_html(false)
	for i in 7:
		var z:=(i-3)*.185
		var x:=-.74+z*z*.46-.09*z
		art._part("drizzle",p+Vector3(x*w,h*.95,z*length),Vector3(.005,h*.066,length*.115),cap,Vector3(0,z*.58-.12,0))
	for i in 4:
		var q:=Vector3(w*.24*cos(i*1.5),h,.24*length*(i-1.5))
		art._part("drizzle",p+q,Vector3(w*.19,.001,.0017),cap,Vector3(0,-.5+i*.08,0))

static func plate(art,p:Vector3,id:String,temp:String) -> float:
	var center:String=DONENESS.get(temp,"ac5c42")
	match id:
		"special","strip","pepper-steak","ribeye","filet","tasting","pork-chop","pork-apple","ham-steak","jerk-chicken","chicken-skillet","chicken-and-onions":
			var skin:String={"special":"98482a","ribeye":"894024","strip":"8b391c","pepper-steak":"763720","filet":"6d391f",
				"ham-steak":"ec8664","pork-chop":"d37d40","pork-apple":"bb6929","chicken-skillet":"efa749","jerk-chicken":"773724",
				"chicken-and-onions":"bc6428"}.get(id,"9f5629")
			var w:=.06 if id in ["filet","strip"] else .07
			var length:=.068 if id=="filet" else .108
			var h:=.061 if id=="filet" else .029 if id=="ham-steak" else .043
			steak(art,p,id,w,length,h,center if Shapes.protein(id)!="cutlet" else "ffd69a",skin)
			sear(art,p+Vector3.UP*h,w*.69,length,4 if id=="filet" else 6)
			match id:
				"ribeye","pork-chop":
					art._part("ball",p+Vector3(-.056,h*.53,-.006),Vector3(.013,h*.43,.078),"f7d596",Vector3(0,.04,.18))
					if id=="pork-chop":art._part("button",p+Vector3(-.042,h*.58,.075),Vector3(.013,.039,.011),"ffe4bd",Vector3(1.4,.62,0))
				"pork-apple":
					for i in 4:
						var a:=Vector3(.15,i*.28,.16)
						var q:=p+Vector3(.0,h+.005*i,(i-1.5)*.027)
						art._part("ball",q,Vector3(.043,.008,.026),"be3720",a)
						art._part("ball",q+Vector3.UP*.004,Vector3(.039,.007,.023),"ffe9aa",a)
				"chicken-skillet":citrus(art,p+Vector3(.021,h+.005,-.018))
				"jerk-chicken":
					for i in 5:art._part("box",p+Vector3(.034*cos(i),h,.037*sin(i)),Vector3(.01,.004,.007),["50a34d","ef941e","d42d25"][i%3])
				"tasting","chicken-and-onions":
					for i in 5:art._part("ring",p+Vector3(.012*cos(i),h+.005,.025*(i-2)),Vector3(.034,.026,.019),"d68832" if i%2 else "f2ad49",Vector3(.15,i*.67,0))
					h+=.009
				"pepper-steak":art._garnish(p+Vector3.UP*h,["peppercorn"],1.)
				"ham-steak":art._part("ring",p+Vector3.UP*h,Vector3(.054,.048,.055),"ffc72b")
			return h+.002
		"pork-medallions","scallops","lamb-chops":
			var scallop:=id=="scallops"
			for i in 3:
				var q:=p+Vector3(.016*cos(i*PI),.017+i*.005,.066*(i-1))
				if id=="lamb-chops":art._part("button",q+Vector3(-.038,.021,0),Vector3(.008,.046,.009),"fff0bd",Vector3(.25,.16,.86))
				var w:=.033 if scallop else .044
				art._part("disk",q,Vector3(w,.018,w),("fff2ce" if scallop else center))
				art._part("ball",q+Vector3.UP*.016,Vector3(w*1.03,.006,w),"dda245" if scallop else "a45329" if id=="pork-medallions" else "703421")
				if not scallop:sear(art,q+Vector3.UP*.022,w*.78,w,3)
			return .044
		"flat-iron","skirt","tuna","short-rib":
			var count:=3 if id=="short-rib" else 7 if id=="skirt" else 5
			for i in count:
				var q:=p+Vector3(.003*i,.02,(float(i)/(count-1)-.5)*.15)
				var a:=Vector3(.39,.19,.0)
				var cut:=Vector3(.057,.022,.091/count)
				art._part("slice",q,cut,"ec6c6c" if id=="tuna" else center,a)
				art._part("slice",q+Vector3(0,.02,.008),Vector3(.058,.004,cut.z*1.02),"e8b173" if id=="tuna" else "632817",a)
			return .047
		"chicken-quarters":
			for sign_x in [-1.,1.]:
				var q:=p+Vector3(0,.029,.045*sign_x)
				art._part("ball",q,Vector3(.061,.035,.051),"ae4923")
				art._part("ball",q+Vector3(.019,.021,.019*sign_x),Vector3(.047,.023,.028),"d27324")
				art._part("button",q+Vector3(.054,.018,.025*sign_x),Vector3(.009,.025,.009),"fbe1ad",Vector3(0,0,1.8))
				for i in 3:art._part("box",q+Vector3((i-1)*.014,.042,.019*sign_x),Vector3(.002,.002,.02),"793218",Vector3(0,.45,0))
			return .071
		"salmon","salmon-honey","swordfish","trout":
			var color:String={"trout":"ffc886","swordfish":"f8dea1","salmon-honey":"ef803c"}.get(id,"fc9476")
			fish_cut(art,p,color,"814523" if id=="swordfish" else "ffeab7")
			if id=="salmon-honey":art._garnish(p+Vector3.UP*.05,["honey"],1.)
			else:citrus(art,p+Vector3(-.033,.052,-.043))
			return .05
		"lobster-tail":
			for i in 6:
				var w:=.058-.005*i
				var q:=p+Vector3(0,.023,.027*(i-3))
				art._part("ball",q,Vector3(w,.033,.024),"c92b18" if i%2 else "ed4822")
				art._part("ball",q+Vector3.UP*.015,Vector3(w*.64,.033,.017),"ffe4a8")
			for i in [-1,0,1]:
				art._part("ball",p+Vector3(.02*i,.011,.088),Vector3(.018,.011,.035),"d7321d",Vector3(.12,.56*i,.0))
			return .071
		"chicken-fajitas","veg-fajitas":
			art._crock(p+Vector3.UP*.012,Vector3(.079,.012,.119),"2a363a")
			for i in 16:
				var color:String=["ea4532","569339","ffb335","d887ae","efad62" if id=="chicken-fajitas" else "9b592a"][i%5]
				art._part("box",p+Vector3(.033*sin(i*2.4),.027+i*.0017,.055*cos(i*2.4)),Vector3(.009,.008,.046),color,Vector3(.12,i*.61,.18))
			return .058
		"tofu","eggplant","cauliflower":
			for i in (12 if id=="cauliflower" else 5):
				if id=="cauliflower":
					var q:=p+Vector3(.042*sin(i*2.4),.021+.009*cos(i*2),.061*cos(i*2.4))
					art._part("pearl",q,Vector3(.029,.024,.032),"fff3c7" if i%3 else "e3b356")
				elif id=="tofu":
					art._part("box",p+Vector3(.013*cos(i*3.),.023,(i-2)*.038),Vector3(.044,.021,.017),"f0b359",Vector3(0,.16,.0))
				else:
					var q:=p+Vector3(0,.013+i*.006,(i-2)*.034)
					art._part("disk",q,Vector3(.058,.012,.043),"4c2845")
					art._part("disk",q+Vector3.UP*.012,Vector3(.054,.002,.039),"dad079")
			return .05
		"shrimp","halloumi","beef-skewers","chicken-kebab","pork-skewers","lamb-kebab":
			var meat:String={"shrimp":"f38253","halloumi":"ffe49e","beef-skewers":"753221","chicken-kebab":"df9c55","pork-skewers":"b95324","lamb-kebab":"894437"}[id]
			for n in [-1,1]:
				var q:=p+Vector3(.032*n,.024,0.)
				art._part("box",q,Vector3(.002,.002,.117),"e5b771")
				for i in 7:
					var tint:String=["78a830","e64026","eccf89"][i%3] if i%2 else meat
					var piece:=q+Vector3(0,0,.029*(i-3))
					if id=="shrimp" and not i%2:
						shrimp(art,piece,Basis(Vector3.UP,n*PI*.5),.84,tint,true)
					else:
						art._part("box",piece,Vector3(.024,.021,.017) if not i%2 else Vector3(.021,.018,.012),tint,Vector3(.04*i,.0,.12*i))
			return .05
		_:
			# A newly authored dish keeps its serviceware without silently
			# turning into an unrelated burger.
			return 0.

static func starter(art,p:Vector3,id:String,browning:=1.) -> float:
	if id in ["garden","wedge","beet","cobb","greek","southwest","pear-salad"]:
		art._salad(p,1.)
		if id=="wedge":art._part("wedge",p+Vector3.UP*.071,Vector3(.106,.028,.104),"cee580",Vector3(.13,.0,.09))
		var colors:Array={"beet":["99213c","fffbea"],"cobb":["ffd945","c8432d"],"greek":["fffcec","332038"],"southwest":["ffb924","85442c"],"pear-salad":["fffa94","99391e"]}.get(id,[])
		if colors:
			for i in 9:art._part("fruit" if id=="beet" else "dice",p+Vector3(.06*cos(i*2.4),.076,.05*sin(i*2.4)),Vector3(.013,.011,.015),colors[i%2],Vector3(.12,i,.16))
		return .099 if id=="wedge" else .084
	if id=="shrimp-cocktail":
		art._crock(p+Vector3.UP*.048,Vector3(.066,.048,.066),"b7e8e9")
		art._part("disk",p+Vector3.UP*.096,Vector3(.06,.002,.06),"a92913")
		for i in 7:
			var a:=TAU*i/7.
			var q:=p+Vector3(.066*cos(a),.1,.066*sin(a))
			shrimp(art,q,Basis(Vector3.UP,-a-PI*.5)*Basis(Vector3.BACK,PI*.5),1.08,"f9825a")
		return .132
	if id in ["caprese","melon","peppers"]:
		var colors:Array={"caprese":["c92f1a","fff7dd"],"melon":["f46d56","aacf54"],"peppers":["ffa217","ce3920"]}[id]
		for i in 8:
			var a:=i*TAU/8.
			var q:=p+Vector3(.068*cos(a),.019,.068*sin(a))
			art._part("disk" if id=="caprese" else "wedge" if id=="melon" else "ball",q,Vector3(.044,.011,.041),colors[i%2],Vector3(.35,-a,0))
			if id=="caprese":art._part("leaf",q+Vector3.UP*.014,Vector3(.016,.005,.009),"4aa037",Vector3(.12,a,0))
		return .04
	var color:String={"zucchini":"9fb956","pineapple":"ffcc55","stuffed-mushrooms":"995839"}.get(id,"d43e20")
	for i in 2:
		var q:=p+Vector3((i-.5)*.116,.018,0)
		art._part("ball" if id=="stuffed-mushrooms" else "disk",q,Vector3(.056,.018,.056),color)
		art._part("disk",q+Vector3.UP*.019,Vector3(.043,.003,.043),"fc7540" if id=="tomato" else "f2dbae" if id=="stuffed-mushrooms" else color)
		var char_tint:=Color(color).lerp(Color("7a3021"),browning).to_html(false)
		for n in 3:art._part("box",q+Vector3(0,.022,(n-1)*.022),Vector3(.043,.002,.004),char_tint)
		art._part("ball",q+Vector3(.012,.026,0),Vector3(.02,.006,.012),"7dae32")
	return .046

static func sweets(art,p:Vector3,id:String) -> float:
	if id in ["sundae","banana-split","vanilla-scoop","lemon-sorbet","peaches"]:
		var single:=id in ["vanilla-scoop","lemon-sorbet"]
		var split:=id=="banana-split"
		var peaches:=id=="peaches"
		art._crock(p+Vector3.UP*.025,Vector3(.114 if split else .068 if single else .082,.025,.077),"487c84")
		if split or peaches:
			for i in [-1,1]:art._part("ball",p+Vector3(0,.056,i*.043),Vector3(.102,.023,.024),"ffe17d" if split else "f38f47")
		var flavors:Array=["feefb8" if id!="lemon-sorbet" else "f7da43","f58794","7a3924"]
		for i in (1 if single or peaches else 3):
			var offset:=Vector3.ZERO if single or peaches else Vector3((i-1)*.056,0,0) if split else Vector3(.035*cos(i*2.1),0,.033*sin(i*2.1))
			art._part("ball",p+offset+Vector3.UP*.069,Vector3.ONE*.039,flavors[i])
			for j in 6:
				var ridge:=Vector3(.029*cos(j*1.047),.054,.029*sin(j*1.047))
				art._part("pearl",p+offset+ridge,Vector3(.014,.01,.015),flavors[i])
			if not single:
				art._part("fruit",p+offset+Vector3.UP*.109,Vector3.ONE*.01,"c62734")
		return .107 if single else .119
	var pie:=id in ["apple-pie","pecan-pie","lime-pie","lemon-tart","cheesecake"]
	var small:=id in ["brownie","bread-pudding"]
	var crumb:String={"apple-pie":"cc7134","pecan-pie":"8f4c2b","lime-pie":"b8dc71","lemon-tart":"f2cf46","brownie":"432526","bread-pudding":"e0a253","tiramisu":"c87c43","cheesecake":"fff2c4","carrot-cake":"bf5c27"}.get(id,"562c25")
	var shape:="pie" if pie else "sponge"
	var h:=.038 if small else .057 if pie else .09
	var size:=Vector3(.083 if pie else .061,h*.5,.098 if pie else .072)
	art._part(shape,p+Vector3.UP*(h*.5),size,crumb)
	var layer:=Vector3(size.x,.005,size.z)
	if pie:art._part(shape,p+Vector3.UP*.006,layer,"e5a05d")
	elif not small:art._part(shape,p+Vector3.UP*(h*.46),layer,"fff0d6")
	art._part(shape,p+Vector3.UP*h,layer,"fff3df" if id in ["tiramisu","cheesecake","carrot-cake"] else crumb if pie else "65221e")
	if pie:
		for i in 11:
			var x:=(i-5)/5.
			art._part("crust",p+Vector3(.074*x,h+.003,.092-.016*x*x),Vector3(.01,.009,.011),"cf8032" if i%2 else "f7b959")
	elif small:
		for i in 5:
			art._part("drizzle",p+Vector3(0,h+.006,(i-2)*.022),Vector3(.051,.002,.003),"d8924a",Vector3(0,-.31,0))
	else:
		for i in 5:
			var q:=p+Vector3(.021*(i-2),h+.008,-.058)
			art._part("bun",q,Vector3(.012,.009,.012),"ffedd4")
		art._part("fruit",p+Vector3(.033,h+.016,-.051),Vector3(.013,.014,.014),"b91d3a")
		art._part("leaf",p+Vector3(.015,h+.022,-.048),Vector3(.009,.004,.017),"6f9e33",Vector3(0,1.18,0))
	if id=="pecan-pie" or id=="apple-pie":
		for i in 7:art._part("pearl",p+Vector3(.041*cos(i*2.4),h+.007,.036*sin(i*2.4)),Vector3(.016,.005,.008),"632817" if id=="pecan-pie" else "ffbd54",Vector3(.0,i,.0))
	if id in ["carrot-cake","tiramisu","cake"]:
		for i in 12:
			var q:=p+Vector3(.046*sin(i*2.4),h+.006,.057*cos(i*2.4))
			art._part("box",q,Vector3(.006,.002,.005),"bb7c3d" if id=="carrot-cake" else "9c5f42",Vector3(.0,i,.2))
		if id=="carrot-cake":
			art._part("cone",p+Vector3.UP*(h+.011),Vector3(.011,.026,.008),"ee6720",Vector3(1.57,.52,.0))
			for i in [-1,1]:art._part("pearl",p+Vector3(.016+.006*i,h+.014,.029),Vector3(.005,.004,.011),"4d9645",Vector3(.13,.55+i*.51,.0))
	return h+.009
