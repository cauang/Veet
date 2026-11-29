extends Control
## Batalha clinica por turnos (estilo Undertale) de um paciente.
##
## Todo o conteudo (acoes, ferramentas, temperamento, pistas, fases de chefe,
## textos) vem de data/batalha/<paciente_id>.json.
## Ciclo do turno:
##   1. MENU: escolher ANALISAR / FERRAMENTA / CARINHO / DIAGNOSTICO / TRATAMENTO
##      (ou abrir PRONTUARIO [TAB] sem gastar turno);
##   2. SUBMENU: escolher a opcao na caixa de batalha;
##   3. TEXTO: resultado, pistas e atualizacao das barras de Diagnostico/Estresse;
##   4. ESQUIVA: vez do paciente na caixinha com a patinha (WASD ou Setas).

enum Estado { MENU, SUBMENU, TEXTO, ESQUIVA, PRONTUARIO, FIM }

const CENA_PRONTUARIO: PackedScene = preload("res://scenes/prontuario/prontuario.tscn")
const SCRIPT_MINIGAMES = preload("res://scripts/batalha/minigames_clinicos.gd")
const SHADER_ATMOSFERA: Shader = preload("res://shaders/batalha_atmosfera.gdshader")
const SHADER_PACIENTE: Shader = preload("res://shaders/paciente_destaque.gdshader")
const ORDEM_ACOES_BASE: Array[String] = ["analisar", "ferramenta", "carinho", "tratamento"]
const ROTULOS := {
	"analisar": "EXAMINAR",
	"ferramenta": "FERRAMENTA",
	"carinho": "ACALMAR",
	"diagnostico": "DIAGNÓSTICO",
	"tratamento": "TRATAMENTO",
}
const SPRITE_PACIENTE := "res://assets/animais/%s/exportado/%s_%s.png"
const RETRATO_PACIENTE := "res://assets/animais/%s/exportado/%s_retratos.png"
const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const COR_NORMAL := Color(0.89, 0.8, 0.64)
const COR_SEL := Color(0.949, 0.839, 0.459)
const COR_USADO := Color(0.55, 0.55, 0.6)
const VELOCIDADE_TEXTO := 46.0

@export var paciente_id := "fibonacci"

@onready var fundo: Control = $Fundo
@onready var paciente: TextureRect = %Paciente
@onready var caixinha = %Caixinha
@onready var texto_caixa: Label = %TextoCaixa
@onready var scroll_opcoes: ScrollContainer = %ScrollOpcoes
@onready var lista: VBoxContainer = %ListaOpcoes
@onready var menu: GridContainer = %Menu
@onready var cursor: TextureRect = %Cursor
@onready var barra_diagnostico: ProgressBar = %BarraDiagnostico
@onready var barra_estresse: ProgressBar = %BarraEstresse
@onready var resolvido: Control = %Resolvido
@onready var gato_final: TextureRect = %GatoFinal

var caso: Dictionary = {}
var estado := Estado.MENU
var progresso := 0
var estresse := 0
var turnos := 0
var pistas: Array[String] = []
var diario_padroes: Array[Dictionary] = []
var diagnostico_confirmado := false
var diagnostico_id := ""
var tratamento_parcial := false
var erros := 0

var _acoes_ativas: Array[String] = []
var _usados: Dictionary = {}
var _acao := ""
var _opcoes: Array = []
var _indice_menu := 0
var _indice_sub := 0
var _botoes: Array[Button] = []
var _rotulos_sub: Array[Label] = []
var _digitando := false
var _tween_texto: Tween
var _depois_do_texto := Callable()
var _audio: Node
var _estado_anterior := "neutro"
var _patinha_aliviada := false
var _confirmacao_saida: CaixaConfirmacao
var _minigames: Control
var _callback_pos_minigame := Callable()
var _prontuario: Control
var _camada_prontuario: CanvasLayer
var _btn_prontuario: Button
var _btn_diagnostico: Button
var _diagnostico_estava_disponivel := false
var _painel_fase_chefe: PanelContainer
var _lbl_fase_chefe: Label
var _lbl_placeholder: Label
var _painel_tutorial: PanelContainer
var _lbl_tutorial: Label
var _ultimo_padrao_id := ""
var _ultimo_padrao_nome := ""
var _ultimo_caractere := 0
var _estilo_normal: StyleBoxFlat
var _estilo_sel: StyleBoxFlat

# Suporte a chefes em multiplas fases (ex.: Capi em 3 fases).
var _fases_chefe: Array = []
var _fase_chefe_idx := 0
var _acoes_na_fase_chefe := 0
var _variante_sprite_ativa := ""

# Base para animacoes procedurais por estado e shaders de CG (P1.1).
var _pos_base_paciente := Vector2.ZERO
var _tween_paciente: Tween
var _mat_atmosfera: ShaderMaterial
var _mat_paciente: ShaderMaterial
var _efeito_shader_atual := ""
var _tempo_anim := 0.0
var _rng_anim := RandomNumberGenerator.new()


func _ready() -> void:
	_audio = get_node_or_null("/root/GerenciadorAudio")
	if GerenciadorCenas.em_fluxo():
		paciente_id = GerenciadorProgresso.caso_atual_id()
	caso = _carregar_caso()
	if caso.is_empty():
		push_error("Batalha: caso '%s' nao encontrado em data/batalha/" % paciente_id)
		return

	_rng_anim.randomize()
	_pos_base_paciente = paciente.position
	_configurar_shaders_cg()
	_configurar_fases_chefe()
	_criar_estilos()
	_criar_menu()
	_criar_minigames()
	_criar_prontuario()
	_criar_selo_chefe_e_placeholder()

	caixinha.fase_sobrevivida.connect(_on_esquiva_terminou)
	caixinha.vida_zerada.connect(_on_vida_zerada)
	caixinha.petisco_coletado.connect(_on_petisco_coletado)
	caixinha.emissor.fase_iniciada.connect(_on_padrao_iniciado)
	caixinha.emissor.efeito_fase_alterado.connect(_on_efeito_fase_alterado)
	caixinha.dica_derrota = String(caso.get("dica_derrota", "Use ACALMAR para reduzir o estresse e facilitar a esquiva."))

	_importar_dados_triagem()
	if _eh_chefe_multifase() and _audio != null and _audio.has_method("tocar_musica_chefe"):
		_audio.call("tocar_musica_chefe", paciente_id)
	barra_diagnostico.value = float(progresso)
	barra_estresse.value = float(estresse)
	_atualizar_patinha()
	_atualizar_paciente()
	_atualizar_shader_atmosfera()
	_atualizar_botao_diagnostico()
	_atualizar_tutorial()
	_animar_paciente()
	_voltar_ao_menu(_texto_estado_atual())


