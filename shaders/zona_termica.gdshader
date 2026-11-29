shader_type canvas_item;
// Minigame 4 (CG): Zona de Conforto Termico sobre a caixa de batalha.
// Fora do circulo seguro: ondas de calor avermelhadas com leve distorcao.
// Dentro do circulo seguro: clareira fresca em verde-menta/azul-pastel com anel nitido.

uniform vec2 centro_uv = vec2(0.5, 0.5);
uniform float raio_uv = 0.22;
uniform float proporcao = 1.833; // largura / altura da caixa (550 / 300)
uniform float reduzir_efeitos = 0.0;

void fragment() {
	vec2 delta = UV - centro_uv;
	delta.x *= proporcao;
	float dist = length(delta);

	float onda = sin(UV.y * 36.0 + TIME * 5.0) * 0.012 * (1.0 - reduzir_efeitos);
	float dist_anim = dist + onda;

	float borda_anel = smoothstep(raio_uv + 0.015, raio_uv, abs(dist - raio_uv) + raio_uv);
	float fora = smoothstep(raio_uv - 0.01, raio_uv + 0.03, dist_anim);

	// Calor quente fora da zona segura
	float pulso = 0.78 + 0.22 * sin(TIME * 4.5) * (1.0 - reduzir_efeitos);
	vec4 cor_calor = vec4(0.86, 0.30, 0.16, 0.40 * pulso);
	// Frescor suave dentro da zona segura
	vec4 cor_fresco = vec4(0.55, 0.85, 0.76, 0.16);
	vec4 cor_anel = vec4(0.659, 0.835, 0.729, 0.92);

	vec4 res = mix(cor_fresco, cor_calor, fora);
	// Desenha anel claro na fronteira da zona
	float anel = 1.0 - smoothstep(0.0, 0.016, abs(dist - raio_uv));
	res = mix(res, cor_anel, anel * 0.85);
	COLOR = res;
}
