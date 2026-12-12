"""Build the design book from versioned stories, duty specifications and game packs."""
import json, re, os, math, textwrap, html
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
kits=load("role-equipment")["items"]
world=load("world")
stations=[s for s in doc("ROLE_GAMEPLAY_OPEN_SHIFTS").split("## ") if re.match(r"(?:[5-9]|10|11)\. .*duty station",s)]
drills=[s.strip().splitlines() for s in doc("design/DRILLS").split("## ")[1:]]
scenarios=[s.strip().splitlines() for s in doc("design/SERVICE").split("\n## ")[1:]]
assert len(stations)==len(roles)==7 and len(scenarios)==31
W,H=612,792
c=Canvas(str(out),pagesize=(W,H),invariant=1)
c.setTitle("Rush & Revenue Online | Game design and crew handbook")
c.setAuthor("Rush & Revenue Online")
ink="#102E32"; green="#056457"; coral="#AC4530"; cream="#FBF8F0"; sand="#E9E4D7"
gold="#FFC469"; muted="#456566"; mint="#DDEFE8"; paper="#FFFFFF"
def clean(t):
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
    txt(44,93,title,"Title",26,ink,524)
    rect(44,745,524,1,sand)
    txt(44,765,"RUSH & REVENUE    /    SERVICE DESIGN     +     ALPHA  01","Bold",9,muted)
    txt(417,765,"CONTENTS","Bold",9,green)
    c.linkRect("", "p2", (410,18,480,42),relative=0,thickness=0)
    txt(528,766,"%03d"%c.getPageNumber(),"Bold",12,ink)
def end(y):
    if y>739:overflow.append((c.getPageNumber(),int(y)))
    c.showPage()
def callout(y,s,head="CREW DRILL",w=524):
    rect(44,y,w,3,coral)
    txt(44,y+20,head,"Bold",10,coral)
    return para(44,y+28,s,w,12.3,"Bold")
def line(y,t):
    txt(44,y+13,t,"Bold",13,green)
    return y+21
overflow=[]
# Front matter and linked index
c.bookmarkPage("p1")
c.addOutlineEntry("Rush & Revenue Online","p1",0)
rect(0,0,W,H,ink)
rect(43,46,62,5,gold)
txt(43,79,"DESIGN BOOK     /     01                                 PLAYABLE ALPHA SPECIFICATION","Bold",11,gold)
txt(40,161,"Rush & Revenue","Title",51,cream)
txt(44,200,"ONLINE","Bold",22,gold)
para(44,241,"A regular crew. A difficult dinner service. A finite crowd of hungry guests.",508,22,"Story",paper,1.23)
photo("shift",0,342,612,341)
txt(44,716,"TEAM PLAY     /     RIVAL DINING     /     RESTAURANT OWNERSHIP","Bold",12,gold)
txt(44,750,"31 system stories     +     89 activities     +     47 crew drills     +     13 regional markets","Text",12,cream)
c.showPage()
page("How to use this book","Find a decision","Edition 01",0)
para(44,110,"Source describes current rules. Demo contract defines the short rehearsal. Target and proposal describe work to build. All prices and timings are balance settings.",524,12.5)
idx=34
links=[]
for role in roles:
    links.append((role["label"],idx))
    idx+=2+math.ceil(sum(a["roleId"]==role["id"] for a in acts)/2)
assert idx==95
def link(x,y,num,title):
    txt(x,y,"%03d"%num,"Bold",10,coral)
    txt(x+29,y,title,"Text",11.6,ink,220)
    c.linkRect("", "p"+str(num),(x,H-y-4,x+249,H-y+12),relative=0,thickness=0)
for n,entry in enumerate(scenarios):
    link(44 if n<22 else 314,183+(n%22)*24.5,n+3,entry[0].split(" | ")[1])
