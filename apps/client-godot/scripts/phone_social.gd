extends RefCounted
## Only page metadata loads when browsing. Fetch a preview as it scrolls
## into view and fetch a full-resolution photo only after a tap.
const UI=preload("res://scripts/atlas_ui.gd")
const Images=preload("res://scripts/phone_images.gd")
const Auction=preload("res://scripts/world_shop.gd")
const Gear=preload("res://scripts/work_gear.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const TAN:=Color("eee6d1")
const MINT:=Color("c3efde")
const WHITE:=Color("fffdf7")
var app
var mode:="feed"
var scope:="all"
var posts:Array=[]
var pages:Array[int]=[0]
var more:=false
var ready:=false
var deleting:=0
var thumbnails:Dictionary={}
var targets:Dictionary={}
var busy_preview:=0
var preview_dirty:=false
var revision:=0
var restore_y:=0
var photo:ImageTexture
var title:=""
var draft:=""
var audience:="friends"
var previous:=""
var nonce:=""
var auction:Auction
var auction_clock:=0
var ad:Dictionary={}
var ad_index:=0
var ad_ends:=0
var ad_time:Label
var next_slide:=0
var loading_ad:=false

func fetch(filter:="",before:=-1) -> void:
	if app.host.busy:return
	var selected:=filter if filter else scope
	var payload:={"action":"timeline","scope":selected}
	if before>0:payload.before=before
	elif before==0 and pages.size()>1 and pages[-2]:payload.before=pages[-2]
	app.request(payload,func(data):
		revision+=1
		busy_preview=0
		thumbnails.clear()
		ready=true
		mode="feed"
		scope=selected
		posts=data.posts
		more=data.more
		deleting=0
		if before>0:pages.append(before)
		elif before==0 and pages.size()>1:pages.pop_back()
		else:pages=[0]
		ad_index=randi_range(0,mini(3,posts.size()))
		app.draw()
		if not ad or Time.get_ticks_msec()>ad_ends:_ad())

func back() -> bool:
	if mode=="feed":
		if deleting:
			deleting=0
			_redraw()
			return true
		return false
	if mode=="auction" and auction.busy:return true
	auction=null
	photo=null
	mode="feed"
	app.draw()
	app.scroll.set_deferred("scroll_vertical",restore_y)
	return true

func _redraw() -> void:
	var pos:=int(app.scroll.scroll_vertical)
	app.draw()
	app.scroll.set_deferred("scroll_vertical",pos)

func draw() -> void:
	match mode:
		"feed":_timeline()
		"compose":_compose()
		"large":_photo()
		"auction":_auction()

func _controls(options:Array,from_x:float,y:float,width:float) -> void:
	var step:=(width+8)/options.size()
	for i in options.size():
		var option:Array=options[i]
		app.button(Rect2(from_x+step*i,y,step-8,50),option[0],option[1],option[2],18 if step>110 else 15)

func _timeline() -> void:
	var w:float=app.w
	var h:float=app.h
	var wide:=w>1060
	var links:=[["Write post",_write,true],["Camera",app.open.bind("camera"),false],
		["Photos",app.open.bind("album"),false],["Contacts",app.open.bind("contacts"),false],
		["Find friends",app.open.bind("finder"),false]]
	var filters:=[["All posts",fetch.bind("all"),scope=="all"],["Friends",fetch.bind("friends"),scope=="friends"],
		["My posts",fetch.bind("mine"),scope=="mine"],["Refresh",fetch,false]]
	if wide:_controls(links+filters,0,0,w)
	else:
		_controls(links,0,0,w)
		_controls(filters,0,61,w)
	var top:=65. if wide else 125.
	var content:Control=app.scroller(top,h-top)
	app.scroll.get_v_scroll_bar().value_changed.connect(_moved)
	var width:=minf(924.,w-18)
	var x:=(w-18-width)*.5
	var y:=0.
	targets.clear()
	ad_time=null
	for i in posts.size()+1:
		if i==ad_index and scope=="all" and ad and Time.get_ticks_msec()<ad_ends:
			y+=_ad_card(content,x,y,width)
		if i<posts.size():y+=_post(content,x,y,width,posts[i])
	if not posts:
		if ready:
			app.para(content,Rect2(x,y+14,width,80),"No posts here yet. Share a photo or write the first update.",21,SEA,true)
		y+=96
	if more or pages.size()>1:
		app.host.action(content,Rect2(x,y,width*.5-6,55),"‹ Newer",fetch.bind("",0)).disabled=pages.size()<2
		app.host.action(content,Rect2(x+width*.5+6,y,width*.5-6,55),"Older ›",_older).disabled=not more
		y+=64
	content.custom_minimum_size=Vector2(w-18,maxf(126,y))
	preview_dirty=true
	app.notice("Only your friends see posts marked Friends. Tap a photo to enlarge it.")

func _older() -> void:
	if posts:fetch("",int(posts.back().id))

func _post(parent:Control,x:float,y:float,width:float,p:Dictionary) -> float:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",UI.box(WHITE,TAN,18,2))
	UI.place(parent,panel,Rect2(x,y,width,90))
	app._badge(panel,14,13,56,p.name,p.relation=="friend")
	var deleting_this:=deleting==int(p.id)
	UI.text(panel,Rect2(82,5,width-286,39),p.name,22,INK,810)
	UI.text(panel,Rect2(82,41,width-112,30),p.audience.capitalize()+"   ·   "+app.date(p.posted),16,SEA,660)
	var area:=Rect2(width-196,12,180,42)
	match p.relation:
		"mine":
			var label:="Delete photo" if p.photo else "Delete post"
			app.host.action(panel,area,"Confirm deletion" if deleting_this else label,_delete.bind(p),deleting_this,16)
		"friend":
			app.host.action(panel,area,"Message",app.open.bind("messages",{"id":p.author,"name":p.name}),false,17)
		"new":app.host.action(panel,area,"Add friend",_invite.bind(p),true,17)
		"incoming":app.host.action(panel,area,"Review invite",app.open.bind("friends"),true,17)
		"sent":app.host.action(panel,area,"Invite sent",app.open.bind("friends"),false,17)
	var bottom:=79.
	if p.body:
		var label:Label=app.para(panel,Rect2(18,bottom,width-36,32),p.body,21)
		label.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		label.size.y=label.get_line_count()*(label.get_line_height()+6)
		bottom+=label.size.y+6
	if p.photo:
		var height:=minf(365.,(width-32)*9./16.)
		var image_w:=height*16./9.
		var pos:=Rect2((width-image_w)*.5,bottom,image_w,height)
		var b:Button=app.host.action(panel,pos,"Open photo",_enlarge.bind(p),false,18)
		var image:=TextureRect.new()
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,image,Rect2(Vector2.ZERO,pos.size))
		# JSON numbers arrive as floats. Keep the same key type when
		# scheduling, retiring and reusing previews on rotation.
		var id:=int(p.id)
		if thumbnails.has(id):image.texture=thumbnails[id]
		else:targets[id]={"image":image,"top":y+bottom,"bottom":y+bottom+height}
		bottom+=height+6
	panel.size.y=bottom+10
	return panel.size.y+16

