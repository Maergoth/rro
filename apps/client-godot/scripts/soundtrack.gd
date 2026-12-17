extends RefCounted
## A local record shelf shared by dashboard and house speakers. Track order
## and clock offsets are deterministic. No audio or per-song events cross the wire.
const Catalog=preload("res://scripts/radio_catalog.gd")
const STATIONS:=["Off","Jazz","Bossa","Funk","Synthwave","House","Lo-fi","Mix","Ambient","Reggae","Rock","Folk"]
const MIX:=7
const LAST:=11
const ROOT:="res://assets/sound/records/"
static var schedules:={}

static func genre(station:int) -> String:
	return STATIONS[station] if station>0 and station<=LAST else STATIONS[0]

static func count(station:int) -> int:
	return Catalog.RECORDS.size() if station==MIX else Catalog.PER_GENRE if station>0 and station<=LAST else 0

static func band(station:int,index:int) -> int:
	# Interleave the stations on Mix so no two consecutive tracks share a style.
	if station!=MIX:return station-1 if station<MIX else station-2
	var slot:=posmod(index,count(station))
	return posmod(slot*7+floori(float(slot)/Catalog.GROUPS)*2,Catalog.GROUPS)

static func entry(station:int,index:int) -> Array:
	var group:=band(station,index)
	var slot:=posmod(index,count(station))
	if station==MIX:
		slot=posmod(floori(float(slot)/Catalog.GROUPS)+group,Catalog.PER_GENRE)
	return Catalog.RECORDS[group*Catalog.PER_GENRE+slot]

static func track(station:int,index:int) -> Dictionary:
	if not count(station):return {"title":"","stream":null,"genre":""}
	var record:=entry(station,index)
	var path:=ROOT+str(record[0])+".ogg"
	var category:=band(station,index)+1
	return {"title":record[1],"stream":clip(path),"genre":genre(category+1 if category>=MIX else category)}

static func clip(path:String,loop:=false) -> AudioStreamOggVorbis:
	# Both the exported pack and a portable source tree are playable.
	var audio:AudioStreamOggVorbis=load(path) if ResourceLoader.exists(path) else AudioStreamOggVorbis.load_from_file(path)
	if audio:audio.loop=loop
	return audio

static func on_air(station:int,seconds:float) -> Dictionary:
	if not count(station):return {}
	# Keep only the cumulative timestamps. A passenger joining mid-song
	# can locate the same playback position without decoding prior tracks.
	if not schedules.has(station):
		var times:=PackedFloat64Array([0.])
		for i in count(station):times.append(times[-1]+float(entry(station,i)[2]))
		schedules[station]=times
	var timeline:PackedFloat64Array=schedules[station]
	var position:=fposmod(seconds,timeline[-1])
	var index:=timeline.bsearch(position,false)-1
	return {"index":index,"position":position-timeline[index],"remaining":timeline[index+1]-position}
