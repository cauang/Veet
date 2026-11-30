shader_type canvas_item;
// Outline e brilho suave para sprites pixel art do paciente (GDD secao 7).
// Preserva pixels nitidos (filter_nearest) e permite destacar o paciente
// conforme o estado emocional (aliviado, curado, agressivo, dor).

uniform vec4 cor_outline : source_color = vec4(0.949, 0.839, 0.459, 1.0);
uniform float forca_outline : hint_range(0.0, 1.0) = 0.0;
uniform float espessura : hint_range(0.5, 3.0) = 1.5;
uniform float brilho_interno : hint_range(0.0, 0.5) = 0.0;
uniform float pulso_velocidade : hint_range(0.0, 10.0) = 3.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float pulso = 0.7 + 0.3 * sin(TIME * pulso_velocidade);
	float a_outline = forca_outline * pulso;

	if (tex.a < 0.1 && a_outline > 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * espessura;
		float vizinho = 0.0;
		vizinho = max(vizinho, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		vizinho = max(vizinho, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		vizinho = max(vizinho, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		vizinho = max(vizinho, texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		if (vizinho > 0.2) {
			COLOR = vec4(cor_outline.rgb, cor_outline.a * a_outline);
		} else {
			COLOR = vec4(0.0);
		}
	} else {
		vec3 cor_final = mix(tex.rgb, cor_outline.rgb, brilho_interno * pulso);
		COLOR = vec4(cor_final, tex.a) * COLOR;
	}
}
