extends RefCounted
## Each reader keeps its own cursor so a live arrival and a background
## importer can assemble exactly the same levels without sharing a seek.
const SOURCE:="res://runtime3d/data/crowd-lods.bin"
const ERRORS:=[.0035,.009,.021]
var directory:={}
var indices:FileAccess
var start:=0

func open_levels(path:=SOURCE) -> void:
	directory={}
	if not FileAccess.file_exists(path):return
	indices=FileAccess.open(path,FileAccess.READ)
	if not indices:return
	var length:=indices.get_length()
	if length<4:return
	var size:=indices.get_32()
	if not size or size>length-4:return
	var header=JSON.parse_string(indices.get_buffer(size).get_string_from_utf8())
	if not header is Dictionary:return
	start=indices.get_position()
	for id in header:
		var blocks=header[id]
		if not blocks is Array or blocks.size()!=ERRORS.size():continue
		var valid:=true
		for block in blocks:
			if not block is Array or block.size() not in [2,3]:
				valid=false
				break
			if block[0]<0 or block[1]<=0 or int(block[1])%12 or block[-1]<=0 or start+block[0]+block[-1]>length:
				valid=false
				break
		if valid:directory[id]=blocks

# Older stages store [offset, byte length] without the third field.
# Expand one cut on the worker without widening indices in a script loop.
func _read_indices(block:Array) -> PackedInt32Array:
	indices.seek(start+int(block[0]))
	var bytes:=indices.get_buffer(int(block[-1]))
	if block.size()==3:bytes=bytes.decompress(int(block[1]),FileAccess.COMPRESSION_ZSTD)
	if bytes.size()!=int(block[1]):return PackedInt32Array()
	return bytes.to_int32_array()

func _levels(id:String,total:int) -> Dictionary:
	var levels:={}
	var last:=total
	for i in ERRORS.size():
		var block:Array=directory[id][i]
		if block[1]>=last*4:continue
		var ix:=_read_indices(block)
		if not ix:continue
		levels[ERRORS[i]]=ix
		last=ix.size()
	return levels

# A panel may skip a level when simplification did not remove any
# triangles. Carry its last indices forward while its neighbors simplify.
func _group_levels(spans:Array,triangles:PackedInt32Array) -> Dictionary:
	if spans.size()==1:return _levels(spans[0].id,triangles.size())
	for i in spans.size():
		var span:Dictionary=spans[i]
		var end:int=spans[i+1].first if i+1<spans.size() else triangles.size()
		span.current=triangles.slice(span.first,end)
		span.levels=_levels(span.id,end-span.first)
	var result:={}
	for error in ERRORS:
		var changed:=false
		for span in spans:
			if not span.levels.has(error):continue
			var ix:PackedInt32Array=span.levels[error]
			if span.offset:
				for j in ix.size():ix[j]+=span.offset
			span.current=ix
			changed=true
		if changed:
			var combined:=PackedInt32Array()
			for span in spans:combined.append_array(span.current)
			result[error]=combined
	for span in spans:
		span.erase("current")
		span.erase("levels")
	return result
