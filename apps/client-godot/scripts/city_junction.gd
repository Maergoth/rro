extends RefCounted
## One rule per surveyed approach. Signs, ambient vehicles and Auto all
## use the very same gate. Short links in divided junctions stay unmarked.
const Lamps=preload("res://scripts/city_lanterns.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const FREE:=-1
const STOP:=2
const RED:=0
const AMBER:=1
const GREEN:=2

static func phase(seconds:float,group:int) -> int:
	var t:=fposmod(seconds+group*8.,16.)
	return GREEN if t<6. else AMBER if t<7.25 else RED

static func mount(survey,edge:int,end:int,side:int) -> Vector2:
	var e:Array=survey.edges[edge]
	var p:Vector2=survey.nodes[e[end]]
	var from:Vector2=survey.nodes[e[1-end]]
	var dir:=from.direction_to(p)
	var length:=from.distance_to(p)
	var paint:Vector4=survey.markings[edge]
	var zebra:=length-paint.w if end==1 else paint.z
	# Keep a pole out of the crossing and the first lamp and tree bases.
	var step:=length/maxi(1,roundi(length/26.))
	var first:=step*.5+side*minf(4.5,step*.5-8.)
	for at:float in [10.15,10.85,15.8,16.65]:
		if at>11. and absf(zebra-13.)>.2:break
		if absf(first-at)<.75 or absf(first+(1.32 if end==0 else -1.32)-at)<.7:continue
		if side<0 and absf(step*.5-side*4.-at)<.98:continue
		var candidate:Vector2=p-dir*at-dir.orthogonal()*side*Lamps.OFFSET
		if Lamps.clear(survey,candidate,edge):return candidate
	return Vector2.INF

static func approach(survey,edge:int,end:int,side:int) -> Dictionary:
	var link:Array=survey.edges[edge]
	var node:int=link[end]
	var arms:Array=survey.incident[node]
	if arms.size()<3 or link[3]!=0:return {}
	var p:Vector2=survey.nodes[node]
	var start:Vector2=survey.nodes[link[1-end]]
	var length:=p.distance_to(start)
	if length<31.:return {}
	var forward:=start.direction_to(p)
	var anchor:=mount(survey,edge,end,side)
	if anchor==Vector2.INF:return {}
	var group:=STOP
	if arms.size()==4:
		# Pair opposite approaches, even on a diagonal avenue. Four
		# misaligned arms use stop control instead of conflicting greens.
		var main:Array=survey.edges[arms[0]]
		var axis:=p.direction_to(survey.nodes[main[0] if main[1]==node else main[1]])
		var arms_seen:=0
		for other in arms:
			var e:Array=survey.edges[other]
			var radial:Vector2=survey.nodes[e[0] if e[1]==node else e[1]]-p
			var alignment:=axis.dot(radial.normalized())
			if radial.length()<31. or e[3]!=0:break
			if absf(alignment)>.83:arms_seen|=1 if alignment>0. else 2
			elif absf(alignment)<.55:arms_seen|=4 if axis.cross(radial)>0. else 8
			else:break
			if other!=edge and mount(survey,other,0 if e[0]==node else 1,side)==Vector2.INF:
				arms_seen=0
				break
		if arms_seen==15:group=0 if absf(axis.dot(forward))>.83 else 1
	var marks:Vector4=survey.markings[edge]
	var zebra:=length-marks.w if end==1 else marks.z
	return {"p":anchor,"center":p,"dir":forward,"group":group,"line":18. if absf(zebra-13.)<.2 else 11.}

static func must_wait(group:int,now:float,remaining:float,pace:float,hold:Dictionary) -> bool:
	if group==FREE or remaining<-.6:return false
	if group==STOP:
		if remaining>1. or pace>.2:hold.erase("stopped_at")
		elif not hold.has("stopped_at"):hold.stopped_at=now
		return not hold.has("stopped_at") or now-hold.stopped_at<.72
	var state:=phase(now,group)
	return state==RED or (state==AMBER and pace*pace<14.*maxf(.2,remaining))

static func build(block,item:Dictionary,y:float,japan:bool) -> void:
	var p:Vector2=item.p
	var front:Vector2=-item.dir
	var right:=front.orthogonal()
	var frame:=Basis(Vector3.UP,atan2(front.x,front.y))
	var pole:=2.28 if item.group==STOP else 5.24
	Lamps.part(block,frame,p,y+pole*.5,.102,pole+.12,.102,"6b797a"+Tag.BRUSHED)
	Lamps.part(block,frame,p,y+.162,.204,.38,.204,Lamps.IRON)
	Lamps.part(block,frame,p,y+.36,.172,.051,.172,Lamps.COLLAR)
	if item.group==STOP:
		var face:=p+front*.093
		if japan:
			# Inverted red triangle, with the international stop legend.
			for i in 3:
				var a:=PI+i*TAU/3.
				var b:=a+TAU/3.
				var v:=Vector2(sin(a),cos(a))*.52
				var w:=Vector2(sin(b),cos(b))*.52
				var mid:=(v+w)*.5
				var axis:=frame*Basis(Vector3.BACK,(w-v).angle())
				Lamps.part(block,axis,face+right*mid.x,y+pole+mid.y,.928,.055,.072,"ffe6ca")
				Lamps.part(block,axis,face+right*mid.x*.65,y+pole+mid.y*.65,.676,.174,.078,"bb322d")
			Lamps.part(block,frame,face,y+pole+.048,.43,.273,.084,"bb322d")
		else:
			# Four bands with width/height = 1 + sqrt(2) form an octagon.
			for k in 4:
				var axis:=frame*Basis(Vector3.BACK,PI*.25*k)
				Lamps.part(block,axis,face,y+pole,.696,.288,.067+k*.0005,"ffebcd")
				Lamps.part(block,axis,face+front*.019,y+pole,.632,.262,.064+k*.0005,"bc3026")
		# The legend is real geometry and stays in the street batch.
		var letter_size:=.022 if japan else .029
		var rows:=["111011101110111","100001001010101","111001001010111","001001001010100","111001001110100"]
		for j in 5:
			var x:=0
			while x<15:
				if rows[j][x]=="0":
					x+=1
					continue
				var first:=x
				while x<15 and rows[j][x]=="1":x+=1
				var offset:float=((first+x)*.5-7.5)*letter_size
				Lamps.part(block,frame,face+front*.062+right*offset,y+pole+(2-j)*letter_size+.054*(1 if japan else 0),letter_size*(x-first),letter_size,.011,"fff4db")
		return
	var lateral:Vector2=right*(1. if japan or item.side<0 else -1.)
	var head:=p+lateral*3.52
	Lamps.part(block,frame,p+lateral*1.85,y+pole,3.86,.116,.118,Lamps.IRON)
	Lamps.part(block,frame,head,y+pole-.29,.105,.59,.103,Lamps.IRON)
	Lamps.part(block,frame,head,y+pole-.48,.94 if japan else .38,.38 if japan else .98,.29,Lamps.IRON)
	for i in 3:
		var center:=head+right*((1-i)*.292 if japan else 0.)
		var h:float=y+pole-.48+(0. if japan else (1-i)*.293)
		Lamps.part(block,frame,center+front*.213,h+.135,.266,.042,.226,Lamps.IRON)
		# Encoded lenses. One shared clock uniform for the entire street.
		var rgb:String=["f22914","faae13","16eb38"][i] if not item.group else ["f229b4","faaeb3","16ebb8"][i]
		for k in 4:
			Lamps.part(block,frame*Basis(Vector3.BACK,k*PI*.25),center+front*.155,h,.231,.096,.039+k*.0005,rgb+"ce")
