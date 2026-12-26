extends RefCounted
## Only page metadata loads when browsing. Fetch a preview as it scrolls
## into view and fetch a full-resolution photo only after a tap.
const UI=preload("res://scripts/atlas_ui.gd")
const Images=preload("res://scripts/phone_images.gd")
const Auction=preload("res://scripts/world_shop.gd")
const Gear=preload("res://scripts/work_gear.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const BACK:=Color("101821")
const CARD:=Color("1c2836")
const FIELD:=Color("29394a")
const SUB:=Color("b5c5d7")
const BLUE:=Color("77bbff")
const ACTION:=Color("1764c5")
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
var chosen:Array[int]=[]
var previews:Dictionary={}
var photos:Array=[]
var album_pages:Array[int]=[0]
var album_more:=false
var viewing:Dictionary={}
var photo_index:=0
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
	if mode=="picker":
		_done()
		return true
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
	if mode!="auction":UI.block(app.view,Rect2(-24,-8,app.w+48,app.h+16),BACK)
	match mode:
		"picker":_picker()
		"feed":_timeline()
		"compose":_compose()
		"large":_photo()
		"auction":_auction()

func _tile(parent:Control,rect:Rect2,color:=CARD,radius:=16) -> Panel:
	var panel:=Panel.new()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(color,Color.TRANSPARENT,radius))
	UI.place(parent,panel,rect)
	return panel

func _button(parent:Control,rect:Rect2,label:String,fn:Callable,active:=false,pt:=19,fill:=FIELD) -> Button:
	var b:=UI.button(parent,rect,label,fn,pt)
	UI.skin(b,ACTION if active else fill,Color.TRANSPARENT,Color("2676d9") if active else Color("364d67"),mini(24,int(rect.size.y*.5)))
	b.add_theme_color_override("font_color",WHITE if active else Color("dae7f6"))
	return b

func _me() -> String:
	return str(app.host.game.bootstrap.character.get("name","You"))

func _avatar(parent:Control,x:float,y:float,person:String) -> void:
	var swatch:=[Color("1b6bcb"),Color("376b8b"),Color("8360bb"),Color("147969"),Color("a5534e")]
	var badge:=_tile(parent,Rect2(x,y,52,52),swatch[person.hash()%swatch.size()],26)
	UI.text(badge,Rect2(0,0,52,52),person.left(1).to_upper(),25,WHITE,780,HORIZONTAL_ALIGNMENT_CENTER)

func _timeline() -> void:
	var w:float=app.w
	var h:float=app.h
	var wide:=w>1060
	var rail:=roundf(w*.255) if wide else 0.
	var links:=[["Photos","album"],["Camera","camera"],["Contacts","contacts"],["Find friends","finder"]]
	var filters:=[["All posts","all"],["Friends","friends"],["My posts","mine"]]
	var step:=(w-rail-134.)/3.
	for i in 3:
		var on:bool=scope==filters[i][1]
		var tab:=_button(app.view,Rect2(rail+i*step,0,step-4,46),filters[i][0],fetch.bind(filters[i][1]),false,20,BACK)
		tab.add_theme_color_override("font_color",BLUE if on else SUB)
		if on:UI.block(app.view,Rect2(rail+i*step+18,48,step-40,4),BLUE)
	_button(app.view,Rect2(w-130,3,130,42),"Refresh",fetch,false,17,CARD)
	var content:Control=app.scroller(64.,h-64.)
	app.scroll.position.x=rail
	app.scroll.size.x=w-rail
	app.scroll.get_v_scroll_bar().value_changed.connect(_moved)
	var width:=w-rail-18.
	var x:=0.
	var y:=0.
	var owner:String=_me()
	var card:=_tile(app.view if wide else content,Rect2(0,8 if wide else 0,rail-16. if wide else width,h-16. if wide else 145.))
	var span:=card.size.x
	_avatar(card,14,14,owner)
	if wide:
		UI.text(card,Rect2(78,12,span-84,52),owner,22,WHITE,800)
		_button(card,Rect2(12,84,span-24,52),"Write post",_write,true)
		_button(card,Rect2(12,146,span-24,52),"Add photos",_start_photos)
		UI.block(card,Rect2(16,218,span-32,1),FIELD)
	else:
		var prompt:="What’s on your mind, %s?"%owner.get_slice(" ",0).left(14)
		var write:=_button(card,Rect2(80,14,span-264,52),prompt,_write,false,20)
		write.name="WritePost"
		_button(card,Rect2(span-171,14,157,52),"Add photos",_start_photos,true,18)
		UI.block(card,Rect2(16,78,span-32,1),FIELD)
		y=160.
	for i in links.size():
		var area:=Rect2(12,232+i*58,span-24,50) if wide else Rect2(8+i*(span-16)*.25,86,(span-16)*.25,48)
		_button(card,area,links[i][0],app.open.bind(links[i][1]),false,18,CARD)
	targets.clear()
	ad_time=null
	for i in posts.size()+1:
		if i==ad_index and scope=="all" and ad and Time.get_ticks_msec()<ad_ends:
			y+=_ad_card(content,x,y,width)
		if i<posts.size():y+=_post(content,x,y,width,posts[i])
	if not posts:
		if ready:
			app.para(content,Rect2(x,y+14,width,80),"No posts here yet. Share a photo or write the first update.",21,SUB,true)
		y+=96
	if more or pages.size()>1:
		_button(content,Rect2(x,y,width*.5-6,55),"‹ Newer",fetch.bind("",0)).disabled=pages.size()<2
		_button(content,Rect2(x+width*.5+6,y,width*.5-6,55),"Older ›",_older).disabled=not more
		y+=64
	content.custom_minimum_size=Vector2(width,maxf(126,y))
	preview_dirty=true
	app.notice("")

