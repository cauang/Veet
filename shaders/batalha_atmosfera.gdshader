shader_type canvas_item;
// Atmosfera reativa da batalha (destaque tecnico de CG - GDD secao 7):
//  - Ondas de calor / distorcao UV durante sintomas de dor ou febre;
//  - Dessaturacao progressiva e pulso de vinheta proporcional ao Estresse.

uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;
uniform float estresse_norm : hint_range(0.0, 1.0) = 0.0;
uniform float intensidade_calor : hint_range(0.0, 1.0) = 0.0;
uniform float intensidade_dor : hint_range(0.0, 1.0) = 0.0;
uniform float reduzir_efeitos : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	float fator_mov = 1.0 - reduzir_efeitos;

	// Distorcao de ondas de calor / dor no fundo.
	float forca_onda = (intensidade_calor * 0.0045 + intensidade_dor * 0.0022) * fator_mov;
	if (forca_onda > 0.0001) {
		uv.x += sin(uv.y * 28.0 + TIME * 4.2) * forca_onda;
		uv.y += cos(uv.x * 22.0 + TIME * 3.1) * forca_onda * 0.65;
	}

	vec3 cor = texture(tela, clamp(uv, vec2(0.001), vec2(0.999))).rgb;

	// Dessaturacao progressiva com o Estresse do paciente.
	float luma = dot(cor, vec3(0.299, 0.587, 0.114));
	float dessat = clamp(estresse_norm * 0.62, 0.0, 0.62);
	cor = mix(cor, vec3(luma), dessat);

	// Tingimento quente de febre ou pulso avermelhado de estresse/dor nas bordas.
	float dist_centro = distance(SCREEN_UV, vec2(0.5));
	float borda = smoothstep(0.28, 0.85, dist_centro);
	float pulso = 0.72 + 0.28 * sin(TIME * (2.5 + estresse_norm * 4.0)) * fator_mov;

	vec3 tom_estresse = vec3(0.52, 0.14, 0.16);
	vec3 tom_febre = vec3(0.75, 0.34, 0.16);
	float forca_vinheta = clamp((estresse_norm * 0.42 + intensidade_dor * 0.22) * borda * pulso, 0.0, 0.68);
	cor = mix(cor, tom_estresse, forca_vinheta);
	cor = mix(cor, tom_febre, intensidade_calor * 0.22 * (0.5 + 0.5 * borda));

	COLOR = vec4(cor, 1.0);
}
