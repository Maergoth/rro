extends RefCounted
## Match the section swatches in the office, at the stand and on the POS.
const COLORS:=[Color("80e4be"),Color("ffcc7f"),Color("93c8ff"),Color("fba5bf"),
	Color("d5b6ff"),Color("ccdf70"),Color("79dbe9"),Color("ff9b7f"),
	Color("fff39c"),Color("91cf7a")]

static func section_color(index:int) -> Color:
	if index<0:return Color("cad7dd")
	if index<COLORS.size():return COLORS[index]
	return Color.from_hsv(fmod(index*.618034,1.),.46,.95)