func _older() -> void:
	if posts:fetch("",int(posts.back().id))

func _post(parent:Control,x:float,y:float,width:float,p:Dictionary) -> float:
	var panel:=_tile(parent,Rect2(x,y,width,90))
	_avatar(panel,16,14,p.name)
	var deleting_this:=deleting==int(p.id)
	UI.text(panel,Rect2(82,5,width-286,39),p.name,22,WHITE,810)
	UI.text(panel,Rect2(82,41,width-112,30),p.audience.capitalize()+"   ·   "+app.date(p.posted),16,SUB,660)
	var area:=Rect2(width-196,12,180,42)
	match p.relation:
		"mine":
			var label:="Delete photo" if p.photo and not p.get("attached",0) else "Delete post"
			_button(panel,area,"Confirm deletion" if deleting_this else label,_delete.bind(p),deleting_this,16)
		"friend":
			_button(panel,area,"Message",app.open.bind("messages",{"id":p.author,"name":p.name}),false,17)
		"new":_button(panel,area,"Add friend",_invite.bind(p),true,17)
		"incoming":_button(panel,area,"Review invite",app.open.bind("friends"),true,17)
		"sent":_button(panel,area,"Invite sent",app.open.bind("friends"),false,17)
	var bottom:=79.
	if p.body:
		var label:Label=app.para(panel,Rect2(18,bottom,width-36,32),p.body,21,WHITE)
		label.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		label.size.y=label.get_line_count()*(label.get_line_height()+6)
		bottom+=label.size.y+6
	if p.photo:
		var height:=(width-24)*9./16.
		var image_w:=height*16./9.
		var pos:=Rect2((width-image_w)*.5,bottom,image_w,height)
		var b:Button=_button(panel,pos,"Open photo",_enlarge.bind(p),false,18)
		var image:=TextureRect.new()
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,image,Rect2(Vector2.ZERO,pos.size))
		# JSON numbers arrive as floats. Keep the same key type when
		# scheduling, retiring and reusing previews on rotation.
		var id:=int(p.id)
		if thumbnails.has(id):image.texture=thumbnails[id]
		else:targets[id]={"image":image,"top":y+bottom,"bottom":y+bottom+height}
		if p.get("attached",0)>1:
			var count:=_tile(b,Rect2(image_w-88,12,76,36),Color("0b1425eb"))
			UI.text(count,Rect2(0,0,76,36),"1 / %d"%int(p.attached),18,WHITE,720,HORIZONTAL_ALIGNMENT_CENTER)
		bottom+=height+2
	panel.size.y=bottom+10
	return panel.size.y+16

func _delete(p:Dictionary) -> void:
	if deleting!=int(p.id):
		deleting=int(p.id)
		_redraw()
		app.notice("Delete this post"+(" and the photo in your album" if p.photo and not p.get("attached",0) else "")+"? Use Back to cancel.")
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
	app.draw()

