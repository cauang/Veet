shader_type canvas_item;
// Minigame 1 (CG): Feixe radial da Lanterna Clinica na caixa de batalha.
// Escurece a caixa e revela um cone de luz quente onde o jogador aponta.

uniform vec2 foco_uv = vec2(0.5, 0.5);
uniform float raio_uv = 0.24;
uniform float proporcao = 1.833;

void fragment() {
	vec2 d = UV - foco_uv;
	d.x *= proporcao;
	float dist = length(d);

	// Mascara de escuridao suave fora do feixe
	float escuro = smoothstep(raio_uv * 0.55, raio_uv * 1.15, dist);
	// Halo quente dentro do feixe
	float halo = (1.0 - smoothstep(0.0, raio_uv * 1.05, dist)) * 0.22;

	vec3 cor_escura = vec3(0.015, 0.02, 0.04);
	vec3 cor_luz = vec3(1.0, 0.92, 0.68);
	vec3 rgb = mix(cor_luz, cor_escura, escuro);
	float alfa = clamp(escuro * 0.93 + halo * (1.0 - escuro), 0.0, 0.94);

	COLOR = vec4(rgb, alfa);
}
