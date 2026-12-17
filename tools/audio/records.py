"""The instrumental records shared by restaurants and car radios.
Offline build: Python 3.12 with numpy and soundfile. No samples or network.
"""
import json
from functools import lru_cache
from pathlib import Path
import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]/"apps"/"client-godot"
OUT = ROOT/"assets"/"sound"/"records"
SR = 32000
TAU = 2*np.pi

# Title, tempo, tonic (MIDI), lead, A and bridge changes, two 4-bar
# phrases. Digits are scale steps above the chord root, not MIDI pitches.
# The arranger answers these phrases at a second register on the way out.
CHARTS = {
    "jazz": [
        ("Night Porter",104,38,"reed","I vi ii V iii VI ii V","IV iv iii VI ii V I I","2465 4210 2346 5410","6431 2354 6754 4210"),
        ("Apricot Jam",128,41,"vibes","ii V I VI ii V I V","iii VI ii V IV #iv I V","4502 3454 2765 4210","2467 8635 4212 0542"),
        ("Two for Lunch",116,36,"piano","I III vi v IV iii ii V","iv VII iii VI ii V iii VI","2347 6521 0424 5401","0246 8532 6421 2341"),
        ("Glass Elevator",94,43,"muted","vi ii V I IV ii iii VI","ii V iii vi IV iv I III","6421 2410 0242 4675","5476 4321 2320 2456"),
    ],
    "bossa": [
        ("Blue Parasol",148,41,"flute","I iv I VI ii V iii VI","IV iii ii V iii VI ii V","4212 6454 2431 2540","4657 8431 2654 3241"),
        ("Lime & Salt",136,38,"nylon","vi II ii V I VI ii III","IV iii vi V IV iii ii III","2565 4212 0241 0245","7524 0234 6421 2432"),
        ("Island Ferry",154,43,"piano","I VI ii V iii vi ii V","IV iv iii VI ii V I V","2451 2042 6243 2104","2468 6754 2435 0212"),
        ("Market Day",126,39,"vibes","I iii IV V iii VI ii V","vi II ii V bVII IV ii V","4678 6426 0412 4354","6421 2502 5734 2675"),
    ],
    "funk": [
        ("Snap Peas",107,38,"brass","i i IV7 IV7 i i bVII V","bVI bVII i i IV7 iv bVII V","0424 6542 0427 4410","4421 2642 4246 7221"),
        ("Curb Appeal",116,41,"clav","i iv i i iv iv i V","bVI bVII i bVII iv v bVI V","4204 7624 4202 1432","2467 5404 5427 6542"),
        ("Double Shift",101,36,"organ","I7 I7 IV7 IV7 I7 bVII IV7 V","vi II ii V vi IV7 I7 V","2424 6724 0246 2454","7642 1642 2446 7324"),
        ("Wax & Chrome",112,43,"muted","i i bVII IV7 i V i V","iv iv bVII bVII i i VI V","6542 0424 5421 2046","4210 2476 5452 0424"),
    ],
    "synthwave": [
        ("Signal Hill",97,40,"saw","i i bVI bVI bIII bIII bVII bVII","iv bVI i bVII iv bVI V V","0124 7654 0124 6876","2645 7654 2576 5421"),
        ("Violet Exit",112,38,"bell","i bVII bVI bVII i bIII iv V","bVI bIII bVII i bVI iv V V","4201 4512 4212 6764","7654 2154 2657 4210"),
        ("Last Train",86,45,"pulse","i iv bVII bIII bVI iv V V","bVI bVII v i iv bVI bVII V","4676 4204 6524 2142","2102 4675 4201 2431"),
        ("Night Glass",122,41,"saw","i v bVI bIII iv i bVI bVII","bVI bVII i v bVI bVII V V","0245 4674 6246 5421","7654 6542 3210 2465"),
    ],
    "house": [
        ("Pool Access",124,40,"piano","i i bVII bVII bVI bVI bVII bVII","iv bVI i i iv bVI V V","2464 0210 2467 4721","6424 6210 2645 7210"),
        ("Turn the Key",120,43,"pluck","I V vi IV I iii IV V","vi vi IV IV I I ii V","0424 2654 0242 7675","4321 2542 5431 2434"),
        ("On the Meter",129,36,"organ","i i iv iv bVI bVII i i","iv bVI i i iv bVI bVII V","4212 0424 7421 2420","0454 6712 2432 1245"),
        ("Rooftop",118,38,"bell","i bVI bIII bVII i bVI iv V","bVI bVII v i iv iv bVII V","2404 2674 2604 2510","7210 2432 4204 5432"),
    ],
    "lo-fi": [
        ("Soft Focus",76,41,"keys","I iii vi ii IV iii ii V","vi II ii V iii VI ii V","2464 2104 2454 1021","4321 0242 5432 1641"),
        ("Second Cup",82,36,"vibes","ii V iii VI ii V I VI","IV iii ii V vi ii iii VI","4214 0421 2476 5241","6452 2102 2432 4234"),
        ("Rain Ledger",70,38,"flute","i iv bVII bIII bVI iv V V","bVI bVII i i iv v bVI V","2102 4210 6421 0412","4212 6142 5675 2104"),
        ("In the Margins",89,43,"nylon","IV iii vi vi ii V I VI","ii V iii vi IV iv iii VI","0242 4574 2642 5012","2465 4121 4201 4321"),
    ],
}