txt(314,423,"STATIONS AND LOADOUTS","Bold",10,green)
for i,(name,num) in enumerate(links):link(314,448+i*21,num,name)
txt(314,618,"WORLD ATLAS","Bold",10,green)
for i,country in enumerate(world):link(314,637+i*17,95+i,country["name"])
end(728)
pictures={2:"alpha-lobby",10:"alpha-live",15:"alpha-result",8:"crew",17:"creator",19:"market",21:"lot",22:"tabletop",23:"compare-tiers",25:"radial",26:"garage",28:"mopping"}
for n,rows in enumerate(scenarios,1):
    code,title,status=rows[0].split(" | ")
    page(code+"    /    "+status,title,"System story",0 if n in (1,9,17,25,29) else 1)
    story=rows[2].removeprefix("> ")
    rect(44,114,4,60,green)
    y=para(62,114,story,493,13.7,"Story",green,1.36)+17
    storyrows=[s for s in rows[3:] if s.strip()]
    test=storyrows.pop().removeprefix("**Check** ")
    for s in storyrows:
        if s.startswith("### "):y=line(y+4,s[4:])
        else:y=para(44,y,s,size=11.75 if n in pictures else 13.1,lead=1.27)+12
    if n in pictures and 614-y>82:
        y=photo(pictures[n],44,y,524,614-y)+8
    y=callout(max(621,y+6),test,"ACCEPTANCE    /    "+code)
    end(y)
capacity=[1,1,2,1,1,2,2]
outputs=["Service recovery, decisions and relief","Cash, maintenance and investment","Orders, guest promises and payment","Clean items, capacity and release","Approved plates, refires and pacing","Cooked components and pickup times","Tables, access and a clean reset"]
advice=[
    "The first intervention should protect a promise that another role cannot keep alone. Ask for one acknowledgement. A second order from the desk can make the bottleneck worse.",
    "Keep the cash needed to finish tonight separate from money you can invest. A house can look profitable on the floor and still fail its obligations.",
    "The same order has to make sense at the table, on the line and at the till. A modifier that lives only in your memory has already been lost.",
    "Your best predictor of a shortage is often a gap in what comes back. Ask the floor about missing stock before racing a half-empty machine.",
    "A pickup is a promise to another station. Read all components of the table before asking a fast station to start, particularly when the last item is a refire.",
    "Make the remaining usable window visible. If you are about to lose a plate, a timely warning lets the chef save the other seats.",
    "A vacant chair is only one part of a seat. Check reset status, path and section workload before promising the next party a time."
]
for i,r in enumerate(roles):
    label=r["label"]
    jobs=[a for a in acts if a["roleId"]==r["id"]]
    rows=[[clean(x) for x in s.split("|")[1:-1]] for s in stations[i].splitlines() if s.startswith("| ")][1:]
    drills_here=[s.split(" | ") for s in drills[i][1:] if s.strip()]
    assert len(jobs)==len(rows) and len(drills_here)==math.ceil(len(jobs)/2)
    page("Duty "+str(i+1)+"    /    "+r["primaryGame"],label,"Station brief",0)
    y=para(44,119,r["fantasy"],524,18,"Story",green)+19
    rect(44,y,524,73,ink)
    for x,a,b in [(59,"SEATS",capacity[i]),(128,"ACTIVITIES",len(jobs)),(228,"DELIVER TO THE CREW",outputs[i])]:
        txt(x,y+25,a,"Bold",10,gold)
        txt(x,y+49,b,"Bold",14,paper,320)
    y=para(44,y+93,advice[i],524,13.5)+20
    y=line(y,"Choose a specialization")
    for b in r["branches"]:
        txt(44,y+14,b["label"],"Bold",12.2,ink,131)
        y=max(y+34,para(188,y,b["description"],379,12.5)+12)
    y=line(y+10,"Where work originates")
    for k in range(0,len(jobs),2):
        yy=[]
        for j,a in enumerate(jobs[k:k+2]):
            x=44+j*267
            txt(x,y+12,"%02d"%(k+j+1),"Bold",10,coral)
            yy.append(para(x+21,y,a["label"],232,11.8))
        y=max(yy)+7
    end(y)
    page(label+"    /    Equipment","Packing for the shift","Source catalog")
    items=[v for v in kits if v["allowedRoleIds"]==[r["id"]]]
    y=para(44,116,"Listed costs use personal money. Level gates apply to the selected role. Consumables spend units. Modifier values describe the catalog, and individual effects still require live integration.",524,12.3)+14
    for obj in items:
        rect(44,y,524,1,sand)
        txt(44,y+20,obj["name"],"Bold",14.1,ink,323)
        txt(388,y+19,"LV %s    /    $%.2f    /    %s"%(obj["requiredRoleLevel"],obj["priceCents"]/100,obj["kind"].upper()),"Bold",10,coral,176)
        y=para(44,y+28,obj["description"],524,11.8)+3
        mods="     ".join(re.sub("([A-Z])",r" \1",k).capitalize()+" "+("%+g"%v) for k,v in obj["modifiers"].items())
        y=para(44,y,mods,524,10.7,"Bold",green)+14
    shared=[v for v in kits if len(v["allowedRoleIds"])>1 and r["id"] in v["allowedRoleIds"]]
    y=line(y+7,"Shared choices")
    y=para(44,y,"   /   ".join(v["name"]+"  $%.2f"%(v["priceCents"]/100) for v in shared),524,12)
    end(y)
    for j,(story,drill) in enumerate(drills_here):
        pair=jobs[2*j:2*j+2]
        page(label+"    /    "+str(j+1)+" of "+str(len(drills_here)),pair[0]["label"],"Station drill")
        y=para(44,116,story,524,14,"Story",green)+17
        for k,job in enumerate(pair):
            title,play,inputs,recovery=rows[j*2+k]
            a=job["label"]
            assert re.split("[ /-]",title.lower())[0]==re.split("[ /-]",a.lower())[0],(title,a)
            rect(44,y,524,32,ink)
            txt(53,y+21,a,"Bold",12.8,paper,270)
            txt(331,y+21,job["id"],"Text",10,gold,226)
            y+=41
            flow="  /  ".join(p["actions"][0].replace("-"," ").capitalize() for p in job["phases"])
            risks="  /  ".join(p["actions"][1].replace("-"," ").capitalize() for p in job["phases"])
            for key,value in [("Target play",play),("Changing inputs",inputs),("If it goes wrong",recovery),("Alpha sequence",flow),("Risk options",risks)]:
                txt(44,y+11,key,"Bold",10.8,green if key!="If it goes wrong" else coral)
                y=para(139,y,value,429,11.45,lead=1.18)+6
            txt(139,y+10,job["lane"].upper()+"   /   "+job["grammar"].upper()+"   /   PRIORITY "+str(job["priority"]),"Bold",9.5,muted)
            y+=26
        y=callout(max(y+2,606 if len(pair)>1 else 432),drill,"ACCEPTANCE    /    "+label.upper()+"    "+str(j+1))
        end(y)
