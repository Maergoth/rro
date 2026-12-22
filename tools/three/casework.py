"""Fitted commercial equipment, built with the supplier's shared mesh tools.
Front -Y. Local dimensions are scaled to the catalogue envelope on export.
"""
from math import atan2, pi, sin, cos, tau
from mathutils import Quaternion

COLD=("reach-in-refrigerator","upright-freezer","wine-refrigerator","blast-chiller","staff-locker")
CASEWORK=set(COLD) | {"chest-freezer","deli-display-case","ice-machine","pizza-oven",
    "hot-holding-bath","exhaust-hood","handwashing-sink","toilet","wall-mirror",
    "changing-station","air-conditioner","water-heater","water-cooler","tumble-dryer"}
INK,DARK,BRUSH,STEEL,LIGHT="202736","394658","83959e","d1dcdd","fff3d9"
GLASS,JADE,ICE,GOLD,COPPER="233d50","76d8c6","96cfdd","f8b555","ab633b"

def build(kind,index,palette,tools):
    body,accent,trim=palette
    box,cyl,disk,rod,line,part,rings,rect=tools
    tier,arc=divmod(index,2)
    edge=.033 if arc else .015
    pair=(-1,1)
    def panel(x,y,z,w,d,h,color,r=edge):
        # An eased shoulder, a straight side and a narrow return on top.
        bevel=min(r*.47,min(w,d,h)*.23)
        rings([rect(w-q,d-q,v,r) for q,v in ((bevel,-h*.5),(0,-h*.5+bevel),
              (0,h*.5-bevel),(bevel*2,h*.5))],color,(x,y,z))
    def roundel(x,y,z,r,hue):
        disk(x,y,z,r,.018,INK)
        disk(x,y-.012,z,r*.81,.019,hue)
        box(x,y-.023,z+r*.41,r*.14,.008,r*.50,LIGHT)
    def handle(x,y,z,length,vertical=False):
        dx,dz=(0,length/2) if vertical else (length/2,0)
        line([(x-dx,y,z-dz),(x-dx,y-.029,z-dz),(x+dx,y-.029,z+dz),(x+dx,y,z+dz)],.012,trim)
        for i in pair:disk(x+dx*i,y,z+dz*i,.022,.019,DARK)
    def grille(x,y,z,w,h,n):
        box(x,y,z,w,.016,h,DARK,.005)
        for i in range(n):
            box(x,y-.011,z+h*((i+.5)/n-.5),w*.92,.022,h*.38/n,BRUSH,
                q=Quaternion((1,0,0),-.26))
    def readout(x,y,z,w):
        panel(x,y,z,w,.018,w*.36,INK,.009)
        for i in range(3):
            box(x+w*(i*.19-.23),y-.011,z,w*.125,.005,w*(.06+.04*i),JADE if tier else ICE)
        disk(x+w*.34,y-.01,z,.034*w,.005,GOLD)
    def feet(w,d):
        for i in pair:
            for j in pair:
                cyl(i*w,j*d,.021,.027,.042,DARK,.021,10)
                cyl(i*w,j*d,.041,.023,.016,STEEL,n=10)
    def shelf(y,z,w,d):
        box(0,y,z,w,d,.014,BRUSH,.005)
        box(0,y-d*.5,z,w,.014,.018,STEEL,.003)
    def rim(x,y,z,w,d,h,color):
        # Hollow rectangular opening with a rolled lip.
        for sign in pair:
            box(x,y+sign*(d-.022)*.5,z,w,.022,h,color,.006)
            box(x+sign*(w-.022)*.5,y,z,.022,d-.044,h,color,.006)
    def vessel(x,y,profile,ratio,hue,n=28,open_ends=False):
        rings([[(r*cos(a*tau/n),r*ratio*sin(a*tau/n),z) for a in range(n)]
              for z,r in profile],hue,(x,y,0),open_ends=open_ends)
    def cabinet(width,depth,base,top,color):
        # Side returns remain in the case while the gasket moves with the leaf.
        for side in pair:
            panel(side*(width-.038)*.5,0,(top+base)/2,.038,depth,top-base,color)
        panel(0,depth*.5-.018,(top+base)/2,width-.076,.036,top-base,DARK)
        for z in (base+.019,top-.019):panel(0,0,z,width-.056,depth,.038,BRUSH)
    # Arc tops wrap the shoulders. Line tops expose separate rails and fascias.
    def arch(x,y,z,w,d,h,hue,shape=None):
        style=index if shape is None else shape
        peak=[
            [(-.5,.42),(-.42,.5),(.42,.5),(.5,.42)],
            [(.5*cos(a*pi/16),.19+.31*sin(a*pi/16)) for a in range(16,-1,-1)],
            [(-.5,.33),(-.3,.50),(.5,.50)],
            [(-.5,.17),(-.31,.43),(0,.5),(.31,.43),(.5,.17)],
            [(-.5,.35),(-.32,.35),(-.32,.43),(-.21,.43),(-.21,.5),(.21,.5),(.21,.43),(.32,.43),(.32,.35),(.5,.35)],
            [(.5*cos(a*pi/20),.5*sin(a*pi/20)) for a in range(20,-1,-1)]
        ][style]
        # Shallow profile strips fill the crown, including the stepped cornice.
        for (a,b),(c,v) in zip(peak,peak[1:]):
            if a==c:continue
            rings([[(a*w,t,-h*.5),(c*w,t,-h*.5),(c*w,t,v*h),(a*w,t,b*h)]
                   for t in (d/2,-d/2)],hue,(x,y,z))
    def fan(x,y,z,r):
        disk(x,y,z,r, .017,INK)
        for j in range(7):
            a=j*tau/7
            box(x+.51*r*sin(a),y-.013,z+.51*r*cos(a),.29*r,.019,.74*r,BRUSH,.01,Quaternion((0,1,0),a+.38))
        disk(x,y-.023,z,r*.24,.012,trim)
        for u in (-.65,-.33,0,.33,.65):
            bar=r*(1-u*u)**.5
            rod((x-bar,y-.032,z+u*r),(x+bar,y-.032,z+u*r),.004,DARK)
    if kind in COLD:
        locker=kind=="staff-locker"
        wine=kind=="wine-refrigerator"
        blast=kind=="blast-chiller"
        glass=wine or kind=="reach-in-refrigerator"
        # Short counter cases, tall refrigerated vitrines and wide commercial
        # units share a moving door, with the hinge fitted to each new opening.
        width=(.438,.563,.727,.489,.642,.718)[index]*(1.24 if blast else .81 if locker else 1)
        depth=(.442,.533,.474,.388,.558,.401)[index]*(1.15 if blast else .83 if locker else 1)
        y=-depth/2
        base=(.12,.065,.192,.123,.23,.085)[index]
        crown=(.878,.843,.95,.777,.903,.846)[index]
        h=crown-base
        mid=base+h*.5
        if index in (0,2):feet(width*.404,depth*.395)
        bottom=.044 if index in (0,2) else .0
        panel(0,0,(bottom+base)/2,width*(.82 if index in (3,5) else .99),depth*.97,base-bottom,DARK)
        if index in (2,4):
            panel(0,0,base*.67,width,depth,.65*base,body)
            if index==2 and locker:
                grille(0,y-.005,.123,width*.773,.086,4)
            elif index==2:
                for s in pair:fan(s*width*.282,y,.12,.055)
                grille(0,y-.003,.12,width*.30,.092,5)
            else:
                for j in range(2):
                    panel(0,y-.018,.089+.09*j,width-.031,.04,.084,accent)
                    handle(0,y-.04,.089+.09*j,width*.31)
        else:grille(0,y-.003,(base+bottom)*.5,width*.72,(base-bottom)*.83,4)
        cabinet(width,depth,base,crown,body)
        top=1.-crown
        arch(0,0,crown+top*.5,width+.016,depth+.033,top,body)
        if index in (0,2):panel(0,0,1.,width+.037,depth+.047,.022,trim,.007)
        if locker:
            rod((-.47*width,0,crown-.101),(.47*width,0,crown-.101),.012,STEEL)
            panel(0,y-.021,crown+top*.41,.151,.017,top*.61,STEEL)
            box(0,y-.03,crown+top*.41,.108,.006,.017,INK)
        elif index==1:
            # Ribbed roll-top case with centered medallion.
            r=top*.32
            for j in (-1,0,1):panel(0,y-.019,crown+top*(.399+.115*j),width*(.56-.06*j),.014,.009,trim)
            roundel(0,y-.036,crown+top*.521,r,trim)
        elif index==3:
            fan(0,y-.022,crown+top*.405,top*.335)
            for s in pair:grille(s*width*.305,y-.021,crown+top*.396,width*.19,.065,4)
        else:
            readout(-width*.20,y-.023,crown+top*.406,min(top*1.83,width*.39))
            for j in range(1+tier):roundel(width*.298-.041*j,y-.023,crown+top*.39,min(.017,top*.27),JADE if not j else trim)
        n=1 if locker else 5 if wine else 4 if blast else 3+tier
        for j in range(n):
            z=base+.06+j*((h-.12)/n)
            shelf(0,z,width-.083,depth-.092)
            if wine:
                count=int((width-.083)/.08)
                for a in range(count):
                    x=(a-(count-1)*.5)*.08
                    rod((x,.125,z+.041),(x,-.086,z+.041),.034,"285a44" if (j+a)%2 else "833049",12)
                    rod((x,-.086,z+.041),(x,-.137,z+.041),.034,"475665",12,.016)
                    disk(x,-.148,z+.041,.016,.041,COPPER)
            if blast:rim(0,0,z+.035,width-.118,depth-.138,.048,STEEL)
        for z in (base+.092,crown-.092):cyl(-width*.478,y-.02,z,.014,.077,trim)
        part("door",(-width*.478,y-.02,base))
        panel(0,y-.014,mid,width-.022,.029,h-.017,INK)
        panel(0,y-.036,mid,width-.035,.032,h-.032,accent)
        if glass:
            win=width-.146
            arch(-.019,y-.054,mid,win,.016,h-.109,GLASS)
            for j in range(n):
                z=base+.105+j*(h-.23)/n
                box(-.019,y-.064,z,win*.96,.006,.012,BRUSH)
                if wine:
                    for col in range(int(win/.078)):
                        x=-.019+win*((col+.5)/int(win/.078)-.5)
                        disk(x,y-.067,z+.037,.025,.006,"527481")
                        disk(x,y-.071,z+.037,.012,.005,COPPER)
            if index in (2,4):
                for u in ([0] if index==2 else [-.166,.166]):
                    panel(u*win-.019,y-.072,mid,.026,.024,h-.093,trim)
            if index==3:
                for z in (mid-.108,mid+.108):panel(-.019,y-.073,z,win,.021,.025,body)
            box(-.019-win*.394,y-.064,mid+.093,.009,.004,h*.26,ICE)
        elif locker:
            if arc:
                for j in range(3):
                    disk(-.026,y-.054,mid+.146-.069*j,.025,.016,trim)
                    disk(-.026,y-.063,mid+.146-.069*j,.017,.005,DARK)
            else:
                for z in (base+.117,crown-.114):grille(0,y-.059,z,width*.57,.081,3+tier)
            disk(width*.251,y-.058,mid-.076,.022,.023,STEEL)
            box(width*.251,y-.073,mid-.076,.006,.006,.019,INK)
        else:
            if index in (1,5):
                for r,hue in ((.221,trim),(.198,GLASS),(.163,BRUSH),(.151,GLASS)):
                    disk(-.031,y-.083+.093*r,mid+.074,width*r,.014,hue)
            elif index in (0,2):
                for j in range(3):box((j-1)*.048-.04,y-.054,mid,.007,.007,h*.675,trim)
            else:
                for j in range(4):
                    panel(-.018,y-.055,mid+(j-1.5)*h*.191,width*.665,.026,h*.156,body)
                    handle(-.018,y-.069,mid+(j-1.5)*h*.191,.111)
            if blast and index in (0,1,2,5):grille(-.031,y-.064,base+.134,width*.61,.105,6)
        handle(width*.387,y-.06,mid,.15 if locker else h*(.66 if index in (2,5) else .34),True)
        part()
    elif kind=="chest-freezer":
        base=(.344,.462,.31,.41,.382,.523)[index]
        d=(.577,.525,.653,.481,.614,.573)[index]
        feet(.404,d*.394)
        panel(0,0,.079,.94,d*.92,.081,DARK)
        panel(0,0,(.112+base)/2,.986,d,base-.112,body)
        if index in (0,4,5):grille(.297,-d/2-.004,.201,.258,.121,5)
        if index==1:fan(.267,-d/2,.248,.101)
        if index==2:
            for x in pair:
                line([(x*.471,-d*.48,.229),(x*.524,-d*.48,.168),(x*.524,-d*.48,.075)],.017,trim)
        readout(-.312,-d/2-.016,.196,.168)
        panel(0,0,base,.997,d+.011,.034,trim)
        panel(0,0,base+.018,.879,d*.839,.015,GLASS)
        for x in (-.17,.17):box(x,0,base+.026,.018,d*.791,.028,STEEL)
        for x in (-.356,.356):rod((x-.061,d/2,base+.046),(x+.061,d/2,base+.046),.017,DARK)
        part("lid",(0,d/2,base+.046))
        panel(0,0,base+.044,1,d,.022,INK)
        rise=(.051,.108,.057,.12,.071,.166)[index]
        arch(0,0,base+.052+rise*.5,.997,d+.022,rise,accent)
        handle(0,-d*.5-.012,base+.069,.24 if arc else .418)
        if index in (0,2,4):
            for x in (-.241,.241):
                panel(x,0,base+.052+rise,.451,d*.82,.011,GLASS if tier else STEEL)
                for j in range(4):
                    box(x+(j-1.5)*.092,0,base+.059+rise,.013,d*.71,.012,trim)
        else:
            for a in (-1,1):box(0,d*.5*a,base+.055,.921,.022,.018,trim)
        part()
    elif kind=="deli-display-case":
        panel(0,0,.044,.955,.581,.088,DARK)
        panel(0,0,.139,1,.616,.137,body)
        grille(.301,-.31,.139,.299,.074,3)
        readout(-.29,-.319,.139,.205)
        panel(0,0,.22,1,.636,.029,trim)
        # Profiles from the lip to the pass shelf, from a low pastry guard
        # to a bakery tower, a raked counter and a rolled gelato cabinet.
        profile=(
            [(-.313,.232),(-.313,.366),(-.273,.419),(.263,.419)],
            [(-.311,.232),(-.31,.331),(-.282,.411),(-.212,.479),(-.102,.505),(.263,.505)],
            [(-.311,.232),(-.311,.595),(-.292,.614),(.263,.614)],
            [(-.311,.232),(-.29,.292),(-.211,.343),(-.151,.368),(.263,.368)],
            [(-.311,.232),(-.179,.519),(-.164,.536),(.263,.536)],
            [(-.311,.232)]+[(-.079-.232*cos(a*pi/16),.429+.232*sin(a*pi/16)) for a in range(9)]+[(.263,.661)]
        )[index]
        top=profile[-1][1]
        for j,((y,z),(yy,zz)) in enumerate(zip(profile,profile[1:])):
            angle=-atan2(yy-y,zz-z)
            hue=body if j==len(profile)-2 else ("23485b","316278","5588a2","79baca")[int(4*j/(len(profile)-2))]
            box(0,(y+yy)*.5,(z+zz)*.5,.957,.012,((y-yy)**2+(z-zz)**2)**.5,hue,q=Quaternion((1,0,0),angle))
        for x in ([-.48,.48] if arc else [-.48,0,.48]):
            line([(x,y,z) for y,z in profile],.013,trim)
            rod((x,.257,.232),(x,.257,top),.011,DARK)
            if x:
                outline=[(.263,.232)]+list(reversed(profile))
                rings([[(dx,y,z) for y,z in outline] for dx in (-.005,.005)],GLASS,(x,0,0))
        panel(0,.252,(top+.232)/2,.952,.022,top-.232,DARK)
        if index in (2,4):
            for x in pair:rod((x*.482,.187,top),(x*.482,.187,top+.093),.011,STEEL)
            panel(0,.167,top+.104,1,.218,.034,accent)
        for i in range(6):
            x=(i-2.5)*.147
            panel(x,-.32,.263,.135,.014,.048,"516572")
            for j in range(3):box(x+.037*(j-1),-.33,.273,.028,.014,.022,["f9b15e","9dd580","f98360"][i%3])
            box(x,-.336,.252,.067,.01,.012,LIGHT)
        if index in (2,5):
            for z in (.342,.438,.529):box(0,-.312,z,.949,.013,.011,trim)
    elif kind=="ice-machine":
        width=(.574,.663,.806,.529,.967,.74)[index]
        feet(width*.395,.186)
        panel(0,0,.436,width,.464,.789,body)
        if index in (0,3,4):grille(0,-.236,.181,width*.816,.182,8)
        else:
            for s in pair:fan(s*width*.213,-.233,.178,.10)
        arch(0,0,.917,width+.016,.491,.194,accent)
        readout(.127,-.259,.885,.192)
        if index==0:
            # Top-cooled compact bin, with a raised louvred condenser shroud.
            panel(0,.039,1.056,.464,.341,.117,body,.022)
            grille(0,-.131,1.06,.418,.077,5)
            for j in range(8):box((j-3.5)*.05,.048,1.115,.026,.261,.006,DARK,.003)
        if index==5:
            for side in pair:
                panel(side*(width/2+.031),.012,.32,.068,.38,.558,BRUSH,.019)
                for j in range(5):box(side*(width/2+.031),-.179,.476-.041*j,.051,.01,.017,DARK,.004)
        if index==4:
            for j in range(4):roundel(-.305+j*.057,-.259,.889,.021,BRUSH)
        if index in (2,3):
            for s in pair:
                line([(s*width*.49,.148,.37),(s*(width*.5+.068),.141,.46),(s*(width*.5+.068),-.144,.46),(s*width*.49,-.144,.37)],.019,STEEL)
        panel(0,-.238,.549,width-.051,.04,.526,DARK)
        part("lid",(0,-.252,.798))
        panel(0,-.273,.539,width-.069,.049,.475,accent)
        if arc:
            disk(0,-.301,.576,.132,.026,trim)
            disk(0,-.317,.576,.115,.017,GLASS)
            for a in range(6):
                rod((0,-.328,.576),(.082*cos(tau*a/6),-.328,.576+.082*sin(tau*a/6)),.007,ICE)
        elif tier:
            panel(0,-.307,.555,width-.142,.029,.284,GLASS)
            for j in range(4):box(-.154+.097*j,-.326,.482,.078,.018,.038+.018*(j%2),ICE,.011)
        handle(0,-.305,.362,width*.489)
        part()
    elif kind=="pizza-oven":
        feet(.414,.225)
        panel(0,0,.095,.964,.582,.094,DARK)
        panel(0,0,.293,1,.642,.323,body)
        if index in (0,2):
            panel(0,0,.48,1,.649,.052,trim)
            if tier:
                # Second stone deck behind a fixed upper aperture.
                panel(0,0,.615,1,.635,.23,body)
                panel(-.071,-.321,.618,.746,.043,.153,INK)
                panel(-.071,-.347,.57,.697,.033,.015,COPPER)
                for x in (-.36,-.2,-.04,.12):roundel(x,-.349,.65,.017,GOLD)
                roundel(.389,-.326,.623,.041,trim)
                panel(0,0,.752,1,.64,.049,trim)
        elif index==4:
            rings([rect(1,.64,.447,.018),rect(.64,.467,.593,.018)],STEEL,(0,0,0))
            panel(0,0,.59,.67,.477,.048,trim)
            for s in pair:
                panel(.563*s,0,.174,.177,.47,.037,BRUSH)
                for j in range(6):
                    x=s*(.516+j*.024)
                    rod((x,-.226,.207),(x,.226,.207),.011,STEEL)
        else:
            height=(.214 if index==1 else .152 if index==3 else .306)
            vessel(0,.002,[(.446+height*sin(j*pi/18),.493*cos(j*pi/18)) for j in range(9)],.64,
                   "dc6238" if index==1 else body,36)
            for j in (1,3,5):
                cyl(0,.002,.446+height*sin(j*pi/18),.493*cos(j*pi/18)+.003,.014,trim,n=36,ratio=.64)
            if index!=3:
                cyl(0,.052,.466+height,.074,.169,INK,n=22)
                cyl(0,.052,.553+height,.104,.036,trim,.056,n=22)
            else:cyl(0,0,.6,.106,.031,trim,n=28,ratio=.66)
        panel(-.091,-.324,.288,.729,.027,.247,INK)
        panel(-.091,-.341,.197,.689,.038,.034,"e7ae6b")
        for j in range(3):roundel(.383,-.337,.218+j*.083,.034,trim if j else GOLD)
        grille(-.085,-.334,.44,.587,.034,2)
        part("drop",(-.091,-.345,.159))
        panel(-.091,-.357,.282,.714,.036,.233,accent)
        arch(-.091,-.381,.267,.625,.014,.129,GLASS)
        for j in range(3):box(-.091,-.39,.224+j*.025,.544,.008,.008,COPPER if j else GOLD)
        handle(-.091,-.388,.355,.494)
        part()
    elif kind=="hot-holding-bath":
        feet(.394,.211)
        h=(.25,.334,.274,.22,.354,.282)[index]
        panel(0,0,h*.5+.03,.95,.609,h-.043,body)
        panel(0,0,h,1,.661,.034,trim)
        count=(3,2,4,3,2,3)[index]
        for j in range(count):
            w=.937/count
            x=(j-(count-1)/2)*w
            if arc:
                r=.45*w
                for z,d,c in [(.018,1.09,INK),(.029,1.,STEEL),(.047,.94,BRUSH)]:
                    cyl(x,0,h+z,r*d,.024,c,n=24,ratio=.249/r)
                rise=.061 if index==3 else .103
                vessel(x,0,[(h+.046+rise*sin(a*pi/12),r*.92*cos(a*pi/12)) for a in range(6)],.249/r,accent)
                cyl(x,0,h+rise+.056,.027,.041,trim,.043,16)
            else:
                panel(x,0,h+.022,w-.007,.584,.018,DARK)
                panel(x,0,h+.039,w-.026,.558,.023,STEEL)
                panel(x,0,h+.054,w-.077,.486,.017,BRUSH)
                handle_width=.16*w
                line([(x+u*handle_width,0,h+v) for u,v in [(-1,.058),(-1,.09),(1,.09),(1,.058)]],.011,INK)
            roundel(x,-.318,h*.569,.036,trim)
            disk(x+.068,-.323,h*.587,.011,.014,JADE)
        if index in (2,4,5):
            z=h+(.35 if index==4 else .27)
            for s in pair:
                line([(s*.45,.264,h),(s*.45,.264,z),(s*.45,-.025,z)],.019,STEEL)
            panel(0,.106,z,.981,.326,.049,accent)
            if index==4:
                for s in pair:
                    cyl(.224*s,.022,z-.061,.092,.099,body,.043,22)
                    cyl(.224*s,.022,z-.113,.083,.009,GOLD,n=22)
            else:panel(0,.01,z-.027,.8,.065,.016,LIGHT)
    elif kind=="exhaust-hood":
        panel(0,0,.077,1,.664,.134,body)
        height=(.338,.408,.249,.321,.465,.376)[index]
        span=(.478,.336,.727,.565,.29,.524)[index]
        section=[]
        for i in range(8):
            u=i/7
            slope=1-(1-u)**2 if arc else max(0,(u-.115)/.885)
            section.append(rect(.984-(.984-span)*slope,.648-.288*slope,.14+(height-.14)*u,.016+.051*arc))
        rings(section,accent if arc else BRUSH,(0,0,0))
        if index==2:
            for x in (-.262,.262):
                cyl(x,0,height+.071,.128,.154,STEEL,n=20)
                cyl(x,0,height+.15,.142,.028,DARK,n=20)
        else:
            rise=(.188,.133,0,.25,.107,.051)[index]
            panel(0,0,height+.49*rise,span,.34,rise,STEEL)
            rim(0,0,height+rise,span+.028,.371,.025,trim)
            grille(0,-.176,height+.45*rise,span*.75,rise*.62,4)
        panel(0,0,.017,.923,.58,.031,INK)
        for x in (-.296,0,.296):
            for i in range(8):
                box(x+.033*(i-3.5),0,.002,.026,.436,.022,STEEL,.004,q=Quaternion((0,1,0),.42))
            for y in pair:box(x,.223*y,.002,.278,.019,.015,BRUSH)
        for x in (-.423,.423):
            cyl(x,-.224,-.011,.032,.013,DARK,n=18)
            cyl(x,-.224,-.019,.023,.005,LIGHT,n=18)
        panel(0,-.336,.026,1,.034,.041,trim)
        for i in range(3):disk(.296+.041*i,-.335,.093,.013,.012,[JADE,GOLD,BRUSH][i])
    elif kind=="handwashing-sink":
        top=(.721,.812,.816,.964,1.082,1.014)[index]
        arch(0,.269,(.074+top)/2,.888,.052,top-.074,body)
        if index in (0,3):
            for x in (-.317,.317):
                line([(x,.216,.149),(x,-.211,.415),(x,.216,.415),(x,.216,.149)],.026,BRUSH)
            line([(0,-.03,.333),(0,-.03,.162),(0,.072,.11),(0,.238,.11)],.03,BRUSH)
        elif index in (1,5):
            vessel(0,.015,[(0,.232),(.04,.235),(.117,.16),(.254,.122),(.323,.215)],.89,accent)
            cyl(0,.015,.048,.218,.023,trim,n=28,ratio=.89)
        else:
            feet(.261,.187)
            panel(0,0,.19,.664,.491,.292,body)
            for x in pair:
                panel(x*.159,-.243,.176,.309,.047,.226,accent)
                handle(x*.078,-.272,.176,.117,True)
        if arc:
            vessel(0,-.032,[(.313,.273),(.408,.364),(.565,.446),(.601,.448),(.601,.416),(.574,.396),(.357,.211)],.68,LIGHT)
        else:
            rings([rect(w,d,z,.061) for w,d,z in ((.564,.326,.31),(.778,.472,.513),(.896,.586,.563),
                   (.897,.586,.604),(.692,.421,.604),(.639,.375,.575),(.475,.256,.359))],STEEL,(0,-.044,0))
        cyl(0,-.042,.365,.058,.014,BRUSH,n=24)
        cyl(0,-.042,.374,.04,.01,DARK,n=24)
        for i in range(5):box(0,-.042+i*.012-.024,.381,.055,.005,.006,STEEL)
        panel(0,.204,.656,.52,.072,.099,trim)
        for side in pair:
            disk(side*.179,.154,.656,.035,.091,BRUSH)
            disk(side*.179,.103,.656,.029,.019,GOLD if side<0 else ICE)
            rod((side*.179,.103,.656),(side*.221,.103,.732),.013,STEEL)
        if arc:
            line([(0,.17,.658)]+[(0,.041+.13*cos(pi*u/16),.783+.13*sin(pi*u/16)) for u in range(17)],.021,STEEL)
        else:
            line([(0,.17,.658),(0,.116,.824),(0,.073,.859),(0,-.064,.859),(0,-.103,.816)],.022,STEEL)
            cyl(0,-.102,.8,.028,.036,DARK,n=18)
        if tier==2:
            for s in pair:
                panel(s*.333,.188,.823,.145,.128,.218,accent)
                cyl(s*.333,.169,.707,.022,.043,BRUSH)
                box(s*.333,.117,.823,.083,.022,.117,trim)
    elif kind=="toilet":
        skirt=(.146,.106,.221,.161,.256,.207)[index]
        ceramic=LIGHT if index in (0,1,2) else ("d5f2f7","fff2cf","e0f2ed")[index-3]
        vessel(0,-.06,[(0,.202),(.041,.207),(.093,skirt+.013),(.222,skirt),(.301,.235),(.451,.279),
              (.49,.28),(.49,.212),(.442,.198),(.285,.104)],1.28,ceramic)
        cyl(0,-.06,.333,.136,.009,ICE,ratio=1.24,n=24)
        vessel(0,-.066,[(.493,.262),(.512,.284),(.541,.279),(.552,.246),(.543,.202),
               (.51,.201),(.492,.222),(.493,.262)],1.28,accent,32,open_ends=True)
        for side in pair:rod((.115*side,.145,.549),(.115*side,.188,.549),.027,BRUSH)
        if index in (2,5):
            # Flushometer and tankless bidet.
            panel(0,.288,.354,.435,.193,.454,ceramic)
            if index==2:
                cyl(0,.28,.711,.053,.293,STEEL,n=24)
                cyl(0,.28,.844,.079,.145,BRUSH,n=24)
                rod((0,.28,.852),(-.169,.28,.852),.018,trim)
                rod((0,.28,.771),(.194,.28,.771),.035,STEEL)
            else:
                arch(0,.262,.562,.493,.208,.183,body)
                panel(.294,.014,.435,.101,.207,.055,body)
                for j in range(3):cyl(.295,.05-j*.043,.464,.014,.012,trim)
        else:
            height=(.95,1.124,0,.821,1.042,0)[index]
            panel(0,.292,.398,.406,.18,.583,ceramic)
            if index==1: cyl(0,.292,.711,.088,.282,STEEL,n=20)
            arch(0,.276,height-.145,.534,.218,.295,ceramic)
            if arc:
                disk(0,.159,height-.131,.051,.023,trim)
                disk(0,.141,height-.131,.031,.018,body)
            else:
                panel(0,.276,height,.554,.234,.033,trim)
                for side in pair:cyl(.027*side,.259,height+.023,.026,.016,STEEL,n=16)
            line([(-.148,.33,.021),(-.309,.319,.061),(-.291,.29,.355),(-.231,.29,height-.213)],.013,BRUSH)
    elif kind=="wall-mirror":
        w,h=((.788,.977),(.75,1.),(1.,.628),(.96,.96),(.667,1.),(.983,.763))[index]
        for shrink,y,c in ((0,0,body),(.042,-.038,trim),(.083,-.057,"5786a2"),(.106,-.071,"a4d8ea")):
            if index in (1,3):
                cyl(0,y,.5,(w-shrink)/2,.071 if not y else .024,c,n=40,
                    q=Quaternion((1,0,0),pi/2),ratio=(h-shrink)/(w-shrink))
            else:arch(0,y,.5,w-shrink,.071 if not y else .024,h-shrink,c)
        if index in (0,3,5):
            for x in (-w*.298,w*.298):
                box(x,-.063,.33*h,.052,.151,.131,DARK,.013)
                disk(x,-.141,.33*h,.014,.008,STEEL)
            panel(0,-.114,.27*h,w*.924,.184,.031,trim,.012)
        if index==4:
            for x in pair:
                panel(.39*x,.001,.4,.121,.047,.764,trim)
                panel(.39*x,-.026,.4,.081,.014,.721,"98cada")
        if index in (1,3):
            for j in range(20):
                a=tau*j/20
                disk((w-.059)*.5*sin(a),-.059,.5+(h-.061)*.5*cos(a),.013,.018,LIGHT)
        else:
            for x in pair:box((w/2-.065)*x,-.092,.416,.012,.008,h*(.388 if index==5 else .518),LIGHT)
    elif kind=="changing-station":
        w=(.907,1.,.82,.982,.936,.749)[index]
        h=(.761,.938,.882,.705,1.06,1.021)[index]
        arch(0,.247,h/2,w,.118,h,body)
        panel(0,.184,.421,w-.184,.061,.518,accent)
        for i in (-1,1):panel(i*w*.186,.125,.509,w*.316,.09,.118,DARK)
        if index in (1,2,4):
            panel(0,.177,h-.137,w*.55,.182,.056,trim)
            for i in (-1,1):cyl(i*.123,.159,h-.078,.049,.103,LIGHT,n=18)
        for x in pair:rod((x*(w-.175)/2,.142,.155),(x*(w-.017)/2,.142,.155),.059,trim,16)
        part("drop",(0,.132,.155))
        panel(0,.115,.387,w-.14,.109,.486,STEEL)
        arch(0,.049,.403,w-.192,.057,.45,accent)
        if index in (0,4):
            for x in pair:box(x*w*.316,.002,.397,.037,.079,.417,trim,.016)
        else:
            disk(0,.011,.355,.099,.026,body)
            for x in (-.042,0,.042):disk(x,-.004,.346,.013,.012,trim)
        handle(0,.012,.512,.211 if arc else .385)
        box(0,.175,.409,w-.216,.023,.044,DARK,.007)
        panel(0,.188,.409,.093,.026,.07,trim)
        part()
    elif kind=="air-conditioner":
        height=(.415,.538,.344,.46,.625,.307)[index]
        arch(0,0,height/2,1,.339,height,body)
        if index in (1,4):
            for x in (-.255,.255):fan(x,-.179,height*.56,.142 if index==1 else .17)
            readout(0,-.194,height*.71,.12)
        else:
            arch(0,-.163,height*.62,.951,.079,height*.58,accent)
            readout(.257,-.213,height*.542,.174)
            if index==3:roundel(-.31,-.214,height*.54,.063,STEEL)
        grille(0,-.179,height*.168,.886,height*.221,4)
        panel(0,-.201,.016,.924,.062,.035,trim)
        for side in pair:
            for j in range(5):box(.498*side,.055,height*(.16+j*.112),.017,.158,.019,DARK,.006)
        if index in (0,4):
            for j in range(4):box(0,j*.049-.053,height,.428 if tier else .828,.019,.011,BRUSH)
    elif kind=="water-heater":
        radius=(.229,.155,.274,.186,.304,.279)[index]
        if index in (2,4):
            arch(0,0,.453,radius*2,.392,.886,body)
            for u in pair:panel(u*radius*.872,0,.456,.044,.412,.882,trim)
            for j in range(6):box(0,-.197,.166+.019*j,.354,.01,.01,DARK)
            radius=.202
        else:
            vessel(0,0,[(0,radius*.908),(.051,radius*.955),(.094,radius),(.796,radius),(.859,radius*.94),(.9,.125)],1,body)
            for z in (.059,.144,.792,.847):cyl(0,0,z,radius*(1.03 if z<.8 else .96),.021,trim,n=28)
        for s in pair:
            cyl(s*.106,0,.889,.034,.09,COPPER)
            cyl(s*.106,0,.932,.044,.029,ICE if s<0 else GOLD)
            side=.281 if index in (1,3,4) else .105
            line([(s*.106,0,.944),(s*.106,0,.977),(s*side,.091,.977),(s*side,.214,.977)],.017,COPPER)
        if index==3:
            for x in pair:
                line([(x*.124,0,.969),(x*(radius+.079),0,.93),(x*(radius+.079),0,.165),(x*radius*.94,0,.123)],.026,STEEL)
        panel(0,-radius+.009,.535,.215,.067,.282,accent)
        if tier==2:
            readout(0,-radius-.036,.591,.194)
            grille(0,-radius-.032,.471,.156,.061,3)
        else:
            disk(0,-radius-.031,.58,.074,.023,INK)
            disk(0,-radius-.047,.58,.061,.019,LIGHT)
            rod((0,-radius-.058,.58),(.03,-radius-.058,.613),.006,"cc5338")
            roundel(0,-radius-.04,.466,.032,trim)
        disk(0,-radius,.107,.022,.089,COPPER)
    elif kind=="water-cooler":
        w=(.481,.373,.501,.586,.333,.518)[index]
        if index in (1,5):
            vessel(0,0,[(0,w*.536),(.04,w*.54),(.132,w*.356),(.313,w*.394),(.418,w*.5)],.828,body)
        else:
            panel(0,0,.045,w,.38,.067,DARK)
            panel(0,0,.234,w-.018,.365,.356,body)
            if tier:grille(0,-.185,.168,w*.744,.121,5)
        panel(0,.093,.486,w-.011,.181,.237,DARK)
        panel(0,0,.651,w,.381,.11,body)
        panel(0,-.091,.418,w-.025,.204,.035,trim)
        for i in range(9):box((i-4)*.034,-.1,.436,.013,.145,.007,DARK)
        for x in (-.092,.092):
            cyl(x,-.09,.587,.033,.042,STEEL,.018)
            box(x,-.161,.615,.066,.114,.035,ICE if x>0 else "dd5948",.012)
        if index in (2,5):
            arch(0,0,.799,w,.366,.201,accent)
            readout(0,-.192,.774,.211)
            for s in pair:panel(s*.45*w,-.075,.526,.034,.194,.223,trim)
        else:
            r=w*(.325 if index==4 else .435)
            rise=(.296,.413,0,.257,.322,0)[index]
            vessel(0,0,[(.705+z*rise,v*r) for z,v in ((0,.569),(.16,.918),(.232,1),(.818,1),(.944,.866),(1,.573))],1,"339fcb")
            for u in (.294,.423,.74,.812):cyl(0,0,.705+u*rise,r+.007,.017,ICE,n=26)
    elif kind=="tumble-dryer":
        width=(.97,.86,1.08,.797,.946,.681)[index]
        feet(width*.40,.328)
        panel(0,0,.458,width,.751,.834,body)
        arch(0,0,.927,width+.016,.773,(.113,.229,.156,.102,.235,.172)[index],trim)
        if index==4:
            for x in pair:
                panel(.492*x,0,.481,.057,.706,.91,DARK)
                line([(.464*x,-.312,.093),(.549*x,-.321,.163),(.549*x,-.321,.734),(.464*x,-.312,.789)],.021,trim)
        if index in (0,3):
            arch(0,.304,1.017,width*.923,.13,.279,accent)
            readout(-.137,.235,1.047,.268)
            roundel(.204,.235,1.038,.058,trim)
        else:
            panel(0,-.381,.801,width-.038,.054,.135,accent)
            readout(-.143,-.412,.807,.266)
            roundel(width*.306,-.418,.803,.051,trim)
        grille(0,-.381,.099,width*.774,.067,4)
        ratio=(1,.824,.894,.971,.761,.893)[index]
        mid=.431
        for radius,y,hue in ((.302,-.39,INK),(.284,-.414,trim),(.251,-.427,BRUSH),(.233,-.442,GLASS)):
            cyl(0,y,mid,radius*ratio,.032,hue,n=32,q=Quaternion((1,0,0),pi/2))
        handle(.295*ratio,-.438,mid,.17,True)
        part("rotor",(0,-.464,mid))
        for j in range(3):
            a=j*tau/3
            box(.18*ratio*sin(a),-.462,mid+.18*ratio*cos(a),.15*ratio,.015,.043,"506d80",.014,q=Quaternion((0,1,0),a))
        disk(0,-.462,mid,.148*ratio,.016,"345366")
        part()
    else:raise ValueError(kind)
