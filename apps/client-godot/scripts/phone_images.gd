extends RefCounted
## Both sides accept only these two RGB layouts. Never parse arbitrary
## image formats from an album or from another player’s timeline.
const WIDTH:=1280
const HEIGHT:=720
const BYTES:=WIDTH*HEIGHT*3
const LIMIT:=4*1024*1024

static func texture(data:Dictionary) -> ImageTexture:
	var pixels:PackedByteArray
	var width:=320
	var height:=180
	if data.has("frame"):
		if not data.frame is String or data.frame.length()>LIMIT:return null
		var compressed:=Marshalls.base64_to_raw(data.frame)
		if compressed.is_empty():return null
		pixels=compressed.decompress(BYTES,FileAccess.COMPRESSION_ZSTD)
		width=WIDTH
		height=HEIGHT
	elif data.get("pixels") is String and data.pixels.length()==230400:
		pixels=Marshalls.base64_to_raw(data.pixels)
	if pixels.size()!=width*height*3:return null
	return ImageTexture.create_from_image(Image.create_from_data(width,height,false,Image.FORMAT_RGB8,pixels))

static func pack(image:Image) -> String:
	if image.get_size()!=Vector2i(WIDTH,HEIGHT) or image.get_format()!=Image.FORMAT_RGB8:return ""
	return Marshalls.raw_to_base64(image.get_data().compress(FileAccess.COMPRESSION_ZSTD))
