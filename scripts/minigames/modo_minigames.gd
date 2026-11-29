extends Control
## Modo Minigames (pratica livre sem turnos, exames nem dialogos).
##
## Exibe os cards de todos os minigames do jogo para selecionar e jogar na hora,
## reaproveitando diretamente Caixinha (esquivas + shaders) e MinigamesClinicos
## (Lanterna Clinica, Ritmo ECG e Procedimento Final).

enum Estado { SELECAO, JOGANDO, RESULTADO }

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const SCRIPT_MINIGAMES = preload("res://scripts/batalha/minigames_clinicos.gd")
const SHADER_ATMOSFERA: Shader = preload("res://shaders/batalha_atmosfera.gdshader")

const COR_OURO := Color(0.949, 0.839, 0.459)
const COR_MENTA := Color(0.659, 0.835, 0.729)
const COR_AREIA := Color(0.89, 0.8, 0.64)
const COR_CREME := Color(0.957, 0.922, 0.851)
const COR_AZUL := Color(0.55, 0.82, 0.96)
const COR_LARANJA := Color(0.92, 0.60, 0.36)
const COR_ALERTA := Color(0.851, 0.424, 0.424)

const MINIGAMES: Array[Dictionary] = [
	{
		"id": "lanterna_clinica",
		"motor": "clinico",
		"cfg": {"moveis": true},
		"titulo": "LANTERNA CLÍNICA",
		"tag": "SHADER DE LUZ 2D",
		"cor": Color(0.949, 0.839, 0.459),
		"desc": "Ilumine no escuro e escaneie os 3 focos escondidos na pelagem.",
		"controles": "Mouse ou WASD/Setas",
		"shader": "",
	},
	{
		"id": "ritmo_ecg",
		"motor": "clinico",
		"cfg": {},
		"titulo": "RITMO DO ECG",
		"tag": "ESTETOSCÓPIO",
		"cor": Color(0.659, 0.835, 0.729),
		"desc": "Acerte o tempo do batimento cardíaco para acalmar o paciente.",
		"controles": "ESPAÇO, ENTER ou Clique",
		"shader": "",
	},
	{
		"id": "respeito_espaco",
		"motor": "esquiva",
		"padrao": "respeito_espaco",
		"duracao": 12.0,
		"titulo": "RESPEITE O ESPAÇO",
		"tag": "ONDAS AZUL/LARANJA",
		"cor": Color(0.55, 0.82, 0.96),
		"desc": "Fique imóvel nas ondas azuis, mova-se nas laranjas e pegue corações!",
		"controles": "WASD ou Setas",
		"shader": "dor",
	},
	{
		"id": "calor_febre",
		"motor": "esquiva",
		"padrao": "calor_febre",
		"duracao": 12.0,
		"titulo": "ZONA DE FEBRE",
		"tag": "SHADER DE CALOR",
		"cor": Color(0.95, 0.52, 0.34),
		"desc": "Acompanhe o círculo verde fresco desviando das faíscas de calor.",
		"controles": "WASD ou Setas",
		"shader": "febre",
	},
	{
		"id": "procedimento_final",
		"motor": "clinico",
		"cfg": {},
		"titulo": "CURATIVO FINAL",
		"tag": "ALTA DE PRECISÃO",
		"cor": Color(0.91, 0.75, 0.45),
		"desc": "Guie o cursor pelos 4 passos dourados até carimbar a alta clínica!",
		"controles": "Mouse ou WASD/Setas",
		"shader": "",
	},
	{
		"id": "caotico_espiral",
		"motor": "esquiva",
		"padrao": "caotico_espiral",
		"duracao": 12.0,
		"titulo": "DESAFIO DA CAPI",
		"tag": "ESPIRAIS 2D · CHEFE",
		"cor": Color(0.91, 0.62, 0.68),
		"desc": "Espiral rotativa, caixa que contrai e ondas azuis tudo ao mesmo tempo!",
		"controles": "WASD ou Setas",
		"shader": "febre",
	},
]

@onready var fundo: Control = $Fundo
@onready var caixinha = %Caixinha

var _estado := Estado.SELECAO
var _indice := 0
var _atual: Dictionary = {}
var _audio: Node

# Camadas de UI
var _tela_selecao: Control
var _cards: Array[PanelContainer] = []
var _estilos_card_n: Array[StyleBoxFlat] = []
var _estilos_card_s: Array[StyleBoxFlat] = []