func _carregar_caso() -> Dictionary:
	var caminho := "res://data/batalha/%s.json" % paciente_id
	if not FileAccess.file_exists(caminho):
		return {}
	var dados: Variant = JSON.parse_string(FileAccess.get_file_as_string(caminho))
	return dados if dados is Dictionary else {}


func _importar_dados_triagem() -> void:
	if not GerenciadorCenas.em_fluxo():
		return
	var triagem := GerenciadorProgresso.obter_triagem_atual()
	if triagem.is_empty():
		return
	estresse = clampi(int(triagem.get("estresse_inicial", int(caso.get("estresse_inicial", 0)))), 0, 10)
	var pistas_triagem: Variant = triagem.get("pistas_iniciais", [])
	if pistas_triagem is Array:
		for p in pistas_triagem:
			var texto_pista := String(p)
			if texto_pista != "" and not pistas.has(texto_pista):
				pistas.append(texto_pista)


func _configurar_fases_chefe() -> void:
	var fases: Variant = caso.get("fases_chefe", [])
	if fases is Array and not fases.is_empty():
		_fases_chefe = fases
		_fase_chefe_idx = 0
		_acoes_na_fase_chefe = 0
		_variante_sprite_ativa = String(_fase_chefe_atual().get("variante_sprite", ""))


func _eh_chefe_multifase() -> bool:
	return not _fases_chefe.is_empty()


func _fase_chefe_atual() -> Dictionary:
	if _fases_chefe.is_empty():
		return {}
	return _fases_chefe[clampi(_fase_chefe_idx, 0, _fases_chefe.size() - 1)]


# ------------------------------------------------------------------ montagem

func _criar_estilos() -> void:
	_estilo_normal = _novo_estilo(COR_NORMAL)
	_estilo_sel = _novo_estilo(COR_SEL)


func _novo_estilo(borda: Color) -> StyleBoxFlat:
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0, 0, 0, 0.92)
	e.border_color = borda
	e.set_border_width_all(3)
	e.content_margin_left = 42.0
	e.content_margin_right = 8.0
	e.content_margin_top = 8.0
	e.content_margin_bottom = 8.0
	return e


func _criar_menu() -> void:
	_acoes_ativas.clear()
	var acoes_json: Dictionary = caso.get("acoes", {})
	for id_acao in ORDEM_ACOES_BASE:
		if acoes_json.has(id_acao):
			_acoes_ativas.append(id_acao)
	if _acoes_ativas.is_empty():
		_acoes_ativas = ["analisar", "carinho", "tratamento"]

	menu.columns = 2
	menu.offset_left = 365.0
	menu.offset_right = 915.0

	for i in _acoes_ativas.size():
		var id_acao := _acoes_ativas[i]
		var b := Button.new()
		b.text = String(ROTULOS.get(id_acao, id_acao.to_upper()))
		b.custom_minimum_size = Vector2(267, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", FONTE)
		b.add_theme_font_size_override("font_size", 13)
		b.mouse_entered.connect(_on_botao_hover.bind(i))
		b.pressed.connect(_on_botao_pressionado.bind(i))
		menu.add_child(b)
		_botoes.append(b)
	_marcar_menu()


func _criar_minigames() -> void:
	_minigames = Control.new()
	_minigames.set_script(SCRIPT_MINIGAMES)
	_minigames.position = Vector2(365.0, 276.0)
	_minigames.size = Vector2(550.0, 300.0)
	add_child(_minigames)
	_minigames.concluido.connect(_on_minigame_concluido)


func _criar_prontuario() -> void:
	# CanvasLayer dedicado garante que a ficha do TAB sempre fique acima da Caixinha (Node2D) e do HUD.
	_camada_prontuario = CanvasLayer.new()
	_camada_prontuario.layer = 30
	add_child(_camada_prontuario)

	_prontuario = CENA_PRONTUARIO.instantiate()
	_camada_prontuario.add_child(_prontuario)
	_prontuario.fechado.connect(_on_prontuario_fechado)
	_prontuario.diagnostico_enviado.connect(_on_prontuario_diagnostico)
	_prontuario.tratamento_enviado.connect(_on_prontuario_tratamento)

	_btn_prontuario = Button.new()
	_btn_prontuario.text = "PRONTUÁRIO [TAB]"
	_btn_prontuario.position = Vector2(1000, 184)
	_btn_prontuario.size = Vector2(250, 38)
	_btn_prontuario.focus_mode = Control.FOCUS_NONE
	_btn_prontuario.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn_prontuario.add_theme_font_override("font", FONTE)
	_btn_prontuario.add_theme_font_size_override("font_size", 11)
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	est.border_color = COR_NORMAL
	est.set_border_width_all(3)
	var est_hover := est.duplicate() as StyleBoxFlat
	est_hover.border_color = COR_SEL
	_btn_prontuario.add_theme_stylebox_override("normal", est)
	_btn_prontuario.add_theme_stylebox_override("hover", est_hover)
	_btn_prontuario.add_theme_stylebox_override("pressed", est_hover)
	_btn_prontuario.add_theme_color_override("font_color", COR_NORMAL)
	_btn_prontuario.add_theme_color_override("font_hover_color", COR_SEL)
	_btn_prontuario.pressed.connect(_abrir_prontuario)
	add_child(_btn_prontuario)

	# Botao DIAGNOSTICO no canto direito (so aparece e fica disponivel quando permitido).
	_btn_diagnostico = Button.new()
	_btn_diagnostico.text = "DIAGNÓSTICO [G]"
	_btn_diagnostico.position = Vector2(1000, 234)
	_btn_diagnostico.size = Vector2(250, 42)
	_btn_diagnostico.focus_mode = Control.FOCUS_NONE
	_btn_diagnostico.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn_diagnostico.visible = false
	_btn_diagnostico.add_theme_font_override("font", FONTE)
	_btn_diagnostico.add_theme_font_size_override("font_size", 11)
	var est_diag := StyleBoxFlat.new()
	est_diag.bg_color = Color(0.14, 0.11, 0.04, 0.95)
	est_diag.border_color = COR_SEL
	est_diag.set_border_width_all(3)
	var est_diag_hover := est_diag.duplicate() as StyleBoxFlat
	est_diag_hover.bg_color = Color(0.24, 0.19, 0.06, 0.98)
	est_diag_hover.border_color = Color(1.0, 0.96, 0.72, 1.0)
	_btn_diagnostico.add_theme_stylebox_override("normal", est_diag)
	_btn_diagnostico.add_theme_stylebox_override("hover", est_diag_hover)
	_btn_diagnostico.add_theme_stylebox_override("pressed", est_diag_hover)
	_btn_diagnostico.add_theme_stylebox_override("disabled", est_diag)
	_btn_diagnostico.add_theme_color_override("font_color", COR_SEL)
	_btn_diagnostico.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.85))
	_btn_diagnostico.add_theme_color_override("font_disabled_color", COR_USADO)
	_btn_diagnostico.mouse_entered.connect(func() -> void:
		if not _btn_diagnostico.disabled:
			_som("hover"))
	_btn_diagnostico.pressed.connect(_on_botao_diagnostico)
	add_child(_btn_diagnostico)


