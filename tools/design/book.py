"""Build the design book from gameplay contracts, duty specifications and game packs."""
import json, re, os, math, textwrap, html, subprocess
from pathlib import Path
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.colors import HexColor
from reportlab.lib.styles import ParagraphStyle
from reportlab.platypus import Paragraph
from reportlab.lib.utils import ImageReader

root=Path(__file__).resolve().parents[2]
out=root/"output/pdf/RRO-Game-Design.pdf"
out.parent.mkdir(parents=True,exist_ok=True)
fontdir=Path(os.getenv("RRO_BOOK_FONTS","C:/Windows/Fonts"))
for face,filename in [("Text","calibri"),("Bold","calibrib"),("Title","georgiab"),("Story","georgiai")]:
    pdfmetrics.registerFont(TTFont(face,str(fontdir/(filename+".ttf"))))
def load(name):
    return json.loads((root/"packages/game-data/core"/(name+".json")).read_text(encoding="utf8"))
def doc(name):
    return (root/"docs"/(name+".md")).read_text(encoding="utf8")
roles=load("roles")
acts=load("activities")["activities"]
# Derive player-facing stats and prices from the same adapter as the game.
# Run npm run build:server before generating this book.
kits=json.loads(subprocess.check_output(["node","--input-type=module","-e",
    'import {loadContent} from "./dist/server/content.js";console.log(JSON.stringify(loadContent().content.roleEquipment.items))'],
    cwd=root, encoding="utf-8"))
world=load("world")

briefs = [[line.strip() for line in block.splitlines() if line.strip()] for block in doc("design/CAMPAIGN").split("\n## ")[1:]]
assert len(briefs)==4
scenarios = [s.strip().splitlines() for s in doc("design/SERVICE").split("\n## ")[1:]]
drills = [s.strip().split("\n### ") for s in doc("design/DRILLS").split("\n## ")[1:]]
assert len(scenarios)==34 and len(drills)==len(roles)==7
lookup={a["id"]:a for a in acts}
seen=[]
W,H=612,792
c=Canvas(str(out),pagesize=(W,H),invariant=1)
c.setTitle("Rush & Revenue Online | Systems and implementation guide")
c.setAuthor("Rush & Revenue Online")
ink="#112538"; green="#126257"; coral="#AC4530"; cream="#FBF8F0"; sand="#E9E4D7"
gold="#FFC469"; muted="#456566"; mint="#DDEFE8"; paper="#FFFFFF"
def clean(t):
    t=re.sub(r"\[([^\]]+)\]\([^)]+\)",r"\1",t)
    t=re.sub(r";\s*([a-z])",lambda m:". "+m.group(1).upper(),t)
    return re.sub(r"\s+"," ",t.replace("`","").replace("**","").replace(";",".").replace("–","-").replace("—"," - ").replace("‑","-")).strip()
def rect(x,y,w,h,tone,r=0):
    c.setFillColor(HexColor(tone))
    c.roundRect(x,H-y-h,w,h,r,fill=1,stroke=0)
def txt(x,y,s,f="Text",size=12,tone=ink,limit=530):
    s=clean(str(s))
    while pdfmetrics.stringWidth(s,f,size)>limit:size-=.2
    assert size>=7,(c.getPageNumber(),s)
    c.setFillColor(HexColor(tone))
    c.setFont(f,size)
    c.drawString(x,H-y,s)
def para(x,y,s,w=524,size=12.4,f="Text",tone=ink,lead=1.29):
    p=Paragraph(html.escape(clean(s)),ParagraphStyle("p",fontName=f,fontSize=size,textColor=HexColor(tone),leading=size*lead))
    h=p.wrap(w,1000)[1]
    p.drawOn(c,x,H-y-h)
    return y+h
def photo(name,x,y,w,h):
    raw=ImageReader(str(root/"artwork/review"/(name+".png")))
    iw,ih=raw.getSize()
    d=min(w/iw,h/ih)
    c.drawImage(raw,x+(w-d*iw)/2,H-y-ih*d,d*iw,d*ih,mask="auto")
    return y+ih*d
def page(section,title,code,level=1):
    global key
    key="p"+str(c.getPageNumber())
    c.bookmarkPage(key)
    c.addOutlineEntry(title,key,level,closed=(level==0))
    rect(0,0,W,H,cream)
    rect(0,0,10,H,green)
    txt(44,37,section.upper(),"Bold",10,green,390)
    txt(464,37,code.upper(),"Bold",9.2,coral,106)
    rect(44,50,524,1,sand)
    txt(44,93,title,"Title",23,ink,524)
    rect(44,745,524,1,sand)
    txt(44,765,"RUSH & REVENUE    /    GAME SYSTEMS     /     EDITION  10","Bold",9,muted)
    txt(417,765,"CONTENTS","Bold",9,green)
    c.linkRect("", "p2", (410,18,480,42),relative=0,thickness=0)
    txt(528,766,"%03d"%c.getPageNumber(),"Bold",12,ink)
def end(y):
    if y>739:overflow.append((c.getPageNumber(),int(y)))
    c.showPage()

overflow=[]
def heading(x,y,title,tag):
    rect(x,y,524,32,ink,4)
    txt(x+11,y+21,title,"Bold",14,paper,362)
    txt(x+382,y+21,tag.upper(),"Bold",9.3,gold,133)
    return y+44

def check(y,s,w=524):
    text=s.removeprefix("**Check** ")
    style=ParagraphStyle("check",fontName="Bold",fontSize=11,leading=13.4,textColor=HexColor(ink))
    body=Paragraph(html.escape(clean(text)),style)
    h=body.wrap(w-91,1000)[1]
    rect(44,y,w,h+16,mint,4)
    txt(54,y+19,"ASSERT","Bold",9.7,green)
    body.drawOn(c,120,H-y-h-8)
    return y+h+16

def link(x,y,num,title):
    txt(x,y,"%02d"%num,"Bold",10,coral)
    txt(x+26,y,title,"Text",11.4,ink,220)
    c.linkRect("", "p"+str(num),(x,H-y-2,x+249,H-y+9.5),relative=0,thickness=0)

def contract(y,entry):
    code,title,status=entry[0].split(" | ")
    y=heading(44,y,code+"    "+title,status)
    lines=[line for line in entry[1:] if line.strip()]
    assert len(lines)==4 and lines[-1].startswith("**Check**"),code
    y=para(44,y,lines[0],524,12.1,"Bold",green,1.18)+9
    for text in lines[1:3]:
        _,term,body=text.split("**",2)
        txt(44,y+11,term,"Bold",10.9,coral,86)
        y=para(138,y,body.strip(),430,11.3,"Text",ink,1.22)+9
    return check(y,lines[-1])

def case(y,source,role):
    rows=[s.strip() for s in source.splitlines() if s.strip()]
    code,title=rows.pop(0).split(" | ")
    y=heading(44,y,code+"    "+title,"Build   /   "+role["label"])
    for line in rows[:-1]:
        ident,description=line.split(chr(96))[1:]
        job=lookup[ident]
        assert job["roleId"]==role["id"] and ident not in seen
        seen.append(ident)
        txt(44,y+10,job["label"],"Bold",12.6,green,254)
        txt(308,y+10,ident,"Text",10,muted,258)
        y=para(44,y+16,description,524,11.35,lead=1.18)+5
        actions="   >   ".join(p["actions"][0].replace("-"," ") for p in job["phases"])
        risks=" / ".join(p["actions"][1].replace("-"," ") for p in job["phases"])
        txt(44,y+8,"Play    "+actions+"    /    Risk    "+risks,"Text",9.5,muted,524)
        y+=21
    return check(y,rows[-1])

chapters=["World and service boundaries","Addresses and ownership","Booking and ready checks","Disconnects and dispatch",
          "Party sequence and scoring","Paid challenges and defense","Rating and demand","Failure and settlement",
          "Characters and job rewards","Property and acquisition","Expand and furnish in 3D","Stat choices and floors",
          "Parking and dispatch","Delivery and interruptions","Replication and controls","Release gates and opponents",
          "PvP access and world scale"]
# Links follow actual page groups. Single closing exercises share the loadout page.
plan=[]
start=21+len(briefs)
for role,(title,*items) in zip(roles,drills):
    assert title.strip()==role["label"]
    plan.append((start,role,items))
    start+=1+len(items)//2
