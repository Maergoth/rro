extends RefCounted
## NPC dining rooms reuse the builder materials. Keep this purely visual so
## it never rewrites a saved plan, its appraisal or the floor's room type.
## Main floor, outer walls, accent wall and private dining floor.
const COLLECTIONS:={
	"coast":[["ash-plank","white-bead","ocean-plaster","pecan-parquet"],
		["maple-herringbone","linen-plaster","denim-stripe","ash-plank"]],
	"cafe":[["oat-parquet","sage-plaster","pistachio-bead","ash-plank"],
		["bistro-mosaic","milk-brick","coral-stripe","oat-parquet"]],
	"counter":[["ink-checker","white-bead","rhubarb-plaster","ash-plank"],
		["ash-plank","pistachio-bead","milk-brick","ink-checker"]],
	"pub":[["fumed-chestnut","kiln-brick","moss-plaster","pecan-parquet"],
		["pecan-parquet","moss-plaster","walnut-flutes","fumed-chestnut"]],
	"pacific":[["honey-bamboo","linen-plaster","indigo-fan","ash-plank"],
		["ash-plank","sage-plaster","bamboo-flutes","honey-bamboo"]],
	"market":[["bistro-mosaic","milk-brick","saffron-zellige","ash-plank"],
		["maple-herringbone","linen-plaster","kiln-brick","oat-parquet"]],
	"supper":[["pecan-parquet","walnut-flutes","ivy-trellis","fumed-chestnut"],
		["fumed-chestnut","linen-plaster","berry-trellis","pecan-parquet"]],
	"garden":[["maple-herringbone","sage-plaster","garden-fan","ash-plank"],
		["oat-parquet","milk-brick","ivy-trellis","honey-bamboo"]]
}
# The accent wall ties a venue to the district. Market stalls and lunch bars
# get the local floor, other rooms echo it in their private dining area.
const DISTRICTS:={
	"us-mid-atlantic":["kiln-brick","admiral-mosaic"],
	"us-pacific-northwest":["moss-plaster","ash-plank"],
	"us-gulf-coast":["palm-stripe","mint-checker"],
	"ca-great-lakes":["denim-stripe","maple-herringbone"],
	"ca-british-columbia":["bamboo-flutes","lagoon-penny"],
	"mx-central":["saffron-zellige","bistro-mosaic"],
	"mx-yucatan":["lagoon-zellige","surf-scallop"],
	"gb-london":["berry-trellis","smoked-chevron"],
	"gb-northwest":["basalt-brick","cherry-checker"],
	"fr-idf":["porcelain-trellis","pecan-parquet"],
	"fr-provence":["lemon-plaster","lilac-mosaic"],
	"jp-kanto":["indigo-fan","honey-bamboo"],
	"jp-kansai":["apricot-fan","midnight-oak"]
}
const CONCEPTS:={
	"pacific":["noodle","sushi","ramen","japanese","pacific"],
	"coast":["seafood","coast","pier","gulf","harbor","oyster","fish"],
	"cafe":["cafe","café","bakery","brunch","coffee"],
	"counter":["breakfast","diner","counter","griddle"],
	"pub":["pub","smoke","tavern","grill"],
	"market":["market","lunch","taco","cantina"],
	"garden":["garden","natural","seasonal","farm"]
}

static func collection(venue:Dictionary) -> String:
	var description:="%s %s %s"%[venue.get("concept",""),venue.get("name",""),venue.get("style","")]
	description=description.to_lower()
	for category:String in CONCEPTS:
		for word:String in CONCEPTS[category]:
			if word in description:return category
	return "supper"

static func materials(layout:Dictionary,venue:Dictionary) -> Dictionary:
	if not venue.get("isNpc",false) or venue.get("ownerCharacterId"):return layout
	var theme:=collection(venue)
	var options:Array=COLLECTIONS[theme]
	var palette:Array=options[str(venue.get("id","")).hash()%options.size()].duplicate()
	var local:Array=DISTRICTS.get(venue.get("regionId",""),[])
	if local:
		if palette[1]!=local[0]:palette[2]=local[0]
		if theme=="market":
			if local[1]==palette[3]:palette[3]=palette[0]
			palette[0]=local[1]
		elif local[1]!=palette[0]:palette[3]=local[1]
	var private_room:=Rect2i()
	for zone in layout.get("rooms",[]):
		if zone.name=="Private dining":private_room=Rect2i(zone.x,zone.y,zone.width,zone.height)
	var dining:Dictionary[Vector2i,bool]={}
	var cells:Array=layout.cells.duplicate()
	for i in cells.size():
		var tile:Dictionary=cells[i]
		if tile.get("roomTag")!="dining":continue
		var at:=Vector2i(tile.x,tile.y)
		dining[at]=true
		if tile.surfaceId in ["sealed-concrete","white-hex","oak-plank","commercial-vinyl","walnut-plank","pattern-cement"]:
			cells[i]=tile.merged({"surfaceId":palette[3 if private_room.has_point(at) else 0]},true)
	var walls:Array=layout.walls.duplicate()
	for i in walls.size():
		var edge:Dictionary=walls[i]
		if edge.wallStyleId not in ["painted-plaster","oak-panel","subway-tile","exposed-brick"]:continue
		var at:=Vector2i(edge.x,edge.y)
		if not dining.has(at):continue
		# Keep the street-facing dining bays glazed on every public NPC plan.
		# Private partitions, back-of-house walls and owner-built venues stay intact.
		if edge.edge=="north" and edge.y==0 and edge.openingType=="solid" and edge.x>=5 and (int(edge.x)-5)%7<5:
			edge=edge.merged({"openingType":"window"},true)
			walls[i]=edge
		var accent:bool=edge.edge=="west" or private_room.has_point(at)
		walls[i]=edge.merged({"wallStyleId":palette[2 if accent else 1]},true)
	return {"walls":walls,"cells":cells}