# Extra charts use the same lead-sheet format. Keep each station block together:
# dashboard cue offsets and the venue clock both index the resulting catalogue.
CHARTS["jazz"] += [
    ("Crescent Line",132,43,"piano","IV IV iii VI ii V I V","vi III vi v IV iv iii VI","4567 2465 2345 4320","6421 1424 4675 2302"),
    ("Early Table",101,40,"keys","I II ii V I III vi V","IV iv I VI ii V iii VI","2176 4246 4354 2131","2404 6745 2642 4201"),
    ("Top Hat Taxi",142,39,"muted","I I7 IV iv iii VI ii V","iii VI ii V IV #iv I V","0421 0424 6547 5412","2468 7675 3210 4521"),
    ("Paper Lantern",88,36,"flute","ii V I I vi II ii V","IV IV iii VI ii V vi V","4221 5426 2210 4365","5464 2124 2476 6242"),
    ("Press Pass",120,46,"organ","I VI ii V I III vi V","bVII IV iii VI ii V I VI","3210 2475 0424 2132","7642 1043 5424 1421"),
    ("Walk-Up",115,41,"vibes","vi III vi II ii V I V","IV iii VI ii bVII iv iii VI","2454 6764 2464 5132","7656 4742 2465 4324"),
]
CHARTS["bossa"] += [
    ("Marina Verde",132,45,"flute","vi III vi II IV V I III","IV iv iii VI ii V I III","4657 6742 1432 4510","5412 4210 0464 2320"),
    ("On the Terrace",143,40,"keys","I VI ii V I iv I V","iii VI ii V vi II ii V","2462 4301 2346 5401","4202 0416 4524 7540"),
    ("Guava Grove",151,36,"nylon","I IV iii vi ii V I V","IV iv I III vi II ii V","6424 1234 5421 2467","6421 2764 6420 1243"),
    ("Sand in My Shoes",129,41,"reed","ii V iii VI ii iv I VI","IV V I VI ii V I VI","0124 6574 2612 0464","4721 0524 5432 1265"),
    ("Topaz Pier",146,43,"vibes","IV iii ii V I iv I VI","iii VI ii V I I7 IV V","0241 2465 4212 2410","2164 2041 5476 4324"),
    ("Pearl Diver",135,39,"piano","I III vi II ii V I VI","IV #iv iii VI ii V iii VI","4321 0265 2142 6710","2143 4675 6421 4524"),
]
CHARTS["funk"] += [
    ("No Reservations",112,41,"organ","i i IV7 i i bVII iv V","bIII bVI iv i IV7 iv bVI V","2442 5421 0464 6574","7412 0542 1542 6420"),
    ("Side Street",97,38,"clav","I7 IV7 I7 I7 IV7 IV7 V IV7","ii V iii VI ii IV7 I7 V","0242 5410 0242 6742","7042 6142 2041 2642"),
    ("Corduroy",119,43,"brass","i i iv iv i V i V","bVI bVII i i IV7 iv bVI V","0467 6202 0402 6410","6432 4012 4267 6642"),
    ("Jackpot",105,36,"muted","I7 I7 bVII IV7 I7 I7 IV7 V","vi vi IV7 I7 ii V IV7 V","4104 2410 4202 2410","2464 6712 6424 1024"),
    ("Pocket Change",109,45,"slap","i bVII IV7 i i bVII iv V","iv i bIII V iv bVII bVI V","2046 4410 2674 0134","6424 1045 7642 0142"),
    ("Big Brass Bell",116,39,"brass","IV7 I7 IV7 I7 IV7 V I7 V","iv bVII bIII bVI IV7 IV7 V V","4420 1246 4420 2165","7604 2154 7642 4210"),
]
CHARTS["synthwave"] += [
    ("Tunnel Run",126,36,"pulse","i bIII bVII bVI i bIII iv V","bVI iv i i bVI iv bVII V","1247 6454 4204 6421","4675 2432 1764 0412"),
    ("Overpass",96,43,"saw","i bVI bVII bVII i bVI iv v","bVI bVII bIII i iv bVI V V","7442 0412 7442 2154","2542 7604 5421 2434"),
    ("Magnetic Blue",105,38,"pluck","i bVII i bVI iv bVII bVI V","bIII bIII iv i bVI iv V V","0124 2046 0142 6244","4246 7687 5462 4210"),
    ("Two Suns",117,45,"bell","IV V vi vi IV V I I","ii iii IV V vi iii IV V","0247 6424 5432 0412","7642 4354 2412 3102"),
    ("Slipstream",134,40,"saw","i iv v bVI i bIII bVII V","bVI iv bIII bVII iv iv V V","4014 2164 2045 4212","7465 2312 5432 1742"),
    ("Late Checkout",90,41,"keys","vi IV I V vi IV ii V","IV V iii vi ii IV V V","4275 6410 2465 2314","0412 6742 2434 1464"),
]
CHARTS["house"] += [
    ("First Light",122,41,"pluck","i bIII bVI iv i bIII bVII V","iv bVII i i bVI iv V V","2164 0432 2464 2132","4421 6420 5467 3421"),
    ("Private Floor",126,45,"organ","i i bVII i iv iv bVII V","bVI bIII i v bVI iv bVII V","0432 0432 6745 0412","0247 6545 3212 0412"),
    ("Crosswalk",132,38,"bell","i bVI bVII bIII i iv bVI bVII","iv i bIII bVI iv bVI V V","4242 7642 4242 5465","5476 6421 2345 6412"),
    ("Window Seat",115,36,"piano","I iii IV V vi iii IV V","vi ii V iii vi ii IV V","5424 2102 5467 2542","4204 2104 2642 4678"),
    ("All Aboard",121,43,"saw","i bVII i bVII i iv bVI V","bVI bVII i i bVI bIII iv V","4464 0201 4464 2104","6742 0542 3642 2431"),
    ("Every Color",127,40,"keys","IV iii vi V IV iii ii V","vi V IV I ii iii IV V","7641 2424 6424 1402","0246 5434 2102 3476"),
]
CHARTS["lo-fi"] += [
    ("Old Notebook",74,39,"nylon","I VI ii V iii vi ii V","IV iii ii V I III vi V","2142 4342 2475 6421","6524 1021 4764 3212"),
    ("Late Delivery",84,43,"piano","I vi IV V iii VI ii V","IV iv iii VI ii V I V","3024 1621 4564 2134","4212 0424 7465 3120"),
    ("Signal Lost",78,40,"reed","vi III vi v IV iv I III","ii V I VI ii iv iii III","6543 2412 6542 1242","0246 4121 4675 3212"),
    ("Quilted Sky",81,41,"keys","IV V iii VI ii V I I","vi iii IV I ii V iii VI","4204 1264 5476 2321","3274 5410 2345 6240"),
    ("Window Fog",69,45,"vibes","i bVII bVI V i iv bVII V","iv bVII bIII bVI iv v i V","6532 4212 0421 2432","2454 2764 5242 0142"),
    ("Warm Vinyl",87,36,"flute","iii vi ii V I VI ii V","IV iv iii VI ii V I VI","2456 4674 2424 0212","4204 2142 6124 3210"),
]
CHARTS["ambient"] = [
    ("Cloud Forest",68,36,"bell","I I iii iii IV IV I I","vi vi IV IV ii ii V V","0247 6424 0124 2676","7412 4324 6204 4210"),
    ("Quiet Freight",61,38,"flute","i i bVI bVI iv iv V V","bVI bVII i i iv bVI bVII V","7654 4212 0142 6421","4210 1424 6765 4212"),
    ("Drift Ice",72,43,"keys","I iii IV I vi vi IV V","ii IV iii vi IV vi ii V","4264 5432 4210 4320","2467 5421 4321 0412"),
    ("Northern Wire",77,40,"pulse","i i iv bVI i i bVII bVII","bVI bIII iv i bVI bVII i V","4242 0464 6524 2104","2457 8424 2112 4510"),
    ("Buoy Light",64,41,"vibes","I I V V vi vi IV IV","iii vi II II ii ii V V","0214 2765 3214 4104","4324 6521 4765 2310"),
    ("Farmland",70,45,"nylon","I IV I V vi iii ii V","IV IV vi vi ii ii IV V","2142 4675 2475 2462","2467 6424 4210 4324"),
    ("Slow Glass",66,39,"pad","vi vi iii iii ii ii V V","IV iii ii vi IV iv I III","0245 6421 4321 0476","5424 2102 4675 4212"),
    ("Lunar Garden",74,38,"keys","I V iii vi I V IV IV","vi vi IV IV ii V I V","2454 6421 0434 2102","6424 1234 6420 1243"),
    ("After Rain",58,43,"flute","I I IV IV ii ii V V","IV IV iii vi ii V I I","2064 2104 0246 5241","6764 1242 1432 4012"),
    ("Faint Signal",71,40,"bell","i bVI iv i bIII bVII i i","bVI bVI iv iv bVII bVII V V","4276 5412 6214 2410","1421 2464 7204 5432"),
]
CHARTS["reggae"] = [
    ("Harbor Breeze",81,43,"organ","I IV I V I IV V I","vi V IV I ii IV V V","0424 6212 0424 2102","4675 6412 0432 4121"),
    ("Palm Reader",86,41,"reed","i i iv i bVI bVII i V","iv bVII bIII bVI iv iv V V","4201 2454 7464 0212","7632 0421 6754 2102"),
    ("Green Valley",78,38,"brass","IV I V vi IV I V I","ii IV iii vi ii IV V V","2454 6124 2431 0242","6321 0412 2476 6412"),
    ("Mango Sun",92,36,"nylon","I V vi IV I V IV I","ii iii IV I ii IV I V","0246 4204 2142 6432","4678 5421 5424 0124"),
    ("Tide Chart",74,45,"muted","i iv i bVII i iv V V","bVI bVII i i iv iv V V","2475 4264 4324 1421","6541 2104 0242 6210"),
    ("Cut the Engine",89,40,"organ","i bVII bVI bVII i bVII iv V","bVI bIII iv i bVI bVII V V","0424 2432 0454 2102","6452 4612 5421 2412"),
    ("Lucky Steps",84,43,"clav","I I IV V I iii IV V","vi IV I V vi ii IV V","4242 2431 2467 5410","2424 0164 6424 4120"),
    ("Sea Glass",79,39,"flute","I iii IV I ii V I V","vi ii iii vi IV ii V V","2046 2464 5432 1624","7421 4102 2674 6412"),
    ("Hibiscus",94,41,"vibes","ii V I VI ii V I I","IV iii vi vi IV ii V V","4674 0212 2434 1421","3212 5764 5432 0402"),
    ("Sun Deck",83,38,"brass","I IV ii V I IV iii vi","IV iii ii I vi ii V V","0432 0424 5476 4212","7464 2310 2134 5410"),
]
CHARTS["rock"] = [
    ("Cold Start",132,40,"lead","i bIII bVII IV7 i bVI bVII i","bVI bVII i i bVI bVII IV7 V","7442 0242 7442 7654","4677 6542 4657 5430"),
    ("Highway Nine",148,43,"lead","I V vi IV I V IV V","vi IV I V vi ii IV V","4427 6542 0427 5242","7576 5421 4657 7454"),
    ("Switchback",154,38,"organ","i i bVII IV7 i bVII bVI V","bIII bVII i i iv bVI V V","0247 4242 0247 6542","7675 4210 6424 0424"),
    ("Dust Trail",117,45,"slide","I bVII IV I I bVII IV V","IV IV I I ii IV V V","4210 4214 2457 7421","7465 4410 5674 2104"),
    ("Toll Booth",140,36,"lead","i bVI bIII bVII i iv bVI V","bVI bVII i bIII iv bVI V V","7742 1242 7421 0264","4675 6424 6745 5410"),
    ("Full Beam",165,41,"lead","I IV V IV I IV vi V","vi IV I V vi IV V V","4275 4202 6742 6410","2478 7654 2424 4675"),
    ("Head East",125,38,"slide","IV I vi V IV I V V","vi IV I V vi IV ii V","5421 0457 6424 4210","4676 5412 7421 2642"),
    ("Power Line",152,40,"lead","i iv i i bVI bVII i V","iv iv bVI bVII bIII bVI V V","0427 7420 0247 5424","7746 5421 0247 7812"),
    ("Headwinds",138,43,"organ","vi IV I V vi IV ii V","IV V iii vi IV I V V","4274 2104 2474 6542","7642 5421 0457 7541"),
    ("Burnt Orange",145,45,"lead","i bVII i IV7 i bVII bVI V","bVI bIII bVII i iv bVI V V","7440 1242 7424 0246","2467 5674 4312 4576"),
]
CHARTS["folk"] = [
    ("Dusty Boots",152,43,"banjo","I I IV I I V I V","IV IV I I ii IV V V","0242 4042 7542 0142","4675 4210 4024 5432"),
    ("Barley Road",132,38,"fiddle","I IV I V I IV V I","vi IV I V vi IV V V","4204 5421 2465 4202","5467 6412 2465 4312"),
    ("River Bend",119,41,"slide","IV I V I IV I ii V","vi IV I I iii vi IV V","6542 2102 4210 2475","7464 5421 3210 5432"),
    ("Copper Spur",163,45,"banjo","I V IV I IV I V I","IV IV I I vi ii V V","4204 2104 5674 2102","2467 8675 4210 2074"),
    ("Westbound",145,40,"fiddle","I I IV IV I V I V","IV IV vi vi ii IV V V","0247 5642 4324 1210","6042 1765 4724 4210"),
    ("County Fair",157,36,"mandolin","I IV I I V IV I V","vi vi IV IV I I V V","7242 0421 0424 5421","2432 4675 6412 4210"),
    ("Dust on the Map",101,43,"slide","I V vi IV I IV V I","ii IV I vi ii IV V V","4224 7624 5464 3212","6542 0421 2465 4202"),
    ("Timber Ridge",170,38,"fiddle","i bVII i i iv i V i","bIII bVII i i bVI iv V V","0274 5421 6424 2104","2467 8765 4212 6410"),
    ("Sunday Shoes",136,45,"mandolin","I IV V I vi IV V I","ii V iii vi IV I V V","4424 0212 6765 3212","4210 2432 4264 2175"),
    ("Creek Crossing",149,41,"banjo","I I V I IV I V I","IV I IV I IV vi V V","2042 0474 5421 0242","4246 7542 0214 6410"),
]