func _delete(p:Dictionary) -> void:
	if deleting!=int(p.id):
		deleting=int(p.id)
		_redraw()
		app.notice("Delete this post"+(" and the photo in your album" if p.photo else "")+"? Use Back to cancel.")
		return
	app.request({"action":"post-delete","id":p.id},func(_data):fetch())

func _invite(p:Dictionary) -> void:
	app.request({"action":"post-request","peer":p.author,"id":p.id},func(_data):
		for post in posts:
			if post.author==p.author:post.relation="sent"
		_redraw()
		app.notice("Friend request sent."))

func _write() -> void:
	if app.host.busy:return
	restore_y=app.scroll.scroll_vertical
	mode="compose"
	draft=""
	previous=""
	audience="friends"
	app.draw()

func _scope(next:String) -> void:
	audience=next
	app.draw()

func _compose() -> void:
	var w:float=app.w
	var h:float=app.h
	app.button(Rect2(0,0,137,54),"‹ Feed",back)
	UI.text(app.view,Rect2(154,0,w-160,54),"Share an update",25,INK,780)
	var body:TextEdit=app.area_edit(Rect2(0,69,w,h-239),"What’s happening in the district?",draft)
	var count:=UI.text(app.view,Rect2(0,h-62,w-276,60),"%d / 500"%draft.length(),20,SEA,680)
	body.text_changed.connect(func():
		draft=body.text
		count.text="%d / 500"%draft.length()
		app.host.phone.refresh())
	app.button(Rect2(0,h-148,w*.5-6,59),"Friends only",_scope.bind("friends"),audience=="friends")
	app.button(Rect2(w*.5+6,h-148,w*.5-6,59),"Everyone",_scope.bind("everyone"),audience=="everyone")
	app.button(Rect2(w-264,h-62,264,60),"Post to "+audience,_send,true)
	app.notice("Visible to your current friends." if audience=="friends" else "Public post. Other players can read it and send a friend request.")

func _send() -> void:
	if not draft.strip_edges() or draft.length()>500:
		app.notice("Write a post of up to 500 characters.")
		return
	var key:=audience+"\n"+draft
	if previous!=key:
		previous=key
		nonce=app._nonce()
	app.request({"action":"status","nonce":nonce,"text":draft,"audience":audience},func(_data):fetch("all"))

func _moved(_value:float) -> void:
	preview_dirty=true

func _preview(id:int) -> void:
	busy_preview=id
	var current:=revision
	var character:String=app.host.game.bootstrap.character.id
	app.host.game.api.request_json(app.PATH,HTTPClient.METHOD_POST,{"action":"post-photo","id":id,"character":character},
		func(ok:bool,data:Dictionary,_status:int):
			if not is_instance_valid(app) or app.social!=self or revision!=current:return
			busy_preview=0
			if ok:
				var image:=Images.texture(data)
				if image:thumbnails[id]=image
				if targets.has(id) and is_instance_valid(targets[id].image):
					targets[id].image.texture=image
					app.host.phone.refresh()
			targets.erase(id)
			preview_dirty=true,true)

