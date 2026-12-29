extends RefCounted
## All swatches are sRGB. Pigments change on the instance, never the GLB.
const SKIN:=["ffe0ca","f7c8a7","edb994","e0a57d","db996f","c97f57","b97350","aa6748","945639","80452f","6c3c2c","583023","4d2a21","3e221b"]
const HAIR:=["221f25","49342e","764936","ac613c","d19d5a","e8ca92","beb8ac","eeebe6","56415d","983d4d"]
const DYES:=[["315746","f4e7d6"],["6f2838","e5c6a5"],["243d5c","d9d5c9"],["303638","d98b4b"],["e7ddc5","4d5a4e"],["5e345f","d2a24c"]]
const HAIR_LABELS:=["Chignon","Close taper","Quiff","Coils","Bob","Pixie","Twin puffs","Side part","Waves","Twists","Shaved",
	"Buzz cut","Crew cut","French crop","Curly fade","Slick back","Undercut","Swept waves","Short locs","High top","Topknot",
	"Razor crest","Twin peaks","Starburst"]
const HEAD_SIZE:=1.5

static func face_label(i: int) -> String:
	return "Face %02d"%(i+1)

const DEFAULT:= {"head":0,"hair":0,"tone":5,"hair_primary":"221f25","hair_secondary":"5c473b","broad":false,
	"beard":0,
	"primary":"315746","secondary":"f4e7d6","top":0,"apron":0,"legs":0,"shoes":0,"earrings":true,"towel":true,"tray":true}
# The Studio comparison grid has 21 base cuts. Career includes the three extra cuts.
const LIMITS:={"head":20,"hair":21,"tone":14,"top":17,"apron":3,"legs":9,"shoes":7,"beard":5}

# District portraits and on-shift bodies must use the same face and uniform.
# Preserve the original employee's identity even if the manager reassigns them.
static func employee(identity:String,role:String) -> Dictionary:
	var key:=absi(identity.hash())
	var look:=account({})
	look.head=key%20
	look.hair=(key>>5)%21
	look.tone=(key>>10)%14
	look.hair_primary=HAIR[(key>>14)%8]
	look.hair_secondary=Color(look.hair_primary).lightened(.16).to_html(false)
	var pair: Array=DYES[(key>>18)%DYES.size()]
	look.primary=pair[0]
	look.secondary=pair[1]
	var rng:=RandomNumberGenerator.new()
	rng.seed=("staff/"+identity).sha256_text().left(14).hex_to_int()
	look.broad=rng.randf()<.48
	if look.head>=10 and rng.randf()<.48:look.beard=rng.randi_range(1,4)
	look.casual=false
	look.towel=role in ["chef","cook","dishwasher"]
	if look.towel:
		look.apron=0
		look.top=2 if role=="dishwasher" else 1
		look.legs=[0,2,3,6][rng.randi_range(0,3)]
		look.shoes=[0,2,4][rng.randi_range(0,2)]
	else:
		look.apron=1 if role=="server" else 2
		look.top=[0,5,10,12,14][rng.randi_range(0,4)] if role in ["server","host-busser"] else [0,8,14,16][rng.randi_range(0,3)]
		look.legs=[0,1,4,7][rng.randi_range(0,3)]
		look.shoes=[0,3,5][rng.randi_range(0,2)]
		look.earrings=rng.randf()<.27
		if look.apron==2:look.belt="leather-belt"
	return look

# Only the first seven bytes of the visit's hash travel to the street.
static func public_party(party:String) -> String:
	return "front-"+party.sha256_text().left(14)

# NPCs only. Use the same public party key as the portrait so employees
# and street observers agree, even when a party spans several tables.
const GIVEN:=["Alex","Nico","Noa","Ari","Camille","Jess","Ali","Rio",
	"Ren","Sam","Mika","Lou","Avery","Jo","Kai","Devin",
	"Quinn","Reese","Ellis","Dani","Jay","Rowan","Robin","Luca",
	"Charlie","Sky","Kit","Harper","Emery","Taylor","Riley","Max",
	"Drew","Blair","André","Parker","Toni","Aki","Jules","Rae",
	"Casey","Morgan","Jordan","Lee","Remy","Eden","Indigo","Frankie"]
const FAMILY:=["Mori","Brooks","Tran","García","Walker","Park","Adams","Leroux",
	"Lee","Patel","Roy","Castillo","Aoki","Grant","Bell","Santos",
	"Clark","Singh","Wilson","Bennett","Murphy","Nguyen","Gagnon","Suzuki",
	"Okafor","Baker","Rivera","Rossi","Chen","Young","Martin","Evans",
	"Petit","Olsen","Jensen","Reyes","Sato","Khan","Davis","Taylor",
	"Kim","Bernard","White","Cooper","Gómez","Tanaka","Thomas","Mercier"]

static func visitor_name(identity:String) -> String:
	var party:=identity.get_slice("/",0)
	if party.begins_with("party_"):party=public_party(party)
	var seat:=identity.get_slice("/",1).to_int()
	var key:=party.hash()
	return GIVEN[(key+seat*13)%GIVEN.size()]+" "+FAMILY[((key>>12)+seat*19)%FAMILY.size()]