func _diagnostico_permitido() -> bool:
	if diagnostico_confirmado or progresso >= 100:
		return false
	var acoes_json: Dictionary = caso.get("acoes", {})
	if not acoes_json.has("diagnostico"):
		return false
	var req := int(acoes_json["diagnostico"].get("requer_pistas", 2))
	if pistas.size() < req:
		return false
	if _eh_chefe_multifase():
		var permitidas: Variant = _fase_chefe_atual().get("acoes_objetivo", [])
		if permitidas is Array and not permitidas.has("diagnostico"):
			return false
	return true


func _atualizar_botao_diagnostico() -> void:
	if _btn_diagnostico == null:
		return
	var permitido := _diagnostico_permitido()
	var interativo := permitido and (estado == Estado.MENU or estado == Estado.SUBMENU)
	_btn_diagnostico.visible = permitido
	_btn_diagnostico.disabled = not interativo
	_btn_diagnostico.modulate.a = 1.0 if interativo else 0.45

	if permitido and not _diagnostico_estava_disponivel:
		_btn_diagnostico.pivot_offset = _btn_diagnostico.size * 0.5
		_btn_diagnostico.scale = Vector2(0.86, 0.86)
		create_tween().tween_property(_btn_diagnostico, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_diagnostico_estava_disponivel = permitido


func _on_botao_diagnostico() -> void:
	if (estado == Estado.MENU or estado == Estado.SUBMENU) and _diagnostico_permitido():
		_ativar_acao("diagnostico")


func _criar_selo_chefe_e_placeholder() -> void:
	_painel_fase_chefe = _criar_painel_hud(Vector2(24, 82), 316.0, COR_SEL)
	_painel_fase_chefe.visible = false
	_lbl_fase_chefe = Label.new()
	_lbl_fase_chefe.custom_minimum_size = Vector2(288.0, 0)
	_lbl_fase_chefe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_fase_chefe.add_theme_font_override("font", FONTE)
	_lbl_fase_chefe.add_theme_font_size_override("font_size", 10)
	_lbl_fase_chefe.add_theme_color_override("font_color", COR_SEL)
	_lbl_fase_chefe.add_theme_constant_override("line_spacing", 6)
	_painel_fase_chefe.get_child(0).add_child(_lbl_fase_chefe)
	add_child(_painel_fase_chefe)

	_lbl_placeholder = Label.new()
	_lbl_placeholder.position = Vector2(460, 240)
	_lbl_placeholder.size = Vector2(360, 20)
	_lbl_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_placeholder.add_theme_font_override("font", FONTE)
	_lbl_placeholder.add_theme_font_size_override("font_size", 9)
	_lbl_placeholder.add_theme_color_override("font_color", Color(0.949, 0.839, 0.459, 0.85))
	_lbl_placeholder.visible = false
	add_child(_lbl_placeholder)

	_painel_tutorial = _criar_painel_hud(Vector2(24, 82), 316.0, Color(0.659, 0.835, 0.729))
	_painel_tutorial.visible = false
	_lbl_tutorial = Label.new()
	_lbl_tutorial.custom_minimum_size = Vector2(288.0, 0)
	_lbl_tutorial.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_tutorial.add_theme_font_override("font", FONTE)
	_lbl_tutorial.add_theme_font_size_override("font_size", 9)
	_lbl_tutorial.add_theme_color_override("font_color", Color(0.659, 0.835, 0.729))
	_lbl_tutorial.add_theme_constant_override("line_spacing", 6)
	_painel_tutorial.get_child(0).add_child(_lbl_tutorial)
	add_child(_painel_tutorial)

	_atualizar_selo_chefe()


func _criar_painel_hud(pos: Vector2, largura: float, cor_borda: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.custom_minimum_size = Vector2(largura, 0)
	p.size = Vector2(largura, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.03, 0.04, 0.07, 0.86)
	est.border_color = cor_borda
	est.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", est)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_bottom", 10)
	p.add_child(m)
	return p


func _atualizar_tutorial() -> void:
	if _painel_tutorial == null or _lbl_tutorial == null:
		return
	if paciente_id != "fibonacci" or _eh_chefe_multifase() or progresso >= 100:
		_painel_tutorial.visible = false
		return
	_painel_tutorial.visible = true
	if diagnostico_confirmado:
		_lbl_tutorial.text = "Dra. Helena: \"Diagnóstico fechado! Aplique o TRATAMENTO correto para dar alta.\""
	elif _diagnostico_permitido():
		_lbl_tutorial.text = "Dra. Helena: \"Boas pistas! O botão DIAGNÓSTICO [G] apareceu no canto direito (ou use o PRONTUÁRIO [TAB]).\""
	else:
		_lbl_tutorial.text = "Dra. Helena: \"Use EXAMINAR ou FERRAMENTA para reunir pistas. ACALMAR facilita a esquiva!\""


func _atualizar_selo_chefe() -> void:
	if _painel_fase_chefe == null:
		return
	if not _eh_chefe_multifase():
		_painel_fase_chefe.visible = false
		return
	var fase := _fase_chefe_atual()
	_painel_fase_chefe.visible = true
	_lbl_fase_chefe.text = "CHEFE · FASE %d/%d\n%s" % [
		_fase_chefe_idx + 1,
		_fases_chefe.size(),
		String(fase.get("titulo", "")),
	]


func _abrir_prontuario() -> void:
	if estado != Estado.MENU and estado != Estado.SUBMENU:
		return
	estado = Estado.PRONTUARIO
	cursor.visible = false
	_atualizar_botao_diagnostico()
	var motivo_bloqueio := _motivo_tratamento_bloqueado()
	_prontuario.abrir({
		"caso": caso,
		"pistas": pistas,
		"diario_padroes": diario_padroes,
		"diagnostico_confirmado": diagnostico_confirmado,
		"diagnostico_id": diagnostico_id,
		"tratamento_bloqueado_motivo": motivo_bloqueio,
	})


func _motivo_tratamento_bloqueado() -> String:
	if not _eh_chefe_multifase():
		return ""
	var fase := _fase_chefe_atual()
	var permitidas: Variant = fase.get("acoes_objetivo", [])
	if permitidas is Array and not permitidas.has("tratamento"):
		return String(fase.get("aviso_tratamento", "Conclua as etapas anteriores da luta antes do tratamento final."))
	return ""


func _on_prontuario_fechado() -> void:
	if estado == Estado.PRONTUARIO:
		_voltar_ao_menu(_texto_estado_atual())


func _on_prontuario_diagnostico(opcao: Dictionary) -> void:
	_acao = "diagnostico"
	_escolher_opcao(opcao)


func _on_prontuario_tratamento(opcao: Dictionary) -> void:
	_acao = "tratamento"
	_escolher_opcao(opcao)


func _on_padrao_iniciado(id: String, nome: String) -> void:
	_ultimo_padrao_id = id
	_ultimo_padrao_nome = nome


func _registrar_padrao_diario() -> void:
	if _ultimo_padrao_id == "":
		return
	for item in diario_padroes:
		if String(item.get("id", "")) == _ultimo_padrao_id:
			return
	var significado := _significado_do_padrao(_ultimo_padrao_id)
	diario_padroes.append({
		"id": _ultimo_padrao_id,
		"nome": _ultimo_padrao_nome,
		"significado": significado,
	})


func _significado_do_padrao(padrao_id: String) -> String:
	var caminho := "res://data/padroes_ataque/%s.json" % padrao_id
	if FileAccess.file_exists(caminho):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(caminho))
		if d is Dictionary and String(d.get("significado", "")) != "":
			return String(d["significado"])
	return "Sintoma observado na esquiva"