var _arena_ui: Control
var _fundo_box: ColorRect
var _lbl_arena_titulo: Label
var _lbl_arena_controles: Label
var _moldura: PanelContainer
var _minigames: Control
var _mat_atmosfera: ShaderMaterial

var _painel_resultado: Control
var _lbl_res_titulo: Label
var _lbl_res_texto: Label
var _res_botoes: Array[Button] = []
var _res_indice := 0


func _ready() -> void:
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_configurar_atmosfera()
	_construir_selecao()
	_construir_arena()
	_construir_resultado()

	caixinha.fase_sobrevivida.connect(_on_esquiva_venceu)
	caixinha.vida_zerada.connect(_on_esquiva_perdeu)
	_mostrar_selecao()


func _configurar_atmosfera() -> void:
	var camada := ColorRect.new()
	camada.set_anchors_preset(Control.PRESET_FULL_RECT)
	camada.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_atmosfera = ShaderMaterial.new()
	_mat_atmosfera.shader = SHADER_ATMOSFERA
	camada.material = _mat_atmosfera
	add_child(camada)
	move_child(camada, fundo.get_index() + 1)
	_definir_shader("")


func _definir_shader(efeito: String) -> void:
	if _mat_atmosfera == null:
		return
	var reduzir := 0.0
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg != null:
		var v: Variant = cfg.call("config_get", "acessibilidade.reduzir_tremores")
		if v is bool and v:
			reduzir = 1.0
	_mat_atmosfera.set_shader_parameter("estresse_norm", 0.35 if efeito != "" else 0.0)
	_mat_atmosfera.set_shader_parameter("intensidade_calor", 0.85 if efeito == "febre" else 0.0)
	_mat_atmosfera.set_shader_parameter("intensidade_dor", 0.7 if efeito == "dor" else 0.0)
	_mat_atmosfera.set_shader_parameter("reduzir_efeitos", reduzir)


# ------------------------------------------------------------------ 1) Selecao de Cards

func _construir_selecao() -> void:
	_tela_selecao = Control.new()
	_tela_selecao.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_tela_selecao)

	var raiz := VBoxContainer.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.offset_left = 48.0
	raiz.offset_top = 26.0
	raiz.offset_right = -48.0
	raiz.offset_bottom = -24.0
	raiz.add_theme_constant_override("separation", 18)
	_tela_selecao.add_child(raiz)

	var cab := VBoxContainer.new()
	cab.add_theme_constant_override("separation", 8)
	raiz.add_child(cab)

	cab.add_child(_lbl("MODO MINIGAMES · ESCOLHA UM DESAFIO", 20, COR_OURO, HORIZONTAL_ALIGNMENT_CENTER))
	cab.add_child(_lbl("Jogue os minigames clínicos e de esquiva livremente · ESC volta", 10, COR_AREIA, HORIZONTAL_ALIGNMENT_CENTER))

	var grade := GridContainer.new()
	grade.columns = 3
	grade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grade.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grade.add_theme_constant_override("h_separation", 20)
	grade.add_theme_constant_override("v_separation", 18)
	raiz.add_child(grade)

	for i in range(MINIGAMES.size()):
		grade.add_child(_criar_card_minigame(i, MINIGAMES[i]))

	var rodape := HBoxContainer.new()
	rodape.alignment = BoxContainer.ALIGNMENT_CENTER
	raiz.add_child(rodape)

	var btn_voltar := _criar_botao("VOLTAR À SELEÇÃO DE MODO [ESC]", COR_AREIA, 340.0)
	btn_voltar.pressed.connect(_voltar_selecao_modo)
	rodape.add_child(btn_voltar)


