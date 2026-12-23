extends RefCounted
## One Godot unit is one metre. Keep the wardrobe source in rig space.
## Head and shoe measurements come from tools/three/yardstick.gd.
const ACTOR:=.96
const EYE:=1.60
# Rest pelvis and gap above the cushion are in rig space. Seat surfaces
# and the eye rise above each surface are in world metres.
const PELVIS_GAP:=.084
const DINING_SURFACE:=.410
const SEATED_RISE:=EYE-(.900-PELVIS_GAP)*ACTOR
const DINING_EYE:=DINING_SURFACE+SEATED_RISE
