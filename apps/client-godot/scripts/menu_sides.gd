extends RefCounted
## Normalize the pre-catalog side labels still found on old tickets.
const LABELS:={
	"side-salad":"salad","roasted-potatoes":"potatoes","seasonal-vegetables":"vegetables",
	"baked-sweet-potato":"sweet-potato","potato-wedges":"wedges","shoestring-fries":"shoestring",
	"sweet-potato-fries":"sweet-fries","mashed-potatoes":"mash","potato-gratin":"gratin",
	"corn-on-the-cob":"corn","charred-asparagus":"asparagus","roasted-brussels-sprouts":"brussels",
	"minted-peas":"peas","braised-cabbage":"cabbage","creamy-coleslaw":"slaw","cucumber-salad":"cucumber",
	"side-caesar":"caesar-side","fresh-fruit-cup":"fruit","steamed-rice":"rice","rice-pilaf":"pilaf",
	"parmesan-risotto":"risotto","mac-and-cheese":"mac","buttermilk-biscuits":"biscuits",
	"skillet-cornbread":"cornbread","stone-ground-grits":"grits","steel-cut-oatmeal":"oatmeal",
	"granola-parfait":"yogurt","smoky-baked-beans":"soup-beans","sweet-plantains":"plantains",
	"sesame-noodles":"noodles","pesto-pasta-salad":"pasta-salad"
}
const BOWLS:={"grits":"ffe39e","oatmeal":"cc9864","yogurt":"fff4db","soup-beans":"973b25","black-beans":"483038",
	"pasta-salad":"74a342","noodles":"c48745","mac":"ffbc32","fruit":"f69050","peas":"77b343","risotto":"f1cf90",
	"mash":"ffe2a8","gratin":"f2aa38","cabbage":"a64175","slaw":"eee4b3","cucumber":"7fbd47"}
static func slot(id:String) -> String:
	var key:=id.to_lower().replace(" ","-")
	return LABELS.get(key,key)