func _start_photos() -> void:
	if app.host.busy:return
	_write()
	_album()

func _scope(next:String) -> void:
	audience=next
	app.draw()

func _done() -> void:
	mode="compose"
	app.draw()

func _album(before:=-1) -> void:
	if app.host.busy:return
	var payload:={"action":"album","grid":true}
	if before>0:payload.before=before
	elif before==0 and album_pages.size()>1 and album_pages[-2]:payload.before=album_pages[-2]
	app.request(payload,func(data):
		if before>0:album_pages.append(before)
		elif before==0 and album_pages.size()>1:album_pages.pop_back()
		else:album_pages=[0]
		album_more=data.more
		photos=[]
		for row in data.images:
			var id:=int(row.id)
			previews[id]=Images.texture(row)
			if previews[id]:photos.append({"id":id,"caption":row.caption})
		mode="picker"
		app.draw())

func _toggle(id:int) -> void:
	if chosen.has(id):chosen.erase(id)
	elif chosen.size()>=4:
		app.notice("Four photos selected. Remove one to choose another.")
		return
	else:chosen.append(id)
	app.draw()

func _thumb(parent:Control,rect:Rect2,id:int) -> void:
	var image:=TextureRect.new()
	image.texture=previews[id]
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,image,rect)

func _picker() -> void:
	var w:float=app.w
	var h:float=app.h
	var wide:=w>1060
	UI.text(app.view,Rect2(6,0,w-190,54),"Your photos   ·   %d / 4"%chosen.size(),24,WHITE,760)
	_button(app.view,Rect2(w-165,0,165,54),"Done",_done,true)
	if not photos:
		app.para(app.view,Rect2(0,92,w,70),"Your album is empty. Save a picture with Camera first.",22,SUB,true)
		app.notice("Return to your post with Done.")
		return
	var columns:=3 if wide else 2
	var rows:=2 if wide else 3
	var span:=minf((w+12.)/columns,((h-136.)/rows-12.)*16./9.+12.)
	var height:=(span-12.)*9./16.
	var x:=(w-span*columns+12.)*.5
	for i in photos.size():
		var source:Dictionary=photos[i]
		var id:=int(source.id)
		var rect:=Rect2(x+(i%columns)*span,68.+floorf(float(i)/columns)*(height+12.),span-12.,height)
		var selected:=chosen.find(id)
		var b:=_button(app.view,rect,"Photo %d"%(i+1),_toggle.bind(id),selected>=0)
		b.tooltip_text=source.caption
		_thumb(b,Rect2(Vector2(4,4),rect.size-Vector2(8,8)),id)
		var count:=_tile(b,Rect2(rect.size.x-45,9,36,36),ACTION if selected>=0 else Color("0f1824cf"),18)
		UI.text(count,Rect2(0,0,36,36),str(selected+1) if selected>=0 else "+",21,WHITE,800,HORIZONTAL_ALIGNMENT_CENTER)
	_button(app.view,Rect2(w*.5-206,h-53,198,52),"‹ Newer",_album.bind(0)).disabled=album_pages.size()<2
	_button(app.view,Rect2(w*.5+8,h-53,198,52),"Older ›",_album.bind(int(photos.back().id))).disabled=not album_more
	app.notice("Tap to select in order. Tap again to remove.")