func _marcar_menu() -> void:
	for i in _botoes.size():
		var sel := i == _indice_menu and estado == Estado.MENU
		var estilo := _estilo_sel if sel else _estilo_normal
		var cor := COR_SEL if sel else COR_NORMAL
		for nome in ["normal", "hover", "pressed", "focus", "disabled"]:
			_botoes[i].add_theme_stylebox_override(nome, estilo)
		for nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			_botoes[i].add_theme_color_override(nome, cor)
	_posicionar_cursor()


func _posicionar_cursor() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if estado == Estado.MENU and _indice_menu < _botoes.size():
		var b := _botoes[_indice_menu]
		cursor.global_position = b.global_position + Vector2(10, (b.size.y - cursor.size.y) / 2.0)
		cursor.visible = true
	elif estado == Estado.SUBMENU and _indice_sub < _rotulos_sub.size():
		var l := _rotulos_sub[_indice_sub]
		scroll_opcoes.ensure_control_visible(l)
		await get_tree().process_frame
		if not is_inside_tree() or estado != Estado.SUBMENU or _indice_sub >= _rotulos_sub.size():
			return
		var rect_vis := scroll_opcoes.get_global_rect()
		var alvo_y := l.global_position.y + minf(l.size.y, 26.0) * 0.5 - cursor.size.y * 0.5
		cursor.global_position = Vector2(l.global_position.x - 32.0, clampf(alvo_y, rect_vis.position.y, rect_vis.end.y - cursor.size.y))
		cursor.visible = true
	else:
		cursor.visible = false


# ------------------------------------------------------------------ entrada

func _unhandled_input(evento: InputEvent) -> void:
	match estado:
		Estado.MENU:
			if _eh_tecla(evento, KEY_TAB) or _eh_tecla(evento, KEY_P) or _eh_gamepad(evento, JOY_BUTTON_Y):
				_abrir_prontuario()
			elif _eh_tecla(evento, KEY_G) and _diagnostico_permitido():
				_ativar_acao("diagnostico")
			elif evento.is_action_pressed("ui_left") or evento.is_action_pressed("ui_right") or _eh_tecla(evento, KEY_A) or _eh_tecla(evento, KEY_D):
				_mover_menu(_indice_menu ^ 1 if _acoes_ativas.size() == 4 else wrapi(_indice_menu + 1, 0, _acoes_ativas.size()))
			elif evento.is_action_pressed("ui_up") or evento.is_action_pressed("ui_down") or _eh_tecla(evento, KEY_W) or _eh_tecla(evento, KEY_S):
				_mover_menu((_indice_menu + 2) % _acoes_ativas.size())
			elif evento.is_action_pressed("ui_accept"):
				_ativar_acao(_acoes_ativas[_indice_menu])
			elif evento.is_action_pressed("ui_cancel"):
				_pedir_saida()
			else:
				return
		Estado.SUBMENU:
			if _eh_tecla(evento, KEY_TAB) or _eh_tecla(evento, KEY_P):
				_abrir_prontuario()
			elif _eh_tecla(evento, KEY_G) and _diagnostico_permitido():
				_ativar_acao("diagnostico")
			elif evento.is_action_pressed("ui_up") or _eh_tecla(evento, KEY_W):
				_mover_sub(-1)
			elif evento.is_action_pressed("ui_down") or _eh_tecla(evento, KEY_S):
				_mover_sub(1)
			elif evento.is_action_pressed("ui_accept"):
				_escolher_opcao(_opcoes[_indice_sub])
			elif evento.is_action_pressed("ui_cancel") or (evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_RIGHT):
				_voltar_ao_menu(_texto_estado_atual())
			else:
				return
		Estado.TEXTO:
			if evento.is_action_pressed("ui_accept") or _clique(evento):
				if _digitando:
					_completar_texto()
				else:
					var proximo := _depois_do_texto
					_depois_do_texto = Callable()
					if proximo.is_valid():
						proximo.call()
			else:
				return
		Estado.FIM:
			if resolvido.visible and (evento.is_action_pressed("ui_accept") or _clique(evento)):
				GerenciadorCenas.avancar()
			else:
				return
		_:
			return
	get_viewport().set_input_as_handled()


func _pedir_saida() -> void:
	if _confirmacao_saida == null:
		_confirmacao_saida = preload("res://scenes/componentes/caixa_confirmacao.tscn").instantiate()
		add_child(_confirmacao_saida)
		_confirmacao_saida.confirmado.connect(GerenciadorCenas.voltar_ao_menu)
	_confirmacao_saida.perguntar("VOLTAR AO MENU", "O progresso deste caso será perdido.\nDeseja voltar ao menu principal?", "SIM, VOLTAR", "CONTINUAR")


func _clique(evento: InputEvent) -> bool:
	return evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


func _eh_gamepad(evento: InputEvent, botao: JoyButton) -> bool:
	return evento is InputEventJoypadButton and evento.pressed and evento.button_index == botao


func _on_botao_hover(i: int) -> void:
	if estado == Estado.MENU and i != _indice_menu:
		_indice_menu = i
		_som("hover")
		_marcar_menu()


func _on_botao_pressionado(i: int) -> void:
	if estado == Estado.MENU:
		_indice_menu = i
		_ativar_acao(_acoes_ativas[i])


func _mover_menu(novo_indice: int) -> void:
	_indice_menu = novo_indice
	_som("hover")
	_marcar_menu()


