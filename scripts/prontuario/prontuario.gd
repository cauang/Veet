class_name Prontuario
extends Control
## Prontuario clinico em formato de prancheta (overlay da batalha).
##
## Exibe as pistas coletadas (triagem + exames + ferramentas), o diario de
## padroes de ataque sobrevividos, as hipoteses diferenciais (com opcao de
## descartar/reativar), a confirmacao de diagnostico e a selecao de tratamento.
## Abrir apenas para consultar nao gasta turno; confirmar diagnostico ou
## aplicar tratamento emite sinais para a batalha executar o turno.

signal fechado()
signal diagnostico_enviado(opcao: Dictionary)
signal tratamento_enviado(opcao: Dictionary)

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const SHADER_ESMAECIDO: Shader = preload("res://shaders/fundo_esmaecido.gdshader")

const COR_PAPEL := Color(0.957, 0.922, 0.851, 1.0)       # #F4EBD9 creme
const COR_MADEIRA := Color(0.725, 0.545, 0.369, 1.0)     # #B98B5E madeira
const COR_MARROM := Color(0.294, 0.227, 0.180, 1.0)      # #4B3A2E contorno/texto
const COR_MENTA := Color(0.659, 0.835, 0.729, 1.0)       # #A8D5BA destaque
const COR_FOLHA := Color(0.435, 0.635, 0.529, 1.0)       # #6FA287 verde folha
const COR_ALERTA := Color(0.851, 0.424, 0.424, 1.0)      # #D96C6C aviso
const COR_AMARELO := Color(0.949, 0.839, 0.459, 1.0)     # #F2D675 carimbo
const COR_DESCARTADA := Color(0.55, 0.5, 0.45, 0.85)

var _caso: Dictionary = {}
var _pistas: Array[String] = []
var _diario_padroes: Array[Dictionary] = []
var _descartadas: Dictionary = {}   # id_hipotese -> bool
var _diagnostico_confirmado := false
var _diagnostico_id := ""
var _requer_pistas := 2
var _tratamento_bloqueado_motivo := ""
var _audio: Node

var _lbl_titulo: Label
var _lbl_subtitulo: Label
var _lbl_carimbo: Label
var _lbl_pistas: VBoxContainer
var _lbl_padroes: VBoxContainer
var _box_diagnostico: VBoxContainer
var _box_tratamento: VBoxContainer
var _lbl_aviso_diag: Label
var _lbl_aviso_trat: Label
var _btn_fechar: Button
var _prancheta: PanelContainer


func _ready() -> void:
	visible = false
	z_index = 100
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_construir_interface()


func _unhandled_input(evento: InputEvent) -> void:
	if not visible:
		return
	if evento.is_action_pressed("ui_cancel") or _eh_tecla(evento, KEY_TAB) or _eh_tecla(evento, KEY_P):
		fechar()
		get_viewport().set_input_as_handled()


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


