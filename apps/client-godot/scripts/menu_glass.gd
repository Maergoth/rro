extends RefCounted
## Opaque liquid plus a thin rim and glass highlights. No transparent
## sorting against other cups, the guest's hands or the dining room windows.
const Meal=preload("res://scripts/meal_finish.gd")
const SHADES:={
	"orange":"ef781b","lime":"96bc36","soda":"92d4e5","cola":"6f3224","diet-cola":"41241e","root-beer":"854322",
	"ginger-ale":"eba239","cherry-cola":"993232","vanilla-cola":"9d6535","berry":"c53058","ginger-spark":"fbbe3f",
	"melon-cooler":"e8575d","sunrise":"fd9232","hibiscus":"a71745","sunset":"ef4f27","rum-cola":"552921",
	"peach-bellini":"ffab52","citrus-sour":"e7e065","ginger-mule":"b1572d","island":"1bbbb3","water":"a2d4e6",
	"sparkling":"69c3d9","lemonade":"ffd762","pink-lemonade":"ed7682","orange-juice":"ffa224","apple-juice":"dd7720",
	"peach-tea":"bd642a","iced-tea":"a3451f","half-and-half":"ea9334","black-tea":"783717","mint-tea":"798b3b",
	"coffee":"462619","espresso":"361b1b","latte":"c49365","mocha":"854732","cold-brew":"723824","hot-cocoa":"642a24",
	"vanilla-shake":"ffe3a6","chocolate-shake":"a05430","berry-shake":"ec6994","banana-shake":"ffd459",
	"lager":"eda022","amber-ale":"b2571d","red-wine":"98213d","white-wine":"f7d87b"
}
const HOT:=["coffee","espresso","latte","mocha","hot-cocoa","black-tea","mint-tea"]

static func vessel(id:String,temp:String) -> Dictionary:
	var warm:=temp in ["warm","hot","extra-hot"] or temp.is_empty() and id in HOT
	var shake:=id.ends_with("-shake")
	var beer:=id in ["lager","amber-ale"]
	var stem:=id in ["white-wine","red-wine","peach-bellini","citrus-sour","island"]
	var juice:=id.ends_with("-juice")
	var mule:=id=="ginger-mule"
	var h:=.066 if id=="espresso" else .095 if warm or mule else .17 if shake or beer else .104 if juice else .19 if stem else .142
	var bottom:=.079 if stem else .016
	var w:=.033 if id in ["espresso","peach-bellini"] else .06 if id=="citrus-sour" else .045 if shake or warm or stem else .04
	var straw:=shake or id in ["orange","berry","soda","sunrise","sunset","lime","cola","cherry-cola","island","lemonade","pink-lemonade","peach-tea","half-and-half","iced-tea"]
	return {"warm":warm,"shake":shake,"beer":beer,"stem":stem,"juice":juice,"mule":mule,"h":h,"bottom":bottom,"w":w,"straw":straw}

