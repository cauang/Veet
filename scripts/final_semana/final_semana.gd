extends Control
## Tela de Final da Semana (Narrativa secao 8.3).
##
## Exibe um dos 4 desfechos da residencia (Excelente, Bom, Regular, Ruim) com
## quadro de notas da semana, selo de alta da Capi, fala da Dra. Helena e opcoes
## de iniciar nova semana ou voltar ao menu principal.

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const COR_NORMAL := Color(0.89, 0.8, 0.64)
const COR_SEL := Color(0.949, 0.839, 0.459)
const COR_MENTA := Color(0.659, 0.835, 0.729)
const COR_ALERTA := Color(0.851, 0.424, 0.424)

const TEXTOS_FINAIS := {
	"excelente": {
		"titulo": "FINAL EXCELENTE · HONRAS NA UNIFOR",
		"cor": Color(0.949, 0.839, 0.459),
		"expressao": "sorrindo",
		"descricao": "Você concluiu o plantão com excelência clínica e empatia. A Capi recebeu alta sob aplausos e sua foto já está no Quadro de Formatura da Clínica Escola!",
		"helena": "Dra. Helena: \"O campus inteiro respira aliviado. Parabéns, doutor(a)!\"",
	},
	"bom": {
		"titulo": "FINAL BOM · RESIDÊNCIA APROVADA",
		"cor": Color(0.659, 0.835, 0.729),
		"expressao": "sorrindo",
		"descricao": "Os pacientes do campus saíram bem cuidados e a Capi se recuperou. Alguns casos exigiram atenção extra, mas você mostrou postura de residente!",
		"helena": "Dra. Helena: \"Excelente evolução nesta semana. A clínica sempre terá portas abertas para você.\"",
	},
	"regular": {
		"titulo": "FINAL REGULAR · RESIDÊNCIA CONCLUÍDA",
		"cor": Color(0.62, 0.77, 0.88),
		"expressao": "neutro",
		"descricao": "Você concluiu os atendimentos da semana, ainda com alguns sustos no caminho. Revisar pistas no Prontuário fará toda a diferença nos próximos plantões.",
		"helena": "Dra. Helena: \"Você chegou até o fim! Da próxima vez, acalme o paciente e cruze cada pista com calma.\"",
	},
	"ruim": {
		"titulo": "PLANTÃO INTERROMPIDO · TENTE NOVAMENTE",
		"cor": Color(0.851, 0.424, 0.424),
		"expressao": "preocupado",
		"descricao": "O estresse tomou conta de vários atendimentos e o plantão precisou ser pausado. Na Clínica Escola, todo erro vira aprendizado — tente uma nova semana!",
		"helena": "Dra. Helena: \"Respire fundo, residente. Vamos revisar a anamnese e começar a semana outra vez.\"",
	},
}

var _botoes: Array[Button] = []
var _indice := 0
var _pronto := false
var _audio: Node


func _ready() -> void:
	_audio = get_node_or_null("/root/GerenciadorAudio")
	var info := GerenciadorProgresso.calcular_final_semana()
	_construir_ui(info)

	await get_tree().create_timer(0.8).timeout
	_pronto = true
	if _audio != null:
		if String(info.get("id", "")) == "ruim":
			_audio.call("derrota")
		else:
			_audio.call("carimbo")
			_audio.call("vitoria")