func _criar_card_minigame(indice: int, dados: Dictionary) -> PanelContainer:
	var cor: Color = dados["cor"]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var est_n := StyleBoxFlat.new()
	est_n.bg_color = Color(0.04, 0.05, 0.09, 0.93)
	est_n.border_color = Color(cor.r, cor.g, cor.b, 0.55)
	est_n.set_border_width_all(3)
	est_n.set_corner_radius_all(6)

	var est_s := est_n.duplicate() as StyleBoxFlat
	est_s.bg_color = Color(0.08, 0.10, 0.16, 0.97)
	est_s.border_color = cor
	est_s.set_border_width_all(4)

	_estilos_card_n.append(est_n)
	_estilos_card_s.append(est_s)
	card.add_theme_stylebox_override("panel", est_n)

	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_bottom", 16)
	card.add_child(m)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	m.add_child(col)

	var tag := _lbl("[%s]" % String(dados["tag"]), 8, cor, HORIZONTAL_ALIGNMENT_LEFT)
	col.add_child(tag)

	var tit := _lbl(String(dados["titulo"]), 13, COR_CREME, HORIZONTAL_ALIGNMENT_LEFT)
	tit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tit)

	var desc := _lbl(String(dados["desc"]), 9, COR_AREIA, HORIZONTAL_ALIGNMENT_LEFT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc)

	var linha_rod := HBoxContainer.new()
	linha_rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(linha_rod)

	var ctrl := _lbl("Controles: " + String(dados["controles"]), 8, Color(cor.r, cor.g, cor.b, 0.9), HORIZONTAL_ALIGNMENT_LEFT)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	linha_rod.add_child(ctrl)

	var jogar := _lbl("JOGAR ▶", 9, COR_OURO, HORIZONTAL_ALIGNMENT_RIGHT)
	linha_rod.add_child(jogar)

	card.mouse_entered.connect(_selecionar_card.bind(indice))
	card.gui_input.connect(_on_card_click.bind(indice))
	_cards.append(card)
	return card


func _on_card_click(evento: InputEvent, i: int) -> void:
	if _estado != Estado.SELECAO:
		return
	if evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT:
		_indice = i
		_iniciar_minigame(MINIGAMES[i])


func _selecionar_card(i: int) -> void:
	if _estado != Estado.SELECAO or i == _indice:
		return
	_indice = i
	_tocar("hover")
	_atualizar_cards()


func _atualizar_cards() -> void:
	for i in range(_cards.size()):
		var sel := i == _indice
		_cards[i].add_theme_stylebox_override("panel", _estilos_card_s[i] if sel else _estilos_card_n[i])


# ------------------------------------------------------------------ 2) Arena Avulsa