## Atualiza e exibe o prontuario com os dados atuais da batalha.
func abrir(dados: Dictionary) -> void:
	_caso = dados.get("caso", {})
	_pistas = []
	for p in dados.get("pistas", []):
		_pistas.append(String(p))

	_diario_padroes = []
	for entry in dados.get("diario_padroes", []):
		if entry is Dictionary:
			_diario_padroes.append(entry)

	_diagnostico_confirmado = bool(dados.get("diagnostico_confirmado", false))
	_diagnostico_id = String(dados.get("diagnostico_id", ""))
	_tratamento_bloqueado_motivo = String(dados.get("tratamento_bloqueado_motivo", ""))

	var acao_diag: Dictionary = _caso.get("acoes", {}).get("diagnostico", {})
	_requer_pistas = int(acao_diag.get("requer_pistas", 2))

	_atualizar_conteudo()
	visible = true
	modulate.a = 0.0
	_prancheta.scale = Vector2(0.95, 0.95)
	_prancheta.pivot_offset = _prancheta.size * 0.5
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)
	t.tween_property(_prancheta, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if _audio != null and _audio.has_method("papel"):
		_audio.call("papel")
	elif _audio != null and _audio.has_method("clique"):
		_audio.call("clique")


func fechar() -> void:
	if not visible:
		return
	if _audio != null and _audio.has_method("clique"):
		_audio.call("clique")
	visible = false
	fechado.emit()


# ------------------------------------------------------------------ construcao UI

func _construir_interface() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var fundo := ColorRect.new()
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.color = Color(0.08, 0.06, 0.05, 0.78)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_ESMAECIDO
	fundo.material = mat
	add_child(fundo)

	# Moldura de madeira externa da prancheta (area ampla e com margem segura).
	_prancheta = PanelContainer.new()
	_prancheta.anchor_left = 0.5
	_prancheta.anchor_top = 0.5
	_prancheta.anchor_right = 0.5
	_prancheta.anchor_bottom = 0.5
	_prancheta.offset_left = -580.0
	_prancheta.offset_top = -326.0
	_prancheta.offset_right = 580.0
	_prancheta.offset_bottom = 326.0
	_prancheta.clip_contents = true
	var estilo_madeira := StyleBoxFlat.new()
	estilo_madeira.bg_color = COR_MADEIRA
	estilo_madeira.border_color = COR_MARROM
	estilo_madeira.set_border_width_all(4)
	estilo_madeira.set_corner_radius_all(6)
	estilo_madeira.content_margin_left = 14.0
	estilo_madeira.content_margin_top = 14.0
	estilo_madeira.content_margin_right = 14.0
	estilo_madeira.content_margin_bottom = 14.0
	_prancheta.add_theme_stylebox_override("panel", estilo_madeira)
	add_child(_prancheta)

	# Folha de papel creme.
	var folha := PanelContainer.new()
	folha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	folha.size_flags_vertical = Control.SIZE_EXPAND_FILL
	folha.clip_contents = true
	var estilo_folha := StyleBoxFlat.new()
	estilo_folha.bg_color = COR_PAPEL
	estilo_folha.border_color = COR_MARROM
	estilo_folha.set_border_width_all(3)
	estilo_folha.content_margin_left = 22.0
	estilo_folha.content_margin_top = 18.0
	estilo_folha.content_margin_right = 22.0
	estilo_folha.content_margin_bottom = 18.0
	folha.add_theme_stylebox_override("panel", estilo_folha)
	_prancheta.add_child(folha)

	var raiz := VBoxContainer.new()
	raiz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	raiz.size_flags_vertical = Control.SIZE_EXPAND_FILL
	raiz.add_theme_constant_override("separation", 12)
	folha.add_child(raiz)

	# Cabecalho em 2 linhas limpas (zero sobreposicao entre titulo, status e botao).
	var linha_topo_1 := HBoxContainer.new()
	linha_topo_1.add_theme_constant_override("separation", 16)
	raiz.add_child(linha_topo_1)

	_lbl_titulo = _criar_label("PRONTUÁRIO CLÍNICO", 15, COR_MARROM)
	_lbl_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha_topo_1.add_child(_lbl_titulo)

	_btn_fechar = _criar_botao("FECHAR [TAB]", COR_MARROM, COR_PAPEL, 9)
	_btn_fechar.custom_minimum_size = Vector2(158, 34)
	_btn_fechar.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn_fechar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_btn_fechar.pressed.connect(fechar)
	linha_topo_1.add_child(_btn_fechar)

	var linha_topo_2 := HBoxContainer.new()
	linha_topo_2.add_theme_constant_override("separation", 16)
	raiz.add_child(linha_topo_2)

	_lbl_subtitulo = _criar_label("", 9, Color(0.36, 0.29, 0.23))
	_lbl_subtitulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha_topo_2.add_child(_lbl_subtitulo)

	_lbl_carimbo = _criar_label("[EM INVESTIGAÇÃO]", 9, COR_FOLHA)
	_lbl_carimbo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_carimbo.autowrap_mode = TextServer.AUTOWRAP_OFF
	_lbl_carimbo.size_flags_horizontal = Control.SIZE_SHRINK_END
	linha_topo_2.add_child(_lbl_carimbo)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 3)
	sep.color = COR_MARROM
	raiz.add_child(sep)

	# Corpo em 2 colunas com ScrollContainer travado na horizontal (wrap correto).
	var corpo := HBoxContainer.new()
	corpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corpo.add_theme_constant_override("separation", 18)
	raiz.add_child(corpo)

	# Coluna esquerda (44%): Pistas + Diario de Padroes
	var scroll_esq := _criar_scroll(0.88)
	corpo.add_child(scroll_esq)

	var col_esq := _criar_coluna_scroll(scroll_esq)
	col_esq.add_child(_criar_label("PISTAS CLÍNICAS", 11, COR_FOLHA))
	_lbl_pistas = VBoxContainer.new()
	_lbl_pistas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_pistas.add_theme_constant_override("separation", 10)
	col_esq.add_child(_lbl_pistas)

	var sep_esq := ColorRect.new()
	sep_esq.custom_minimum_size = Vector2(0, 2)
	sep_esq.color = Color(0.72, 0.62, 0.5, 0.7)
	col_esq.add_child(sep_esq)

	col_esq.add_child(_criar_label("DIÁRIO DE SINTOMAS", 11, COR_FOLHA))
	_lbl_padroes = VBoxContainer.new()
	_lbl_padroes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_padroes.add_theme_constant_override("separation", 10)
	col_esq.add_child(_lbl_padroes)

	# Divisor vertical
	var div_v := ColorRect.new()
	div_v.custom_minimum_size = Vector2(2, 0)
	div_v.color = Color(0.72, 0.62, 0.5, 0.8)
	corpo.add_child(div_v)

	# Coluna direita (56%): Diagnostico + Tratamento
	var scroll_dir := _criar_scroll(1.12)
	corpo.add_child(scroll_dir)

	var col_dir := _criar_coluna_scroll(scroll_dir)
	col_dir.add_child(_criar_label("HIPÓTESES E DIAGNÓSTICO", 11, COR_MARROM))
	_lbl_aviso_diag = _criar_label("", 9, COR_ALERTA)
	col_dir.add_child(_lbl_aviso_diag)

	_box_diagnostico = VBoxContainer.new()
	_box_diagnostico.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box_diagnostico.add_theme_constant_override("separation", 8)
	col_dir.add_child(_box_diagnostico)

	var sep_dir := ColorRect.new()
	sep_dir.custom_minimum_size = Vector2(0, 2)
	sep_dir.color = Color(0.72, 0.62, 0.5, 0.7)
	col_dir.add_child(sep_dir)

	col_dir.add_child(_criar_label("PLANO DE TRATAMENTO", 11, COR_MARROM))
	_lbl_aviso_trat = _criar_label("", 9, COR_ALERTA)
	col_dir.add_child(_lbl_aviso_trat)

	_box_tratamento = VBoxContainer.new()
	_box_tratamento.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box_tratamento.add_theme_constant_override("separation", 8)
	col_dir.add_child(_box_tratamento)


