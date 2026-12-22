shader_type spatial;

uniform float browning : hint_range(0.0, 1.0) = 0.;
#include "res://scripts/meal_detail.gdshaderinc"

void vertex() {
	plated=VERTEX;
	face=NORMAL;
	// Service meshes store sRGB vertex paint. Age only the food before
	// converting to the renderer's working colour space.
	vec3 paint = mix(COLOR.rgb, vec3(69.0, 34.0, 14.0) / 255.0, UV.x * browning);
	if (!OUTPUT_IS_SRGB) {
		paint = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), paint));
	}
	COLOR.rgb = paint;
}
