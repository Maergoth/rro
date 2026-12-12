extends RefCounted
## All swatches are sRGB. Pigments change on the instance, never the GLB.
const SKIN:=["ffe0ca","f7c8a7","edb994","e0a57d","db996f","c97f57","b97350","aa6748","945639","80452f","6c3c2c","583023","4d2a21","3e221b"]
const HAIR:=["221f25","49342e","764936","ac613c","d19d5a","e8ca92","beb8ac","eeebe6","56415d","983d4d"]
const DYES:=[["315746","f4e7d6"],["6f2838","e5c6a5"],["243d5c","d9d5c9"],["303638","d98b4b"],["e7ddc5","4d5a4e"],["5e345f","d2a24c"]]
const HAIR_LABELS:=["Chignon","Close taper","Quiff","Coils","Bob","Pixie","Twin puffs","Side part","Waves","Twists","Shaved",
	"Buzz cut","Crew cut","French crop","Curly fade","Slick back","Undercut","Swept waves","Short locs","High top","Topknot"]
const NAMES:=["Inés","Mara","Cleo","Lin","Nora","Zoya","Eva","Sade","Pia","Hana","Luca","Dev","Raf","Ken","Emil","Malik","Hugo","Joel","Noel","Ash"]
const DEFAULT:= {"head":0,"hair":0,"tone":5,"hair_color":0,"broad":false,"size":1.50,
	"beard":0,
	"primary":"315746","secondary":"f4e7d6","top":0,"apron":0,"legs":0,"shoes":0,"earrings":true,"towel":true,"tray":true}
const LIMITS:={"head":20,"hair":21,"tone":14,"hair_color":10,"top":3,"apron":3,"legs":2,"shoes":2,"beard":5}

static func valid(data: Variant) -> bool:
	if not data is Dictionary:return false
	for field in DEFAULT:
		if not data.has(field):return false
		var v: Variant=data[field]
		if field in LIMITS:
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or v!=int(v) or v<0 or v>=LIMITS[field]:return false
		elif field=="size":
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v) or v<1. or v>1.6:return false
		elif field in ["primary","secondary"]:
			if not v is String or v.length()!=6 or not v.is_valid_html_color():return false
		elif not v is bool:return false
	return true

static func palette(look: Dictionary) -> Dictionary:
	var skin:=Color(SKIN[look.tone])
	var h:=Color(HAIR[look.hair_color])
	var main:=Color(look.primary)
	var trim:=Color(look.secondary)
	var shirt:=main if look.apron==2 else trim
	var edge:=trim if look.apron==2 else main
	var accent:=main.lerp(trim,.28)
	var shadow:=main.darkened(.39)
	return {
		"skin":skin,"ear":skin.darkened(.23),"nose":skin.lightened(.24),"cheek":skin.darkened(.16),
		"mouth":skin.lerp(Color("#75382e"),.46),"lowerlip":skin.lerp(Color("#ae5449"),.39),
		"lips":skin.lerp(Color("#8e243b"),.76),"liplight":skin.lerp(Color("#e66861"),.68),
		"hair":h,"curl":h.lightened(.086),"lock":h.lerp(Color("#b08158"),.41),
		"fade":skin.lerp(h,.45),"temple":skin.lerp(h,.7),"short":skin.lerp(h,.89),
		"brow":h.darkened(.23),"shine":h.lightened(.32),
		"linen":shirt,"chalk":shirt,"denim":shirt.darkened(.22),
		"cuff":shirt.lerp(edge,.32),"navy":edge,"inkblue":edge.darkened(.17),"fold":edge,
		"apron":main,"bistro":main,"pocket":accent,"selvedge":accent,"strap":trim.darkened(.38),
		"leather":trim.darkened(.24),"deep":shadow,"stripe":main,
		"pants":Color("#272530").lerp(main,.34),"press":shadow.darkened(.19),
		"edge":trim.darkened(.47),"tea":trim.lerp(main,.30).darkened(.15),
		"lace":trim,"shoe":Color("#3d2a26").lerp(main,.28),"sole":main.darkened(.64),
		"rim":main,"towel":trim.lightened(.72)
	}

static func pigment(id: String, material: String, original: Color, dyes: Dictionary) -> Color:
	if id=="tray":return original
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