func _enlarge(p:Dictionary) -> void:
	app.request({"action":"post-photo","id":p.id,"full":true},func(data):
		photo=Images.texture(data)
		if not photo:
			app.notice("This photo is unavailable.")
			return
		restore_y=app.scroll.scroll_vertical
		mode="large"
		title=p.name+"   ·   "+p.audience.capitalize()+"   ·   "+p.body
		app.draw())

func _photo() -> void:
	var w:float=app.w
	var h:float=app.h
	app.button(Rect2(0,0,139,54),"‹ Feed",back)
	UI.text(app.view,Rect2(152,0,w-156,54),title,20,INK,710)
	var image:=TextureRect.new()
	image.texture=photo
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	UI.place(app.view,image,Rect2(0,65,w,h-65))
	app.notice("%d × %d"%[photo.get_width(),photo.get_height()])

func _ad() -> void:
	if loading_ad:return
	loading_ad=true
	app.host.game.api.request_json(Auction.PATH,HTTPClient.METHOD_GET,{},func(ok:bool,data:Dictionary,_status:int):
		loading_ad=false
		if not is_instance_valid(app) or app.social!=self or not ok or not data.get("item"):return
		var lots:Array=[data]+data.get("furniture",[])
		lots=lots.filter(func(lot):return lot.limit>0 and lot.endsAt>lot.serverTime)
		if not lots:return
		ad=lots.pick_random()
		ad_ends=Time.get_ticks_msec()+int(ad.endsAt)-int(ad.serverTime)
		if mode=="feed" and scope=="all":_redraw(),true)

func _ad_card(parent:Control,x:float,y:float,width:float) -> float:
	UI.block(parent,Rect2(x,y,width,166),INK)
	var home:=ad.has("lotId")
	if home:UI.mark(parent,"home",x+38,y+52,64,MINT)
	else:Gear.icon(parent,ad.item,Rect2(x+14,y+20,119,120))
	UI.text(parent,Rect2(x+148,y+9,width-160,36),"AD    ·    WORLD AUCTION    ·    "+("HOME" if home else "WORK GEAR"),15,MINT,830)
	UI.text(parent,Rect2(x+148,y+46,width-162,41),ad.item.name,24,WHITE,840)
	UI.text(parent,Rect2(x+148,y+90,width-338,33),"From "+UI.money(ad.priceCents),18,MINT,720)
	ad_time=UI.text(parent,Rect2(x+148,y+122,width-338,33),"",16,WHITE,720)
	_countdown()
	app.host.action(parent,Rect2(x+width-182,y+97,165,54),"View auction",_open_ad,true,17)
	return 182.

func _countdown() -> void:
	if is_instance_valid(ad_time):ad_time.text=Auction.countdown(maxi(0,ceili((ad_ends-Time.get_ticks_msec())*.001)))

func _open_ad() -> void:
	if app.host.busy:return
	if Time.get_ticks_msec()>=ad_ends:
		app.notice("This lot has closed. Refreshing the auction.")
		_ad()
		return
	restore_y=app.scroll.scroll_vertical
	mode="auction"
	app.draw()

func _auction() -> void:
	auction=Auction.new()
	auction.selected=ad.get("lotId","")
	UI.place(app.view,auction,Rect2(0,0,1600,900))
	fit_auction()
	var game=app.host.game
	auction.refreshed.connect(_auction_refresh)
	auction.setup(game.api,game.bootstrap.inventory,game.bootstrap.character.get("activeRoleId",""),UI.money,back)
	app.notice("The server checks eligibility and balances before accepting a bid.")

func fit_auction() -> void:
	app.view.clip_contents=true
	var extent:=Vector2(996,754)
	var scale:=minf(app.w/extent.x,app.h/extent.y)
	auction.scale=Vector2.ONE*scale
	auction.position=(app.view.size-extent*scale)*.5-Vector2(302,73)*scale
	app.host.phone.refresh()

func _auction_refresh(_result:Dictionary) -> void:
	if is_instance_valid(app) and app.social==self:app.host.phone.refresh()

func tick(now:int) -> void:
	if mode=="auction":
		if now>=auction_clock:
			auction_clock=now+500
			app.host.phone.refresh()
		return
	if mode!="feed":return
	if is_instance_valid(ad_time) and now>=next_slide:
		next_slide=now+1000
		if now>=ad_ends:
			ad={}
			_redraw()
			_ad()
		else:
			_countdown()
			app.host.phone.refresh()
	if app.host.busy or busy_preview or not preview_dirty or not is_instance_valid(app.scroll):return
	preview_dirty=false
	var start:=float(app.scroll.scroll_vertical)
	for id in targets:
		var slot:Dictionary=targets[id]
		if slot.bottom>=start and slot.top<=start+app.scroll.size.y:
			_preview(id)
			break
