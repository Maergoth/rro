extends SceneTree
## Compare against the source mip chains, never the decoder's own output.
## Run with the editor binary, which includes the optional BC7 encoder.
const Outdoor=preload("res://scripts/outdoor_surfaces.gd")
const Normals=preload("res://runtime3d/normal_pages.gd")
var failures:=0
var exact:=0
var candidates:=0
var packed_size:=0
var raw_size:=0

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failures+=1

func trial(image:Image) -> void:
	var test:=image.duplicate() as Image
	var bytes:=image.get_data()
	if test.compress(Image.COMPRESS_BPTC,Image.COMPRESS_SOURCE_GENERIC)!=OK:
		check(false,"BC7 encoder unavailable")
		return
	candidates+=1
	raw_size+=bytes.size()
	packed_size+=test.get_data_size()
	check(test.decompress()==OK,"BC7 decoder unavailable")
	if test.get_data()==bytes:exact+=1

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var staged:=0
	var expanded:=0
	var time_us:=0
	for id:String in Outdoor.PAGES:
		var path:="outdoor-"+id+".bin"
		var bytes:=FileAccess.get_file_as_bytes(Outdoor.ROOT+path)
		var original:=FileAccess.get_file_as_bytes(ProjectSettings.globalize_path("res://").path_join("../../artwork/3d/models/"+path))
		var start:=Time.get_ticks_usec()
		var image:=Outdoor.decode_page(bytes)
		time_us+=Time.get_ticks_usec()-start
		check(image and image.get_mipmap_count()==10 and image.get_data()==original,"Lost channel or mip on "+id)
		check(original.size()==Outdoor.BYTES and Outdoor.decode_page(original).get_data()==original,"Legacy chain "+id)
		staged+=bytes.size()
		expanded+=original.size()
		if image:trial(image)
	check(Outdoor.decode_page(PackedByteArray([1,2,3,4]))==null,"Accepted truncated ground page")
	for i in Normals.SETS.size():
		var layers:=Normals.read_pages(i)
		check(layers.size()==Normals.SETS[i].size(),"Normal group "+str(i))
		for layer in layers:trial(layer)
	print("Ground bytes ",expanded," staged ",staged," decode us ",time_us)
	print("BC7 bytes ",raw_size," -> ",packed_size," exact ",exact,"/",candidates,". Trial only.")
	quit(1 if failures else 0)