func _criar_scroll(proporcao: float) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_stretch_ratio = proporcao
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	return sc


func _criar_coluna_scroll(sc: ScrollContainer) -> VBoxContainer:
	var margem := MarginContainer.new()
	margem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margem.add_theme_constant_override("margin_right", 10)
	margem.add_theme_constant_override("margin_bottom", 8)
	sc.add_child(margem)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	margem.add_child(col)
	return col


func _atualizar_conteudo() -> void:
	var nome_pac := String(_caso.get("nome", "Paciente"))
	var tutor_nome := String(_caso.get("tutor", "-"))
	var temp := String(_caso.get("temperamento", "estoico")).capitalize()
	_lbl_titulo.text = "PRONTUÁRIO · %s" % nome_pac.to_upper()
	_lbl_subtitulo.text = "Tutor: %s  |  Temperamento: %s" % [tutor_nome, temp]

	if _diagnostico_confirmado:
		_lbl_carimbo.text = "[DIAGNÓSTICO CONFIRMADO]"
		_lbl_carimbo.add_theme_color_override("font_color", COR_FOLHA)
	else:
		_lbl_carimbo.text = "[EM INVESTIGAÇÃO]"
		_lbl_carimbo.add_theme_color_override("font_color", COR_MADEIRA)

	# Pistas clinicas
	_limpar(_lbl_pistas)
	if _pistas.is_empty():
		_lbl_pistas.add_child(_criar_label("• Nenhuma pista registrada ainda. Use EXAMINAR ou FERRAMENTA.", 9, COR_DESCARTADA))
	else:
		for pista in _pistas:
			_lbl_pistas.add_child(_criar_label("✓ " + pista, 9, COR_MARROM))

	# Diario de padroes de esquiva
	_limpar(_lbl_padroes)
	if _diario_padroes.is_empty():
		_lbl_padroes.add_child(_criar_label("• Sobreviva a uma esquiva para registrar o padrão do sintoma.", 9, COR_DESCARTADA))
	else:
		for entry in _diario_padroes:
			var nome_p := String(entry.get("nome", ""))
			var sig := String(entry.get("significado", ""))
			var texto_item := "• %s" % nome_p
			if sig != "":
				texto_item += " — " + sig
			_lbl_padroes.add_child(_criar_label(texto_item, 9, COR_MARROM))

	# Hipoteses / Diagnostico
	_limpar(_box_diagnostico)
	var pode_diagnosticar := _pistas.size() >= _requer_pistas
	if _diagnostico_confirmado:
		_lbl_aviso_diag.text = "Diagnóstico confirmado. Selecione o tratamento abaixo."
		_lbl_aviso_diag.add_theme_color_override("font_color", COR_FOLHA)
	elif not pode_diagnosticar:
		_lbl_aviso_diag.text = "Colete pelo menos %d pistas (%d/%d) para confirmar." % [
			_requer_pistas, _pistas.size(), _requer_pistas
		]
		_lbl_aviso_diag.add_theme_color_override("font_color", COR_ALERTA)
	else:
		_lbl_aviso_diag.text = "Clique na hipótese para confirmar, ou em [X] para descartar."
		_lbl_aviso_diag.add_theme_color_override("font_color", Color(0.36, 0.29, 0.23))

	var opcoes_diag: Array = _caso.get("acoes", {}).get("diagnostico", {}).get("opcoes", [])
	for op in opcoes_diag:
		if not (op is Dictionary):
			continue
		var op_id := String(op.get("id", ""))
		var descartada := bool(_descartadas.get(op_id, false))
		var linha := HBoxContainer.new()
		linha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		linha.add_theme_constant_override("separation", 8)

		var prefixo := "✓ " if _diagnostico_id == op_id else ("(descartada) " if descartada else "")
		var btn_conf := _criar_botao(
			prefixo + String(op.get("rotulo", "")),
			COR_MENTA if _diagnostico_id == op_id else (Color(0.86, 0.82, 0.75) if descartada else Color(0.99, 0.97, 0.92)),
			COR_DESCARTADA if descartada else COR_MARROM,
			9
		)
		btn_conf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_conf.disabled = not pode_diagnosticar or _diagnostico_confirmado or descartada
		btn_conf.pressed.connect(_on_escolher_diagnostico.bind(op))
		linha.add_child(btn_conf)

		if not _diagnostico_confirmado:
			var btn_desc := _criar_botao("↩" if descartada else "X", COR_PAPEL, COR_MARROM, 9)
			btn_desc.alignment = HORIZONTAL_ALIGNMENT_CENTER
			btn_desc.tooltip_text = "Reativar hipótese" if descartada else "Descartar hipótese"
			btn_desc.custom_minimum_size = Vector2(40, 34)
			btn_desc.size_flags_horizontal = Control.SIZE_SHRINK_END
			btn_desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn_desc.pressed.connect(_alternar_descarte.bind(op_id))
			linha.add_child(btn_desc)

		_box_diagnostico.add_child(linha)

	# Tratamento
	_limpar(_box_tratamento)
	var pode_tratar := _diagnostico_confirmado and _tratamento_bloqueado_motivo == ""
	if _tratamento_bloqueado_motivo != "":
		_lbl_aviso_trat.text = _tratamento_bloqueado_motivo
		_lbl_aviso_trat.add_theme_color_override("font_color", COR_ALERTA)
	elif not _diagnostico_confirmado:
		_lbl_aviso_trat.text = "Confirme o diagnóstico antes de aplicar o tratamento."
		_lbl_aviso_trat.add_theme_color_override("font_color", COR_ALERTA)
	else:
		_lbl_aviso_trat.text = "Selecione a conduta clínica para concluir o caso:"
		_lbl_aviso_trat.add_theme_color_override("font_color", COR_FOLHA)

	var opcoes_trat: Array = _caso.get("acoes", {}).get("tratamento", {}).get("opcoes", [])
	for op in opcoes_trat:
		if not (op is Dictionary):
			continue
		var btn_t := _criar_botao(String(op.get("rotulo", "")), Color(0.99, 0.97, 0.92), COR_MARROM, 9)
		btn_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_t.disabled = not pode_tratar
		btn_t.pressed.connect(_on_escolher_tratamento.bind(op))
		_box_tratamento.add_child(btn_t)