static func build(art,id:String,temp:String,extras:Array,level:int) -> void:
	var shape:=vessel(id,temp)
	var warm:bool=shape.warm
	var shake:bool=shape.shake
	var beer:bool=shape.beer
	var stem:bool=shape.stem
	var juice:bool=shape.juice
	var mule:bool=shape.mule
	var h:float=shape.h
	var bottom:float=shape.bottom
	var w:float=shape.w
	var tint:String=SHADES.get(id,"91c9db")
	var edge:="d2f3f7"
	var rim:="fff1ce" if warm else "e29659" if mule else edge
	var low:=.18 if id=="citrus-sour" else .67 if stem else .83
	var t:=float(level)/6.
	var liquid:=lerpf(bottom,h-.006,t)
	var radius:=w*lerpf(low,.91 if warm or mule else .96,t)
	var stem_width:=.012 if stem else .83*w
	art.meal_coat=Meal.BASE if warm or mule else Meal.CHILLED
	art._part("disk",Vector3.UP*.004,Vector3(w*.85,.004,w*.85),"76a5b9" if not warm else "537481")
	if stem:art._part("button",Vector3.UP*.043,Vector3(.005,.039,.005),edge)
	art._part("disk",Vector3.UP*(bottom-.004),Vector3(stem_width,.004,stem_width),rim)
	art._part("rim",Vector3.UP*h,Vector3(w,.05,w),rim)
	# Narrow highlights span the empty part of a clear glass. Opaque mugs
	# have a dark inner wall and ceramic or copper outer wall instead.
	var strips:=16 if warm or mule else 4
	for i in strips:
		var angle:=TAU*i/strips+.42
		var axis:=Vector3(sin(angle),0,cos(angle))
		var slope:=atan2(w*(1.-low),h-bottom)
		var q:=axis*(w*(1.+low)*.49)+Vector3.UP*((bottom+h)*.5)
		var height:=(h-bottom)*.5/cos(slope)
		var thick:=.19*w if warm or mule else .0011 if i%2 else .0023
		art._part("box",q,Vector3(thick,height,.0016),rim if i%2 or warm or mule else "92cad5",Vector3(slope,angle,0))
	if warm or beer or mule:
		art._part("ring",Vector3(w*.99,h*.55,0),Vector3(.029,.034,h*.292),rim,Vector3(PI*.5,0,0))
	if level>0:
		art.meal_coat=Meal.LIQUID
		var half:=(liquid-bottom)*.5
		art._part("cone" if id=="citrus-sour" else "bowl" if stem else "tumbler",Vector3.UP*(bottom+half),Vector3(radius,half,radius),tint)
		var surface_color:String=Color(tint).lightened(.15).to_html(false)
		if beer or "cream" in extras:surface_color="fff2d2"
		if beer or shake or id in ["latte","mocha","hot-cocoa","espresso"]:art.meal_coat=Meal.FOAM
		art._part("disk",Vector3.UP*liquid,Vector3(radius,.005 if beer else .001,radius),surface_color)
		if warm:
			if id in ["latte","mocha","hot-cocoa"]:
				for i in 3:
					art._part("ring",Vector3.UP*(liquid+.002),Vector3(.03-.009*i,.017,.023-.007*i),"fff4db" if i%2==0 else "673a29")
		elif shake:
			art._part("ball",Vector3.UP*liquid,Vector3(radius,.009,radius),surface_color)
		elif not juice and not beer and not stem:
			art.meal_coat=Meal.CHILLED
			for i in 3:
				art._part("box",Vector3(radius*.48*cos(i*2.),liquid+.001,radius*.48*sin(i*2.)),Vector3.ONE*.009,"d6f4ef",Vector3(.14,i,.28))
		if id in ["ginger-spark","sparkling","sunrise","sunset","island","melon-cooler","hibiscus"]:
			art.meal_coat=Meal.LIQUID
			var accent:String={"sunrise":"dc3533","sunset":"ffb92f","island":"cfdd6a","hibiscus":"5a122b","melon-cooler":"9b2044"}.get(id,"e8fcff")
			art._part("disk",Vector3.UP*(bottom+half*.29),Vector3(radius*1.01,half*.27,radius*1.01),accent)
		if id in ["latte","mocha","coffee","espresso","cold-brew","hot-cocoa"] and "cream" in extras:
			art.meal_coat=Meal.FOAM
			art._part("ring",Vector3.UP*(liquid+.004),Vector3(w*.6,.025,w*.54),"d8a46f")
	art.meal_coat=Meal.BASE
	if shape.straw:
		var half:=(h*1.3-bottom)*.5
		var at:=Vector3(.017,bottom+half,.005)
		art._part("button",at,Vector3(.004,half,.004),"ea4656" if not shake else "33a5a4",Vector3(0,.0,-.18))
		art._part("button",at+Vector3(.014,half*.83,0),Vector3(.0044,.006,.0044),"fff5cf",Vector3(.0,.0,-.18))
	art.meal_coat=Meal.GARNISH
	if id in ["lime","orange","sunset","peach-tea","lemonade","ginger-mule","sunrise","island"]:
		var lime:=id in ["lime","ginger-mule","island"]
		var p:=Vector3(-w,h+.002,0.)
		art._part("disk",p,Vector3(.024,.004,.024),"739725" if lime else "f47c1d",Vector3(1.46,.0,.0))
		art._part("disk",p,Vector3(.019,.005,.019),"cef872" if lime else "ffca56",Vector3(1.46,.0,.0))
	if level<1:return
	toppings(art,extras,h,liquid+(.009 if shake else .004))

static func toppings(art,extras:Array,h:float,head:float) -> void:
	for n in extras.size():
		var garnish:String=extras[n]
		var extra:bool=n>0 and garnish==extras[n-1]
		match garnish:
			"lemon-wedge","lime-wedge":
				var p:=Vector3(.024 if extra else -.018,h+.01,.034)
				art._part("disk",p,Vector3(.025,.004,.025),"8fb42e" if garnish=="lime-wedge" else "ffbb26",Vector3(1.50,0,0))
				art._part("disk",p,Vector3(.02,.005,.02),"d6ee84" if garnish=="lime-wedge" else "fff594",Vector3(1.50,0,0))
			"cherry":
				var x:=.017 if extra else -.009
				art._part("ball",Vector3(x,head+.01,.013),Vector3.ONE*.012,"c82437")
				art._part("button",Vector3(x+.005,head+.03,.013),Vector3(.0017,.014,.0017),"6a472b",Vector3(0,0,-.31))
			"mint":
				for i in [-1,1]:art._part("pearl",Vector3(.012*i,head+.006,.019 if extra else -.019),Vector3(.011,.005,.019),"6ea637",Vector3(.35,.51*i,0))
			"cinnamon","sugar","honey","caramel","sprinkles":art._garnish(Vector3.UP*head,[garnish],.54 if extra else .41)
			"whipped-cream":
				for i in 3:art._part("ball",Vector3.UP*(head+.008+i*.012),Vector3(.035-i*.011,.013,.035-i*.011),"fff5d7")
				head+=.042
