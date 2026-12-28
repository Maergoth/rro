extends RefCounted
## Listings ride the normal stream only while the driver is looking for homes.
## One instanced board per block. No per-sign physics, timers or network actors.
const Art=preload("res://scripts/scenery.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const NAMES={"studio":"Market Studio","loft":"Foundry Loft","cottage":"Garden Cottage","townhouse":"Terrace House",
	"ranch":"Juniper Ranch","gallery":"Harbor Gallery","estate":"Hillcrest Estate","manor":"Linden Manor"}
const LAND={"single":"Standard lot","wide":"Wide lot","deep":"Deep lot","corner":"L-shaped lot","block":"Full block"}
const FRAME:="fff3db"
const BRASS:="f4bd61"
const BASE:="16334b"
var parcels:Dictionary={}
var shown:Dictionary={}
var target:Dictionary={}
var selected:Dictionary={}

static func sign_at(lot:int,columns:int) -> Vector2:
	var ix:=lot%columns
	var iz:=floori(float(lot)/columns)
	return Vector2(10+20*ix+(1.38 if ix%2==0 else -1.38),10+20*iz+(5.48 if iz%2 else -5.48))

static func pin(parcel:Dictionary,listing:String,columns:int) -> Dictionary:
	var point:=sign_at(parcel.lot,columns)
	var title:String=LAND[parcel.shape] if listing=="plot" else NAMES[listing]
	return {"id":"pin","kind":"pin","name":parcel.address,"x":point.x,"z":point.y,
		"realty":{"lot":parcel.lot,"shape":parcel.shape,"listingId":listing,"point":point,"title":title}}

static func commercial(lot:int,cell:int,address:String) -> Dictionary:
	var point:=sign_at(lot,150)
	return {"id":"pin","kind":"pin","name":address,"x":point.x,"z":point.y,
		"realty":{"lot":lot,"cell":cell,"listingId":"restaurant","point":point,"title":"Restaurant site "+address}}

# A street sign can group four lots. The map can select a different
# frontage or size in the same block. Only pin land still in the sale feed.
static func cells(offer:Dictionary,columns:int) -> Array[int]:
	var lot:=int(offer.lot)
	var side:=1 if lot%2==0 else -1
	var back:=columns if floori(float(lot)/columns)%2==0 else -columns
	var result:Array[int]=[lot]
	if offer.shape!="deep" and offer.shape!="single":result.append(lot+side)
	if offer.shape!="wide" and offer.shape!="single":result.append(lot+back)
	if offer.shape=="block":result.append(lot+side+back)
	return result

func match_selection(columns:int) -> void:
	if not selected:return
	var block:=Vector2i((selected.point/40.).floor())
	# Commercial land is reserved separately from residential inventory.
	if selected.has("cell"):
		if not parcels.has(block):parcels[block]=[]
		parcels[block].append(selected)
		return
	if not parcels.has(block):return
	var remaining:=cells(selected,columns)
	for offer in parcels[block]:
		for lot in cells(offer,columns):remaining.erase(lot)
	if remaining:return
	var chosen:=cells(selected,columns)
	var retained:=[]
	for offer in parcels[block]:
		if not cells(offer,columns).any(func(lot):return lot in chosen):retained.append(offer)
	retained.append(selected)
	parcels[block]=retained

func read(chunks:Array,columns:int) -> void:
	parcels.clear()
	for chunk in chunks:
		var apartments:={}
		for item in chunk.get("buildings",[]):
			if item.has("apartmentStories"):apartments[item.id]=true
		for sale in chunk.get("sales",[]):
			var lot:=int(sale[0])
			var ix:=lot%columns
			var iz:=floori(float(lot)/columns)
			var block:=Vector2i(ix>>1,iz>>1)
			if not parcels.has(block):parcels[block]=[]
			var point:=sign_at(lot,columns)
			var caption:String=LAND[sale[1]] if sale[2]=="plot" else NAMES[sale[2]]
			if apartments.has("lot-"+str(lot)):caption="Loft apartment" if sale[2]=="loft" else "Studio apartment"
			parcels[block].append({"lot":lot,"shape":sale[1],"listingId":sale[2],"point":point,
				"title":caption})
	match_selection(columns)