func _alternar_descarte(op_id: String) -> void:
	_descartadas[op_id] = not bool(_descartadas.get(op_id, false))
	if _audio != null and _audio.has_method("clique"):
		_audio.call("clique")
	_atualizar_conteudo()


func _on_escolher_diagnostico(opcao: Dictionary) -> void:
	visible = false
	diagnostico_enviado.emit(opcao)


func _on_escolher_tratamento(opcao: Dictionary) -> void:
	visible = false
	tratamento_enviado.emit(opcao)


func _limpar(no: Node) -> void:
	for filho in no.get_children():
		filho.queue_free()


func _criar_label(texto: String, tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", FONTE)
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("line_spacing", 6)
	return l


func _criar_botao(texto: String, fundo: Color, cor_texto: Color, tamanho_fonte := 9) -> Button:
	var b := Button.new()
	b.text = texto
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", FONTE)
	b.add_theme_font_size_override("font_size", tamanho_fonte)

	var normal := StyleBoxFlat.new()
	normal.bg_color = fundo
	normal.border_color = COR_MARROM
	normal.set_border_width_all(2)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = COR_AMARELO
	hover.border_color = COR_MARROM

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.88, 0.85, 0.79, 0.7)
	disabled.border_color = Color(0.55, 0.5, 0.45, 0.5)

	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_color", cor_texto)
	b.add_theme_color_override("font_hover_color", COR_MARROM)
	b.add_theme_color_override("font_pressed_color", COR_MARROM)
	b.add_theme_color_override("font_disabled_color", COR_DESCARTADA)
	return b
