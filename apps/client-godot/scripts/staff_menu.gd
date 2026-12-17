extends "res://scripts/dining_catalog.gd"
## The copy kept at the host stand. Only the left page is interactive
## apart from returning the book. No ticket, diner or order state here.
signal returned

func setup(room,restaurant:String,copy:Dictionary) -> void:
	name="StaffMenu"
	venue=restaurant
	visit=copy
	courses.insert(3,"side")
	_paginate()
	page=spreads[0].course
	mount_book(room)
	available=true
	_draw_page()

func toggle_book() -> void:
	returned.emit()

func _detail(caption:String,lines:PackedStringArray) -> void:
	if not lines:return
	_rule(paper)
	_text(paper,caption,16,GREEN,HORIZONTAL_ALIGNMENT_LEFT,790)
	_text(paper,"   ·   ".join(lines),17,INK)

func _details(item:Dictionary) -> void:
	var temperatures:=PackedStringArray()
	for key in item.temperatures:
		temperatures.append(str(item.temperatureLabels[key])+(" (standard)" if key==item.defaultTemperature and item.temperatures.size()>1 else ""))
	_detail("Served",temperatures)
	if item.course=="main":
		var options:=PackedStringArray()
		for entry in visit.menu:
			if entry.course=="side":options.append(entry.label+(" (standard)" if entry.id==item.defaultSide else ""))
		_detail("One side included",options)
	if not item.maxModifiers:return
	var dressings:=PackedStringArray()
	var extras:=PackedStringArray()
	for key in item.modifiers:
		var cents:=_portion_cost(item,key)
		var label:String=item.modifierLabels[key]
		if cents:label+=" +"+_price(cents)
		var base:String=item.get("modifierBases",{}).get(key,key)
		if base in item.get("dressings",[]):dressings.append(label)
		else:extras.append(label)
	_detail("One dressing",dressings)
	_detail("Extras   ·   Up to %d%s"%[item.maxModifiers," including dressing" if dressings else ""],extras)

func _draw_page(keep_scroll:=false) -> void:
	if not chosen:chosen=spreads[spread].items[0]
	super._draw_page(keep_scroll)
	var right:VBoxContainer=sheets[1]
	_text(right,"GUEST MENU",17,RUST,CENTER,780)
	_rule(right)
	_text(right,chosen.label,31,INK,CENTER,690,true)
	var price:="Included" if chosen.course=="side" else _price(chosen.priceCents) if chosen.priceCents else "Free"
	if chosen.id in visit.soldOut:price+="   ·   Sold out"
	_text(right,price,20,RUST,CENTER,780)
	_art(right,chosen.id,252,[],chosen.defaultTemperature)
	_text(right,chosen.description,18,MID,CENTER)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	paper=_stack(scroll,7)
	paper.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_details(chosen)
	scroll.get_v_scroll_bar().value_changed.connect(func(_y):reprint())
	_rule(right)
	_button(right,"Return menu    [Esc]",toggle_book,true).name="ReturnMenu"
	reprint()
