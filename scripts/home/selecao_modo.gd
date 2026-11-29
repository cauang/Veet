extends Control
## Tela de Selecao de Modo (aberta ao clicar em JOGAR na Home).
##
## Exibe 2 cards personalizados lado a lado:
##  1. MODO CAMPANHA: leva para a historia normal da residencia (com suporte a save).
##  2. MODO MINIGAMES: abre o seletor para jogar qualquer minigame de forma avulsa.

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const CAIXA_CONFIRMACAO: PackedScene = preload("res://scenes/componentes/caixa_confirmacao.tscn")
const TEX_FIBONACCI: Texture2D = preload("res://assets/animais/fibonacci/exportado/fibonacci_curado_sentado.png")
const TEX_CAPI: Texture2D = preload("res://assets/animais/capivara/exportado/capivara_curado.png")
const TEX_PATINHA: Texture2D = preload("res://assets/patinha/patinha.png")

const COR_MENTA := Color(0.659, 0.835, 0.729)
const COR_OURO := Color(0.949, 0.839, 0.459)
const COR_CREME := Color(0.957, 0.922, 0.851)
const COR_AREIA := Color(0.89, 0.8, 0.64)

var _cards: Array[PanelContainer] = []
var _estilos_normais: Array[StyleBoxFlat] = []
var _estilos_sel: Array[StyleBoxFlat] = []
var _indice := 0
var _bloqueado := false
var _audio: Node
var _confirmacao: CaixaConfirmacao


func _ready() -> void:
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_construir_interface()
	_atualizar_selecao()


func _construir_interface() -> void:
	var raiz := VBoxContainer.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.offset_left = 64.0
	raiz.offset_top = 34.0
	raiz.offset_right = -64.0
	raiz.offset_bottom = -28.0
	raiz.add_theme_constant_override("separation", 24)
	add_child(raiz)

	# Cabecalho
	var cab := VBoxContainer.new()
	cab.add_theme_constant_override("separation", 10)
	raiz.add_child(cab)

	var titulo := _lbl("ESCOLHA O MODO DE JOGO", 22, COR_OURO, HORIZONTAL_ALIGNMENT_CENTER)
	cab.add_child(titulo)

	var sub := _lbl("Use ← → / A D ou o mouse para selecionar · ESC volta ao menu", 10, COR_AREIA, HORIZONTAL_ALIGNMENT_CENTER)
	cab.add_child(sub)

	# Area dos 2 cards personalizados
	var linha_cards := HBoxContainer.new()
	linha_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	linha_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	linha_cards.add_theme_constant_override("separation", 36)
	raiz.add_child(linha_cards)

	var tem_save := GerenciadorProgresso.tem_save_em_andamento()
	var nota_campanha := "Retome ou inicie uma nova semana" if tem_save else "História completa · Segunda a Sexta"
	var badge_campanha := ("SAVE: " + GerenciadorProgresso.resumo_save_curto()).to_upper() if tem_save else "HISTÓRIA · RESIDÊNCIA UNIFOR"

	var card_campanha := _criar_card(
		0,
		"MODO CAMPANHA",
		badge_campanha,
		"Viva o plantão na Clínica Escola: anamnese com tutores, Prontuário clínico, diagnóstico e os chefes da semana.",
		nota_campanha,
		"JOGAR CAMPANHA",
		COR_MENTA,
		Color(0.05, 0.11, 0.10, 0.94),
		TEX_FIBONACCI,
		null
	)
	linha_cards.add_child(card_campanha)

	var card_minigames := _criar_card(
		1,
		"MODO MINIGAMES",
		"PRÁTICA LIVRE · 6 MODOS",
		"Escolha e jogue qualquer minigame de tratamento e esquiva direto, sem turnos nem anamnese: Lanterna, ECG, Febre, Ondas e mais!",
		"Acesso imediato a todos os minigames",
		"ESCOLHER MINIGAME",
		COR_OURO,
		Color(0.11, 0.08, 0.05, 0.94),
		TEX_CAPI,
		TEX_PATINHA
	)
	linha_cards.add_child(card_minigames)

	# Rodape com botao Voltar
	var rodape := HBoxContainer.new()
	rodape.alignment = BoxContainer.ALIGNMENT_CENTER
	raiz.add_child(rodape)

	var btn_voltar := Button.new()
	btn_voltar.text = "VOLTAR AO MENU [ESC]"
	btn_voltar.custom_minimum_size = Vector2(300, 44)
	btn_voltar.focus_mode = Control.FOCUS_NONE
	btn_voltar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_voltar.add_theme_font_override("font", FONTE)
	btn_voltar.add_theme_font_size_override("font_size", 11)
	var est_v := StyleBoxFlat.new()
	est_v.bg_color = Color(0.04, 0.05, 0.08, 0.92)
	est_v.border_color = COR_AREIA
	est_v.set_border_width_all(3)
	var est_vh := est_v.duplicate() as StyleBoxFlat
	est_vh.border_color = COR_OURO
	btn_voltar.add_theme_stylebox_override("normal", est_v)
	btn_voltar.add_theme_stylebox_override("hover", est_vh)
	btn_voltar.add_theme_stylebox_override("pressed", est_vh)
	btn_voltar.add_theme_color_override("font_color", COR_AREIA)
	btn_voltar.add_theme_color_override("font_hover_color", COR_OURO)
	btn_voltar.mouse_entered.connect(_tocar_hover)
	btn_voltar.pressed.connect(_voltar)
	rodape.add_child(btn_voltar)


