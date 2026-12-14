extends RefCounted
## Share textures between the shop preview, inventory list and Misc grid.
const UI=preload("res://scripts/atlas_ui.gd")
const SHEETS=[["cologne","cedar-cologne","hand-cream","mint-balm","earring-single","earring-pair","nose-ring","charm","opal-cuff","lucky-coin","timer","puzzle-book"],["top-1","top-2","legs-1","legs-2","shoes-1","socks","compression-socks","towel","canvas-belt","leather-belt","star-belt","pocket-notebook"]]
static var art: Dictionary={}

static func texture(item_id: String) -> Texture2D:
	if art.has(item_id):return art[item_id]
	for i in SHEETS.size():
		var index: int=SHEETS[i].find(item_id)
		if index<0:continue
		var source: String="res://assets/items/personal-"+str(i)+".png"
		if not ResourceLoader.exists(source):return null
		var sheet: Texture2D=load(source)
		var size:=sheet.get_size()/Vector2(4,3)
		var icon_image:=AtlasTexture.new()
		icon_image.atlas=sheet
		icon_image.region=Rect2(Vector2(index%4,floori(index/4.0))*size,size).grow(-4)
		icon_image.filter_clip=true
		art[item_id]=icon_image
		return icon_image
	return null

static func icon(parent: Control,item_id: String,rect: Rect2) -> TextureRect:
	var picture:=TextureRect.new()
	picture.texture=texture(item_id)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,picture,rect)
	return picture