func _on_opcao_hover(i: int) -> void:
	if estado == Estado.SUBMENU and i != _indice_sub:
		_indice_sub = i
		_som("hover")
		_marcar_sub()


func _on_opcao_gui_input(evento: InputEvent, i: int) -> void:
	if estado != Estado.SUBMENU:
		return
	if evento is InputEventMouseButton and evento.pressed:
		if evento.button_index == MOUSE_BUTTON_LEFT:
			_indice_sub = i
			_escolher_opcao(_opcoes[i])
			accept_event()
		elif evento.button_index == MOUSE_BUTTON_RIGHT:
			_voltar_ao_menu(_texto_estado_atual())
			accept_event()


func _mover_sub(passo: int) -> void:
	_indice_sub = wrapi(_indice_sub + passo, 0, _opcoes.size())
	_som("hover")
	_marcar_sub()


# ------------------------------------------------------------------ menu / submenu

func _voltar_ao_menu(texto := "") -> void:
	estado = Estado.MENU
	scroll_opcoes.visible = false
	texto_caixa.visible = true
	menu.modulate.a = 1.0
	if _btn_prontuario != null:
		_btn_prontuario.disabled = false
	_atualizar_botao_diagnostico()
	if texto != "":
		_digitar(texto)
	_marcar_menu()


func _ativar_acao(acao: String) -> void:
	_som("confirmar")
	var dados: Dictionary = caso["acoes"][acao]

	if acao == "tratamento":
		var motivo_fase := _motivo_tratamento_bloqueado()
		if motivo_fase != "":
			_dizer("* " + motivo_fase, _voltar_ao_menu.bind(_texto_estado_atual()))
			return
		if dados.get("requer_diagnostico", false) and not diagnostico_confirmado:
			_dizer(String(dados["texto_sem_diagnostico"]), _voltar_ao_menu.bind(_texto_estado_atual()))
			return
	if acao == "diagnostico" and pistas.size() < int(dados.get("requer_pistas", 0)):
		_dizer(String(dados["texto_sem_pistas"]), _voltar_ao_menu.bind(_texto_estado_atual()))
		return

	_acao = acao
	_opcoes = dados["opcoes"]
	_indice_sub = 0
	estado = Estado.SUBMENU
	texto_caixa.visible = false
	_montar_lista()
	_marcar_menu()


func _ferramenta_bloqueada(opcao: Dictionary) -> bool:
	if _acao != "ferramenta":
		return false
	var req := String(opcao.get("requer_ferramenta", ""))
	if req == "":
		return false
	if not GerenciadorCenas.em_fluxo():
		return false
	return not GerenciadorProgresso.tem_ferramenta(req)


func _montar_lista() -> void:
	for filho in lista.get_children():
		filho.queue_free()
	_rotulos_sub.clear()

	for opcao in _opcoes:
		var l := Label.new()
		var feito: bool = _usados.has(_chave(opcao))
		var bloqueada := _ferramenta_bloqueada(opcao)
		var sufixo := ""
		if bloqueada:
			sufixo = "  (bloqueada)"
		elif feito and _acao in ["analisar", "ferramenta", "carinho"]:
			sufixo = "  (feito)"
		l.text = String(opcao["rotulo"]) + sufixo
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_override("font", FONTE)
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_constant_override("line_spacing", 6)
		l.add_theme_color_override("font_color", COR_USADO if (feito or bloqueada) else Color.WHITE)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size = Vector2(0, 28)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var indice := _rotulos_sub.size()
		l.mouse_entered.connect(_on_opcao_hover.bind(indice))
		l.gui_input.connect(_on_opcao_gui_input.bind(indice))
		lista.add_child(l)
		_rotulos_sub.append(l)

	var titulo := Label.new()
	titulo.text = "* " + String(caso["acoes"][_acao]["titulo"]).to_upper()
	titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titulo.add_theme_font_override("font", FONTE)
	titulo.add_theme_font_size_override("font_size", 10)
	titulo.add_theme_color_override("font_color", COR_SEL)
	lista.add_child(titulo)
	lista.move_child(titulo, 0)
	scroll_opcoes.scroll_vertical = 0
	scroll_opcoes.visible = true
	_marcar_sub()


func _marcar_sub() -> void:
	for i in _rotulos_sub.size():
		var cor := Color.WHITE
		var bloqueada := _ferramenta_bloqueada(_opcoes[i])
		if bloqueada or (_usados.has(_chave(_opcoes[i])) and _acao in ["analisar", "ferramenta", "carinho"]):
			cor = COR_USADO
		if i == _indice_sub:
			cor = COR_SEL
		_rotulos_sub[i].add_theme_color_override("font_color", cor)
	_posicionar_cursor()


func _chave(opcao: Dictionary) -> String:
	return "%s:%s" % [_acao, opcao["id"]]


# ------------------------------------------------------------------ efeito das acoes

func _escolher_opcao(opcao: Dictionary) -> void:
	if _ferramenta_bloqueada(opcao):
		_dizer("* Você ainda não desbloqueou esta ferramenta na clínica.", _voltar_ao_menu.bind(_texto_estado_atual()))
		return

	_som("confirmar")
	scroll_opcoes.visible = false
	texto_caixa.visible = true
	cursor.visible = false

	var ganho := int(opcao.get("progresso", 0))
	var variacao_estresse := int(opcao.get("estresse", 0))
	var texto := String(opcao["texto"])
	var curou_vinculo := int(opcao.get("curar_vinculo", 0))
	_patinha_aliviada = false

	match _acao:
		"analisar", "ferramenta", "carinho":
			if _usados.has(_chave(opcao)):
				_dizer("* Você já fez isso. Tente outra coisa.", _voltar_ao_menu.bind(_texto_estado_atual()))
				return
			# Pacientes estoicos escondem pistas invasivas se o estresse estiver muito alto.
			var estresse_max_exame := int(opcao.get("estresse_maximo", 10))
			if estresse > estresse_max_exame:
				_dizer("* O paciente está tenso demais para colaborar agora.\n* Tente ACALMAR primeiro.", _voltar_ao_menu.bind(_texto_estado_atual()))
				return
			_usados[_chave(opcao)] = true
			var pista := String(opcao.get("pista", ""))
			if pista != "" and not pistas.has(pista):
				pistas.append(pista)
				_som("bonus")
			if _acao == "carinho" and variacao_estresse < 0:
				_patinha_aliviada = true
		"diagnostico":
			if opcao.get("correta", false):
				diagnostico_confirmado = true
				diagnostico_id = String(opcao.get("id", ""))
				_som("bonus")
			else:
				ganho = 0
				erros += 1
				_som("erro_clinico")
		"tratamento":
			if opcao.get("parcial", false):
				tratamento_parcial = true
				ganho = 100 - progresso
			elif not opcao.get("correto", false):
				ganho = 0
				erros += 1
				_som("erro_clinico")
			elif opcao.get("conclui_caso", false):
				ganho = 100 - progresso

	turnos += 1
	if curou_vinculo > 0:
		caixinha.hud_saude.curar(curou_vinculo)

	var texto_fase := _verificar_avanco_fase_chefe(_acao, opcao)
	if texto_fase != "":
		texto += "\n" + texto_fase

	_aplicar_efeitos(ganho, variacao_estresse)

	var intensidade := float(opcao.get("intensidade", 1.0))
	var padrao := String(opcao.get("padrao", ""))
	if padrao == "" and _eh_chefe_multifase():
		var padroes_fase: Variant = _fase_chefe_atual().get("padroes", [])
		if padroes_fase is Array and not padroes_fase.is_empty():
			padrao = String(padroes_fase[turnos % padroes_fase.size()])
	var duracao := float(opcao.get("duracao", -1.0))
	var minigame := String(opcao.get("minigame", ""))
	var minigame_cfg: Dictionary = opcao.get("minigame_cfg", {})

	if progresso >= 100:
		if minigame != "":
			_dizer(texto, _iniciar_minigame_clinico.bind(minigame, minigame_cfg, _finalizar_caso))
		else:
			_dizer(texto, _finalizar_caso)
	elif minigame != "":
		_dizer(texto, _iniciar_minigame_clinico.bind(minigame, minigame_cfg, Callable()))
	else:
		_dizer(texto, _iniciar_esquiva.bind(padrao, duracao, intensidade))