static func serve(art,p:Vector3,id:String,in_pan:=false) -> float:
	if BOWLS.has(id):
		if in_pan:p.y-=.046
		else:art._crock(p+Vector3.UP*.024,Vector3(.05,.024,.05),"27646b")
		art._part("disk",p+Vector3.UP*.049,Vector3(.046,.003,.046),BOWLS[id])
		for i in 12:
			var q:=p+Vector3(.031*sin(i*2.4),.055,.03*cos(i*2.4)) if i<9 else p+Vector3(.012*sin(i*2.4),.059,.011*cos(i*2.4))
			match id:
				"peas","black-beans","soup-beans":
					art._part("pearl",q,Vector3(.01,.009,.008),BOWLS[id] if i%3 else "ade157" if id=="peas" else "9a674d",Vector3(.3,i,.18))
				"cucumber":
					if i>6:continue
					var at:=p+Vector3(.024*sin(i*2.4),.054+i*.0015,.024*cos(i*2.4))
					art._part("button",at,Vector3(.021,.003,.021),"398d38")
					art._part("button",at+Vector3.UP*.003,Vector3(.018,.001,.018),"c9e88b")
				"fruit","yogurt":
					art._part("pearl",q,Vector3(.012,.009,.012),["b73b57","513276","ffbb48","8fc65a"][i%4] if id=="fruit" or i%2 else "fff6d5")
				"noodles","mac","pasta-salad":
					art._part("ring",q,Vector3(.015,.022,.009),"ffcb55" if id=="mac" else "ffe8b4",Vector3(.22,i,.33))
				"mash":
					if i<4:art._part("ball",p+Vector3(.019*sin(i*2.4),.055,.019*cos(i*2.4)),Vector3(.024,.009,.024),"fff1ca")
				"slaw","cabbage":
					art._part("box",q,Vector3(.014,.005,.003),["ad4382","ec812d","eee4b3","85bb5e"][i%4] if id=="slaw" else "bc6096",Vector3(.11,i,.34))
				_:art._part("box",q,Vector3(.009,.005,.005),"ffd483" if i%2 else "d48743",Vector3(.21,i,0))
		return .066
	match id:
		"baked-potato","sweet-potato":
			var skin:="ac522a" if id=="sweet-potato" else "a86935"
			art._part("ball",p+Vector3.UP*.033,Vector3(.047,.035,.071),skin)
			for i in [-1.,1.]:
				art._part("ball",p+Vector3(.015*i,.058,0),Vector3(.023,.017,.061),"f9933b" if id=="sweet-potato" else "ffecb2",Vector3(.0,.0,-.28*i))
			return .074
		"corn":
			art._part("disk",p+Vector3.UP*.032,Vector3(.03,.071,.03),"ed8c12",Vector3(1.57,.0,.0))
			for i in 8:
				for j in 7:
					var a:=PI*(j/6.+.04*(i%2))
					art._part("pearl",p+Vector3(.029*cos(a),.032+.029*sin(a),(i-3.5)*.017),Vector3(.009,.008,.009),"ffd946" if (i+j)%3 else "ffb522",Vector3(0,0,a))
			return .064
		"onion-rings","fried-pickles","hash-browns","plantains":
			for i in 5:
				art._part("ring" if id=="onion-rings" else "button",p+Vector3(.008*(i%2),.018+i*.004,.027*(i-2)),Vector3(.035,.032 if id=="onion-rings" else .009,.029),"cd8035" if id=="onion-rings" else "ae9234" if id=="fried-pickles" else "be6a29" if id=="plantains" else "feb13a",Vector3(.25,i*.45,0))
			return .046
		"salad","caesar-side":
			art._salad(p,.43)
			if id=="caesar-side":art._garnish(p+Vector3.UP*.038,["caesar","croutons"],.57)
			return .044
		"green-beans","asparagus":
			for i in 5:
				var q:=p+Vector3((i-2)*.014,.012+.013*(i%2),.01*cos(i))
				art._part("button",q,Vector3(.008,.076,.008),"75a73c" if i%2 else "4d812c",Vector3(1.57,.08*cos(i),.0))
				if id=="asparagus":art._part("pearl",q+Vector3(0,0,.07),Vector3(.011,.01,.023),"506428")
			return .034
		"rice","wild-rice","pilaf","coconut-rice":
			var fill:String={"rice":"fffbeb","wild-rice":"9b6031","pilaf":"fbb439","coconut-rice":"f9e7b5"}[id]
			art._part("ball",p+Vector3.UP*.021,Vector3(.046,.025,.065),fill)
			for i in 15:
				art._part("pearl",p+Vector3(.032*cos(i*2.4),.042,.041*sin(i*2.4)),Vector3(.007,.003,.003),fill if i%2 else "65392b" if id=="wild-rice" else "ffeeca" if id!="pilaf" else "d36221",Vector3(.3,i,.23))
			return .047
		"potatoes","vegetables","brussels":
			for i in 8:
				var q:=p+Vector3(.02*(1 if i%2 else -1),.021,.034*(floorf(i/2.)-1.5))
				art._part("pearl" if id=="brussels" else "box",q,Vector3(.019,.017,.017),["6b8f28","a6b42d"][i%2] if id=="brussels" else ["6da83c","fb7926","e6bd4c"][i%3] if id=="vegetables" else ["b76115","e9a349"][i%2],Vector3(.28,i*1.4,.27))
			return .04
		"biscuits","cornbread","garlic-toast":
			for i in 2:
				var q:=p+Vector3(.0,.021,.072*(i-.5))
				art._part("crust" if id=="biscuits" else "toast",q,Vector3(.039,.018,.034),"b8752f",Vector3(.0,.1*i,.06))
				art._part("crust" if id=="biscuits" else "toast",q+Vector3.UP*.02,Vector3(.036,.005,.033),"ffb833" if id=="cornbread" else "f5ce7f")
				if id=="garlic-toast":art._garnish(q+Vector3.UP*.027,["chives"],.62)
			return .047
		"wedges","fries","shoestring","sweet-fries":
			var w:=.005 if id=="shoestring" else .012 if id=="wedges" else .008
			var colors:Array=["c9561f","fa8828"] if id=="sweet-fries" else ["ffda72","f1a330"]
			for i in (12 if id=="shoestring" else 8):
				art._part("fry",p+Vector3(.018*((i%3)-1),w*(1+1.8*floorf(i/3.)),.013*(i%6-2.5)),Vector3(w,w,.05),colors[i%2],Vector3(.08,.39*sin(i),.06))
			return w*6.
	return .04