# Each guest keeps their look through the queue, seating, reconnect and exit.
# Use a party-wide permutation so even adjacent seats have different outfits.
static func visitor(identity:String,seat:int) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	var party:=identity.get_slice("/",0)
	if party.begins_with("party_"):party=public_party(party)
	var anonymous:=party.begins_with("front-") and party.length()==20 and party.substr(6).is_valid_hex_number(false)
	if anonymous:identity=party+"/"+str(seat)
	rng.seed=("wardrobe/"+identity).sha256_text().left(14).hex_to_int()
	var seed_bytes:=party.substr(6).hex_decode() if anonymous else party.sha256_buffer()
	var look:=DEFAULT.duplicate()
	look.merge({"casual":true,"apron":2,"tray":false,"towel":false,
		"broad":rng.randf()<.49,"earrings":rng.randf()<.31,
		"tone":rng.randi_range(0,SKIN.size()-1),"head":(seed_bytes[0]+7*seat)%LIMITS.head,
		"top":1+(seed_bytes[1]+(2*(seed_bytes[2]%8)+1)*seat)%(LIMITS.top-1),
		"legs":(seed_bytes[3]+5*seat)%LIMITS.legs,"shoes":(seed_bytes[4]+3*seat)%LIMITS.shoes,
		"hair":(seed_bytes[5]+11*seat)%HAIR_LABELS.size()},true)
	if look.head>=10 and rng.randf()<.53:look.beard=rng.randi_range(1,4)
	look.hair_primary=HAIR[rng.randi_range(0,HAIR.size()-1)]
	look.hair_secondary=Color(look.hair_primary).lightened(rng.randf_range(.05,.24)).to_html(false)
	if rng.randf()<.14:look.hair_secondary=Color.from_hsv(rng.randf(),.56,.77).to_html(false)
	var hue:float=fposmod(seed_bytes[6]/256.+.382*seat,1.)
	look.primary=Color.from_hsv(hue,rng.randf_range(.34,.77),rng.randf_range(.39,.89)).to_html(false)
	look.secondary=Color.from_hsv(fposmod(hue+.41,1.),.42,.87).to_html(false)
	return look

static func valid(data: Variant) -> bool:
	if not data is Dictionary:return false
	for field in DEFAULT:
		if not data.has(field):return false
		var v: Variant=data[field]
		if field in LIMITS:
			var limit: int=HAIR_LABELS.size() if field=="hair" else LIMITS[field]
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or v!=int(v) or v<0 or v>=limit:return false
		elif field in ["primary","secondary","hair_primary","hair_secondary"]:
			if not v is String or v.length()!=6 or not v.is_valid_html_color():return false
		elif not v is bool:return false
	return true

static func restore(data: Variant) -> Dictionary:
	if not data is Dictionary:return {}
	var migrated: Dictionary=data.duplicate()
	if not migrated.has("beard"):migrated.beard=0
	if not migrated.has("hair_primary") and migrated.has("hair_color"):
		var i: Variant=migrated.hair_color
		if typeof(i) not in [TYPE_FLOAT,TYPE_INT] or i!=int(i) or i<0 or i>=HAIR.size():return {}
		migrated.hair_primary=HAIR[i]
		migrated.hair_secondary=Color(HAIR[i]).lerp(Color("b08158"),.41).to_html(false)
	if not valid(migrated):return {}
	var result:={}
	for k in DEFAULT:result[k]=int(migrated[k]) if k in LIMITS else migrated[k]
	return result

static func account(data: Dictionary) -> Dictionary:
	var saved: Dictionary=data.creator.duplicate() if data.get("creator") is Dictionary else {}
	saved.tray=false
	var result:=restore(saved)
	if result.is_empty():
		result=DEFAULT.duplicate()
		result.tray=false
		result.primary=Color.from_string(data.get("primaryColor",""),Color(result.primary)).to_html(false)
		result.secondary=Color.from_string(data.get("secondaryColor",""),Color(result.secondary)).to_html(false)
		result.hair_primary=Color.from_string(data.get("hairColor",""),Color(result.hair_primary)).to_html(false)
		result.hair_secondary=Color(result.hair_primary).lightened(.18).to_html(false)
		var skin:=Color.from_string(data.get("skinTone",""),Color(SKIN[result.tone]))
		var best:=INF
		for i in SKIN.size():
			var c:=Color(SKIN[i])
			var d:=Vector3(skin.r-c.r,skin.g-c.g,skin.b-c.b).length()
			if d<best:
				best=d
				result.tone=i
		result.hair={"short":1,"shaved":10}.get(data.get("hairStyle",""),0)
	# Studio may still compare uniforms. Career starts in an everyday shirt,
	# with the belt exposed so a purchased towel can be worn without an apron.
	result.casual=true
	result.apron=2
	apply_accessories(result,data.accessories if data.get("accessories") is Array else [])
	return result

