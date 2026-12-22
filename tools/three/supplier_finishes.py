"""Authored supplier finishes in sRGB. Separate exterior, inset and hardware.
Line and Arc alternate within each tier. Vehicle paints live with their coachwork.
"""
FINISH = {
    "a": ("f7a921","174364","e2ebeb"), # Marigold
    "b": ("2770cc","eff5df","bed7e3"), # Porcelain blue
    "c": ("ec5237","ffeabc","fbd298"), # Persimmon
    "d": ("16ad9b","fff6d5","e5edef"), # Sea glass
    "e": ("ebeee3","26639e","9ed9eb"), # Alpine
    "f": ("f4e8d2","d93c38","f3bc76"), # Soda shop
    "g": ("17574b","18b591","ffc65d"), # Malachite
    "h": ("84412b","e79745","efb852"), # Walnut
    "i": ("163857","287ec9","ffbf62"), # Harbor
    "j": ("923562","e75973","ffcd8c"), # Hibiscus
    "k": ("51bbdc","135377","edf4ed"), # Glacier
    "l": ("d4dfe8","117e8a","80e2cf"), # Brushed alloy
    "m": ("7e4eac","f8c995","fcd87e"), # Aster
    "n": ("fbe9bd","23b290","ecc169"), # Pistachio
    "o": ("ee7426","294054","f6d65e"), # Signal
    "p": ("1f3748","df6a32","f3ba72"), # Copper
    "q": ("acc947","235965","f9f3bf"), # Citron
    "r": ("ac273e","ffb73f","fff4cd"), # Cranberry
    "s": ("204281","67cbef","f4cc85"), # Cerulean
    "t": ("1f2938","38ceb3","ccede8"), # Graphite
    "u": ("d88b48","224b61","f4d6a3"), # Oak
    "v": ("68c9b6","185476","e5f8f3"), # Mint
    "w": ("fff2d9","8d304c","edbf68"), # Bone
    "x": ("e9c378","19455b","ffe8ad"), # Champagne
    "y": ("e56a83","ffe9ad","e4f5ef"), # Rose
    "z": ("41556b","f1bb3c","bed3e3"), # Workwear
}
RANGES = {
    "curb":"zobqat","gate":"ocbkgi","charger":"azeldt","pickup-zone-sign":"ubcqir",
    "board":"uhncdg","marquee":"hfbdrm","blade":"ubrcgj","direction-sign":"hcodsi",
    "banner":"qfbdjr","awning":"ucabgm","bench":"ubcdpg","kiosk":"zcelmt",
    "parasol":"habdrm","heater":"oucbpt","patio-rail":"hubqpg","ash":"zbocgt",
    "pallet":"uhboqg","highchair":"ucbnyg","tree":"uhdmgi","flatmop":"ubqkot",
    "dumpster":"obqdrt","barrel":"zarbgt","trap":"zolbpt",
    "reach-in-refrigerator":"zfebgt","upright-freezer":"bolnsi","chest-freezer":"kfdqip",
    "deli-display-case":"ufblgj","ice-machine":"ekbfst","wine-refrigerator":"hcrdgj",
    "blast-chiller":"zblept","staff-locker":"zqbcgi","handwashing-sink":"ufldig",
    "pizza-oven":"ocbfpr","hot-holding-bath":"zunlbp","exhaust-hood":"zdbepg",
    "tumble-dryer":"zfebgj","toilet":"znekwt","wall-mirror":"hbfdxj",
    "changing-station":"unqbyi","air-conditioner":"belkpt","water-heater":"zekcpt",
    "water-cooler":"ebdnts",
}

def finish(item,index):
    # Other families retain their authored asset and colour contract.
    key=RANGES.get(item["id"],RANGES.get(item["recipe"]))
    if key:return FINISH[key[index]]
    return (("937453","ba6547","505458"),("708776","ccaa72","454d51"),
            ("bd4b38","eee4cb","cedbd4"),("29726e","bbd0c7","c2d1db"),
            ("202f49","d4ae6d","f3bd69"),("722944","ffdfad","e8ac52"))[index]