for i,country in enumerate(world):
    assert c.getPageNumber()==95+i
    name,scenario=drills[-1][2+i].split(" | ")
    assert country["name"]==name
    page("World atlas    /    "+country["code"],name,"Launch markets",0 if i==0 else 1)
    y=para(44,113,scenario,524,13.2,"Story",green)+18
    for reg in country["regions"]:
        budget=24+math.floor(.6*reg["demand"])
        rect(44,y,524,31,ink)
        txt(54,y+20,reg["name"],"Bold",13,paper,210)
        txt(283,y+20,"%d GUESTS    /    %d OF %d LICENSES FREE"%(budget,reg["capacity"]-len(reg["restaurants"]),reg["capacity"]),"Bold",10.5,gold,277)
        y+=51
        txt(45,y,"Demand  %d      Operating index  %d      Equal-share estimate  %.1f guests"%(reg["demand"],reg["costIndex"],budget/(1+len(reg["restaurants"]))),"Bold",11.9)
        txt(45,y+19,"     ".join(k.capitalize()+"  "+str(v) for k,v in reg["resources"].items()),"Text",11.4,green)
        y+=40
        for h in reg["restaurants"]:
            txt(45,y,h["name"],"Bold",11.6,ink,167)
            txt(222,y,h["concept"],"Text",11.4,muted,174)
            txt(398,y,"%.1f rating    /    %d sanitation"%(h["rating"],h["sanitation"]),"Text",11.1)
            y+=18
        y+=10
    y=callout(max(626,y),"Assume one new restaurant beside all seeded rivals, identical draw and available tables. Count people per five-minute wave. In play, the crew board shows the actual shares. Resource values are initial game settings.","READ THE ESTIMATE")
    end(y)
assert c.getPageNumber()==101
assert not overflow,overflow
c.save()
print("100 pages, 31 system stories, 47 drills, 89 minigames, 7 duties, 13 regions",out)
