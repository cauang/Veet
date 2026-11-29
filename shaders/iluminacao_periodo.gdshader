shader_type canvas_item;
// Iluminacao por periodo do dia na clinica escola da UNIFOR (Narrativa secao 1):
//   0 = manha clara (quente suave), 1 = tarde dourada, 2 = noite azulada.

uniform int periodo : hint_range(0, 2) = 2;
uniform float intensidade : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 tom = vec3(0.45, 0.58, 0.85);   // noite azulada
	if (periodo == 0) {
		tom = vec3(1.0, 0.96, 0.86);     // manha clara
	} else if (periodo == 1) {
		tom = vec3(1.0, 0.78, 0.52);     // tarde dourada
	}
	vec3 misturado = mix(base.rgb, base.rgb * tom + tom * 0.18, intensidade);
	COLOR = vec4(misturado, base.a) * COLOR;
}
