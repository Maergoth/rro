extends "check-commute-street.gd"
## Abandon actual district, wardrobe, crowd and car parses at different
## stages. No network calls, desktop input or artificial worker sleeps.
const Retired=preload("res://scripts/worker_retirement.gd")
var outcomes:Array[bool]=[]
var peak:=0

class Timed extends Offline:
	var probe
	func _exit_tree() -> void:
		var now:=Time.get_ticks_usec()
		super._exit_tree()
		probe.peak=maxi(probe.peak,Time.get_ticks_usec()-now)

func load_trip(b:Street,data:Dictionary) -> void:
	outcomes.append(await b.load_download(data))

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	var samples:=0
	var weak_jobs:Array[WeakRef]=[]
	for attempt in 12:
		var b:=Timed.new()
		b.probe=self
		root.add_child(b)
		var data:=fixture(8.)
		data.width=400
		data.depth=400
		data.boarded=true
		load_trip(b,data.duplicate(true))
		if attempt%3:
			for i in 300:
				if not b.preparation or b.activity.get_parent():break
				await process_frame
			if attempt%3==2:
				for i in 1+attempt/3:await process_frame
		if b.preparation:weak_jobs.append(weakref(b.preparation))
		if b.activity.pending:weak_jobs.append(weakref(b.activity.pending))
		# The tour owner queues the preview for removal at frame end.
		b.queue_free()
		await b.tree_exited
		samples=maxi(samples,Retired.tasks.size())
		await process_frame
	for i in 400:
		if not Retired.tasks:break
		await process_frame
	check(outcomes.size()==12 and not outcomes.has(true),"Premature street activation")
	check(samples>0 and samples<=9 and not Retired.tasks,"Abandoned jobs did not drain")
	for job in weak_jobs:check(not job.get_ref(),"Worker retained a retired import")
	check(not process_frame.is_connected(Retired.poll) and not root.tree_exiting.is_connected(Retired.drain),"Retirement still hooked to scene")
	print("Trip cancellations ",outcomes.size(),", max street exit callback us ",peak,", peak jobs ",samples,", retained ",Retired.tasks.size())
	# Quit in the same frame as a cancelled district load.
	var last:=Offline.new()
	root.add_child(last)
	load_trip(last,fixture(8.))
	var district=last.preparation
	last.free()
	check(district.task<0,"District reader outlived the street")
	quit(0 if errors.is_empty() else 1)