func _criar_card(indice: int, titulo_txt: String, badge_txt: String, desc_txt: String,
		rodape_txt: String, botao_txt: String, cor_destaque: Color, cor_fundo: Color,
		tex_principal: Texture2D, tex_extra: Texture2D) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(490, 480)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var est_n := StyleBoxFlat.new()
	est_n.bg_color = cor_fundo
	est_n.border_color = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.55)
	est_n.set_border_width_all(3)
	est_n.set_corner_radius_all(8)
	est_n.shadow_color = Color(0, 0, 0, 0.45)
	est_n.shadow_size = 10

	var est_s := est_n.duplicate() as StyleBoxFlat
	est_s.border_color = cor_destaque
	est_s.set_border_width_all(5)
	est_s.bg_color = cor_fundo.lightened(0.06)

	_estilos_normais.append(est_n)
	_estilos_sel.append(est_s)
	card.add_theme_stylebox_override("panel", est_n)

	var margem := MarginContainer.new()
	margem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margem.add_theme_constant_override("margin_left", 26)
	margem.add_theme_constant_override("margin_top", 22)
	margem.add_theme_constant_override("margin_right", 26)
	margem.add_theme_constant_override("margin_bottom", 22)
	card.add_child(margem)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 14)
	margem.add_child(col)

	# Selo superior
	var badge := _lbl(badge_txt, 9, cor_destaque, HORIZONTAL_ALIGNMENT_CENTER)
	badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(badge)

	# Vitrine ilustrada do card
	var vitrine := PanelContainer.new()
	vitrine.custom_minimum_size = Vector2(0, 175)
	vitrine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var est_vit := StyleBoxFlat.new()
	est_vit.bg_color = Color(0.02, 0.03, 0.05, 0.65)
	est_vit.border_color = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.4)
	est_vit.set_border_width_all(2)
	est_vit.set_corner_radius_all(6)
	vitrine.add_theme_stylebox_override("panel", est_vit)
	col.add_child(vitrine)

	var linha_art := HBoxContainer.new()
	linha_art.alignment = BoxContainer.ALIGNMENT_CENTER
	linha_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linha_art.add_theme_constant_override("separation", 16)
	vitrine.add_child(linha_art)

	var art := TextureRect.new()
	art.texture = tex_principal
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.custom_minimum_size = Vector2(156, 156)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linha_art.add_child(art)

	if tex_extra != null:
		var extra := TextureRect.new()
		extra.texture = tex_extra
		extra.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		extra.custom_minimum_size = Vector2(64, 64)
		extra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		extra.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		extra.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		linha_art.add_child(extra)

	var lbl_tit := _lbl(titulo_txt, 17, COR_CREME, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(lbl_tit)

	var lbl_desc := _lbl(desc_txt, 10, COR_AREIA, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(lbl_desc)

	var lbl_nota := _lbl(rodape_txt, 8, Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	lbl_nota.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(lbl_nota)

	var btn := Button.new()
	btn.text = botao_txt
	btn.custom_minimum_size = Vector2(0, 44)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONTE)
	btn.add_theme_font_size_override("font_size", 12)
	var est_b := StyleBoxFlat.new()
	est_b.bg_color = cor_destaque
	est_b.border_color = Color(0.18, 0.14, 0.11)
	est_b.set_border_width_all(3)
	var est_bh := est_b.duplicate() as StyleBoxFlat
	est_bh.bg_color = cor_destaque.lightened(0.14)
	btn.add_theme_stylebox_override("normal", est_b)
	btn.add_theme_stylebox_override("hover", est_bh)
	btn.add_theme_stylebox_override("pressed", est_bh)
	btn.add_theme_color_override("font_color", Color(0.12, 0.09, 0.07))
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.06, 0.04))
	btn.pressed.connect(_ativar_card.bind(indice))
	col.add_child(btn)

	card.mouse_entered.connect(_selecionar.bind(indice))
	card.gui_input.connect(_on_card_gui_input.bind(indice))
	_cards.append(card)
	return card