c.bookmarkPage("p1")
c.addOutlineEntry("Rush & Revenue Online","p1",0)
rect(0,0,W,H,ink)
rect(43,46,62,5,gold)
txt(43,79,"DESIGN     /     10                                    GAMEPLAY IMPLEMENTATION GUIDE","Bold",11,gold)
txt(40,156,"Rush & Revenue","Title",50,cream)
txt(44,199,"ONLINE","Bold",21,gold)
para(44,235,"A team war game disguised as a restaurant simulator. Hold a base, compete for a finite crowd and send players to rival restaurants. Every shift changes what the crew can do next.",516,17,"Text",paper,1.22)
photo("career-start",0,333,612,345)
txt(44,711,"34 SYSTEM CONTRACTS     /     89 ACTIVITIES     /     47 TEST CASES","Bold",12,gold)
txt(44,747,"Career identifies playable rules. Build identifies proposed mechanics.","Text",12,cream)
c.showPage()
page("Design 10","Implementation index","Start here",0)
y=para(44,117,"Start with the regional campaign. Career describes current play. Build identifies proposed mechanics. Each contract names a decision, the state it changes and a test.",524,12.7)+20
txt(44,y,"SYSTEMS     /     TWO PER PAGE","Bold",10,green)
txt(314,y,"MARKET AND DUTY TABLES","Bold",10,green)
for i,title in enumerate(chapters):link(44,y+23+i*16.1,i+3+len(briefs),title)
link(314,y+25,20+len(briefs),"Region and license matrix")
for i,(num,role,_) in enumerate(plan):link(314,y+43+i*17,num,role["label"])
y+=176
txt(314,y,"THE REGIONAL CAMPAIGN","Bold",10,green)
for i,brief in enumerate(briefs):
    link(314,y+23+i*17,i+3,brief[0].split(" | ")[1])
appendix=["Career walkthrough","Active ability examples","Owner calendar","A day on the floor",
    "Last call and the relief crew","Restaurant flow experiments","Set the menu","Service recovery",
    "Compete as a guest","Repeat orders and table calls","Read the kitchen","Check in person or step away",
    "Shared burners","Graphics and display","Who clicked first?","One wallet, separate workers",
    "Build from the lot","Learn the house menu","Shift and hourly offers","Limited editions",
    "Compete for tips","Shop off the clock","Choose the local service window","Prep and training shifts","Read a cut and wind the timer","Order and select protein","Portion a whole cut","Prep for the rush","Clock in and cover","Recognize a matching set","Examine a teammate","Stock the first service","From the host to the check",
    "Set the last seating","Share the floor","Choose a dish load","Handle a surprise inspection","Seats and guest expectations","Friends and food critics","Pass time and remakes","Working owners and managers","First day at an NPC shop","A crew that can cover","Starter first, then main","When waiting hurts"]