func _verificar_avanco_fase_chefe(acao: String, opcao: Dictionary) -> String:
	if not _eh_chefe_multifase():
		return ""
	if _fase_chefe_idx >= _fases_chefe.size() - 1:
		return ""

	var fase := _fase_chefe_atual()
	var permitidas: Variant = fase.get("acoes_objetivo", [])
	var conta := false
	if permitidas is Array and permitidas.has(acao):
		if acao == "carinho":
			conta = int(opcao.get("estresse", 0)) <= 0
		elif acao == "diagnostico":
			conta = bool(opcao.get("correta", false))
		else:
			conta = true

	if not conta:
		return ""

	_acoes_na_fase_chefe += 1
	var necessario := maxi(int(fase.get("requisito_acoes", 1)), 1)
	if _acoes_na_fase_chefe >= necessario:
		_fase_chefe_idx += 1
		_acoes_na_fase_chefe = 0
		var nova_fase := _fase_chefe_atual()
		_variante_sprite_ativa = String(nova_fase.get("variante_sprite", ""))
		_atualizar_selo_chefe()
		_som("bonus")
		return String(nova_fase.get("texto_transicao", ""))
	return ""


func _aplicar_efeitos(ganho: int, variacao_estresse: int) -> void:
	progresso = clampi(progresso + ganho, 0, 100)
	estresse = clampi(estresse + variacao_estresse, 0, 10)
	create_tween().tween_property(barra_diagnostico, "value", float(progresso), 0.6).set_trans(Tween.TRANS_SINE)
	create_tween().tween_property(barra_estresse, "value", float(estresse), 0.5).set_trans(Tween.TRANS_SINE)
	_atualizar_patinha()
	_atualizar_paciente()
	_atualizar_shader_atmosfera()
	_atualizar_botao_diagnostico()
	_atualizar_tutorial()


func _atualizar_patinha() -> void:
	var eh_capivara := paciente_id == "capi" or paciente_id == "capivara"
	caixinha.definir_estado_patinha(estresse, _patinha_aliviada, eh_capivara)


func _estado_visual() -> String:
	if progresso >= 100:
		return "curado"
	var temp := String(caso.get("temperamento", "estoico"))
	if temp == "bravo" and estresse >= 6:
		return "agressivo"
	if estresse >= 8:
		return "agressivo"
	if estresse >= 6:
		return "dor"
	if estresse >= 4:
		return "assustado"
	if progresso >= 70 or _patinha_aliviada:
		return "aliviado"
	return "neutro"


func _texto_estado_atual() -> String:
	var mapa: Dictionary = caso.get("texto_estados", {})
	var est := _estado_visual()
	if mapa.has(est):
		return String(mapa[est])
	return String(mapa.get("neutro", "* O paciente observa você com atenção."))


func _atualizar_paciente() -> void:
	var estado_visual := _estado_visual()
	if estado_visual != _estado_anterior:
		if estado_visual in ["assustado", "dor", "agressivo"] and _audio != null:
			_audio.call("miado", false)
		elif estado_visual in ["aliviado", "curado"] and _audio != null:
			_audio.call("miado", true)
		_estado_anterior = estado_visual
		_animar_paciente()

	var sprite_id := String(caso.get("sprite_id", paciente_id))
	var caminho := ""
	if _variante_sprite_ativa != "":
		var cand_var := SPRITE_PACIENTE % [sprite_id, sprite_id, _variante_sprite_ativa]
		if ResourceLoader.exists(cand_var):
			caminho = cand_var
	if caminho == "":
		var cand := SPRITE_PACIENTE % [sprite_id, sprite_id, estado_visual]
		if ResourceLoader.exists(cand):
			caminho = cand

	if caminho != "":
		paciente.texture = load(caminho)
		if _lbl_placeholder != null:
			_lbl_placeholder.visible = false
	else:
		# Fallback limpo com retrato (ex.: Capivara ate o sprite 192x192 de corpo inteiro ser gerado).
		var retrato := RETRATO_PACIENTE % [sprite_id, sprite_id]
		if ResourceLoader.exists(retrato):
			var tex_folha: Texture2D = load(retrato)
			var atlas := AtlasTexture.new()
			atlas.atlas = tex_folha
			atlas.region = Rect2(0, 0, 96, 80)
			paciente.texture = atlas
		if _lbl_placeholder != null:
			var alvo := _variante_sprite_ativa if _variante_sprite_ativa != "" else estado_visual
			_lbl_placeholder.text = "[PLACEHOLDER: %s_%s.png]" % [sprite_id, alvo]
			_lbl_placeholder.visible = true


