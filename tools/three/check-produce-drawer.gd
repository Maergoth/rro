extends SceneTree

const Drawer=preload("res://scripts/produce_drawer.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1600,900)
	var drawer:=Drawer.new()
	root.add_child(drawer)
	drawer.size=Vector2(1018,652)
	var yesterday:={"quantity":2,"today":false,"date":"2027-04-15","expiresOn":"2027-04-21","expiresAt":86400000}
	var today:={"quantity":7,"today":true,"date":"2027-04-16","expiresOn":"2027-04-22","expiresAt":172800000}
	var stock:={"tomato":{"ingredient":"tomato","portions":9,"batches":[yesterday,today]},
		"onion":{"ingredient":"onion","portions":0,"batches":[]}}
	drawer.render(stock,{},-Time.get_ticks_msec())
	await process_frame
	assert(drawer.rows.size()==3)
	assert(drawer.rows[0].prepared.text==yesterday.date and drawer.rows[0].count==2)
	assert(drawer.rows[1].prepared.text.contains("Today") and drawer.rows[1].prepared.text.contains(today.date))
	assert(drawer.rows[1].expiry.text==today.expiresOn and drawer.rows[1].remaining.text.contains("left"))
	assert(drawer.rows[2].prepared.text=="Empty")
	assert(Drawer.stock_label(stock.tomato).contains(yesterday.date) and Drawer.stock_label(stock.tomato).contains(today.date))
	assert(Drawer.receipt([{"label":"Tomato","left":3},{"label":"Onion","left":0}])=="Produce drawer   ·   Tomato +3")
	assert(Drawer.receipt([{"label":"Tomato","left":0}]).contains("All portions used"))
	var split:=Drawer.receipt([{"label":"Tomato","left":4,"overflow":3}])
	assert("Produce drawer   ·   Tomato +1" in split and "Walk-in   ·   Tomato +3" in split)
	stock.tomato.batches=[today]
	stock.tomato.portions=7
	drawer.render(stock,{},-Time.get_ticks_msec(),{"capacity":80,"used":73,"held":4})
	assert("3 free" in drawer.summary.text)
	await process_frame
	assert(drawer.rows.size()==2 and drawer.rows[0].count==7)
	assert(drawer.contents.get_child_count()==2)
	print("PASS Dated produce pans, kitchen stock labels and made-to-order surplus")
	quit()