func _construir_arena() -> void:
	_arena_ui = Control.new()
	_arena_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena_ui.visible = false
	_arena_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arena_ui)

	_lbl_arena_titulo = _lbl("", 18, COR_OURO, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_arena_titulo.position = Vector2(240, 120)
	_lbl_arena_titulo.size = Vector2(800, 32)
	_arena_ui.add_child(_lbl_arena_titulo)

	_lbl_arena_controles = _lbl("", 10, COR_CREME, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_arena_controles.position = Vector2(240, 162)
	_lbl_arena_controles.size = Vector2(800, 26)
	_arena_ui.add_child(_lbl_arena_controles)

	# Moldura branca alinhada a Caixinha (365, 276, 550x300)
	_moldura = PanelContainer.new()
	_moldura.position = Vector2(361, 272)
	_moldura.size = Vector2(558, 308)
	_moldura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var est_m := StyleBoxFlat.new()
	est_m.draw_center = false
	est_m.border_color = Color.WHITE
	est_m.set_border_width_all(4)
	_moldura.add_theme_stylebox_override("panel", est_m)
	_arena_ui.add_child(_moldura)

	# Fundo escuro da caixa apenas para os minigames clinicos (Lanterna, ECG, Procedimento)
	_fundo_box = ColorRect.new()
	_fundo_box.position = Vector2(365, 276)
	_fundo_box.size = Vector2(550, 300)
	_fundo_box.color = Color(0.03, 0.02, 0.03, 0.96)
	_fundo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundo_box.visible = false
	_arena_ui.add_child(_fundo_box)
	_arena_ui.move_child(_fundo_box, 0)

	_minigames = Control.new()
	_minigames.set_script(SCRIPT_MINIGAMES)
	_minigames.position = Vector2(365, 276)
	_minigames.size = Vector2(550, 300)
	_arena_ui.add_child(_minigames)
	_minigames.concluido.connect(_on_clinico_concluido)

	var btn_sair := _criar_botao("SAIR DO MINIGAME [ESC]", COR_AREIA, 280.0)
	btn_sair.position = Vector2(500, 616)
	btn_sair.size = Vector2(280, 42)
	btn_sair.pressed.connect(_cancelar_e_voltar_cards)
	_arena_ui.add_child(btn_sair)


func _iniciar_minigame(dados: Dictionary) -> void:
	_atual = dados
	_estado = Estado.JOGANDO
	_tocar("confirmar")

	_tela_selecao.visible = false
	_painel_resultado.visible = false
	_arena_ui.visible = true
	_lbl_arena_titulo.text = String(dados["titulo"])
	_lbl_arena_controles.text = "Controles: " + String(dados["controles"])
	_definir_shader(String(dados.get("shader", "")))

	if String(dados["motor"]) == "esquiva":
		_minigames.call("cancelar")
		_fundo_box.visible = false
		caixinha.visible = true
		caixinha.hud_saude.atualizar_vida(10, 10)
		caixinha.definir_estado_patinha(0, false, dados["id"] == "caotico_espiral")
		caixinha.iniciar_esquiva(String(dados["padrao"]), float(dados.get("duracao", 12.0)), 1.0)
	else:
		caixinha.encerrar_esquiva()
		caixinha.visible = false
		_fundo_box.visible = true
		_minigames.call("iniciar", String(dados["id"]), dados.get("cfg", {}))


func _cancelar_e_voltar_cards() -> void:
	_tocar("clique")
	caixinha.encerrar_esquiva()
	caixinha.visible = false
	_minigames.call("cancelar")
	_mostrar_selecao()


func _mostrar_selecao() -> void:
	_estado = Estado.SELECAO
	_definir_shader("")
	_arena_ui.visible = false
	_painel_resultado.visible = false
	caixinha.visible = false
	_tela_selecao.visible = true
	_atualizar_cards()


# ------------------------------------------------------------------ 3) Resultado

func _construir_resultado() -> void:
	_painel_resultado = Control.new()
	_painel_resultado.set_anchors_preset(Control.PRESET_FULL_RECT)
	_painel_resultado.visible = false
	add_child(_painel_resultado)

	var esc := ColorRect.new()
	esc.set_anchors_preset(Control.PRESET_FULL_RECT)
	esc.color = Color(0, 0, 0, 0.72)
	_painel_resultado.add_child(esc)

	var painel := PanelContainer.new()
	painel.anchor_left = 0.5
	painel.anchor_top = 0.5
	painel.anchor_right = 0.5
	painel.anchor_bottom = 0.5
	painel.offset_left = -360.0
	painel.offset_top = -170.0
	painel.offset_right = 360.0
	painel.offset_bottom = 170.0
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.03, 0.04, 0.07, 0.97)
	est.border_color = COR_OURO
	est.set_border_width_all(4)
	painel.add_theme_stylebox_override("panel", est)
	_painel_resultado.add_child(painel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 28)
	m.add_theme_constant_override("margin_top", 24)
	m.add_theme_constant_override("margin_right", 28)
	m.add_theme_constant_override("margin_bottom", 24)
	painel.add_child(m)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	m.add_child(col)

	_lbl_res_titulo = _lbl("MINIGAME CONCLUÍDO!", 18, COR_OURO, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_lbl_res_titulo)

	_lbl_res_texto = _lbl("", 11, COR_CREME, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_res_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_lbl_res_texto)

	var linha := HBoxContainer.new()
	linha.alignment = BoxContainer.ALIGNMENT_CENTER
	linha.add_theme_constant_override("separation", 18)
	col.add_child(linha)

	var b_rep := _criar_botao("JOGAR DE NOVO", COR_MENTA, 260.0)
	b_rep.pressed.connect(_acao_resultado.bind(0))
	b_rep.mouse_entered.connect(func() -> void: _res_indice = 0)
	linha.add_child(b_rep)

	var b_outro := _criar_botao("OUTRO MINIGAME", COR_OURO, 260.0)
	b_outro.pressed.connect(_acao_resultado.bind(1))
	b_outro.mouse_entered.connect(func() -> void: _res_indice = 1)
	linha.add_child(b_outro)

	_res_botoes = [b_rep, b_outro]


func _on_clinico_concluido(sucesso: bool, _bonus: Dictionary) -> void:
	if _estado != Estado.JOGANDO:
		return
	_abrir_resultado(
		sucesso,
		"EXCELENTE EXECUÇÃO!" if sucesso else "TEMPO ESGOTADO!",
		"Você mandou muito bem em %s!" % String(_atual["titulo"]) if sucesso else "Continue praticando %s para ficar ainda mais rápido!" % String(_atual["titulo"])
	)


func _on_esquiva_venceu() -> void:
	if _estado != Estado.JOGANDO:
		return
	caixinha.encerrar_esquiva()
	var v: int = caixinha.hud_saude.vida_atual
	var vm: int = caixinha.hud_saude.vida_maxima
	_abrir_resultado(true, "DESAFIO SOBREVIVIDO!", "%s concluído com Vínculo %d/%d!" % [String(_atual["titulo"]), v, vm])


func _on_esquiva_perdeu() -> void:
	if _estado != Estado.JOGANDO:
		return
	caixinha.encerrar_esquiva()
	_abrir_resultado(false, "VÍNCULO ZERADO!", "Você quase conseguiu em %s — tente novamente!" % String(_atual["titulo"]))


func _abrir_resultado(sucesso: bool, titulo_txt: String, msg: String) -> void:
	_estado = Estado.RESULTADO
	_res_indice = 0
	_lbl_res_titulo.text = titulo_txt
	_lbl_res_titulo.add_theme_color_override("font_color", COR_MENTA if sucesso else COR_ALERTA)
	_lbl_res_texto.text = msg
	_painel_resultado.visible = true
	_painel_resultado.modulate.a = 0.0
	create_tween().tween_property(_painel_resultado, "modulate:a", 1.0, 0.25)
	_tocar("bonus" if sucesso else "derrota")


func _acao_resultado(i: int) -> void:
	if _estado != Estado.RESULTADO:
		return
	if i == 0:
		_iniciar_minigame(_atual)
	else:
		_tocar("clique")
		_mostrar_selecao()


# ------------------------------------------------------------------ entrada

func _unhandled_input(evento: InputEvent) -> void:
	match _estado:
		Estado.SELECAO:
			if evento.is_action_pressed("ui_left") or _eh_tecla(evento, KEY_A):
				_selecionar_card(wrapi(_indice - 1, 0, MINIGAMES.size()))
			elif evento.is_action_pressed("ui_right") or _eh_tecla(evento, KEY_D):
				_selecionar_card(wrapi(_indice + 1, 0, MINIGAMES.size()))
			elif evento.is_action_pressed("ui_up") or _eh_tecla(evento, KEY_W):
				_selecionar_card(wrapi(_indice - 3, 0, MINIGAMES.size()))
			elif evento.is_action_pressed("ui_down") or _eh_tecla(evento, KEY_S):
				_selecionar_card(wrapi(_indice + 3, 0, MINIGAMES.size()))
			elif evento.is_action_pressed("ui_accept"):
				_iniciar_minigame(MINIGAMES[_indice])
			elif evento.is_action_pressed("ui_cancel"):
				_voltar_selecao_modo()
			else:
				return
			get_viewport().set_input_as_handled()
		Estado.JOGANDO:
			if evento.is_action_pressed("ui_cancel"):
				_cancelar_e_voltar_cards()
				get_viewport().set_input_as_handled()
		Estado.RESULTADO:
			if evento.is_action_pressed("ui_left") or evento.is_action_pressed("ui_right"):
				_res_indice = 1 - _res_indice
				_tocar("hover")
				get_viewport().set_input_as_handled()
			elif evento.is_action_pressed("ui_accept"):
				_acao_resultado(_res_indice)
				get_viewport().set_input_as_handled()
			elif evento.is_action_pressed("ui_cancel"):
				_acao_resultado(1)
				get_viewport().set_input_as_handled()


func _voltar_selecao_modo() -> void:
	_tocar("clique")
	GerenciadorCenas.ir_para("selecao_modo")


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


func _tocar(nome: String) -> void:
	if _audio != null and _audio.has_method(nome):
		_audio.call(nome)


func _lbl(texto: String, tam: int, cor: Color, alinhamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = alinhamento
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", FONTE)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("line_spacing", 6)
	return l


func _criar_botao(texto: String, cor: Color, largura: float) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(largura, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", FONTE)
	b.add_theme_font_size_override("font_size", 10)
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.04, 0.05, 0.08, 0.94)
	est.border_color = cor
	est.set_border_width_all(3)
	var est_h := est.duplicate() as StyleBoxFlat
	est_h.bg_color = Color(0.11, 0.13, 0.18, 0.98)
	est_h.border_color = Color(1, 0.95, 0.78)
	b.add_theme_stylebox_override("normal", est)
	b.add_theme_stylebox_override("hover", est_h)
	b.add_theme_stylebox_override("pressed", est_h)
	b.add_theme_color_override("font_color", cor)
	b.add_theme_color_override("font_hover_color", Color(1, 0.98, 0.88))
	b.mouse_entered.connect(_tocar.bind("hover"))
	return b