func _animar_paciente() -> void:
	if _tween_paciente != null and _tween_paciente.is_valid():
		_tween_paciente.kill()
	paciente.position = _pos_base_paciente
	paciente.scale = Vector2.ONE
	paciente.pivot_offset = Vector2(paciente.size.x * 0.5, paciente.size.y)

	var est := _estado_visual()
	_atualizar_shader_paciente(est)
	_atualizar_shader_atmosfera()

	if _reduzir_tremores():
		return

	var base_y := _pos_base_paciente.y
	match est:
		"dor":
			# Respiracao lenta e encolhida (Guia de Prompts secao 6).
			_tween_paciente = create_tween().set_loops()
			_tween_paciente.tween_property(paciente, "scale", Vector2(1.02, 0.95), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tween_paciente.tween_property(paciente, "scale", Vector2.ONE, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		"agressivo":
			# Pulsos de escala (100 a 105%) e postura tensa.
			_tween_paciente = create_tween().set_loops()
			_tween_paciente.tween_property(paciente, "scale", Vector2(1.05, 1.05), 0.35).set_trans(Tween.TRANS_SINE)
			_tween_paciente.tween_property(paciente, "scale", Vector2(0.98, 1.0), 0.35).set_trans(Tween.TRANS_SINE)
		"assustado":
			# Corpo encolhido; o tremor rapido e aplicado em _process().
			paciente.scale = Vector2(0.97, 0.96)
		"aliviado":
			# Subida e descida lenta e calma.
			_tween_paciente = create_tween().set_loops()
			_tween_paciente.tween_property(paciente, "position:y", base_y - 4.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tween_paciente.tween_property(paciente, "position:y", base_y, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		"curado":
			# Pulinho (squash and stretch) celebrando a alta.
			_tween_paciente = create_tween().set_loops()
			_tween_paciente.tween_property(paciente, "scale", Vector2(1.06, 0.93), 0.2).set_trans(Tween.TRANS_SINE)
			_tween_paciente.tween_property(paciente, "scale", Vector2(0.95, 1.07), 0.25).set_trans(Tween.TRANS_BACK)
			_tween_paciente.tween_property(paciente, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_SINE)
			_tween_paciente.tween_interval(1.2)
		_:
			# Neutro: respiracao suave.
			_tween_paciente = create_tween().set_loops()
			_tween_paciente.tween_property(paciente, "position:y", base_y - 4.0, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tween_paciente.tween_property(paciente, "position:y", base_y, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	_tempo_anim += delta
	if _reduzir_tremores():
		return
	var est := _estado_visual()
	if est == "assustado":
		# Tremor leve a ~10 Hz (Guia de Prompts secao 6).
		if int(_tempo_anim * 10.0) != int((_tempo_anim - delta) * 10.0):
			paciente.position = _pos_base_paciente + Vector2(_rng_anim.randf_range(-2.0, 2.0), _rng_anim.randf_range(-1.0, 1.0))
	elif est == "agressivo":
		if int(_tempo_anim * 14.0) != int((_tempo_anim - delta) * 14.0):
			paciente.position = _pos_base_paciente + Vector2(_rng_anim.randf_range(-3.0, 3.0), _rng_anim.randf_range(-1.5, 1.5))


func _configurar_shaders_cg() -> void:
	# 1) Overlay de atmosfera reativa logo acima do fundo da clinica (preserva UI nitida).
	var camada_cg := ColorRect.new()
	camada_cg.set_anchors_preset(Control.PRESET_FULL_RECT)
	camada_cg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_atmosfera = ShaderMaterial.new()
	_mat_atmosfera.shader = SHADER_ATMOSFERA
	camada_cg.material = _mat_atmosfera
	add_child(camada_cg)
	move_child(camada_cg, fundo.get_index() + 1)

	# 2) Outline/brilho pixel-art no sprite do paciente.
	_mat_paciente = ShaderMaterial.new()
	_mat_paciente.shader = SHADER_PACIENTE
	paciente.material = _mat_paciente


func _on_efeito_fase_alterado(_efeito_caixa: String, efeito_shader: String) -> void:
	_efeito_shader_atual = efeito_shader
	_atualizar_shader_atmosfera()


func _atualizar_shader_atmosfera() -> void:
	if _mat_atmosfera == null:
		return
	var reduzir := 1.0 if _reduzir_tremores() else 0.0
	var est_norm := clampf(float(estresse) / 10.0, 0.0, 1.0)
	var calor := 1.0 if _efeito_shader_atual == "febre" else 0.0
	var dor := 0.85 if _efeito_shader_atual == "dor" else (0.35 if _estado_visual() in ["dor", "agressivo"] else 0.0)
	_mat_atmosfera.set_shader_parameter("estresse_norm", est_norm)
	_mat_atmosfera.set_shader_parameter("intensidade_calor", calor)
	_mat_atmosfera.set_shader_parameter("intensidade_dor", dor)
	_mat_atmosfera.set_shader_parameter("reduzir_efeitos", reduzir)


func _atualizar_shader_paciente(est: String) -> void:
	if _mat_paciente == null:
		return
	match est:
		"aliviado", "curado":
			_mat_paciente.set_shader_parameter("cor_outline", Color(0.949, 0.839, 0.459, 1.0))
			_mat_paciente.set_shader_parameter("forca_outline", 0.9 if est == "curado" else 0.65)
			_mat_paciente.set_shader_parameter("brilho_interno", 0.14 if est == "curado" else 0.08)
			_mat_paciente.set_shader_parameter("pulso_velocidade", 2.5)
		"agressivo":
			_mat_paciente.set_shader_parameter("cor_outline", Color(0.851, 0.424, 0.424, 1.0))
			_mat_paciente.set_shader_parameter("forca_outline", 0.85)
			_mat_paciente.set_shader_parameter("brilho_interno", 0.12)
			_mat_paciente.set_shader_parameter("pulso_velocidade", 6.5)
		"dor":
			_mat_paciente.set_shader_parameter("cor_outline", Color(0.890, 0.604, 0.357, 1.0))
			_mat_paciente.set_shader_parameter("forca_outline", 0.45)
			_mat_paciente.set_shader_parameter("brilho_interno", 0.05)
			_mat_paciente.set_shader_parameter("pulso_velocidade", 3.0)
		_:
			_mat_paciente.set_shader_parameter("forca_outline", 0.0)
			_mat_paciente.set_shader_parameter("brilho_interno", 0.0)


func _reduzir_tremores() -> bool:
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg == null:
		return false
	var val: Variant = cfg.call("config_get", "acessibilidade.reduzir_tremores")
	return val is bool and val


# ------------------------------------------------------------------ esquiva (vez do paciente)

func _iniciar_minigame_clinico(tipo: String, cfg: Dictionary, ao_terminar: Callable) -> void:
	estado = Estado.ESQUIVA
	texto_caixa.visible = false
	scroll_opcoes.visible = false
	cursor.visible = false
	menu.modulate.a = 0.4
	if _btn_prontuario != null:
		_btn_prontuario.disabled = true
	_atualizar_botao_diagnostico()
	_marcar_menu()
	_callback_pos_minigame = ao_terminar
	if _audio != null and _audio.has_method("definir_intensidade_esquiva"):
		_audio.call("definir_intensidade_esquiva", true)
	_minigames.call("iniciar", tipo, cfg)


func _on_minigame_concluido(_sucesso: bool, bonus: Dictionary) -> void:
	if _audio != null and _audio.has_method("definir_intensidade_esquiva"):
		_audio.call("definir_intensidade_esquiva", false)

	var d_prog := int(bonus.get("progresso", 0))
	var d_est := int(bonus.get("estresse", 0))
	var d_vinc := int(bonus.get("vinculo", 0))
	if d_vinc > 0:
		caixinha.hud_saude.curar(d_vinc)
	if d_prog != 0 or d_est != 0:
		_aplicar_efeitos(d_prog, d_est)

	var prox := _callback_pos_minigame
	_callback_pos_minigame = Callable()
	if prox.is_valid():
		prox.call()
	else:
		_voltar_ao_menu(_texto_estado_atual())


func _on_petisco_coletado() -> void:
	# Se o Vinculo ja estava cheio, o petisco reduz 1 ponto de Estresse!
	if estresse > 0 and caixinha.hud_saude.vida_atual >= caixinha.hud_saude.vida_maxima:
		_aplicar_efeitos(0, -1)


func _iniciar_esquiva(padrao: String, duracao: float, intensidade: float) -> void:
	estado = Estado.ESQUIVA
	texto_caixa.visible = false
	scroll_opcoes.visible = false
	cursor.visible = false
	menu.modulate.a = 0.4
	if _btn_prontuario != null:
		_btn_prontuario.disabled = true
	_atualizar_botao_diagnostico()
	_marcar_menu()

	var mult_estresse := 1.0 + estresse * 0.05
	if String(caso.get("temperamento", "")) == "bravo" and estresse >= 6:
		mult_estresse += 0.15
	if _patinha_aliviada:
		mult_estresse *= 0.85
	if _audio != null and _audio.has_method("definir_intensidade_esquiva"):
		_audio.call("definir_intensidade_esquiva", true)
	caixinha.iniciar_esquiva(padrao, duracao, intensidade * mult_estresse)


func _on_esquiva_terminou() -> void:
	caixinha.encerrar_esquiva()
	if _audio != null and _audio.has_method("definir_intensidade_esquiva"):
		_audio.call("definir_intensidade_esquiva", false)
	_patinha_aliviada = false
	_atualizar_patinha()
	_registrar_padrao_diario()
	_voltar_ao_menu(_texto_estado_atual())


func _on_vida_zerada() -> void:
	estado = Estado.FIM
	if _btn_prontuario != null:
		_btn_prontuario.disabled = true
	_atualizar_botao_diagnostico()


# ------------------------------------------------------------------ fim do caso

func _finalizar_caso() -> void:
	estado = Estado.TEXTO
	_atualizar_paciente()
	var texto_fim := String(caso["fim"]["texto"])
	if tratamento_parcial and caso["fim"].has("texto_parcial"):
		texto_fim = String(caso["fim"]["texto_parcial"])
	_dizer(texto_fim, _mostrar_resolvido)


func _mostrar_resolvido() -> void:
	estado = Estado.FIM
	_guardar_resultado()
	gato_final.texture = paciente.texture
	var fala_tutor := String(caso["fim"]["fala_tutor"])
	if tratamento_parcial and caso["fim"].has("fala_tutor_parcial"):
		fala_tutor = String(caso["fim"]["fala_tutor_parcial"])
	%FalaTutor.text = "%s:\n\"%s\"" % [caso.get("tutor", ""), fala_tutor]
	resolvido.modulate.a = 0.0
	resolvido.visible = true
	create_tween().tween_property(resolvido, "modulate:a", 1.0, 0.6)
	_som("carimbo")
	_som("vitoria")


func _guardar_resultado() -> void:
	var hud = caixinha.hud_saude
	var vinculo: int = hud.vida_atual
	var vinculo_max: int = hud.vida_maxima
	var pontos := 100 - erros * 15 - (vinculo_max - vinculo) * 5 - estresse * 2
	var resultado := {
		"paciente": caso.get("nome", paciente_id),
		"tutor": caso.get("tutor", ""),
		"tutor_id": caso.get("tutor_id", ""),
		"paciente_id": paciente_id,
		"pontos": pontos,
		"erros": erros,
		"turnos": turnos,
		"pistas": pistas.size(),
		"vinculo": vinculo,
		"vinculo_max": vinculo_max,
		"estresse": estresse,
		"tratamento_parcial": tratamento_parcial,
	}
	resultado["nota"] = GerenciadorProgresso.calcular_nota(resultado)
	GerenciadorCenas.dados_partida = resultado
	if GerenciadorCenas.em_fluxo():
		GerenciadorProgresso.registrar_resultado_caso(resultado)


# ------------------------------------------------------------------ texto

func _dizer(texto: String, depois: Callable) -> void:
	estado = Estado.TEXTO
	_depois_do_texto = depois
	scroll_opcoes.visible = false
	texto_caixa.visible = true
	cursor.visible = false
	_atualizar_botao_diagnostico()
	_digitar(texto)


func _digitar(texto: String) -> void:
	var vel := VELOCIDADE_TEXTO
	var tam := 13 if texto.length() <= 140 else (11 if texto.length() <= 230 else 10)
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg != null:
		var grande: Variant = cfg.call("config_get", "acessibilidade.texto_grande")
		if grande is bool and grande:
			tam = mini(tam + 2, 15)
			vel *= 1.5
	texto_caixa.add_theme_font_size_override("font_size", tam)
	texto_caixa.add_theme_constant_override("line_spacing", 8 if tam >= 12 else 6)
	texto_caixa.text = texto
	texto_caixa.visible_characters = 0
	_ultimo_caractere = 0
	_digitando = true
	if _tween_texto != null and _tween_texto.is_valid():
		_tween_texto.kill()
	_tween_texto = create_tween()
	_tween_texto.tween_method(_ao_digitar, 0, texto.length(), maxf(texto.length() / vel, 0.05))
	_tween_texto.finished.connect(_fim_digitar)


func _ao_digitar(n: int) -> void:
	texto_caixa.visible_characters = n
	if n <= _ultimo_caractere:
		return
	_ultimo_caractere = n
	var letra := texto_caixa.text.substr(n - 1, 1)
	if n % 2 == 0 and letra != " " and letra != "\n" and _audio != null:
		_audio.call("voz", "narrador")


func _fim_digitar() -> void:
	texto_caixa.visible_characters = -1
	_digitando = false


func _completar_texto() -> void:
	if _tween_texto != null and _tween_texto.is_valid():
		_tween_texto.kill()
	texto_caixa.visible_characters = -1
	_digitando = false


func _som(nome: String) -> void:
	if _audio != null and _audio.has_method(nome):
		_audio.call(nome)