## Accessories are an inventory overlay. Never grant them from the creator's flags.
static func apply_accessories(look: Dictionary, ids: Array) -> void:
	look.single_earring="earring-single" in ids and "earring-pair" not in ids
	look.earrings=look.single_earring or "earring-pair" in ids
	look.nose_ring="nose-ring" in ids
	look.towel="towel" in ids
	look.belt_towel=look.towel
	look.belt=""
	look.opal_cuff="opal-cuff" in ids
	look.pocket_watch="timer" in ids
	look.wearables=[]
	for item in ids:
		if item in ["canvas-belt","leather-belt","star-belt"]:look.belt=item
		var module: String={"socks":"socks","compression-socks":"compression_socks","charm":"bracelet","pocket-notebook":"memo","puzzle-book":"crosswords"}.get(item,"")
		if module!="":look.wearables.append(module)

static func palette(look: Dictionary) -> Dictionary:
	var skin:=Color(SKIN[look.tone])
	var h:=Color(look.hair_primary)
	var streak:=Color(look.hair_secondary)
	var main:=Color(look.primary)
	var trim:=Color(look.secondary)
	var shirt:=main if look.apron==2 else trim
	var edge:=trim if look.apron==2 else main
	var accent:=main.lerp(trim,.28)
	var shadow:=main.darkened(.39)
	var street:bool=look.get("casual",false) and look.apron==2
	var trousers:=trim.lerp(Color("222030"),.18) if street else Color("#272530").lerp(main,.34)
	return {
		"skin":skin,"ear":skin.darkened(.23),"nose":skin.lerp(Color("ffc199"),.1),"cheek":skin.darkened(.16),
		"mouth":skin.lerp(Color("#75382e"),.46),"lowerlip":skin.lerp(Color("#ae5449"),.39),
		"lips":skin.lerp(Color("#8e243b"),.76),"liplight":skin.lerp(Color("#e66861"),.68),
		"hair":h,"curl":h.lerp(streak,.52),"lock":streak,
		"fade":skin.lerp(streak,.62),"temple":skin.lerp(h.lerp(streak,.58),.82),"short":skin.lerp(h,.89),
		"brow":h.darkened(.23),"shine":streak.lightened(.045),
		"linen":shirt,"chalk":shirt,"denim":shirt.darkened(.22),
		"cuff":shirt.lerp(edge,.32),"navy":edge,"inkblue":edge.darkened(.17),"fold":edge,
		"apron":main,"bistro":main,"pocket":accent,"selvedge":accent,"strap":trim.darkened(.38),
		"leather":trim.darkened(.24),"deep":shadow,"stripe":main,
		"pants":trousers,"press":trousers.darkened(.31) if street else shadow.darkened(.19),
		"edge":trim.darkened(.47),"tea":trim.lerp(main,.30).darkened(.15),
		"lace":trim,"shoe":Color("#3d2a26").lerp(main,.28),"sole":main.darkened(.64),
		"rim":main,"towel":trim.lightened(.72)
	}

static func garment_color(id:String,material:String,original:Color,dyes:Dictionary,belt:String) -> Color:
	var c:=pigment(id,material,original,dyes)
	if id.ends_with("_belt") and (material=="strap" or material.ends_with("_band")):
		var cloth:Color=c if id.begins_with("cut_") else dyes.pants
		return {"canvas-belt":Color("53818a"),"leather-belt":Color("8d482a"),"star-belt":Color("282236")}.get(belt,cloth)
	return c

static func pigment(id: String, material: String, original: Color, dyes: Dictionary) -> Color:
	if id=="tray":return original
	if id=="tee" and material=="navy":return dyes.navy
	# Keep the fabric and hardware recognizable under every personal palette.
	if material.begins_with("cut_"):
		if material.ends_with("_d"):return original.lerp(dyes.linen,.14)
		if material.ends_with("_c"):return original.lerp(dyes.navy,.13)
		return original
	if id=="trainers" and material=="chalk":return dyes.lace
	if id=="chef" and material=="chalk":return dyes.linen.lightened(.13)
	return dyes.get(material,original)

static func portrait_colors(dyes: Dictionary, beard: int) -> Image:
	# Match the authored red-byte keys in tools/three/facepaint.py. Alpha
	# controls the contribution of fine ink to the cel shading.
	var table:=Image.create(256,1,false,Image.FORMAT_RGBA8)
	var skin: Color=dyes.skin
	var hair: Color=dyes.hair
	table.fill(Color(skin,0.))
	var accents:={"201c28":32,"34212a":52,"67432d":103,"fbecd8":251,"fffaf2":255}
	for rgb in accents:table.set_pixel(accents[rgb],0,Color(rgb))
	var ids:={"ear":158,"brow":41,"nose":232,"lips":157,"liplight":222,"mouth":159,"lowerlip":187}
	for id in ids:table.set_pixel(ids[id],0,dyes[id])
	var scruff:=skin.lerp(hair,.28)
	var full:=hair.lerp(skin,.12)
	for i in [197,198,199,200]:
		var c:=skin
		if beard==1:c=scruff if i!=197 else skin.lerp(hair,.47)
		elif beard==2 and i==198:c=full
		elif beard==3 and i in [198,199]:c=full
		elif beard==4:c=full if i!=197 else hair
		table.set_pixel(i,0,Color(c,0.))
	return table
