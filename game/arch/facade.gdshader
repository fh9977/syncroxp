shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D fittings : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D panes : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	// UV2 holds the finish and the lamp or interior intensity. Sample the
	// quadrants with unwrapped gradients to keep sharp grain at low angles.
	float kind = floor(UV2.x + 0.5);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec3 color = COLOR.rgb * COLOR.rgb;
	float rough = .82;
	float spec = .23;
	if (kind < 3.5) {
		vec2 quadrant = vec2(mod(kind, 2.), floor(kind * .5));
		vec2 tile = quadrant * .5 + .003 + fract(UV) * .494;
		vec3 diffuse = textureGrad(sheet, tile, dx * .494, dy * .494).rgb;
		color *= diffuse * 1.12;
		rough = .9 - .19 * diffuse.r;
	} else if (abs(kind - 5.) > .5) {
		if (kind < 5.5) { color *= textureGrad(fittings, UV, dx, dy).rgb; }
		if (kind > 5.5) {
			color *= textureGrad(panes, UV, dx, dy).rgb;
			vec3 reflection = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.)).xyz;
			float sky = smoothstep(-.18, .34, reflection.y);
			color += sky * vec3(.038, .069, .095);
			rough = .23;
			spec = .56;
		}
	}
	// Replace the winter finish only on pale, upward-facing caps.
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz;
	if (kind < 5.5 && up.y > .58 && color.r > .49 && color.b > .55 && color.b > color.r * .95) {
		color = vec3(.153,.083,.048) * (.88 + .21 * color.g);
	}
	ALBEDO = color;
	SPECULAR = spec;
	ROUGHNESS = rough;
	EMISSION = color * UV2.y;
}
