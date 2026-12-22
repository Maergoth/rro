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
    if kind in COLD:
        locker=kind=="staff-locker"
        wine=kind=="wine-refrigerator"
        blast=kind=="blast-chiller"
        glass=wine or kind=="reach-in-refrigerator"
        width=.68 if blast else .43 if locker else .533
        depth=.55 if blast else .36 if locker else .466
        y=-depth*.5
        feet(width*.404,depth*.395)
        cabinet(width,depth,.132,.89,body)
        panel(0,0,.091,width,depth,.106,DARK)
        grille(0,y-.003,.091,width*.86,.077,4)
        panel(0,0,.937,width+.013,depth+.021,.107,body)
        panel(0,0,.995,width+.019,depth+.028,.018,trim,.007)
        if locker:
            rod((-.176,0,.804),(.176,0,.804),.012,STEEL)
            panel(0,y-.018,.94,.171,.015,.058,STEEL)
            box(0,y-.027,.94,.122,.006,.018,INK)
        else:
            readout(-width*.214,y-.023,.939,.183)
            for i in range(1+tier):roundel(.18-.046*i,y-.02,.936,.018,JADE if i==0 else trim)
        n=1 if locker else 6 if wine else 4 if blast else 3+tier
        for i in range(n):
            z=.209+i*(.599/n)
            shelf(0,z,width-.083,depth-.092)
            if wine:
                for j in range(4):
                    x=(j-1.5)*.093
                    rod((x,.136,z+.041),(x,-.086,z+.041),.036,"355456" if (i+j)%2 else "733c47",12)
                    rod((x,-.086,z+.041),(x,-.137,z+.041),.036,"475665",12,.016)
                    disk(x,-.148,z+.041,.016,.041,COPPER)
            if blast:rim(0,0,z+.035,width-.118,depth-.138,.048,STEEL)
        for z in (.244,.762):cyl(-width*.478,y-.02,z,.014,.077,trim)
        part("door",(-width*.478,y-.02,.15))
        panel(0,y-.014,.513,width-.022,.029,.737,INK)
        panel(0,y-.036,.513,width-.035,.032,.722,accent)
        if glass:
            # Compressed interior silhouettes keep a legible tint without
            # ordering transparent layers in the single-material supplier.
            panel(-.021,y-.054,.517,width-.151,.016,.641,GLASS)
            for j in range(n):
                z=.232+j*.59/n
                box(-.021,y-.064,z,width-.163,.006,.011,BRUSH)
                if wine:
                    for x in [-.15,-.064,.022,.108]:
                        disk(x,y-.067,z+.039,.028,.006,"517180")
                        disk(x,y-.071,z+.039,.012,.005,COPPER)
            box(-width*.296,y-.064,.71,.008,.004,.18,ICE)
        elif locker:
            for z in (.25,.697):grille(0,y-.059,z,.254,.086,4)
            disk(width*.251,y-.058,.432,.022,.023,STEEL)
            box(width*.251,y-.073,.432,.006,.006,.019,INK)
        else:
            for i in range(3):
                x=(i-1)*.048
                box(x-.04,y-.054,.536,.007,.007,.534,trim)
            if blast:grille(-.031,y-.064,.311,width*.644,.146,6)
        handle(width*.388,y-.06,.522,.15 if locker else .303,True)
        part()
    elif kind=="chest-freezer":
        feet(.422,.226)
        panel(0,0,.08,.944,.536,.081,DARK)
        panel(0,0,.239,.986,.574,.295,body)
        grille(.297,-.29,.201,.258,.121,5)
        readout(-.321,-.301,.194,.172)
        panel(0,0,.393,.997,.582,.034,trim)
        panel(0,0,.414,.879,.482,.015,GLASS)
        for x in (-.17,.17):box(x,0,.425,.018,.46,.028,STEEL)
        for x in (-.356,.356):rod((x-.061,.285,.439),(x+.061,.285,.439),.017,DARK)
        part("lid",(0,.285,.437))
        panel(0,0,.437,1,.573,.022,INK)
        panel(0,0,.475,.997,.59,.062,accent)
        handle(0,-.295,.469,.283)
        for x in pair:box(x*.343,0,.507,.012,.496,.006,trim)
        part()
    elif kind=="deli-display-case":
        panel(0,0,.044,.955,.581,.088,DARK)
        panel(0,0,.139,1,.616,.137,body)
        grille(.301,-.31,.139,.299,.074,3)
        readout(-.29,-.319,.139,.205)
        panel(0,0,.22,1,.636,.029,trim)
        profile=[(-.311,.232),(-.31,.331),(-.282,.411),(-.212,.479),(-.102,.505),(.263,.505)]
        for j,((y,z),(yy,zz)) in enumerate(zip(profile,profile[1:])):
            angle=-atan2(yy-y,zz-z)
            box(0,(y+yy)*.5,(z+zz)*.5,.957,.012,((y-yy)**2+(z-zz)**2)**.5,
                ["263e51","365566","608596","7aa3af",body][j],q=Quaternion((1,0,0),angle))
        for x in (-.48,0,.48):
            line([(x,y,z) for y,z in profile],.013,trim)
            rod((x,.257,.232),(x,.257,.502),.011,DARK)
            if x:
                # Close each end to the curved hood without a square overhang.
                outline=[(.263,.232)]+list(reversed(profile))
                rings([[(dx,y,z) for y,z in outline] for dx in (-.005,.005)],GLASS,(x,0,0))
        panel(0,.252,.365,.952,.022,.256,DARK)
        for i in range(6):
            x=(i-2.5)*.147
            panel(x,-.32,.283,.135,.014,.054,"516572")
            for j in range(3):box(x+.037*(j-1),-.33,.29,.028,.014,.024,["d99660","8eb298","e4b668"][i%3])
            box(x,-.336,.262,.067,.01,.018,LIGHT)
        box(0,-.312,.346,.947,.014,.008,ICE)
    elif kind=="ice-machine":
        feet(.212,.186)
        panel(0,0,.517,.574,.464,.944,body)
        grille(0,-.236,.18,.46,.191,8)
        readout(.125,-.253,.905,.21)
        panel(0,0,.978,.602,.491,.039,trim)
        panel(0,-.238,.549,.523,.04,.526,DARK)
        part("lid",(0,-.252,.798))
        panel(0,-.273,.539,.505,.049,.475,accent)
        handle(0,-.305,.362,.266)
        part()
    elif kind=="pizza-oven":
        feet(.422,.24)
        panel(0,0,.095,.971,.606,.094,DARK)
        panel(0,0,.301,1,.642,.337,body)
        panel(0,0,.48,1,.649,.049,trim)
        panel(-.091,-.324,.288,.729,.027,.247,INK)
        panel(-.091,-.341,.197,.689,.038,.034,"d2a775")
        for j in range(3):roundel(.383,-.337,.218+j*.083,.034,trim if j else GOLD)
        grille(-.085,-.334,.44,.587,.034,2)
        part("drop",(-.091,-.345,.159))
        panel(-.091,-.357,.282,.714,.036,.233,accent)
        panel(-.091,-.381,.267,.625,.014,.129,GLASS)
        for j in range(3):box(-.091,-.39,.224+j*.025,.558,.008,.008,COPPER if j else GOLD)
        handle(-.091,-.388,.355,.494)
        part()
    elif kind=="hot-holding-bath":
        feet(.411,.212)
        panel(0,0,.145,.95,.609,.221,body)
        panel(0,0,.252,1,.661,.034,trim)
        for i in range(3):
            x=(i-1)*.314
            panel(x,0,.272,.307,.584,.018,DARK)
            panel(x,0,.289,.288,.558,.023,STEEL)
            panel(x,0,.304,.221,.486,.017,BRUSH)
            line([(x-.059,0,.313),(x-.059,0,.338),(x+.059,0,.338),(x+.059,0,.313)],.011,INK)
            roundel(x,-.318,.144,.037,trim)
            disk(x+.068,-.323,.151,.011,.014,JADE)
    elif kind=="exhaust-hood":
        # Folded stainless canopy with an open throat and angled baffle banks.
        panel(0,0,.077,1,.664,.134,body)
        rings([rect(.984,.648,.14,.026),rect(.94,.616,.176,.024),
               rect(.478,.36,.338,.019)],BRUSH,(0,0,0))
        panel(0,0,.408,.455,.34,.178,STEEL)
        rim(0,0,.5,.498,.384,.025,trim)
        grille(0,-.176,.411,.382,.101,4)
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
        # A recessed, sloped basin and drain beneath a wall-mounted mixer.
        panel(0,.269,.517,.888,.052,.949,body)
        for x in (-.317,.317):
            line([(x,.216,.149),(x,-.211,.415),(x,.216,.415),(x,.216,.149)],.026,BRUSH)
        line([(0,-.03,.333),(0,-.03,.162),(0,.072,.11),(0,.238,.11)],.03,BRUSH)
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
        line([(0,.17,.658),(0,.116,.824),(0,.073,.859),(0,-.064,.859),(0,-.103,.816)],.022,STEEL)
        cyl(0,-.102,.8,.028,.036,DARK,n=18)
    elif kind=="toilet":
        vessel(0,-.06,[(0,.202),(.041,.207),(.093,.168),(.222,.145),(.301,.222),(.451,.279),
              (.49,.28),(.49,.212),(.442,.198),(.285,.104)],1.28,LIGHT)
        cyl(0,-.06,.333,.136,.009,ICE,ratio=1.24,n=24)
        vessel(0,-.066,[(.493,.262),(.512,.284),(.541,.279),(.552,.246),(.543,.202),
               (.51,.201),(.492,.222),(.493,.262)],1.28,accent,32,open_ends=True)
        panel(0,.292,.498,.442,.18,.764,LIGHT)
        panel(0,.265,.735,.534,.218,.323,LIGHT)
        panel(0,.265,.906,.534,.217,.025,BRUSH)
        panel(0,.265,.931,.563,.235,.041,LIGHT)
        for side in pair:
            cyl(.027*side,.259,.955,.026,.016,trim,n=16)
            rod((.115*side,.145,.549),(.115*side,.188,.549),.027,BRUSH)
        line([(-.148,.33,.021),(-.309,.319,.061),(-.291,.29,.355),(-.231,.29,.648)],.013,BRUSH)
    elif kind=="wall-mirror":
        # Bevelled glass, backing, clips and a shelf for toiletries.
        panel(0,0,.52,.832,.071,.963,body)
        panel(0,-.039,.52,.795,.023,.92,trim)
        panel(0,-.055,.52,.748,.016,.878,"5b7d8f")
        panel(0,-.064,.52,.717,.011,.844,"95bbca")
        for x in (-.336,.336):
            box(x,-.063,.14,.052,.151,.131,DARK,.013)
            disk(x,-.141,.139,.014,.008,STEEL)
        panel(0,-.114,.18,.84,.184,.031,trim,.012)
        for x in (-.351,.351):box(x,-.071,.551,.011,.008,.707,LIGHT)
    elif kind=="changing-station":
        panel(0,.247,.41,1,.118,.731,body)
        panel(0,.184,.434,.826,.061,.554,accent)
        for i in range(2):panel(-.199+.4*i,.125,.537,.355,.09,.118,DARK)
        for x in (-.443,.443):
            rod((x-.042,.142,.181),(x+.042,.142,.181),.064,trim,16)
        part("drop",(0,.132,.181))
        panel(0,.115,.431,.848,.108,.52,STEEL)
        panel(0,.049,.437,.748,.051,.45,accent)
        for x in (-.351,.351):
            box(x,.002,.441,.037,.079,.427,trim,.016)
        handle(0,.012,.596,.253)
        box(0,.175,.427,.797,.023,.044,DARK,.007)
        panel(0,.188,.427,.093,.026,.07,trim)
        part()
    elif kind=="air-conditioner":
        panel(0,0,.234,1,.339,.43,body)
        panel(0,-.157,.296,.969,.086,.256,accent)
        grille(0,-.179,.132,.911,.127,4)
        panel(0,-.201,.054,.918,.061,.037,trim)
        readout(.322,-.203,.279,.172)
        for side in pair:
            for j in range(6):
                box(.498*side,.055,.169+j*.043,.017,.158,.019,DARK,.006)
        for j in range(4):box(0,j*.049-.053,.451,.857,.019,.011,BRUSH)
    elif kind=="water-heater":
        vessel(0,0,[(0,.207),(.051,.216),(.094,.227),(.796,.227),(.859,.212),(.9,.13)],1,body)
        for z in (.059,.144,.792,.847):cyl(0,0,z,.233 if z<.8 else .218,.02,trim,n=28)
        for s in pair:
            cyl(s*.106,0,.889,.034,.09,COPPER)
            cyl(s*.106,0,.932,.044,.029,ICE if s<0 else GOLD)
            line([(s*.106,0,.944),(s*.106,0,.977),(s*.106,.261,.977)],.017,COPPER)
        panel(0,-.221,.535,.215,.067,.282,accent)
        disk(0,-.258,.58,.074,.023,INK)
        disk(0,-.274,.58,.061,.019,LIGHT)
        rod((0,-.284,.58),(.03,-.284,.613),.006,"cc5338")
        roundel(0,-.267,.466,.032,trim)
        disk(0,-.229,.107,.022,.089,COPPER)
    elif kind=="water-cooler":
        panel(0,0,.045,.427,.38,.067,DARK)
        panel(0,0,.234,.407,.365,.356,body)
        panel(0,.093,.486,.412,.181,.237,DARK)
        panel(0,0,.651,.424,.381,.11,body)
        panel(0,-.091,.418,.389,.204,.035,trim)
        for i in range(9):box((i-4)*.034,-.1,.436,.013,.145,.007,DARK)
        for x in (-.092,.092):
            cyl(x,-.09,.587,.033,.042,STEEL,.018)
            box(x,-.161,.615,.066,.114,.035,ICE if x>0 else "dd5948",.012)
        vessel(0,0,[(.705,.106),(.743,.171),(.767,.184),(.943,.184),(.979,.163),(.991,.108)],1,"51859e")
        for z in [.78,.825,.914,.951]:cyl(0,0,z,.191,.019,ICE,n=26)
    elif kind=="tumble-dryer":
        feet(.389,.328)
        panel(0,0,.494,.97,.751,.919,body)
        panel(0,0,.976,1,.798,.048,trim)
        panel(0,-.381,.851,.94,.054,.149,accent)
        readout(-.187,-.412,.853,.319)
        roundel(.29,-.418,.853,.062,trim)
        grille(-.006,-.381,.098,.793,.064,4)
        for radius,y,hue in ((.314,-.39,INK),(.294,-.414,trim),(.257,-.427,BRUSH),(.233,-.442,GLASS)):
            cyl(0,y,.449,radius,.032,hue,n=32,q=Quaternion((1,0,0),pi/2))
        handle(.301,-.438,.449,.181,True)
        part("rotor",(0,-.464,.449))
        for j in range(3):
            a=j*tau/3
            box(.18*sin(a),-.462,.449+.18*cos(a),.15,.015,.043,"506d80",.014,q=Quaternion((0,1,0),a))
        disk(0,-.462,.449,.148,.016,"345366")
        part()
    else:raise ValueError(kind)