FORMS = {"jazz":"AABAA", "bossa":"AABABA", "funk":"AABAA", "ambient":"ABA",
         "synthwave":"AABAA", "house":"AABABA", "lo-fi":"AABA",
         "reggae":"AABA", "rock":"AABABA", "folk":"AABABA"}


def arrangement(genre,variation):
    base = FORMS[genre]
    if variation < 4:return base
    # Vary the lead exchanges, breakdown and return to the chorus.
    return {3:("ABA","ABAA","AABA"),4:("AABA","ABAA","ABBA"),
            5:("ABABA","AABAA","AABBA"),6:("ABABAA","AABABA","AABBAB")}[len(base)][variation%3]


def catalog():
    rows = []
    OUT.mkdir(exist_ok=True, parents=True)
    for genre, charts in CHARTS.items():
        for i, (title, bpm, *_) in enumerate(charts):
            length = round(SR*len(arrangement(genre,i))*32*60/bpm)
            rows.append([genre+str(i+1), title, length/SR])
    assert len(set(record[1] for record in rows))==100 and all(len(charts)==10 for charts in CHARTS.values())
    data = ",\n".join("\t"+json.dumps(record) for record in rows)
    (ROOT/"scripts"/"radio_catalog.gd").write_text(
        "extends RefCounted\n## Generated by tools/audio/records.py. Asset, title, duration in seconds.\n"
        +"const PER_GENRE:=10\nconst GROUPS:=10\nconst RECORDS:=[\n"+data+"\n]\n",encoding="utf-8")