func _compose() -> void:
	var w:float=app.w
	var h:float=app.h
	_button(app.view,Rect2(0,0,130,50),"‹ Feed",back)
	_button(app.view,Rect2(w-359,0,183,50),"Friends only",_scope.bind("friends"),audience=="friends")
	_button(app.view,Rect2(w-166,0,166,50),"Everyone",_scope.bind("everyone"),audience=="everyone")
	var width:=minf(960.,w)
	var x:=(w-width)*.5
	var step:=(width+12.)*.25
	var photo_h:=(step-12.)*9./16.
	var reserve:=0. if not chosen else photo_h+60.
	var body:TextEdit=app.area_edit(Rect2(x,68,width,h-156-reserve),"What’s on your mind?",draft)
	body.add_theme_color_override("font_color",WHITE)
	body.add_theme_color_override("caret_color",BLUE)
	body.add_theme_color_override("font_placeholder_color",SUB)
	for key in ["normal","focus"]:
		var skin:=UI.box(CARD,BLUE if key=="focus" else FIELD,18,2)
		skin.set_content_margin_all(18)
		body.add_theme_stylebox_override(key,skin)
	for i in chosen.size():
		var pos:=Vector2(x+step*i,h-reserve-76.)
		_thumb(app.view,Rect2(pos,Vector2(step-12.,photo_h)),chosen[i])
		_button(app.view,Rect2(pos+Vector2(0,photo_h+4),Vector2(step-12.,40)),"Remove",_toggle.bind(chosen[i]),false,17)
	var count:=UI.text(app.view,Rect2(x+206,h-60,width-472,58),"%d / 500"%draft.length(),18,SUB,680,HORIZONTAL_ALIGNMENT_CENTER)
	body.text_changed.connect(func():
		draft=body.text
		count.text="%d / 500"%draft.length()
		count.modulate=Color("ff7261") if draft.length()>500 else Color.WHITE
		app.host.phone.refresh())
	_button(app.view,Rect2(x,h-60,202,58),"Edit photos" if chosen else "Add photos",_album)
	_button(app.view,Rect2(x+width-256,h-60,256,58),"Post to "+audience,_send,true)
	app.notice("Your friends can see this post." if audience=="friends" else "Everyone can see this post and its photos.")

func _send() -> void:
	if app.host.busy:return
	if not draft.strip_edges() and not chosen:
		app.notice("Write something or add a photo first.")
		return
	if draft.length()>500:
		app.notice("Use up to 500 characters.")
		return
	var key:=JSON.stringify([audience,draft,chosen])
	if previous!=key:
		previous=key
		nonce=app._nonce()
	app.request({"action":"status","nonce":nonce,"text":draft,"photos":chosen.duplicate(),"audience":audience},func(_data):
		draft=""
		previous=""
		chosen.clear()
		previews.clear()
		photos.clear()
		audience="friends"
		mode="feed"
		app.draw()
		fetch("all"))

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

func _enlarge(p:Dictionary,index:=0) -> void:
	app.request({"action":"post-photo","id":p.id,"index":index,"full":true},func(data):
		photo=Images.texture(data)
		if not photo:
			app.notice("This photo is unavailable.")
			return
		if mode!="large":restore_y=app.scroll.scroll_vertical
		viewing=p
		photo_index=index
		mode="large"
		title=p.name+"   ·   "+p.audience.capitalize()+"   ·   "+p.body
		app.draw())

func _photo() -> void:
	var w:float=app.w
	var h:float=app.h
	_button(app.view,Rect2(0,0,139,54),"‹ Feed",back)
	UI.text(app.view,Rect2(152,0,w-156,54),title,20,WHITE,710)
	var image:=TextureRect.new()
	image.texture=photo
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	var total:=int(viewing.get("attached",0))
	UI.place(app.view,image,Rect2(0,65,w,h-(132 if total>1 else 65)))
	if total>1:
		_button(app.view,Rect2(w*.5-234,h-56,164,52),"‹ Previous",_enlarge.bind(viewing,photo_index-1)).disabled=photo_index==0
		UI.text(app.view,Rect2(w*.5-70,h-56,140,52),"%d / %d"%[photo_index+1,total],20,WHITE,730,HORIZONTAL_ALIGNMENT_CENTER)
		_button(app.view,Rect2(w*.5+70,h-56,164,52),"Next ›",_enlarge.bind(viewing,photo_index+1)).disabled=photo_index+1==total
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
	_tile(parent,Rect2(x,y,width,166),Color("192f41"))
	var home:=ad.has("lotId")
	if home:UI.mark(parent,"home",x+38,y+52,64,MINT)
	else:Gear.icon(parent,ad.item,Rect2(x+14,y+20,119,120))
	UI.text(parent,Rect2(x+148,y+9,width-160,36),"AD    ·    WORLD AUCTION    ·    "+("HOME" if home else "WORK GEAR"),15,MINT,830)
	UI.text(parent,Rect2(x+148,y+46,width-162,41),ad.item.name,24,WHITE,840)
	UI.text(parent,Rect2(x+148,y+90,width-338,33),"From "+UI.money(ad.priceCents),18,MINT,720)
	ad_time=UI.text(parent,Rect2(x+148,y+122,width-338,33),"",16,WHITE,720)
	_countdown()
	_button(parent,Rect2(x+width-182,y+97,165,54),"View auction",_open_ad,true,17)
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
