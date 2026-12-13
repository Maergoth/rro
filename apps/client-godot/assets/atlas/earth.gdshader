shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

// Numeric channels in geographic coordinates. No sRGB decoding.
uniform sampler2D terrain : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_ids : filter_linear_mipmap, repeat_enable;
uniform float selected = 1.0;
uniform float hovered = 0.0;
uniform float markets = 63.0;
varying vec3 surface;

void vertex() {
	surface = VERTEX;
}

void fragment() {
	vec3 p = normalize(surface);
	vec2 uv = vec2(0.5 + atan(p.x, p.z) / TAU, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / PI);
	uv.y = clamp(uv.y, 0.00025, 0.99975);
	// Wrap the longitude derivatives across the antimeridian before sampling mip levels.
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	// Keep anisotropic footprints near the poles from sampling the opposite pole.
	dx.x = clamp(dx.x, -0.009, 0.009);
	dy.x = clamp(dy.x, -0.009, 0.009);
	vec3 geo = textureGrad(map_ids, uv, dx, dy).rgb;
	vec3 relief = textureGrad(terrain, uv, dx, dy).rgb;
	float polar = smoothstep(0.998, 1.0, abs(p.y));
	geo = mix(geo,vec3(step(p.y,0.0),0.0,0.0),polar);
	relief = mix(relief,p.y>0.0?vec3(0.4,0.6,0.75):vec3(0.93,0.95,0.98),polar);
	float zone = round(textureLod(map_ids, uv, 0.0).b * (255.0 / 32.0));
	bool available = zone > 0.0 && mod(floor(markets/exp2(zone-1.0)),2.0)>0.5;
	float focus = float(zone == selected && zone > 0.0);
	float hover = float(zone == hovered && zone > 0.0 && zone != selected);
	vec3 n = normalize(NORMAL);
	float rim = 1.0 - clamp(n.z, 0.0, 1.0);
	float sun = dot(n,normalize(vec3(-0.52, 0.68, 0.62)));
	float ice = smoothstep(0.73, 0.93, relief.b);
	float dry = smoothstep(-0.10, 0.09, relief.r - relief.g);
	float valleys = (relief.g - 0.73)*1.6;
	vec3 ground = mix(vec3(0.20,0.54,0.39), vec3(0.84,0.68,0.42), dry);
	ground += vec3(0.9,1.1,1.0)*valleys + 0.02;
	ground = mix(ground, vec3(0.90,0.96,0.92), ice);
	ground = mix(ground, vec3(1.0,0.69,0.25) + valleys, 0.60*focus);
	ground += hover * 0.13;
	ground *= 1.0-0.34*geo.g;
	ground += vec3(0.50,0.32,0.10)*geo.g*focus;

	float shelf = clamp((relief.b-0.70)*6.4,0.0,1.0);
	vec3 sea = mix(vec3(0.021,0.127,0.257),vec3(0.06,0.49,0.60),shelf);
	sea += vec3(0.04,0.13,0.16)*smoothstep(0.0,0.9,sun);
	// Fine 15-degree graticule, anti-aliased in screen space.
	vec2 grid = vec2(24.0, 12.0);
	vec2 widths = max((abs(dx)+abs(dy))*grid,vec2(0.0001));
	vec2 lines = abs(fract(uv*grid+0.5)-0.5)/widths;
	float ink = (1.0-smoothstep(0.1,0.82,min(lines.x,lines.y))) * (1.0-smoothstep(0.08,0.22,max(widths.x,widths.y)));
	sea += vec3(0.10,0.12,0.12)*ink;
	vec3 color = mix(sea, ground, geo.r);
	color *= (0.48 + 0.57*smoothstep(-0.45,0.75,sun));
	color += vec3(0.015,0.065,0.13) * (1.0-sun);
	color = mix(color,vec3(0.11,0.44,0.66),0.56*pow(rim,2.2));
	color += vec3(0.42,0.73,0.78)*pow(rim,5.0)*(0.68+sun*0.4);
	if (!available) {
		float gray = 0.19 + 0.48*dot(color,vec3(.24,.61,.15));
		color = mix(color,vec3(gray*.97,gray,gray*1.045),smoothstep(.03,.94,geo.r));
	}
	ALBEDO = color;
}