# Pages 55 and 56 continue the walkthrough.
rect(44,462,524,1,sand)
for i,title in enumerate(appendix):
    link(44+(i%2)*270,479+(i//2)*11.6,54 if i==0 else i+56,title)
end(735)
panels=[
    [("Base","Claim an address"),("Crew","Assign work"),("Rival","Spend or defend"),("Map","Reinvest or lose")],
    [("Pool","75 diners"),("Equal draw","25.0% each"),("Improved house","37.2% target"),("Other houses","20.9% each")],
    [("Visitor","$50 wallet"),("Focused","$19 spent"),("Deadline","40 s to 24 s"),("Defense","76 controlled")],
    [("Observe","Show demand"),("Travel","Reserve a seat"),("Relieve","Cover a station"),("Compare","Two outcomes")]]
for i,(head,intro,*items) in enumerate(briefs):
    code,title,status=head.split(" | ")
    assert len(items)==4 and items[-1].startswith("**Check**")
    page(code+"   /   Regional campaign",title,status,0)
    y=para(44,113,intro,524,13.1,"Bold",green,1.23)+17
    for j,(term,value) in enumerate(panels[i]):
        x=44+j*132
        rect(x,y,128,51,ink,5)
        txt(x+10,y+17,term.upper(),"Bold",9.2,gold,108)
        txt(x+10,y+38,value,"Bold",13.1,paper,108)
    y+=76
    for item in items[:-1]:
        _,term,detail=item.split("**",2)
        txt(44,y,term,"Title",14.1,green,524)
        y=para(44,y+8,detail,524,12.3,"Text",ink,1.27)+23
    end(check(y-4,items[-1]))
for i,title in enumerate(chapters):
    page("S%02d   +   S%02d"%(i*2+1,i*2+2),title,"Systems",0)
    y=contract(113,scenarios[2*i])
    y=contract(max(423,y+20),scenarios[2*i+1])
    end(y)
page("S03    /    S14    /    S32","Regional starting conditions","Career",0)
y=para(44,113,"Base demand sets the five-minute wave. During the 17:00–20:00 local rush round 1.35 times that budget. Compare street locations on the 12 × 9 km city map. Nearby houses compete most strongly. Only open venues draw live arrivals.",524,12.5)+21
def row(y,fields,positions,widths,mode=0):
    if mode==1:rect(44,y,524,27,ink,3)
    elif mode==2:rect(44,y,524,27,sand,2)
    for j,(value,x,w) in enumerate(zip(fields,positions,widths)):
        txt(x,y+18,value,"Bold" if mode==1 or j==0 else "Text",10.2 if mode==1 else 11.4,gold if mode==1 else ink,w)
    return y+28
bounds=[53,99,270,329,382,444,494]
width=[37,163,50,46,53,45,66]
y=row(y,["ID","Market","Demand","Cost","Guests","NPCs","Licenses"],bounds,width,1)
i=0
for country in world:
    for rg in country["regions"]:
        y=row(y,[country["code"],rg["name"],rg["demand"],rg["costIndex"],24+math.floor(.6*rg["demand"]),len(rg["restaurants"]),rg["capacity"]],bounds,width,2 if i%2 else 0)
        i+=1
assert i==13 and sum(len(r["restaurants"]) for a in world for r in a["regions"])==130
y=para(44,y+16,"Example    /    Four equally weighted Mid-Atlantic houses can split 75 people outside rush hours. Demand, competition and reachable seats change actual arrivals. Local supply and costs affect the operating result.",524,12,"Bold",green)+14
end(check(y,"Verify 130 NPCs and 520 free addresses. List at most 20% of capacity. Rotate on Mondays at New York midnight. Occupied sites stay fixed."))
# The print catalog and the creator read the same five stats and 21 paths.
stat_labels={stat["id"]:stat["label"] for stat in load("attributes")}
assert len(stat_labels)==5 and sum(len(role["branches"]) for role in roles)==21
for start,role,items in plan:
    assert c.getPageNumber()==start
    label=role["label"]
    page("Loadout    /    "+role["id"],label,"Role catalog",0)
    specific=[o for o in kits if not o.get("lootOnly") and o["allowedRoleIds"]==[role["id"]]]
    shared=[o for o in kits if not o.get("lootOnly") and len(o["allowedRoleIds"])>1 and role["id"] in o["allowedRoleIds"]]
    for column,branch in enumerate(role["branches"]):
        path=branch["label"]
        first=stat_labels[branch["statId"]]
        second=stat_labels[branch["secondaryStatId"]]
        x=44+column*176
        txt(x,119,path,"Bold",12.3,green,168)
        txt(x,134,"Linked stat    "+first,"Bold",10.6,coral,168)
        txt(x,148,"Also useful    "+second,"Text",10.6,ink,168)
    txt(44,165,"Fundamentals uses "+stat_labels[role["fundamentalStatId"]]+". Stored gear still costs upkeep. See p. 75 for items shared by every duty.","Text",10.8,muted,524)
    y=178
    for item in specific+shared:
        rect(44,y,524,1,sand)
        txt(44,y+14,item["name"],"Bold",11.6,ink,266)
        source="CLOSET" if item.get("restaurantOnly") else "PERSONAL L%d"%item["requiredRoleLevel"]
        txt(323,y+14,"%s   /   $%.2f   /   %s"%(source,item["priceCents"]/100,item["kind"].upper()),"Bold",9.7,coral,242)
        mods=item["roleStats"][role["id"]]
        values="      ".join(re.sub(r"([A-Z])",r" \1",key).capitalize()+" rating "+("%+g"%value) for key,value in mods.items())
        txt(44,y+27,values+"     /     $%.2f per month"%(item["monthlyCents"]/100),"Text",10.6,muted,524)
        y+=32 if len(items)%2 else 38
    if len(items)%2:y=case(y+12,items[-1],role)
    else:
        y=para(44,y+18,"Traceability    /    Each exercise on the following pages pairs activity IDs with proposed player input and a pass condition. See S10 and S18 for live controls and payouts.",524,11.7,"Bold",green)
    end(y)
    for i in range(0,len(items)-1,2):
        left,right=items[i:i+2]
        page(label+"     /     "+left.split(" | ")[0]+"    +    "+right.split(" | ")[0],label+" mechanics","Build tests")
        y=case(113,left,role)
        y=case(max(419,y+16),right,role)
        end(y)
assert len(seen)==len(lookup)==89 and sum(len(items) for _,_,items in plan)==47
assert c.getPageNumber()==50+len(briefs)
for title,shot,intro,parts,fixture in [
    ("Create a worker","career-dish-example","A new account has $10,000. Choose a look and a role. Compare three playstyles, then pick a path. Dotted green outlines suggest two stats and a skill. You spend the points.",[
    ("Stats and skills","Every duty uses Stamina, Intellect, Dexterity, Charisma and Luck. Spend five stat points and pick one skill. Each page has one Reset button that refunds only that page. Deep Scrub gives you a wider sponge."),
    ("Personal purchases","Walk or choose one of six cars. Compare upkeep. Choose casual clothing, shoes and writing gear. Pack accessories in a 4 × 3 bag. Pay on final save.")],
    "Discard the draft at Starting gear. Verify no charge. Create a Cook, save at checkout and take a Server seat."),
    ("Open with four friends","career-path","Use a single world. The leader creates a crew and sends a code. Friends join with independent wallets, appearances and training.",[
    ("Purchase and reserve","Choose a home region. The leader buys a property. Each worker accepts a job with Ready. A seat is held for ten minutes. A duplicate seat request must leave the first reservation intact."),
    ("Open and clock in","The owner opens a shift for one or more hours. Five workers can play five different duties with five NPC seats. A teammate covering the Owner duty cannot change the title, calendar or loan.")],
    "Run tests/crew-mastery.test.mjs. Observe five independent WebSocket sessions, five payouts and one property."),
    ("Earn and specialize","career-drinks","Each of the 89 activities trains one of 28 primaries. Finish a table ticket for 20 XP or a house task for 10. NPC work earns no personal XP.",[
    ("Spend skill points","Every 100 XP in a skill earns one point for that skill. Raise its passive or learn a perk. The first perk activates the tree’s linked stat on matching tickets. Perks cap at three ranks."),
    ("Flex into another role","The most invested duty names your class. A tie gives All-rounder. Cover any duty. Each learned tree benefits from points spent above 5 on its linked stat, once regardless of rank.")],
    "Start with Steady Pour for 40 ms more tolerance. Spend the points earned at 100 and 200 Drinks XP on it to reach 80 ms and 120 ms respectively.")]:
    page("Career walkthrough",title,"Playable",0)
    y=para(44,111,intro,524,12.4,"Bold",green)+12
    y=photo(shot,44,y,524,295)+20
    for name,detail in parts:
        txt(44,y,name,"Bold",12.3,green)
        y=para(44,y+8,detail,524,11.6)+18
    end(check(y+2,fixture))
page("Action ranks","One pair per duty","Playable",0)
y=para(44,112,"Choose an active perk before the first step on a matching ticket. Each rank buys one use per shift. A protected request, another worker’s claim or an exhausted charge must reject before spending.",524,12.1,"Bold",green)+16
# The printable and in-repo catalogs share the exact same trigger and effect descriptions.
ability_table=doc("CAREER").split("| Duty and primary | First path | Second path |",1)[1].strip().split("\n\n",1)[0].splitlines()[1:]
assert len(ability_table)==len(roles)
for line in ability_table:
    role,left,right=[p.strip() for p in line.strip("|").split("|")]
    txt(44,y+10,role,"Bold",12,coral)
    bottom=max(para(44,y+18,left,251,11.2),para(317,y+18,right,251,11.2))
    rect(44,bottom+8,524,1,sand)
    y=bottom+17
end(check(y+5,"A three-person Floater order earns $12 on departure. A duplicate command earns nothing extra."))
page("Owner calendar","Keep a contested address","Playable",0)
y=para(44,111,"Use the real New York date. Weekly days and dated exceptions decide which venues can serve. The server settles missed days before the next month.",524,12.4,"Bold",green)+12
y=photo("career-schedule",44,y,524,295)+21
for name,detail in [
    ("Open or closed","A crew shift replaces NPC service. Otherwise, a built and open site receives one NPC hour. A closed day has no sales or payroll. Land, furniture and displays still cost upkeep."),
    ("Default and release","Twelve nonpositive month-end balances in sequence retire the business and release its site. A positive close clears the streak. The next business loan costs one percentage point more annually.")]:
    txt(44,y,name,"Bold",12.3,green)
    y=para(44,y+8,detail,524,11.6)+18
end(check(y+2,"A worker keeps their personal assets when the owner fails. An operator can append ten sites without renumbering existing plots."))
page("Restaurant flow    /    1 of 3","One table through service","Career",0)
y=para(44,111,"Five friends can leave two duties to NPCs. Guests enter through the door, sit at their actual table and eat after delivery. Without a suitable free table the house loses the arrival.",524,12.5,"Bold",green)+13
y=photo("activity-pour",44,y,524,295)+21
for title,detail in [
    ("Before opening","Check coverage and stock the closet. The owner or an on-duty Manager buys copies. Each worker can borrow one alongside personal gear. Return it when switching tools or clocking out."),
    ("Through the rush","Host seats the party. Server greets, mixes drinks and records the order. Cook grills, Chef plates and Server delivers. For the duo, grilled tomato comes first. Finish checkback, dessert, payment and reset."),
    ("Help another worker","Select a ticket to see the cost to cover. Start cover accepts it. Return ticket leaves completed steps and the deadline in place. The next worker uses their own training.")]:
    txt(44,y,title,"Bold",12.3,green)
    y=para(44,y+8,detail,524,11.5)+16
end(check(y,"Preview a drink. Return it after step one. A teammate must resume at step two. Only the finisher earns the ticket XP."))
page("Restaurant flow    /    2 of 3","Stay for one more load?","Career",0)
y=para(44,111,"A backed-up sink costs the kitchen score during service. After the doors close, waiting costs the restaurant money. The clock stops for each worker when they clock out.",524,12.5,"Bold",green)+13
y=photo("career-closing",44,y,524,295)+19
for title,detail in [
    ("Wash or cover","Up to three workers can split a large dish backlog. Drag the sponge across every spot on a plate or spill in any order. There is no deadline. A faster wash can clear more dishes and ease the pressure on Cook and Chef sooner."),
    ("After the last order","The facility costs $2 per minute plus $1 per employee per minute. At the last exit, relief costs $1.50 per unfinished batch. The facility stays open 36 seconds per batch for up to three minutes. The ledger settles once.")]:
    txt(44,y,title,"Bold",12.3,green)
    y=para(44,y+8,detail,524,11.5)+16
end(check(y,"One spill left. Leaving costs $1.50 for relief and $1.20 for the facility. One worker who finishes and clocks out in 20 seconds costs $1.00. The costs match at 54 seconds. Count regular pay separately."))
page("Restaurant flow    /    3 of 3","Which handoffs deserve a game?","Build",0)
y=para(44,113,"Keep a decision when another player can act on the result. Reuse the current ticket, skills and scoring. Routine checks can resolve in the background.",524,13.2,"Bold",green)+20
for title,owner,detail,test in [
    ("Flag only the exception","Owner",
    "A supplier short-ships one item. Compare the order and invoice in Check the delivery. Pass the shortage to Cook as a prep choice. Use the actual order for the picture. Only the owner can approve a purchase.",
    "A matching delivery opens no ticket. A mismatch can change one prep choice. Replaying the input cannot cause a second debit."),
    ("Keep one order recognizable","Floor and kitchen",
    "Carry a dish icon, seat reference and requested change from the order through cooking, inspection, tray and payment. Bind each to the party ID. A rival request competes for attention without advancing dinner.",
    "Give two parties the same table label. Hand off one tray after step one. Finish the rival task. Verify both orders retain their own dish, step and review."),
    ("Call for help at the deadline","Manager",
    "On Manager duty, select an open ticket and use Call for help. For 20 seconds a free teammate can preview it and choose Start cover. A claim clears the request. The lineup drill teaches station roles separately.",
    "Two helpers respond together. One claim wins. The other helper stays free. Neither the deadline nor the other station’s current step changes.")]:
    y=heading(44,y,title,owner)
    y=para(44,y,detail,524,11.8)+10
    y=check(y,test)+18
y=para(44,y,"Research and test cases    /    docs/design/RESTAURANT_FLOW.md links the receiving, table service, sanitation and closing sources to each proposal.",524,11.4,"Bold",green)
end(y)
for title,shot,intro,parts,fixture in [
    ("Set the menu","career-menu-full","The owner can set the menu before opening. The owner or the Chef on duty can change it during service. Seated parties keep their original orders.",[
    ("Reach","Drop the burger to see which budgets still fit. Value cuts $2 per guest for 15% more weight in the regional draw. Premium adds $3. Higher ratings attract bigger orders."),
    ("Risk","Compare the average check with ingredient costs. Butter-basted steak adds $8, the onion steak duo $25. Supplies cost 80% of the extras. Earn the upgrade sale with 70+ and no misses. Watch the separate table clock.")],
    "Two onion steak duos cost $40 in supplies. Two clean plates earn $50. Losing one sale changes the net from +$10 to −$15. Changing tomorrow’s menu cannot change today’s seated orders."),
    ("When a table goes wrong","career-recovery","A table gives up to two points of praise per ticket. Meal waits follow the curve on page 100. A manager can protect the review before the guests leave.",[
    ("One consequence per mistake","Use the largest loss from poor quality, misses or delay. Multiply it by 1.5 for orders from $8 or 2 from $18. Round up and cap at 18. Praise caps at four per dimension. Use the examples in docs/design/SERVICE_RECOVERY.md."),
    ("One offer per party","Preview an apology, a house credit or a partial comp. Restore up to half of one net loss, rounded down. Confirm before debiting the treasury. The offer never restores a lost sale.")],
    "Outside rush hours 3.0 drops 4.00 to 3.85 and 5.0 raises it to 4.05. One $30 comp can erase the $26.31 operating surplus in the worked 36-cover example."),
    ("Compete as a guest","career-pair","Pick a request, intensity and target. If doubles are enabled, spend both slots on two new specials or tastings. Staff earn each sale separately.",[
    ("Test of execution","Base windows are 9, 7 and 5 seconds for Light, Focused and Expert. Subtract 0.75 seconds at $8 or 1.5 at $18. Price uses the base order, excluding the visitor’s markup. The minimum is 3.5 seconds."),
    ("Review at checkout","Wait for all additional requests. Start all five dimensions at the mean of completed ticket scores divided by 20, bounded to 1–4.8. Add the party’s evidence. A successful defense pays the worker separately.")],
    "Two Expert tastings cost $120. The Chef gets 3.5 seconds per step. The house can earn $50 on $40 of supplies. The $70 markup adds no review penalty."),
    ("Repeat orders and table calls","career-reorder","The guest can order another round after the greeting. Each delivery reopens ordering until the check. High-touch NPCs ask for a second helping after their first meal.",[
    ("Who notices first?","Each worker rolls 1–100 once per call. Reveal the call when seconds waiting plus 20 per Read the Table rank reaches the roll. A glance becomes a search for service at 40 seconds, a wave at 80 and an overdue call at 120."),
    ("Who answers?","Any worker can cover. A visit to the table or an explicit claim stops the wait. The kitchen gets one job per plate. Inspect once, then deliver. Payment waits for delivery. The guest pays $8 per extra House plate or special, $25 per tasting.")],
    "Answer at 122.9 seconds and finish intake cleanly. Record a four-point service loss. A handoff cannot reset the wait. A clean plate can still sell.")]:
    page("Service economics",title,"Career",0)
    y=para(44,111,intro,524,12.4,"Bold",green)+12
    y=photo(shot,44,y,524,295)+20
    for name,detail in parts:
        txt(44,y,name,"Bold",12.3,green)
        y=para(44,y+8,detail,524,11.6)+18
    end(check(y+2,fixture))
page("Service timing","Read the kitchen","Career",0)
y=para(44,111,"A new Cook judges the dish against a sample. Training helps the worker notice a change as it happens. Everyone faces the same target for a given plate.",524,12.4,"Bold",green)+14
for label,shot,info in [
    ("Learning the station","career-pan-start","Choose Start grilling. Drag the cut sideways to 90° for crossed marks. Tap it or press F to check. Flip now when it matches the example."),
    ("Recognizing doneness","career-pan-cue","Pan Sense and Doneness Read combine up to rank three. Notice chances are 0%, 45%, 75% and 100%. Each rank gives a one-second lead on a House steak. A cue identifies the pan and table.")]:
    txt(44,y+12,label,"Bold",12.3,green)
    photo(shot,44,y+24,302,146)
    para(362,y+26,info,206,11.4)
    y+=185
txt(44,y+12,"Watching the queue","Bold",12.3,green)
y=para(44,y+23,"Cook training or the Chef’s Ticket Watch can warn of a ticket deadline. Allow six seconds per rank minus a fixed offset under five seconds. At rank zero, show no warning. The timer for a paid challenge step is separate from food readiness.",524,11.6)+17
end(check(y,"Hand off a ticket before the pan starts. Preserve the target and apply the new worker’s skills. Once a pan heats, stepping away keeps its original clock and sensing roll."))
page("Service timing","Check in person or step away","Career",0)
y=para(44,111,"A worker can always go and look. Training saves the walk when an early cue reaches them at another station.",524,12.4,"Bold",green)+14
for label,shot,info in [
    ("Check a table","career-check","Click a table or use WASD and press F nearby. The first worker to reach a waiting guest stops the response clock. The order stays open for anyone to take."),
    ("Work two tickets","career-pan-cue","Select Step away or press Esc after starting a pan. Pick another ticket. The pan keeps cooking at exactly the same rate. In this example the cook senses Pan 2 while preparing another dish."),
    ("Return to Kitchen","career-pan-turn","Visit the stove to inspect your pans and ticket times. The reading lasts seven seconds. Press F to check again. Turning judges the selected pan at that instant, even if the last reading said it was ready.")]:
    txt(44,y+12,label,"Bold",12.3,green)
    photo(shot,44,y+23,264,149)
    para(324,y+26,info,244,11.4)
    y+=183
end(y)
page("Service timing","Shared burners","Career",0)
y=para(44,111,"Two cooks share one six-burner range. If Maya has four pans on, the team can start two more. Walking away frees the cook and keeps the burner occupied.",524,12.4,"Bold",green)+10
y=photo("career-pan-shared",44,y,524,295)+16
for name,detail in [
    ("Read the board","Choose a cut to switch. Each pan keeps its angle, heat and burner. Only its cook gets cues. Pick an open ticket to start another dish. See page 80 for cut thickness."),
    ("Score by the server clock","For a target of 1,500 and tolerance of 250, normal heat enters the good window at 10 seconds and leaves it at 14. The pan burns at 16.4 seconds. Paid and rival challenges keep the deadline that began with the step."),
    ("Carry the mistake forward","A burn, expiry or abandonment costs the step, scoring 5 out of 100. A miss can lose the sale and lower the review. Reopen unfinished work for the crew. A failed final step earns no XP or pay.")]:
    txt(44,y,name,"Bold",12.1,green)
    y=para(44,y+7,detail,524,11.3)+16
end(check(y,"Split six pans across two cooks. Reject a seventh pan. Turn one, start its replacement and check that the five other clocks stay unchanged."))
page("Client options","Graphics and display","Career",0)
y=para(44,111,"Open Options at the title, Graphics in the creator, or Graphics & display at home. Compare settings on a live room or keep the character in view.",524,12.4,"Bold",green)+10
y=photo("career-lighting-High",44,y,524,295)+16
for name,detail in [
    ("Quality","Performance renders at 75%. Balanced uses native resolution and 2× MSAA. High adds 4× MSAA, local shadows and contact rays. Ultra renders at 150% on each axis with more detailed shadows."),
    ("Appearance","Pick ink width, cel shading and rim light. Presets leave these choices intact. Reset appearance restores fine outlines, classic shading and soft rim light. Each reset affects only the active tab."),
    ("Display","Windowed allows a choice of resolution. Fullscreen and Windowed fullscreen use the desktop resolution. Frame limit and VSync persist independently of the preset. All choices save on this machine.")]:
    txt(44,y,name,"Bold",12.1,green)
    y=para(44,y+7,detail,524,11.3)+16
end(check(y,"At 3840 × 2160 change High to Ultra. The creator draws 5760 × 3240 pixels. Clicking the same visible thumbnail still selects the same build."))
for title,shot,intro,parts,fixture in [
    ("Who clicked first?","career-network","Two employees want the same ticket. Show both players the first step immediately. The bar tracks confirmation while play continues.",[
    ("Collect one second of inputs","At sign-in, estimate server time using the midpoint of the round trip. Timestamp each action on the local monotonic clock. Send up to 32 inputs together at each whole server second. Leave later clicks for the next batch."),
    ("Decide each contest","Allow 150 ms for transit. Bound timestamps, merge actions across the shift and apply the earliest valid click first. Exact ties keep arrival order. Reject only the lost ticket’s steps. Late packets cannot undo a settled claim."),
    ("Keep moving","Send collision with the room. Sample controls at 60 Hz and bundle runs of the same direction. Apply the same collision and speed limits on the host. Replay only movement after the last confirmed frame.")],
    "A clicks at 120 ms, B at 165 ms. B’s packet arrives first. A wins. B wins a second ticket at 260 ms ahead of A at 290 ms. A late replay grants no second payout."),
    ("One wallet, separate workers","career-characters","Give a fresh account $10,000. On return, choose a worker or start a new one with the remaining account balance.",[
    ("Confirm once","Choose a name, look, role, five stat points, one skill point, commute and gear locally. Save the whole draft from Starting gear. A failed validation or cancelled checkout leaves the previous roster and wallet intact."),
    ("Choose a commute","Show two budget, two midrange and two premium cars. Walk for free. The $2,800 city car costs $437.50 monthly. Lock in 1% personal XP per Form and Function point for the first hour from clock-in. Rejoining cannot restart it."),
    ("Switch workers","Keep skills, car, jobs and equipment per character. Credit pay to the account. At month-end prorate each item by time owned. Prevent switches during service. A restart on a multi-character account preserves the wallet.")],
    "Spend $2,800 on the first character’s car. Start a second character with $7,200, then choose Walk. The first character still owns the car and both see $7,200."),
    ("Build from the lot","career-studio-overview","Keep the restaurant and parking visible in the same 3D view. Show the footprint, cost and any conflict before charging the owner.",[
    ("Extend an edge","Drag the east or south arrow up to six metres. Snap in half-metre steps. Release to buy the full extension. Reject overlap with another bay, obstacle or lot boundary. Keep the new doorway clear on both sides."),
    ("Paint and place","Drag a floor rectangle or draw walls along grid lines. Charge once for changed cells. Search by item, category or tier. Click or drag a card to place. Press R to rotate or Esc to cancel."),
    ("Mark parking","Select a space for a $48 standard or $85 accessible bay. Preserve existing equipment until removal. Require the vehicle to leave before unmarking its bay. Keep wheel stops out of the placement flow.")],
    "Block one cell of an extension. Reject the entire quote and leave the treasury untouched. Clear the obstruction, retry and walk through the generated door."),
    ("Learn the house menu","career-menu-school","Pair a main and drink, then choose a station. The first drill reserves one real table until Back to shift. Service continues at the other tables.",[
    ("Take the order","Take the drink order. Confirm the main and side. Slice tomato for a burger. Turn and flip the patty. Baste steak three times and stir the onions for the duo."),
    ("Prepare the plate","Match the grill sample. Drag each main, side and garnish to its plate. My scores combines that plate’s cooking mean and the Chef’s plating mean for its course, equally."),
    ("Pour and deliver","Plain soda takes one pour. The Sunset cocktail needs three precise measures. Load only the cooked plates for this course. Add deferred drinks when needed.")],
    "Retry a drill with the same request ID. Verify one table, no debit and no live ticket. Only a full passing sequence earns the rested refill."),
    ("Shift and hourly offers","career-recap","One scored step earns a shop discount. Each full hour worked adds a separate opportunity. A two-hour shift can yield three purchases.",[
    ("Guarantee a discount","Draw a random eligible item for the first duty worked. Take 35% off green or 25% off blue. Count actual time across visits. Exclude breaks. At scheduled close allow up to one minute to connect."),
    ("Roll once per hour","Average scored actions and round down. Servers use tips instead. Each point above 85 adds 1% Epic. Each point above 95 also adds 1% Legendary. The remaining chance always gives a blue item at 25% off."),
    ("Decide separately","Buy or pass on each card. Close the panel to return later from home. Rejoining the same service preserves its offers. The next qualifying shift replaces pending offers. A spare costs upkeep without stacking bonuses.")],
    "At quality 94, give each hour a 9% purple and 91% blue chance. Buy one blue item and pass on the discount. Verify exactly one debit.")]:
    page("Career systems",title,"Playable",0)
    y=para(44,111,intro,524,12.4,"Bold",green)+10
    y=photo(shot,44,y,524,295)+15
    for name,detail in parts:
        txt(44,y,name,"Bold",12,green)
        y=para(44,y+6,detail,524,11.2)+15
    end(check(y,fixture))

page("Career systems","Limited editions","Playable",0)
y=para(44,112,"Equip two different pieces of a purple set or wear one orange item. Each effect checks the work you perform, even when you cover another station.",524,12.4,"Bold",green)+17
bounds=[52,120,277,433]
widths=[60,147,148,126]
y=row(y,["Grade","Set or item","General effect","Work bonus"],bounds,widths,1)
exclusive=[item for item in kits if item.get("edition")]
groups={}
for item in exclusive:
    groups.setdefault(item["edition"].get("setId") or item["id"],[]).append(item)
assert len(exclusive)==35 and len(groups)==14
names={"rush":"Dinner rush","miss":"Recover a miss","final":"Finishing steps","house":"Non-table work",
       "guest":"Table orders","drinks":"Drinks","cleaning":"Cleaning","opening":"Controlled starts",
       "success":"Minigame success","heat":"Hot food timing","first":"Opening steps","late":"Recover lateness",
       "guests":"Guest service","tables":"Seating and resets","plates":"Handling plates",
       "kitchen":"Kitchen","team":"Team coordination","money":"Budget and bills"}
def effect(data):
    if data["trigger"]=="miss":return "Recover up to %d on a miss"%data["amount"]
    if data["trigger"]=="late":return "Recover up to %d if late"%data["amount"]
    return "+%d  "%data["amount"]+names[data["trigger"]]
for i,items in enumerate(groups.values()):
    item=items[0]
    edition=item["edition"]
    epic=item["rarity"]=="purple"
    assert len(items)==(4 if epic else 1)
    y=row(y,["Epic" if epic else "Legendary",edition.get("setName") or item["name"],
        effect(edition["generalEffect"]),effect(edition["roleEffect"])],bounds,widths,2 if (i//2)%2 else 0)
    rect(110,y-19,4,12,"#80489E" if epic else "#CB5D10",1)
y=para(44,y+17,"Each purple piece adds 22 gear rating. Each orange item adds 30. The table lists quality bonuses. Apply each set once and cap the combined bonus at eight. Recovery can only restore quality actually lost. Stored spares still cost monthly upkeep.",524,11.7)+14
end(check(y,"Wear Turbine Shoes to wash plates. Expect +4 for cleaning and +3 for handling plates. Deliver a plate to a table and expect only +3. Change the worker’s class and repeat."))
for title,shot,intro,parts,fixture in [
    ("Compete for tips","career-loot-spare","Servers compete for the highest tip total. Claiming a ticket alone earns nothing. The worker who performed the most service steps wins the table.",[
    ("Settle the table","Count human steps on completed Server tickets. Break ties by total step score, then earliest service. Pay one tip on departure. Walkouts, NPCs and the visitor’s own account receive nothing."),
    ("Price the tip","Each diner adds the regional base price adjusted for house pricing. Include sold extras and exclude challenge fees. Weight stars 75% service and 25% food. Each star above one pays 5%. Round to whole percent and cap at 20."),
    ("Read the example","When at least half your steps are on Server duty, each $9 in tips earns a point up to 100. Use total tips for the first hour, then average tips per hour worked. Here $882 in one hour earns 98 points and a 3% Legendary chance.")],
    "For two guests at demand 86, $8 in extras and four stars each for food and service, charge a $60.92 check. Credit the winning server $9.14 once."),
    ("Shop off the clock","career-world-shop","Open Shop to buy ordinary work gear. Open World shop to compete for a limited daily item. Both use shared account cash.",[
    ("One world, one supply","At New York midnight rotate to a new item. Offer 10 Epic or 3 Legendary copies worldwide. Cycle through 28 personal pieces over 28 dates. Every fourth offer is Legendary. Show time and remaining units."),
    ("One per account","Verify offer ID, stock, shift status, wallet and account limit in the purchase transaction. Credit the selected character. A character switch cannot bypass the limit. Leave a worker’s hourly offers intact."),
    ("Confirm the purchase","Refresh the quote when availability changes. A successful receipt opens Work gear. A duplicate adds one spare. The regular shop cannot grant the daily item. The next date uses a fresh supply.")],
    "Five accounts try to buy the last three Legendary copies. Exactly three succeed. Retry a winning receipt after sellout. Verify one debit and one item for that account.")]:
    page("Career systems",title,"Playable",0)
    y=para(44,111,intro,524,12.4,"Bold",green)+10
    y=photo(shot,44,y,524,295)+15
    for name,detail in parts:
        txt(44,y,name,"Bold",12,green)
        y=para(44,y+6,detail,524,11.2)+15
    end(check(y,fixture))
page("S13    /    S14    /    Career","Choose the local service window","Balance",0)
y=para(44,115,"Pick the region and hour before the crew clocks in. A quiet service gives more weight to each review. Dinner favors cash, quick decisions and turnover.",524,13,"Bold",green)+19
col=[54,194,392]
widths=[124,181,165]
for i,fields in enumerate([
    ["Local clock","Focused service","Dinner rush"],
    ["Party arrives","Before 17:00 or from 20:00","17:00 through 19:59"],
    ["Regional draw","Every 12 seconds","Every 6 seconds"],
    ["Pool per 5 minutes","24 + floor(0.6 × demand)","Normal × 1.35, rounded"],
    ["NPC patience","Normal for that guest","85% of normal"],
    ["Correct, on time","+2 per visual table step","Normal score"],
    ["Base sales","Normal check","+5% for dinner guests"],
    ["Table ticket pay","Normal rate","+10% for the worker"],
    ["Reputation","5% gain or 15% loss","3.33% gain or 10% loss"]]):
    y=row(y,fields,col,widths,1 if i==0 else 2 if i%2==0 else 0)
y=para(44,y+14,"Move reputation by the listed fraction of the gap between the current rating and the review. A poor review carries triple weight in either window. A table keeps its arrival terms through dessert. The accounting calendar stays on New York time.",524,11.6)+15
y=heading(44,y,"Can the crew pay the bills?","One hour")
y=para(44,y,"Mid-Atlantic starter, demand 86, costs 79, supply pressure 29.67 and $45.93 for cleaning. Exclude upgrades, extras, overtime and incidents. Track monthly upkeep separately.",524,11.6)+10
for i,fields in enumerate([["Guests needed","Focused service","Dinner rush"],["Quality 80","38 to cover operating costs","35 to cover operating costs"],["With $250 principal","151 at quality 80","67 at quality 80"]]):
    y=row(y,fields,col,widths,1 if i==0 else 2 if i==2 else 0)
end(check(y+14,"At quality 90 both can cover principal by 60 guests. For a mixed service with two of eight guests arriving during dinner, add $1.25 to $100 in base sales."))
page("Career systems","Prep and training shifts","Playable",0)
y=para(44,111,"The first five minutes of a new work shift belong to the crew. Borrow tools, check the roster and try a station before guests arrive.",524,12.4,"Bold",green)+10
y=photo("career-training-service",44,y,524,295)+15
for name,detail in [
    ("Before the doors open","The server admits guests at minute five. During prep the owner or an on-duty manager can confirm Training only on a one-hour booking. NPC employers give the first worker the same prep period."),
    ("Give up an hour of sales","Once per restaurant per New York calendar month, keep the doors shut for that hour. Use the start date. Charge normal overhead. No guests, tips, tickets, sales or loot."),
    ("Double one level of character XP","Each worker’s first passing drill per shift refills rested XP to 1,000. Match base ticket XP until empty. Carry the balance forward. Skill XP, role XP, commute and defense bonuses stay unchanged.")]:
    txt(44,y,name,"Bold",12,green)
    y=para(44,y+6,detail,524,11.2)+15
end(check(y,"Confirm at 4:59, reconnect and verify the doors stay closed. Reject a new declaration at 5:00. With 7 rested XP, a 20 XP ticket and 2 commute XP pay 29 character XP."))
page("Service timing","Read a cut and wind the timer","Playable",0)
y=para(44,111,"Serve the finish on the ticket. The clock is optional. A cook can read the food by eye or press F at the stove to check it.",524,12.4,"Bold",green)+10
y=photo("career-pan-focus",44,y,524,295)+15
for name,detail in [
    ("Read the order","Live beef orders run from rare to well done. Show the usual time for that finish. Select a pile in the drawer before heating. Each pan takes one cut and keeps it while you switch pans. Practice uses standard medium cuts."),
    ("Choose when to come back","A piece 12% thicker needs 12% more time. Watch juices, crossed marks, browning and smoke against the sample. A thicker piece needs longer to look the same. A timer cannot turn food or stop a burn."),
    ("Share one alarm","A working Premium or Iconic range or griddle includes one. Otherwise buy one in the closet for $59 plus $1.18 monthly upkeep. Hold and drag up or down for just over two seconds. Release to start. The crew hears it across the floor.")]:
    txt(44,y,name,"Bold",12,green)
    y=para(44,y+6,detail,524,11.2)+15
end(check(y,"At an eight-second standard, a 12% thinner steak peaks at 7.04 seconds. Confirm the timer stays idle. Wind it to 60:00 and back to 00:04. Switch pans and check that it rings once."))
page("Career systems","Order and select protein","Playable",0)
y=para(44,111,"Owners and chefs buy ready portions or whole cuts with restaurant funds. Choose Kitchen stock on the Career screen or open it from Edit menu during a shift.",524,12.4,"Bold",green)+10
for label,shot,info in [
    ("Place a mixed order","career-stock-whole","Ready patties cost $1.25, steaks $3.50 and medallions $5.50. Five ready pieces of one type cover all five thicknesses. Each whole package counts as five toward the 500-portion limit. The first order arrives instantly."),
    ("Balance cost and urgency","career-stock-whole-tracking","Reorders arrive after 24 real hours with free shipping, four hours for $15 or one hour for $35. Charge once at checkout. Keep goods in transit out of the drawer. Apply the prepaid food cost at closing."),
    ("Pick a pile","career-protein-drawer","Choose a piece at standard thickness, 6% or 12% thinner, or 6% or 12% thicker. Starting heat spends one portion. A double needs two pans. Switching pans spends nothing. A burn consumes the cut. Practice keeps its own supply.")]:
    txt(44,y+12,label,"Bold",12.3,green)
    photo(shot,44,y+21,252,141)
    para(310,y+22,info,258,11.4)
    y+=174
end(check(y,"Two cooks pick the last thin steak. Only the first accepted start consumes it. The other cook can choose a different pile. Confirm the failed start occupies no burner."))
page("Kitchen prep","Portion a whole cut","Playable",0)
y=para(44,111,"A $14 strip loin replaces $17.50 of ready steaks. The crew saves 20% but has to make time for prep before those steaks can go on the grill.",524,12.4,"Bold",green)+10
y=photo("career-portion-result",44,y,524,295)+15
for name,detail in [
    ("Buy for the crew you have","A ground beef roll costs $5, a strip loin $14 and a tenderloin $22. Each makes five portions. Keep ready stock for the rush. Only prepared pieces count toward new orders after the opening purchase."),
    ("Make four swipes","During prep or service, open Prep ahead and choose Portion meat. Any employee can cover. Swipe across each guide in either direction. The fourth valid swipe spends one package, fills the drawer and awards 10 Mise en Place XP."),
    ("Read the five widths","An early cut makes the first piece thinner and leaves more for its neighbor. Fit all four boundaries together, keeping the total width fixed. Even cuts give the grill cook a consistent rhythm. Unused hand cuts expire after 90 real minutes.")]:
    txt(44,y,name,"Bold",12,green)
    y=para(44,y+6,detail,524,11.2)+15
end(check(y,"Swipe at 176, 400, 600 and 812 on a 1,000-unit board. Expect 90% accuracy and widths of −12%, +12%, standard, +6% and −6%. Starting the thinnest steak leaves four other pieces."))
for title,shot,intro,parts,fixture in [
    ("Prep for the rush","career-portion-prepared","A $1 tomato pack yields up to five portions. Five ready portions cost $1.25. Cutting more than you can sell erases the saving.",[
    ("Buy whole or ready","Order tomato, basil, onion and cheese under Kitchen stock. Open Prep ahead during prep or service. Swipe three guides. At 85 quality, stock five portions. At 65, stock four. A lower passing score yields three."),
    ("Let the order pull stock","At each course and reorder, use the earliest expiring servings first. Slice only missing ingredients. A fully stocked order goes straight to cooking. Credit the ready price for paid ingredients once at settlement."),
    ("Watch the next expiry","Unopened packs keep. After prep or scheduled delivery, basil lasts 20 real minutes, tomato 30, onion 45 and cheese 60. The clock continues offline. Count trim and expired servings as waste. Never bill the same purchase twice.")],
    "Use one tomato and two basil portions for two steaks. Slice only tomato. Credit 40 cents to the first plate and 15 to the second. Reconnect and verify the trays stay empty."),
    ("Clock in and cover","career-gear-cover","Your job decides the XP bonus. The task decides which equipment effects apply. A Host can earn a kitchen bonus by helping with prep.",[
    ("Pick a job","Choose a duty at clock-in. Pay 10% extra character XP for matching work. Save fractional XP across shifts. Calculate this on base XP before commute, competition or rested XP. Skill XP stays with the activity."),
    ("Equip a pair","Save two different On the Line pieces together. A successful prep minigame grants +3 quality for success and +2 for kitchen work. Wearing all four pieces triggers the pair once. A spare in the bag adds nothing."),
    ("Cover another station","Tasting Flight helps at the pass, on tray delivery and in the dish pit. Each orange item has its own two effects. Check both independently on every action. Use the outfit worn for this shift.")],
    "Give a Cook and a Host equally accurate prep work worth 10 base XP. Expect 11 character XP for the Cook and 10 for the Host. Both receive 10 Mise en Place XP and qualify for the same kitchen gear effects."),
    ["Recognize a matching set","career-rare-lineup","Each of the seven sets has a distinct uniform, emblem and tool. Look for a cuff to recognize a working pair.",[["Keep the uniform personal","Find shirts, shoes and emblems through shift offers or the World shop. The pen clipped to a shirt is decorative. Standalone pens still use their own equipment slot."],
      ["Buy the shared tool","Spend restaurant funds in Closet as owner or on-duty Manager. One copy fits one borrower. Returning it, switching loans or leaving duty releases that copy."],
      ["Check the cuffs","Any two matching pieces activate the pair and one cuff. Four give two cuffs and one bonus. Two different pairs show both colors. Each orange pair of shoes works alone."]],"Equip the High Tide Clogs and borrow the High Tide Sprayer. Verify a cuff appears. Return the tool and check the cuff, active bonus and house availability."],
    ["Examine a teammate","career-social-examine","See how someone built their outfit or ask for help without leaving the shift. Right-click the player on the floor or choose People.",[["Follow the item","Choose Examine and select a piece. Rotate the model. Show the wearer’s current outfit, loan and active set. Keep their account balance and stored items private."],
      ["Ask for cover","Message another player in this shift. Keep the latest 30 messages per viewer until the shift closes. The message limit is 240 characters. Work can continue during a conversation."],
      ["Control contact","Mute blocks private messages between both characters. It persists across shifts. Unmute from the same menu. Work, equipment inspection and access to the floor stay available."]],"Use three accounts. Send a private message between two of them. Verify the third receives no message. Mute, retry, then unmute and reply. Check the next shift opens with an empty inbox."],
    ["Stock the first service","career-stock-basket","A new restaurant starts with empty drawers. The first purchase arrives immediately. The next delivery takes at least one hour.",[["Save the menu first","Choose Fill cart for opening to split 120 sealed portions among the mains. The mix follows local demand at the saved price. Edit it and select Place order to spend restaurant funds."],
      ["Protect open orders","Count portions held for guests before seating anyone else. A double holds two portions. A repeat order needs another free portion. The cook chooses the actual cut at the grill."],
      ["Plan for a rush","If the grill is using stock too quickly, the shift bar estimates minutes left. Slice whole cuts or limit seating. With no free mains, finish current tables and stop new arrivals."]],"Save a burger-only menu. Fill the cart and verify 120 patties at $150. Clear it and confirm nothing was charged. Buy the portions and seat the first party."],
    ["From the host to the check","career-table-service","The table stays with the party. Run the drinks first, hand off the main, then return after the guests have had time to eat.",[["Seat and serve","Sweep menus to the seats at the assigned table. Serve the actual drink and carry prepared plates from the pass. Extra courses delay the first check-back."],
      ["Use the gap","Allow eight seconds for first bites and twelve more after check-back before clearing. During dinner rush use five and eight. Guests can still call for another order."],
      ["Finish the meal","Bring the requested item to its seat. Clear the plate or box leftovers. Leave a drink the diner wants. Split the check using the same bill that determines the eventual tip."]],"Deliver a final course at lunch. Verify the check-back is unavailable for eight seconds. Take another order while the table eats. The original table must stay open through delivery."],
    ["Set the last seating","career-stock-shift-plan","Owner decisions affect what the crew can finish. Use Shift plan to compare sales with costs, loan payments and projected closing cash.",[
      ["Read the estimate","The estimate includes the full booking and ingredients already bought. Check ready portions before taking another wave of orders. A packed room can exhaust stock before the next delivery."],
      ["Stop or keep selling","Choose two minutes, five minutes or no automatic stop. The cutoff pauses new arrivals once. Seated guests keep their orders. Reopen manually if the team catches up."],
      ["Earn Owner progress","The proprietor must work at least half the booking on Owner duty and finish a profitable service with paying guests. Changing settings earns no loot. A completed step on a real job can qualify."]],
      "Schedule a two-minute cutoff on a one-hour dinner. At 58 minutes, refuse a new arrival. Finish a seated guest. Reopen and verify the next tick leaves admissions open."],
    ["Share the floor","career-service-leads","A Host suggestion helps two Servers divide new arrivals. Either can take a greeting or help finish a table.",[
      ["Take the first step","The first valid click wins the ticket. The Host suggestion reserves nothing. A coworker who loses the race gets feedback without a failed step."],
      ["Track the lead","A tip lead follows completed service work. Taking a ticket and returning it earns no credit. Someone else can bring a drink or run hot food while the lead helps another table."],
      ["Help during a lull","A free worker can preview a single offer. It comes from the tickets that worker can see. A hidden request or unobserved pan stays hidden."]],
      "Have two Servers request the same greeting in one tick. Give the second Server more completed steps at that table. At departure, check for a single private tip receipt."],
    ["Choose a dish load","career-dish-choice","Tableware stays with diners until someone clears it. Cooking sends pans separately. Look at the mix before picking up a load.",[
      ["Read the incoming count","Tableware still in use forecasts the next load. Clearing a table transfers it to the pit once. Cooks can already be waiting on pans."],
      ["Choose the method","Quick rack handles tableware in two rounds. Scrub starts with pans and can finish the rest of a mixed load. The team can split a large backlog. Empty jobs disappear."],
      ["Decide who stays","At last call compare the relief cost with paying everyone who stays. Scrubbing has no hard deadline. A backlog can slow the kitchen and keep the shift open."]],
      "Start with three pans and eight pieces of tableware. Rack the eight. Check that the three pans still need scrubbing. Repeat with a strong scrub first and verify one load can clear all eleven."],
    ["Handle a surprise inspection","career-inspector","Failing an inspection halves appeal for 24 hours. Nearby restaurants can win those customers. Pass with diners present to recover early.",[
      ["Work on the cause","Prep, grill, pass, drinks, dishes, greetings, floor traffic and chairs accumulate dirt separately. One wipe clears a whole work area. Paid cleaning removes 80% of remaining dirt per area. The rest carries over."],
      ["Read the visit","Inspectors walk up to three stops. They record heavy buildup on arrival. Spills, faults and overflowing trash get a 30-second grace period."],
      ["Read the bill","Pay $0.30 per furniture workload point at close, up to $150 before inspection. Findings add 50%. A clean visit saves 25% with diners present. An empty, clean room keeps the prior adjustment."]],
      "Leave the prep counter heavily soiled. Inspect, then wipe it. Verify the room improves and the finding stays on the bill. Complete another clean inspection and check the updated estimate."],
    ["Seats and guest expectations","career-chairs","Clearing the table handles the dishes. A chair can still have crumbs when the next guest sits down.",[
      ["Choose a gap","Use Sanitation to preview an area. A preview leaves seats available. Starting a chair wipe holds that table until release or completion. Nobody can scrub occupied seats."],
      ["Roll once per diner","NPC guests have private expectations. Random variation accounts for 80% of the range and spending power for up to 20%. More critical guests notice dirt more often and weigh unresolved faults more heavily."],
      ["Give the Manager a chance","If anyone notices, record one complaint for the party. Include it in Guest care and the review. Visiting players get performance-based results."]],
      "Give two guests identical chairs and different attention rolls. Verify at most one complaint per party. Reconnect and check that the game keeps the result. Repeat after cleaning and expect no complaint."],
    ["Friends and food critics","career-guest-report","Critics look like ordinary diners through payment. When a review posts, open Room check to see the table, stars and rating change.",[
      ["Win over a critic","Critics take 2% of NPC bookings. Food counts for 60% of their review. At 4.2 stars or above, add 0.20 reputation above the better of the old and new ratings. Add 0.13 during dinner. Cap at five."],
      ["Earn repeat visits","Friends start at 1%. Each extraordinarily happy regular or critic adds 0.1 percentage points, up to 10%. A 4.7-star review qualifies everyone. At 4.4, only diners with the lowest expectations qualify."],
      ["Catch a break","A friend orders a real meal, tips 30%, leaves at least 4.5 stars and creates no mess. Friends cannot raise their own odds."]],
      "Reconnect during payment. Verify the critic has ordinary clothes and tickets. Finish the visit and check the review names the original table. Reconnect again and check the rating only moved once."],
    ["Pass time and remakes","career-pass-progress","The table cares how long it waited. Each plate also loses quality while it waits for the rest of the order. The pass shows both risks.",[
      ["Read the recipe card","Aim for 8 minutes for the starter and 15 minutes for the main. An extra order gets its own target. Temperature depends on how long the plate has been waiting since it came off the heat."],
      ["Coordinate the pans","The first twelve seconds off heat are free. A plate then loses up to 30 quality points over twice its cooking time. Hover to see each plate. Use the oldest time to decide what to carry first."],
      ["Handle a return","Guest standards, cooking time and execution set the threshold. Only exceptionally demanding guests return good food quickly. Replace only the returned plate once, using unreserved stock. Keep the original order time."]],
      "Hold two burgers for 17 seconds. Give one diner high standards. Verify that only one patty is replaced, the extra wait counts once and the party gets one check and one review."],
    ["Working owners and managers","career-manager-call","An owner can take a floor job while running the business. A Manager can call for help with a live ticket without moving anybody off their station.",[
      ["Pick a duty","Choose an open job or stay at the desk. Working the floor keeps control of the menu, purchases and seating. Matching tasks earn 10% extra character XP. The owner milestone counts time across jobs."],
      ["Ask for cover","Highlight a waiting ticket and choose Call for help. A teammate can preview and accept for 20 seconds. Cancel or redirect the call when another table needs help. The first valid claim wins."],
      ["Protect the till","Guest care offers a free apology, a $12 house credit and a $30 partial comp. Each table gets one recovery. Reject the purchase if its effect changed or a cheaper choice would help just as much."]],
      "Have the owner work Cook. Request help at the door. Change the complaint while the Manager previews a credit. Verify the old offer spends nothing and a fresh confirmation charges the house once."],
    ["First day at an NPC shop","career-district-jobs","Choose a building on the district map. An NPC employer posts one or two jobs. After each hire, that opening disappears.",[
      ["Take the posted job","Look for Server, Cook, Dishwasher or Host / Busser. If someone beats you to a job, refresh the vacancies. A player-owned house can assign any available employee duty."],
      ["Earn a promotion","Earn 200 job XP here and average 80% quality over the latest ten matching tickets. Use all available tickets if fewer than ten. Cover still helps the team. Only work on your hired duty counts toward promotion."],
      ["Change stations","Once promoted, clock in to any available employee duty here, including Chef and Manager. A new employer keeps its own record. Quitting and rejoining the same shop preserves your progress."]],
      "Apply for a filled job. Verify no hire. Take an open job. Reach 200 job XP at 79% quality. Stay locked until the average reaches 80%. Change duties and verify the promotion sticks."],
    ["A crew that can cover","career-npc-prep","Starting work in an idle restaurant gives the crew a full booking. The first five minutes belong to prep. Guests wait outside until the doors open.",[
      ["Watch the door","Two diners line up first. Three more arrive at minute three. The groups can enter at 5:00 and 5:10 if there is room, food and demand. A new worker joining an active shift shares its clock."],
      ["Choose staffing","NPC employers always cover empty positions. Player owners can switch helpers off before service. Experienced coworkers anticipate deadlines and can manage two burners. Their quality tops out at 92%."],
      ["Compete for guests","Idle rivals near an active restaurant take a share of the district’s demand without running full shifts. An idle NPC venue can switch to live service when a visitor arrives."]],
      "Advance 13 minutes in an empty world. Check for zero active shifts. Start work and check the full hour. At 4:59 all five guests are outside. At 5:00 the first pair reaches the host."],
    ["Starter first, then main","career-recipe-target-duo","A double order for the onion steak duo ties up two burners. Serve both tomatoes together before starting the steaks.",[
      ["At the grill","Reserve the requested steaks when the party arrives. Use tomatoes for the starter. Turn them a quarter turn and flip at golden brown. Serve within 8 minutes of accepting the order."],
      ["At the table","Delivery starts a fresh 15-minute target for the main. Pull the prepared onion, cheese and basil. Sear both steaks, baste and stir. Each finished plate can cool while the other is cooking."],
      ["At checkout","Charge the $25 upgrade with each steak. The starter is included. An extra steak ordered later gets a separate target and arrives without another starter."]],
      "Serve both starters at 8:08. Confirm zero wait loss. Verify that both steaks are still reserved. Serve them 14:42 later and check for one bill and one review."],
    ["When waiting hurts","career-recipe-target-receipt","The crew has time to serve several tables. A cold plate can still disappoint a guest during the grace period.",[
      ["Allow for the walk","Give the team an extra minute or 10% of the target, whichever is longer. The starter can arrive at 9:00 and the main at 16:30 with no loss for waiting."],
      ["Watch the delay","For a standard burger, lose 1 point at 17 minutes, 3 at 22:30 and 12 at 30 minutes. Beyond twice the target, loss rises sharply to 26 at 31:30 and 40 at 33 minutes."],
      ["Record one complaint","Compare the delivery mistake with the wait loss. Apply the larger once. A remake keeps the clock. Only the increase in wait loss counts when it arrives."]],
      "Delay a burger by holding off on cooking. Deliver it fresh at 30 minutes. Expect 12 wait points lost and zero lamp loss. Repeat with a returned plate and deliver at 31:30 for 14 more points."]]:
    page("Crew and kitchen",title,"Playable",0)
    y=para(44,111,intro,524,12.4,"Bold",green)+10
    y=photo(shot,44,y,524,295)+15
    for name,detail in parts:
        txt(44,y,name,"Bold",12,green)
        y=para(44,y+6,detail,524,11.2)+15
    end(check(y,fixture))
assert not overflow,overflow
count=c.getPageNumber()-1
c.save()
print(count,"pages, 34 system contracts, 47 acceptance fixtures, 89 mapped activities",out)
