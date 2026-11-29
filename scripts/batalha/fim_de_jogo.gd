extends Control
## Modal de fim de jogo exibido quando o Vinculo da patinha chega a zero.
##
## A navegacao fica com quem instancia o modal: ele apenas emite os sinais
## "tentar_novamente" e "voltar_ao_menu".

signal tentar_novamente()
signal voltar_ao_menu()

@onready var painel: PanelContainer = $Centro/Painel
@onready var btn_tentar: Button = %BtnTentarNovamente
@onready var btn_voltar: Button = %BtnVoltarMenu

var _audio: Node
var _tween: Tween
var _lbl_dica: Label


func _ready() -> void:
	visible = false
	_audio = get_node_or_null("/root/GerenciadorAudio")

	btn_tentar.pressed.connect(_on_tentar)
	btn_voltar.pressed.connect(_on_voltar)
	btn_tentar.mouse_entered.connect(_som_hover)
	btn_voltar.mouse_entered.connect(_som_hover)
	painel.resized.connect(_atualizar_pivo)


func abrir(dica := "") -> void:
	if visible:
		return

	if dica != "":
		_garantir_label_dica()
		_lbl_dica.text = "Dica da Dra. Helena:\n" + dica
		_lbl_dica.visible = true
	elif _lbl_dica != null:
		_lbl_dica.visible = false

	# Garante tamanho/ancoras corretos mesmo quando filho de Node2D via CanvasLayer.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp := get_viewport_rect().size
	if vp.x > 0.0 and vp.y > 0.0:
		size = vp
		position = Vector2.ZERO

	visible = true
	modulate.a = 0.0
	painel.scale = Vector2(0.92, 0.92)
	_atualizar_pivo()

	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(painel, "scale", Vector2.ONE, 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	btn_tentar.grab_focus()


func _atualizar_pivo() -> void:
	painel.pivot_offset = painel.size * 0.5


func _garantir_label_dica() -> void:
	if _lbl_dica != null:
		return
	var caixa := painel.find_child("Coluna", true, false)
	if caixa == null:
		for filho in painel.get_children():
			if filho is MarginContainer and filho.get_child_count() > 0:
				caixa = filho.get_child(0)
				break
	if caixa == null:
		return
	_lbl_dica = Label.new()
	_lbl_dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_dica.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_dica.custom_minimum_size = Vector2(460, 0)
	_lbl_dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_dica.add_theme_font_override("font", preload("res://assets/fontes/PressStart2P-Regular.ttf"))
	_lbl_dica.add_theme_font_size_override("font_size", 10)
	_lbl_dica.add_theme_color_override("font_color", Color(0.659, 0.835, 0.729))
	_lbl_dica.add_theme_constant_override("line_spacing", 8)
	caixa.add_child(_lbl_dica)
	if caixa.get_child_count() >= 2:
		caixa.move_child(_lbl_dica, caixa.get_child_count() - 2)


func _on_tentar() -> void:
	_som_clique()
	tentar_novamente.emit()


func _on_voltar() -> void:
	_som_clique()
	voltar_ao_menu.emit()


func _som_hover() -> void:
	if _audio != null and visible:
		_audio.hover()


func _som_clique() -> void:
	if _audio != null:
		_audio.clique()