# Root relative to tonic, chord quality and four-note shell voicings.
CHANGES = {
    "I":(0,"M"),"I7":(0,"7"),"i":(0,"m"),"ii":(2,"m"),"II":(2,"7"),
    "III":(4,"7"), "iii":(4,"m"),"bIII":(3,"M"),"iv":(5,"m"),"IV":(5,"M"),
    "IV7":(5,"7"),"#iv":(6,"dim"),"V":(7,"7"),"v":(7,"m"),
    "vi":(9,"m"),"VI":(9,"7"),"bVI":(8,"M"),"VII":(11,"7"),"bVII":(10,"7"),
}
NOTES = {"M":[0,2,4,5,7,9,11,12,14],"m":[0,2,3,5,7,8,10,12,14],
         "7":[0,2,4,5,7,9,10,12,14],"dim":[0,2,3,5,6,9,10,12,14]}


def register(midi, first):
    return first+(midi-first)%12


def stretch_noise(t, smooth, seed):
    noise = np.random.default_rng(seed).normal(size=len(t))
    return np.convolve(noise, np.ones(smooth)/np.sqrt(smooth), mode="same")


@lru_cache(maxsize=480)
def instrument(name, midi):
    """Waveguide-like decays, breath noise and stereo detune at native rate."""
    t = np.arange(3*SR if name=="pad" else 2*SR)/SR
    freq = 440*2**((midi-69)/12)
    w = TAU*freq*t
    flutter = (1-np.exp(-3*t))*(.19*np.sin(31*t)+.045*np.sin(38*t))
    s,e = np.sin,np.exp
    attack,decay = .003,1.3
    if name in ("kick","snare","rim","clap","brush","open","hat","shaker","ride","conga"):
        n = stretch_noise(t,1,midi+1)
        hiss = np.diff(n,prepend=0)
        attack = .00065
        if name=="kick":
            y = s(TAU*((46+midi)*t+1.72*(1-e(-51*t))))+.18*n*e(-350*t)
            decay = 13.
        elif name=="snare":
            y = .65*s(TAU*(178*t+.45*(1-e(-91*t))))*e(-12*t)+.55*n+.22*s(TAU*334*t)
            decay = 19.
        elif name=="rim":
            y = s(TAU*503*t)+.6*s(TAU*1083*t)+.45*n
            decay = 55.
        elif name=="conga":
            y = s(TAU*((191+midi*2)*t+.39*(1-e(-82*t))))+.46*n*e(-90*t)
            decay = 19.
        elif name=="clap":
            y = stretch_noise(t,5,888)-.7*stretch_noise(t,17,888)
            y *= .49+2*e(-130*np.mod(np.minimum(t,.036),.011))
            decay = 14.
        elif name=="brush":
            y = .6*n+.7*stretch_noise(t,5,888)
            attack,decay = .023,8.
        else:
            cymbal = sum(s(TAU*k*t) for k in (2234,3471,4571,6299,7349))*.12
            y = .5*hiss+.23*n+(cymbal if name!="shaker" else 0)
            attack,decay = {"ride":(.002,5.),"shaker":(.009,32.),"hat":(.0015,53.),"open":(.002,12.)}[name]
    elif name in ("bass","slap","sub"):
        # Initial string stretch and the click of a finger hitting a fret.
        w += .24*(1-e(-123*t))
        y = s(w)+(.17 if name=="sub" else .47)*s(2*w)*e(-2*t)
        if name!="sub":y += .28*s(3*w)*e(-3*t)+.18*stretch_noise(t,17,midi)*e(-51*t)
        if name=="slap":y += sum(.39*s(i*w)*e(-(5+1.7*i)*t) for i in (4,6,7,11,15))
        attack,decay = .006, {"bass":2.4,"slap":2.7,"sub":.58}[name]
    elif name in ("keys","bell","vibes"):
        y = s(w+.77*s(2*w)*e(-5*t))+.19*s(w*1.003)
        if name=="keys":
            y += .31*s(3.993*w)*e(-5*t)
            y *= .93+.07*s(TAU*4.6*t)
        else:
            y += .47*s(w*4.012)*e(-8*t)+.19*s(w*7.37)*e(-16*t)
            y *= .87+.13*s(TAU*5.4*t)
            decay = 1.85
        if name=="bell":y += .38*s(w*2.007)*e(-3*t)
    elif name in ("nylon","piano","clav","pluck"):
        w += .03*s(t*25)
        bite = {"nylon":2.2,"piano":.78,"clav":3.1,"pluck":3.6}[name]
        y = sum((1 if i==1 else s(1.05*i)) * s(i*w*(1+.000037*i*i))*e(-bite*i*t)/i**.87
                for i in range(1, min(13, int(13700/freq))))
        y += .09*stretch_noise(t,4,midi)*e(-92*t)
        if name=="clav":y = np.tanh(1.68*y+.48*s(2*w)*e(-7*t))
        if name=="piano":y += .65*s(w*.9983)*e(-1.7*t)
        decay = .5
    elif name in ("drive","lead","slide","fiddle","banjo","mandolin"):
        # Detuned pairs for mandolin, a short membrane ring for the banjo
        # and two stages of saturation with a rolled-off guitar cab for rock.
        if name in ("lead","fiddle","slide"):
            bend = {"lead":.65,"fiddle":.14,"slide":1.8}[name]
            w += bend*(1.0-e(-28*t)) + flutter*1.38
        body = min(19,int(9400/freq))
        if name in ("drive","lead"):
            # Slightly stiff string, picked near the bridge. The second,
            # detuned take has a different pick/pickup position and timing.
            lead = name=="lead"
            pick = .175 if lead else .214
            w += .63*(1-e(-78*t))+.11*s(t*38)
            dry = np.zeros_like(t)
            for i in range(1,body):
                harmonic = i*w*(1+.000028*i*i)
                pickup = s(i*.48)*s(i*np.pi*pick)/i**.63
                other = s(i*.32)*s(i*.51)/i**.74
                dry += (s(harmonic)*pickup+s(harmonic*.9968+.63)*other)*e(-i*.48*t)
            dry += .051*stretch_noise(t,3,midi)*e(-57*t)
            saturated = np.tanh(3.4*dry+.29)
            saturated = np.tanh(1.92*saturated+.13*dry)
            # Cabinet response with a presence bump and a steep top rolloff.
            hz = np.fft.rfftfreq(len(t),1/SR)
            tone = np.interp(hz,[0,74,134,430,930,1650,2630,3450,4900,6000,16000],
                             [0,.09,.72,.81,.65,.99,1.15,.78,.26,.02,0])
            y = np.fft.irfft(np.fft.rfft(saturated)*tone)
            attack,decay = (.0028,1.14) if not lead else (.007,.62)
        elif name=="fiddle":
            w += .21*s(t*36.3)+.049*stretch_noise(t,345,midi)
            y = sum(s(i*w+.21*i)/i**.86 for i in range(1,body))
            y += .093*stretch_noise(t,3,midi)*(.61+e(-21*t))
            attack,decay = .017,.59
        elif name=="slide":
            y = .9*s(w)+.47*s(w*1.997)+.32*s(w*3.002)*e(-t*4)+.12*s(w*5.)
            attack,decay = .028,1.03
        else:
            w += .047*s(t*30)+.25*(1-e(-143*t))
            y = np.zeros_like(t)
            for i in range(1,body):
                harmonic = i*w*(1+.000033*i*i)
                weight = s(.68*i)*s(i*.3)/i**.61
                course = s(harmonic)+.73*s(harmonic*1.006+.61)
                y += weight*course*e(-i*1.32*t)
            y += .075*stretch_noise(t,3,midi)*e(-88*t)
            if name=="banjo":
                y += (.16*s(335*t*TAU)+.09*stretch_noise(t,5,midi))*e(-51*t)
            decay = 4.4 if name=="banjo" else 1.7
        if name in ("fiddle","mandolin","banjo"):
            # Thin soundboard / body resonances and the bow's upper formants.
            hz = np.fft.rfftfreq(len(t),1/SR)
            body_filter = np.interp(hz,[0,150,275,430,800,1350,2350,3070,5100,8500,16000],
                                    [0,.19,1.32,.94,.67,1.,1.48,1.16,.55,.21,0])
            y = np.fft.irfft(np.fft.rfft(y)*body_filter)
    elif name in ("flute","reed","brass","muted","organ"):
        w += flutter-.35*e(-25*t)
        air = stretch_noise(t,5,midi)*(.038+.24*e(-90*t))
        if name=="flute":y = s(w)+.17*s(2*w)+air
        if name=="reed":y = s(w)+.36*s(3*w)+.15*s(5*w)+air*.66
        if name=="organ":y = .78*s(w)+.24*s(w*.5)+.31*s(w*1.5)+.23*s(w*2.007)+.15*s(3*w)
        if name in ("brass","muted"):
            w -= .68*e(-45*t)
            y = s(w+.52*s(w)+.19*s(3*w))
            y += (.22 if name=="brass" else .49)*s(w*2.003)+.14*s(w*5)*e(-3*t)
            y *= 1+.3*e(-12*t)
        attack,decay = (.018,.91) if name!="organ" else (.007,.43)
    else:
        w += flutter*.37
        partials = range(1,min(14,int(11000/freq)),2 if name=="pulse" else 1)
        y = sum((s(i*w*.997)+s(i*w*1.003))*e(-2.4*(i-1)*t)/i for i in partials)*.55
        if name=="pad":
            y = .5*y+.45*s(.5*w)+.32*s(.998*w)+.29*s(1.001*w)
            attack,decay = .115,.28
        else:attack,decay = .011,.75
    return (y*e(-t*decay)*(1-e(-t/attack))).astype(np.float32)


