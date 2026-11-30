extends Control
## Modal de Creditos do Veet (equipe Capivara Studios, licencas e fontes).

signal fechado()

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const SHADER_ESMAECIDO: Shader = preload("res://shaders/fundo_esmaecido.gdshader")

var _audio: Node


func _ready() -> void:
	visible = false
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_construir()


func _unhandled_input(evento: InputEvent) -> void:
	if visible and (evento.is_action_pressed("ui_cancel") or evento.is_action_pressed("ui_accept")):
		fechar()
		get_viewport().set_input_as_handled()


func abrir() -> void:
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func fechar() -> void:
	if not visible:
		return
	if _audio != null and _audio.has_method("clique"):
		_audio.call("clique")
	visible = false
	fechado.emit()


func _construir() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var fundo := ColorRect.new()
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.color = Color(0.05, 0.05, 0.08, 0.78)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_ESMAECIDO
	fundo.material = mat
	add_child(fundo)

	var painel := PanelContainer.new()
	painel.anchor_left = 0.5
	painel.anchor_top = 0.5
	painel.anchor_right = 0.5
	painel.anchor_bottom = 0.5
	painel.offset_left = -440.0
	painel.offset_top = -270.0
	painel.offset_right = 440.0
	painel.offset_bottom = 270.0
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.957, 0.922, 0.851, 1.0)
	est.border_color = Color(0.294, 0.227, 0.180, 1.0)
	est.set_border_width_all(4)
	painel.add_theme_stylebox_override("panel", est)
	add_child(painel)

	var margem := MarginContainer.new()
	margem.add_theme_constant_override("margin_left", 28)
	margem.add_theme_constant_override("margin_top", 24)
	margem.add_theme_constant_override("margin_right", 28)
	margem.add_theme_constant_override("margin_bottom", 24)
	painel.add_child(margem)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margem.add_child(col)

	col.add_child(_lbl("CRÉDITOS · VEET", 16, Color(0.294, 0.227, 0.180), HORIZONTAL_ALIGNMENT_CENTER))

	var texto := """CAPIVARA STUDIOS — UNIFOR
Equipe: Cauan Gomes · João Victor · Julia Ferreira

MOTOR E TECNOLOGIA
Godot Engine 4 (GDScript, 2D, Shaders GLSL)

TIPOGRAFIA
Press Start 2P — CodeMan38 (SIL OFL 1.1)

ÁUDIO E TRILHAS
Efeitos sintetizados no projeto (vozes, passarinho, carimbo, ECG)
Trilhas ambiente e SFX de terceiros listados em CREDITOS.md
(idoberg, 11325622, Banny Fernandes, u_c2qquy9wvl, universfield,
Dragon Studio, puyopuyomegafan1234, alphix, u_xg7ssi08yr)

AVISO CLÍNICO
Casos baseados na clínica de felinos com adaptações lúdicas;
uso educativo (validação com docente de Medicina Veterinária UNIFOR)."""

	var corpo := _lbl(texto, 10, Color(0.294, 0.227, 0.180), HORIZONTAL_ALIGNMENT_LEFT)
	corpo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(corpo)

	var btn := Button.new()
	btn.text = "FECHAR [ESC]"
	btn.custom_minimum_size = Vector2(220, 40)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", FONTE)
	btn.add_theme_font_size_override("font_size", 11)
	btn.pressed.connect(fechar)
	col.add_child(btn)


func _lbl(texto: String, tam: int, cor: Color, alinhamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = alinhamento
	l.add_theme_font_override("font", FONTE)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("line_spacing", 7)
	return l