func refresh(street) -> void:
	for key:Vector2i in shown.keys():
		var signs=shown[key]
		if not is_instance_valid(signs):
			shown.erase(key)
		elif not street.shopping_homes or (street.last_block-key).length_squared()>2 or signs.get_meta("offers")!=parcels.get(key,[]):
			signs.free()
			shown.erase(key)
	if not street.shopping_homes:
		target={}
		selected={}
		parcels.clear()
		return
	for x in range(-1,2):
		for z in range(-1,2):build(street,street.last_block+Vector2i(x,z))

func build(street,key:Vector2i) -> void:
	if shown.has(key) or not parcels.has(key) or not street.batches.has(key) or (street.last_block-key).length_squared()>2:return
	var board:=Art.new()
	board.name="SaleSigns"
	board._paint=street.paint
	board.set_meta("offers",parcels[key])
	street.batches[key].add_child(board)
	board.set_process(false)
	for parcel in parcels[key]:post(board,parcel)
	board._bake(board)
	shown[key]=board

func post(board:Art,offer:Dictionary) -> void:
	var p:Vector2=offer.point
	var x:=p.x
	var z:=p.y
	var land:bool=offer.listingId=="plot"
	var enamel:="106562" if land else "a33c2b"
	# Mortised post and cross beam, brass ferrules, hanging loops and rider.
	board._box(x-.667,.949,z,.113,1.9,.113,FRAME)
	board._box(x-.667,.18,z,.135,.36,.135,BASE)
	board._box(x-.667,.357,z,.14,.026,.14,BRASS)
	board._box(x-.667,1.888,z,.155,.051,.155,BRASS)
	board._box(x-.667,1.949,z,.095,.075,.095,FRAME,.785)
	board._box(x-.057,1.747,z,1.661,.104,.105,FRAME)
	board._box(x+.75,1.747,z,.045,.113,.115,BRASS)
	for dx:float in [-.392,.392]:
		board._box(x+dx,1.631,z,.024,.147,.024,BASE)
		board._box(x+dx,1.594,z,.061,.039,.058,BRASS)
		board._box(x+dx,.976,z,.023,.119,.027,BRASS)
	board._box(x,1.275,z,1.15,.55,.066,BASE)
	board._box(x,1.275,z,1.115,.518,.069,FRAME)
	board._box(x,1.275,z,1.065,.473,.075,enamel)
	board._box(x,.836,z,1.12,.193,.041,BASE)
	for side:float in [-1.,1.]:
		for dx:float in [-.491,.491]:
			board._box(x+dx,1.466,z+.04*side,.023,.023,.01,BRASS)
		var street:String=offer.get("address","")
		var sale_y:=1.335 if street else 1.275
		lettering(board,Vector3(x,sale_y,z+.041*side),side,"FOR SALE",.165 if street else .177,44.)
		if street:
			lettering(board,Vector3(x,1.148,z+.041*side),side,offer.title.to_upper(),.084,18.)
		lettering(board,Vector3(x,.84,z+.026*side),side,street if street else offer.title.to_upper(),.108,23.)

func lettering(board:Art,at:Vector3,side:float,words:String,height:float,reach:float) -> void:
	var text:=Label3D.new()
	text.font=UI.font(840)
	text.font_size=60
	text.pixel_size=minf(height/60.,.985/text.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,60).x)
	text.outline_size=0
	text.text=words
	text.modulate=Color(FRAME)
	text.double_sided=false
	text.position=at
	text.rotation.y=0. if side>0. else PI
	text.visibility_range_end=reach
	board.add_child(text)

func aim(street) -> void:
	target={}
	if street.driving or street.reading_distance:return
	var pos:Vector2=street.position_2d
	var direction:Vector2=street.forward(street.yaw)
	var best:=3.45
	for key in shown:
		if not is_instance_valid(shown[key]):continue
		for offer in parcels[key]:
			var offset:Vector2=offer.point-pos
			var distance:=offset.length()
			if distance>best or direction.dot(offset)<=0. or absf(direction.cross(offset))>.68:continue
			var h:float=street.Walking.EYE+tan(street.pitch)*distance
			if h<.54 or h>1.94:continue
			var blocked:=false
			var steps:=ceili(distance/.3)
			for i in range(1,steps):
				if not street.walkable(pos.lerp(offer.point,float(i)/steps)):
					blocked=true
					break
			if blocked:continue
			target=offer
			best=distance
