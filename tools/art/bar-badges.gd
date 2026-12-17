extends SceneTree
## From the repository root, run Godot with --headless --path apps/client-godot --script ../../tools/art/bar-badges.gd
const STYLE := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="1024" height="1024">
<defs>
<linearGradient id="gold"><stop stop-color="#99532d"/><stop offset=".31" stop-color="#ffef9e"/><stop offset=".7" stop-color="#f2ac3a"/><stop offset=".95" stop-color="#ffe6a1"/></linearGradient>
<linearGradient id="ink" x1="0" y1="0" x2=".75" y2="1"><stop stop-color="#112756"/><stop offset=".38" stop-color="#44549c"/><stop offset="1" stop-color="#071b47"/></linearGradient>
<linearGradient id="ice"><stop stop-color="#50bebe"/><stop offset=".29" stop-color="#eeffff"/><stop offset=".72" stop-color="#4cdce1"/><stop offset="1" stop-color="#a4fffa"/></linearGradient>
<linearGradient id="plum" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#ec81b4"/><stop offset="1" stop-color="#95429b"/></linearGradient>
</defs>
<g stroke="#09173c" stroke-width="7" stroke-linejoin="round" stroke-linecap="round" fill="url(#gold)">"""
const SYMBOLS := {
	"bartender":"""<path d="M120 120h16v70q0 17 46 20q16 4 8 14H66q-8-10 8-14q46-3 46-20Z"/>
<path fill="url(#ice)" d="M20 46h216L133 157h-10Z"/><path fill="url(#plum)" d="M58 81h140l-70 74Z"/>
<path d="M19 40h218v15H19Z"/><path fill="none" stroke="#285741" d="M195 18l-61 80"/>
<circle cx="166" cy="58" r="24" fill="#90cf46"/><circle cx="155" cy="56" r="9" stroke="none" fill="#ff6667"/>
<path fill="none" stroke="white" stroke-width="8" d="M92 97l20 23"/>""",
	"mixing":"""<g transform="rotate(18 128 128)"><rect x="91" y="17" width="74" height="51" rx="12" fill="url(#ice)"/>
<path d="M91 53h74q31 7 33 48H58q2-41 33-48Z"/><path d="M58 88h140l-23 139H81Z" fill="url(#ink)"/>
<rect x="52" y="87" width="152" height="22" rx="7"/><path d="M79 207h98v25H79Z"/>
<path d="M128 124l11 21 21 11-21 11-11 21-11-21-21-11 21-11Z"/></g>""",
	"frozen":"""<path d="M153 50h62q25 0 20 26l-8 31q-4 18-28 23l-40 4v-19l41-9 10-36h-57Z"/>
<path d="M45 40h147l-22 132H78L51 74 26 50Z" fill="url(#ice)"/><path fill="url(#plum)" d="M60 93q30-20 63-6t61-6l-14 83H78Z"/>
<path d="M49 23h145v25H49Z" fill="url(#ink)"/><path d="M110 12h36v15h-36Z"/>
<path stroke="white" fill="none" d="M81 70l10 44"/>
<path fill="url(#ink)" d="M77 155h97l26 63q4 16-16 16H67q-16 0-13-16Z"/><path d="M75 148h101v22H75Z"/>
<circle cx="126" cy="201" r="19"/><path d="M126 201l5-13"/>""",
	"stock":"""<path d="M64 25h39v49q32 13 32 47v91q0 17-14 17H43q-14 0-14-17v-91q0-33 35-47Z" fill="url(#ink)"/>
<rect x="58" y="18" width="52" height="31" rx="6"/><path d="M30 128h105v63H30Z"/><circle cx="82" cy="159" r="17" fill="url(#plum)"/>
<path fill="url(#ice)" d="M158 53h34v49q27 12 27 45v69q0 16-16 16h-56q-16 0-16-16v-69q0-33 27-45Z"/>
<rect x="151" y="47" width="48" height="26" rx="6"/><path fill="url(#plum)" d="M131 146h88v51h-88Z"/>
<path d="M175 154l16 17-16 17-16-17Z"/><path fill="none" stroke="white" d="M64 94l-9 15"/>"""
}

func _initialize() -> void:
	for id in SYMBOLS:
		var image:=Image.new()
		var status:=image.load_svg_from_string(STYLE+SYMBOLS[id]+"</g></svg>")
		if status!=OK:
			quit(1)
			return
		image.resize(256,256,Image.INTERPOLATE_LANCZOS)
		var file:=ProjectSettings.globalize_path("res://../../artwork/props/skill-"+id+".png").simplify_path()
		if image.save_png(file)!=OK:
			quit(1)
			return
	quit()