def compose(genre, variation, chart):
    title,bpm,key,lead,main,bridge,phrase,answer = chart
    beat = 60/bpm
    form = arrangement(genre,variation)
    length = round(SR*len(form)*32*beat)
    mix = np.zeros((length,2),np.float32)
    seed = bpm*100+key
    rng = np.random.default_rng(seed)
    electronic = genre in ("synthwave","house")
    chords = {"jazz":"piano","bossa":"nylon","funk":"clav","house":"keys",
              "ambient":"pad","rock":"drive","reggae":"organ","folk":"nylon",
              "synthwave":"pad","lo-fi":"keys"}[genre]
    replies = {"jazz":"vibes","bossa":"flute","funk":"brass","house":"pluck",
               "ambient":"bell","rock":"lead","reggae":"brass","folk":"fiddle" if variation%2==0 else "banjo",
               "synthwave":"pulse","lo-fi":"vibes"}[genre]
    swing = {"jazz":.154,"lo-fi":.086,"funk":.025}.get(genre,.0)
    grid = {"jazz":[0,.5,1.5,3],"bossa":[0,.75,1.5,2.5],"funk":[.25,1.5,1.75,2.75],
            "ambient":[0,1,2.5,3.5],"rock":[0,1.5,2,3],"reggae":[0,.75,2,2.75],"folk":[0,.5,1.5,2.5],
            "synthwave":[0,1,2.5,3],"house":[.5,1.25,2.5,3.5],"lo-fi":[0,1.5,2,3]}[genre]
    if variation>=4:
        grid = ((0,.75,2,3.5),(.5,1.5,2,3.5),(0,1.25,1.75,3),(.25,1,2,3.25),
                (0,.5,2.5,3),(0,1,1.5,3.5))[variation-4]
        if genre in ("jazz","bossa","lo-fi","synthwave","house"):
            chords = {"jazz":"keys","bossa":"nylon","lo-fi":"piano","synthwave":"pad","house":"pluck"}[genre]

    def note(pos,voice,pitch,beats,gain,pan=0.):
        if pos%1==.5:pos += swing
        start = round(SR*((bar*4+pos)*beat+rng.normal(0,.0011 if electronic else .004)))
        if start>=length:return
        sample = instrument(voice,pitch)
        release = min(.096,beats*beat*.42)
        sample = sample[:min(length-max(start,0),round(SR*(beats*beat+release)))]
        a = sample * (gain*rng.uniform(.93,1.04))
        fall = min(len(a),round(SR*release))
        if fall:a[-fall:] *= np.linspace(1,0,fall)**2
        offset = max(start,0)
        mix[offset:offset+len(a),0] += a*np.sqrt(1-pan)
        mix[offset:offset+len(a),1] += a*np.sqrt(1+pan)

    def hit(pattern,voice,gain,pan=0.):
        for i, pos in enumerate(pattern):
            note(pos,voice,variation*2+3,.21 if voice in ("hat","rim") else .95,gain*(.84 if i%2 else 1.),pan)

    for bar in range(len(form)*8):
        section,n = divmod(bar,8)
        middle = form[section]=="B"
        intro = section==0 and n<4
        closing = section==len(form)-1
        last = closing and n==7
        odd = n%2
        fill = n%4==3
        root,quality = CHANGES[(bridge if middle else main).split()[n]]
        root += key
        if last:root,quality = key,"m" if main.startswith("i ") else "M"
        scale = NOTES[quality]
        bass = register(root,32)
        tones = sorted(register(root+scale[i],52) for i in (0,2,4,6))
        if genre in ("jazz","bossa","lo-fi"):tones[0] = register(root+2,56)
        if electronic:tones = [register(root+scale[i],52) for i in (0,2,4)]
        if genre=="rock":tones = [register(root,40)+i for i in (0,7,12)]
        if genre=="folk":tones = [register(root+scale[i],49) for i in (0,2,4,7)]
        # Distinct drum and bass charts. The first verse introduces the
        # ensemble in layers, the bridge trades solos, and the last bars resolve.
        if last:
            hit([0],"kick",.29)
            note(0,"bass",bass,2.5,.43)
            comp = [0]
        elif genre=="rock":
            # Panned rhythm guitars trade short damped strokes for ringing
            # choruses. Open crashes and tom pickups mark the section changes.
            hit([0,1.5,2,3.5] if odd else [0,.75,2,2.5],"kick",.67)
            hit([1,3],"snare",.47,.03)
            hit([1,3],"clap",.13,-.33)
            hit(np.arange(0,4,.5),"open" if middle else "hat",.132,-.35)
            if n==0:hit([0],"ride",.27,.24)
            if fill:hit([2.75,3.25,3.5,3.75],"conga",.24,.14)
            for i in range(8):
                note(i*.5,"slap",bass+(7 if i==7 else 0),.43,.29)
            comp = [0,1.5,3] if middle else [0,.5,1.5,2,2.5,3.5]
            for p in comp:
                for j in (0,7):
                    note(p+.024,"drive",register(root,40)+j,1.26 if middle else .29,.129,.72)
        elif genre=="folk":
            hit([0,2],"kick",.25)
            hit([1,3],"brush",.132,.19)
            if not intro:hit([1,3],"rim",.051,.1)
            note(0,"bass",bass,1.26,.41)
            note(2,"bass",register(root+7,34),1.2,.36)
            comp = [1,3] if odd else [1,2.5,3]
            if intro or middle or variation in (0,5,8):
                # Cross-picked rolls, alternating the high open drone and strings.
                for i,interval in enumerate([0,4,2,7,4,2,0,4] if odd else [2,0,4,2,7,4,2,4]):
                    note(i*.5,"banjo" if middle else "mandolin",register(root,55)+scale[interval],.54,.129,.39)
        elif genre=="reggae":
            hit([2],"kick",.47)
            hit([2,3.5] if fill else [2],"rim",.255,.22)
            hit(np.arange(0,4,.5),"shaker",.107,-.31)
            if odd:hit([.5,2.5],"open",.096,.09)
            for p,i in zip(([0,.75,2.,2.75] if odd else [0,1.5,2.,3.5]),[0,4,0,2]):
                note(p,"sub",register(root+scale[i],33),.61,.385)
            comp = [.5,1.5,2.5,3.5]
            for p in comp:
                for keytone in tones[:3]:note(p,"clav",keytone+12,.14,.099,.31)
        elif genre=="ambient":
            note(0,"pad",register(root,37),4.,.24)
            for j,i in enumerate((0,4,6,7,4,2)):
                note(j*.625,"bell" if odd else "vibes",register(root,61)+scale[i],1.57,.059,.62 if j%2 else -.54)
            comp = [0]
        elif genre=="jazz":
            hit([0,2],"kick",.15)
            hit([1,3],"brush",.145,.17)
            hit([0,1,1.5,2,3,3.5],"ride",.064,-.34)
            if fill:hit([2.5,3.5],"rim",.093)
            for i,step in enumerate([0,2,4,6] if not odd else [0,4,2,1]):
                note(i,"bass",register(root+scale[step],33),.88,.41)
            comp = [0,1.5,3] if not odd else [.5,2.5]
        elif genre=="bossa":
            hit([0,1.5,2,3.5],"kick",.17)
            hit([0,1.5,3] if not odd else [1,2.5],"rim",.15,.23)
            hit(np.arange(0,4,.5),"shaker",.11,-.33)
            if fill:hit([1.75,2.75,3.25],"conga",.129,.31)
            for i,p in enumerate([0,1.5,2,3.5]):
                note(p,"bass",bass+(7 if i>=2 else 0),.36 if i%2 else 1.3,.38 if i%2==0 else .23)
            comp = [0,.75,1.5,2.5,3.5] if not odd else [.5,1,2,2.75,3.5]
        elif genre=="funk":
            hit([0,1.5,2.25,3.5] if odd else [0,.75,2,2.75],"kick",.54)
            hit([1,3],"snare",.38)
            hit([.75,2.75],"snare",.08)
            hit(np.arange(0,4,.25 if odd else .5),"hat",.105,-.31)
            if fill:hit([3.25,3.5,3.75],"snare",.16,.18)
            for p,i in zip([0,.75,1.5,1.75,2.25,3,3.5],[0,7,0,2,4,6,7] if odd else [0,4,7,0,6,2,0]):
                note(p,"slap",bass+scale[i],.31 if p%1 else .48,.37 if i<7 else .26)
            comp = [.5,1.25,2,3.5] if odd else [.25,1.5,2.75,3.25]
        elif electronic:
            drop = middle and n<2
            if not drop:hit([0,1,2,3] if genre=="house" else [0,2,2.75] if odd else [0,2],"kick",.61)
            if not intro:hit([1,3],"clap" if genre=="house" else "snare",.27,.1)
            hit([.5,1.5,2.5,3.5],"open",.128,-.25)
            if not intro and not drop:hit(np.arange(0,4,.25),"hat",.074,.26)
            if fill:hit([3.25,3.5,3.75],"clap",.14)
            for i,p in enumerate(np.arange(0,4,.5) if genre=="synthwave" else [.5,1.25,1.5,2.5,3.25,3.5]):
                note(p,"sub",bass+(12 if (i+variation)%4==1 else 0),.37,.39)
            comp = [0] if genre=="synthwave" else [.5,1.5,2.25,3.5]
            if genre=="synthwave" and section>0:
                for i in range(16):
                    note(.25*i,"pluck",tones[(i+variation)%3]+12,.22,.093,.32)
        else:
            hit([0,1.5,2] if odd else [0,2,2.75],"kick",.37)
            hit([1,3],"rim" if intro else "snare",.215,.06)
            hit(np.arange(0,4,.5),"hat",.067,-.31)
            if fill:hit([2.5,3.25],"brush",.08,.31)
            for p,i in zip([0,1.5,2,3.5],[0,4,7,4] if odd else [0,0,4,2]):
                note(p,"bass",bass+scale[i],1.3 if not p%1 else .41,.39)
            comp = [0,2.5] if not odd else [.5,1.5,3]

        sustain = {"jazz":.70,"bossa":.39,"funk":.24,"synthwave":3.88,"house":.41,"lo-fi":1.38,
                   "folk":.52,"ambient":3.98,"rock":1.21 if middle else .36,"reggae":.17}[genre]
        for p in comp:
            for j,pitch in enumerate(tones):
                offset = j*(.025 if genre=="bossa" else .009)
                level = .127 if chords=="piano" else .175 if genre in ("bossa","funk","rock","folk") else .142
                note(p+offset,chords,pitch,2.66 if last else sustain,level,-.53 if genre=="rock" else -.35+j*.18)
        if last:
            note(0,lead,register(root,64),2.45,.28,.13)
            continue
        if intro or (middle and n==0):continue
        melody = (answer if middle else phrase).split()[n%4]
        solo = replies if middle and lead!=replies else lead
        if n>=4 and section%2==1:
            melody = melody[1:]+melody[:1]
            solo = replies
        for i,(p,step) in enumerate(zip(grid,melody)):
            if fill and i==3:break
            if (bar+variation)%3==2 and i==1:continue
            pitch = register(root,60)+scale[int(step)]
            if pitch>81:pitch -= 12
            dur = min((grid[i+1] if i<3 else 4)-p,.42 if genre=="funk" else 1.24)
            if i==0 and variation%2: p += .25
            level = .43 if solo in ("banjo","mandolin") else .22 if solo=="piano" else .27
            note(p,solo,pitch,dur*.9,level,.125)
            if section==len(form)-2 and i in (0,2):
                note(p,"keys",pitch-12,dur*.84,.11,-.26)
        if fill or (odd and section>1):
            accent = {"folk":"mandolin","rock":"lead","reggae":"organ"}.get(genre,"vibes" if not electronic else "bell")
            note(3.5,accent,register(root+scale[4],69),.32,.129,-.29)
        if section==len(form)-2 and not odd:
            note(1.5,"keys",register(root+scale[6],66),1.71,.101,.37)
    if genre=="ambient":
        for delay,gain in [(.21,.43),(.36,.33),(.81,.29),(1.7,.2)]:
            at = round(delay*SR)
            mix[at:] += gain*mix[:-at,::-1]
    if genre=="lo-fi":
        # Cap brittle highs, add quiet vinyl and very slow pitch drift.
        mix = sum(np.roll(mix,i,axis=0) for i in range(5))/5
        t = np.arange(length)
        phase = t+5.2*np.sin(t*TAU*.423/SR)+1.7*np.sin(t*TAU*1.13/SR)
        for lane in mix.T:lane[:] = np.interp(phase,t,lane)
        mix += rng.normal(0,.006,size=mix.shape)
        for tick in rng.integers(0,length-600,172):
            mix[tick:tick+600,:] += rng.normal(0,.049,(600,1))*np.exp(-np.arange(600)[:,None]/41.)
    # Early asymmetric wall reflections and a quiet cross-channel delay.
    for delay,gain in [(.019,.12),(.037,.087),(.068,.064),(beat*.75,.092 if electronic else .045)]:
        at = round(delay*SR)
        mix[at:] += gain*mix[:-at,::-1]
    mix -= mix.mean(axis=0)
    mix = np.tanh(mix*(.173/mix.std()))*.79
    mix[:SR//14] *= np.linspace(0,1,SR//14)[:,None]
    mix[-SR:] *= np.linspace(1,0,SR)[:,None]
    filename = OUT/(genre+str(variation+1)+".ogg")
    with sf.SoundFile(filename,"w",SR,2,subtype="VORBIS",compression_level=.32) as stream:
        for start in range(0,length,4096):
            stream.write(mix[start:start+4096])
    data,rate = sf.read(filename)
    rms = 20*np.log10(data.std())
    peak = np.abs(data).max()
    assert len(data)==length and rate==SR and peak<.98 and -21<rms<-15, title
    assert np.min(data.reshape(-1,2).std(axis=0))>.08, title
    print(f"{title:20} {length/SR:7.2f}s  {peak:.3f} peak  {rms:.2f} dB RMS",flush=True)


if __name__=="__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    for category, records in CHARTS.items():
        for number, record in enumerate(records):
            compose(category,number,record)
    catalog()