func _construir_ui(info: Dictionary) -> void:
	var final_id := String(info.get("id", "regular"))
	var dados_final: Dictionary = TEXTOS_FINAIS.get(final_id, TEXTOS_FINAIS["regular"])

	var painel := PanelContainer.new()
	painel.anchor_left = 0.5
	painel.anchor_top = 0.5
	painel.anchor_right = 0.5
	painel.anchor_bottom = 0.5
	painel.offset_left = -480.0
	painel.offset_top = -300.0
	painel.offset_right = 480.0
	painel.offset_bottom = 300.0
	painel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	painel.grow_vertical = Control.GROW_DIRECTION_BOTH
	painel.clip_contents = true
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.03, 0.04, 0.07, 0.95)
	estilo.border_color = dados_final["cor"]
	estilo.set_border_width_all(4)
	painel.add_theme_stylebox_override("panel", estilo)
	add_child(painel)

	var margem := MarginContainer.new()
	margem.add_theme_constant_override("margin_left", 32)
	margem.add_theme_constant_override("margin_top", 26)
	margem.add_theme_constant_override("margin_right", 32)
	margem.add_theme_constant_override("margin_bottom", 26)
	painel.add_child(margem)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	margem.add_child(col)

	var lbl_titulo := _lbl(String(dados_final["titulo"]), 18, dados_final["cor"], HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(lbl_titulo)

	# Linha central: retrato da Helena + resumo e carimbo da Capi
	var centro := HBoxContainer.new()
	centro.add_theme_constant_override("separation", 24)
	col.add_child(centro)

	var retrato := TextureRect.new()
	retrato.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	retrato.custom_minimum_size = Vector2(128, 128)
	retrato.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	retrato.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	retrato.texture = Personagem.retrato_de("helena", String(dados_final["expressao"]))
	centro.add_child(retrato)

	var col_txt := VBoxContainer.new()
	col_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_txt.add_theme_constant_override("separation", 12)
	centro.add_child(col_txt)

	var lbl_desc := _lbl(String(dados_final["descricao"]), 11, Color(0.95, 0.92, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_txt.add_child(lbl_desc)

	var lbl_helena := _lbl(String(dados_final["helena"]), 11, COR_MENTA, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_helena.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_txt.add_child(lbl_helena)

	# Quadro de atendimentos da semana
	var linhas_casos: Array[String] = []
	var lista: Variant = GerenciadorProgresso.estado.get("resultados_casos", [])
	if lista is Array:
		for item in lista:
			if item is Dictionary:
				linhas_casos.append("• %s (%s) — Nota %s | Vínculo %s/%s | Erros: %s" % [
					String(item.get("paciente", "-")),
					String(item.get("tutor", "-")),
					String(item.get("nota", "-")),
					str(item.get("vinculo", "-")),
					str(item.get("vinculo_max", "-")),
					str(item.get("erros", 0)),
				])

	if linhas_casos.is_empty():
		linhas_casos.append("• Nenhum atendimento registrado nesta sessão.")

	var scroll_casos := ScrollContainer.new()
	scroll_casos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_casos.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_casos.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll_casos)

	var lbl_casos := _lbl("\n".join(linhas_casos), 10, COR_NORMAL, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_casos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_casos.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll_casos.add_child(lbl_casos)

	if bool(info.get("capivara_curada", false)):
		var selo := _lbl("★ ALTA DA CAPI CARIMBADA · QUADRO DE FORMATURA DESBLOQUEADO ★", 10, COR_SEL, HORIZONTAL_ALIGNMENT_CENTER)
		selo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(selo)

	# Botoes
	var botoes_box := HBoxContainer.new()
	botoes_box.alignment = BoxContainer.ALIGNMENT_CENTER
	botoes_box.add_theme_constant_override("separation", 24)
	col.add_child(botoes_box)

	var btn_novo := Button.new()
	btn_novo.text = "NOVA SEMANA"
	btn_novo.custom_minimum_size = Vector2(280, 46)
	btn_novo.focus_mode = Control.FOCUS_NONE
	btn_novo.add_theme_font_override("font", FONTE)
	btn_novo.add_theme_font_size_override("font_size", 13)
	btn_novo.pressed.connect(_ativar.bind(0))
	btn_novo.mouse_entered.connect(_selecionar.bind(0))
	botoes_box.add_child(btn_novo)

	var btn_menu := Button.new()
	btn_menu.text = "MENU PRINCIPAL"
	btn_menu.custom_minimum_size = Vector2(280, 46)
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.add_theme_font_override("font", FONTE)
	btn_menu.add_theme_font_size_override("font_size", 13)
	btn_menu.pressed.connect(_ativar.bind(1))
	btn_menu.mouse_entered.connect(_selecionar.bind(1))
	botoes_box.add_child(btn_menu)

	_botoes = [btn_novo, btn_menu]
	_marcar()


func _lbl(texto: String, tam: int, cor: Color, alinhamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = alinhamento
	l.add_theme_font_override("font", FONTE)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("line_spacing", 8)
	return l


func _unhandled_input(evento: InputEvent) -> void:
	if not _pronto:
		return
	if evento.is_action_pressed("ui_left") or evento.is_action_pressed("ui_right"):
		_selecionar(wrapi(_indice + (1 if evento.is_action_pressed("ui_right") else -1), 0, _botoes.size()))
	elif evento.is_action_pressed("ui_accept"):
		_ativar(_indice)
	else:
		return
	get_viewport().set_input_as_handled()


func _selecionar(i: int) -> void:
	if i == _indice:
		return
	_indice = i
	if _audio != null:
		_audio.call("hover")
	_marcar()


func _marcar() -> void:
	for i in _botoes.size():
		var sel := i == _indice
		var estilo := StyleBoxFlat.new()
		estilo.bg_color = Color(0, 0, 0, 0.92)
		estilo.border_color = COR_SEL if sel else COR_NORMAL
		estilo.set_border_width_all(3)
		for nome in ["normal", "hover", "pressed", "focus"]:
			_botoes[i].add_theme_stylebox_override(nome, estilo)
		for nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			_botoes[i].add_theme_color_override(nome, COR_SEL if sel else COR_NORMAL)


func _ativar(i: int) -> void:
	if not _pronto:
		return
	_pronto = false
	if _audio != null:
		_audio.call("confirmar")
	if i == 0:
		GerenciadorCenas.iniciar_jogo()
	else:
		GerenciadorCenas.voltar_ao_menu()