func _on_card_gui_input(evento: InputEvent, indice: int) -> void:
	if evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT:
		_indice = indice
		_ativar_card(indice)


func _unhandled_input(evento: InputEvent) -> void:
	if _bloqueado:
		return
	if evento.is_action_pressed("ui_left") or evento.is_action_pressed("ui_right") \
			or _eh_tecla(evento, KEY_A) or _eh_tecla(evento, KEY_D):
		_selecionar(1 - _indice)
		get_viewport().set_input_as_handled()
	elif evento.is_action_pressed("ui_accept"):
		_ativar_card(_indice)
		get_viewport().set_input_as_handled()
	elif evento.is_action_pressed("ui_cancel"):
		_voltar()
		get_viewport().set_input_as_handled()


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


func _selecionar(i: int) -> void:
	if i == _indice:
		return
	_indice = i
	_tocar_hover()
	_atualizar_selecao()


func _atualizar_selecao() -> void:
	for i in range(_cards.size()):
		var sel := i == _indice
		var card := _cards[i]
		card.add_theme_stylebox_override("panel", _estilos_sel[i] if sel else _estilos_normais[i])
		card.pivot_offset = card.size * 0.5
		create_tween().tween_property(card, "scale", Vector2(1.03, 1.03) if sel else Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)


func _ativar_card(i: int) -> void:
	if _bloqueado:
		return
	if i == 0:
		if GerenciadorProgresso.tem_save_em_andamento():
			if _audio != null and _audio.has_method("clique"):
				_audio.call("clique")
			if _confirmacao == null:
				_confirmacao = CAIXA_CONFIRMACAO.instantiate()
				add_child(_confirmacao)
				_confirmacao.confirmado.connect(_iniciar_nova_campanha)
			_confirmacao.perguntar(
				"NOVA CAMPANHA",
				"Você já tem um plantão salvo (%s).\nDeseja apagar o progresso atual e começar uma nova semana?" % GerenciadorProgresso.resumo_save_curto(),
				"SIM, RECOMEÇAR",
				"CANCELAR"
			)
			return
		_iniciar_nova_campanha()
	else:
		_bloqueado = true
		if _audio != null and _audio.has_method("confirmar"):
			_audio.call("confirmar")
		GerenciadorCenas.ir_para("minigames")


func _iniciar_nova_campanha() -> void:
	_bloqueado = true
	if _audio != null and _audio.has_method("confirmar"):
		_audio.call("confirmar")
	GerenciadorCenas.iniciar_jogo()


func _continuar_campanha_salva() -> void:
	_bloqueado = true
	if _audio != null and _audio.has_method("confirmar"):
		_audio.call("confirmar")
	GerenciadorCenas.continuar_jogo()


func _voltar() -> void:
	if _bloqueado:
		return
	_bloqueado = true
	if _audio != null and _audio.has_method("clique"):
		_audio.call("clique")
	GerenciadorCenas.voltar_ao_menu()


func _tocar_hover() -> void:
	if _audio != null and _audio.has_method("hover"):
		_audio.call("hover")


func _lbl(texto: String, tam: int, cor: Color, alinhamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = alinhamento
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", FONTE)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("line_spacing", 7)
	return l
