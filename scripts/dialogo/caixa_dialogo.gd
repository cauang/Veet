class_name CaixaDialogo
extends Control
## Caixa de dialogo estilo Undertale: retrato, nome, texto que "digita" e opcoes de escolha.
##
## Uso linear:
##   caixa.tocar_arquivo("res://data/dialogos/introducao.json")
##
## Uso com escolhas (anamnese ramificada / DAG):
##   caixa.mostrar_opcoes(opcoes, "Escolha sua pergunta:")
##   caixa.opcao_escolhida.connect(...)

signal fala_iniciada(indice: int, fala: Dictionary)
signal texto_completo(indice: int)   # terminou de digitar (hora de o personagem parar de falar)
signal fala_concluida(indice: int)   # jogador avancou para a proxima fala
signal dialogo_concluido()
signal opcao_escolhida(opcao: Dictionary)

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const COR_BORDA_NORMAL := Color(0.89, 0.8, 0.64)
const COR_SEL := Color(0.949, 0.839, 0.459)
const CORES_TIPO := {
	"clinica": Color(0.62, 0.77, 0.88),
	"contexto": Color(0.949, 0.839, 0.459),
	"acolhimento": Color(0.659, 0.835, 0.729),
	"armadilha": Color(0.89, 0.8, 0.64),
}
const ROTULOS_TIPO := {
	"clinica": "CLÍNICA",
	"contexto": "CONTEXTO",
	"acolhimento": "ACOLHER",
	"armadilha": "IMPRESSÃO",
}

## Caracteres por segundo no efeito de digitacao.
@export var velocidade_texto := 42.0

@onready var painel: PanelContainer = $Painel
@onready var retrato: TextureRect = %Retrato
@onready var nome: Label = %Nome
@onready var texto: Label = %Texto
@onready var seta: Label = $Seta

var falas: Array = []
var indice := -1
var _digitando := false
var _ativo := false
var _em_escolhas := false
var _opcoes: Array = []
var _indice_opcao := 0
var _botoes_opcoes: Array[Button] = []
var _painel_opcoes: PanelContainer
var _titulo_opcoes: Label
var _lista_opcoes: VBoxContainer
var _tween: Tween
var _audio: Node
var _voz := "narrador"
var _ultimo_caractere := 0


func _ready() -> void:
	visible = false
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_criar_painel_opcoes()


func _process(_delta: float) -> void:
	if seta.visible:
		seta.modulate.a = 1.0 if int(Time.get_ticks_msec() / 350.0) % 2 == 0 else 0.0


func _criar_painel_opcoes() -> void:
	_painel_opcoes = PanelContainer.new()
	_painel_opcoes.visible = false
	_painel_opcoes.anchor_left = 0.0
	_painel_opcoes.anchor_top = 1.0
	_painel_opcoes.anchor_right = 1.0
	_painel_opcoes.anchor_bottom = 1.0
	_painel_opcoes.offset_left = 88.0
	_painel_opcoes.offset_right = -88.0
	_painel_opcoes.offset_bottom = -224.0
	_painel_opcoes.offset_top = -224.0
	_painel_opcoes.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_painel_opcoes.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.03, 0.04, 0.07, 0.96)
	estilo.border_color = COR_BORDA_NORMAL
	estilo.set_border_width_all(4)
	_painel_opcoes.add_theme_stylebox_override("panel", estilo)

	var margem := MarginContainer.new()
	margem.add_theme_constant_override("margin_left", 20)
	margem.add_theme_constant_override("margin_top", 14)
	margem.add_theme_constant_override("margin_right", 20)
	margem.add_theme_constant_override("margin_bottom", 14)
	_painel_opcoes.add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coluna.add_theme_constant_override("separation", 10)
	margem.add_child(coluna)

	_titulo_opcoes = Label.new()
	_titulo_opcoes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_titulo_opcoes.add_theme_font_override("font", FONTE)
	_titulo_opcoes.add_theme_font_size_override("font_size", 11)
	_titulo_opcoes.add_theme_color_override("font_color", COR_SEL)
	coluna.add_child(_titulo_opcoes)

	_lista_opcoes = VBoxContainer.new()
	_lista_opcoes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista_opcoes.add_theme_constant_override("separation", 8)
	coluna.add_child(_lista_opcoes)

	add_child(_painel_opcoes)


## Carrega o JSON e inicia a conversa linear. Retorna false se o arquivo for invalido.
func tocar_arquivo(caminho: String) -> bool:
	var lista := carregar_falas(caminho)
	if lista.is_empty():
		return false
	iniciar(lista)
	return true


static func carregar_falas(caminho: String) -> Array:
	if not FileAccess.file_exists(caminho):
		push_error("CaixaDialogo: arquivo nao encontrado: " + caminho)
		return []
	var dados: Variant = JSON.parse_string(FileAccess.get_file_as_string(caminho))
	if dados is Dictionary and dados.get("falas") is Array:
		return dados["falas"]
	push_error("CaixaDialogo: JSON invalido (esperado {\"falas\": [...]}): " + caminho)
	return []


func iniciar(lista: Array) -> void:
	_esconder_opcoes()
	falas = lista
	indice = -1
	_ativo = true
	visible = true
	_proxima_fala()


## Exibe uma lista de opcoes de escolha para o jogador (anamnese ramificada).
func mostrar_opcoes(opcoes: Array, titulo := "O que você pergunta?") -> void:
	if opcoes.is_empty():
		return
	_opcoes = opcoes
	_indice_opcao = 0
	_em_escolhas = true
	_ativo = true
	visible = true
	seta.visible = false

	for filho in _lista_opcoes.get_children():
		filho.queue_free()
	_botoes_opcoes.clear()

	_titulo_opcoes.text = "* " + titulo.to_upper()
	for i in range(_opcoes.size()):
		var op: Dictionary = _opcoes[i]
		var tipo := String(op.get("tipo", ""))
		var tag := ""
		if ROTULOS_TIPO.has(tipo):
			tag = "[%s] " % ROTULOS_TIPO[tipo]

		var btn := Button.new()
		btn.text = "  %s%s" % [tag, String(op.get("rotulo", "..."))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 38)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", FONTE)
		btn.add_theme_font_size_override("font_size", 11)
		btn.mouse_entered.connect(_on_opcao_hover.bind(i))
		btn.pressed.connect(_confirmar_opcao.bind(i))
		_lista_opcoes.add_child(btn)
		_botoes_opcoes.append(btn)

	_painel_opcoes.visible = true
	_atualizar_visual_opcoes()
	_ajustar_posicao_opcoes()


func _ajustar_posicao_opcoes() -> void:
	# Reposiciona o painel de opcoes logo acima da caixa de dialogo (sem nunca sobrepor).
	await get_tree().process_frame
	if not is_inside_tree() or _painel_opcoes == null or not _painel_opcoes.visible:
		return
	var altura_painel := maxf(painel.size.y, 184.0)
	var base := -(altura_painel + 38.0)
	_painel_opcoes.offset_bottom = base
	_painel_opcoes.offset_top = base - _painel_opcoes.get_combined_minimum_size().y


func _esconder_opcoes() -> void:
	_em_escolhas = false
	_opcoes = []
	if _painel_opcoes != null:
		_painel_opcoes.visible = false


func _atualizar_visual_opcoes() -> void:
	for i in range(_botoes_opcoes.size()):
		var sel := i == _indice_opcao
		var op: Dictionary = _opcoes[i]
		var tipo := String(op.get("tipo", ""))
		var cor_base: Color = CORES_TIPO.get(tipo, Color.WHITE)
		var estilo := StyleBoxFlat.new()
		estilo.bg_color = Color(0.14, 0.14, 0.2, 0.96) if sel else Color(0.05, 0.06, 0.1, 0.92)
		estilo.border_color = COR_SEL if sel else Color(0.45, 0.45, 0.55, 0.8)
		estilo.set_border_width_all(3 if sel else 2)
		estilo.content_margin_left = 14.0
		estilo.content_margin_right = 14.0
		estilo.content_margin_top = 8.0
		estilo.content_margin_bottom = 8.0

		var btn := _botoes_opcoes[i]
		var tag := ""
		if ROTULOS_TIPO.has(tipo):
			tag = "[%s] " % ROTULOS_TIPO[tipo]
		btn.text = ("%s %s%s" % ["▶" if sel else " ", tag, String(op.get("rotulo", "..."))])

		for estado_nome in ["normal", "hover", "pressed", "focus"]:
			btn.add_theme_stylebox_override(estado_nome, estilo)
		var cor_texto := COR_SEL if sel else cor_base
		for cor_nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			btn.add_theme_color_override(cor_nome, cor_texto)


func _on_opcao_hover(i: int) -> void:
	if not _em_escolhas or i == _indice_opcao:
		return
	_indice_opcao = i
	if _audio != null and _audio.has_method("hover"):
		_audio.call("hover")
	_atualizar_visual_opcoes()


func _confirmar_opcao(i: int) -> void:
	if not _em_escolhas or i < 0 or i >= _opcoes.size():
		return
	var escolhida: Dictionary = _opcoes[i]
	if _audio != null and _audio.has_method("confirmar"):
		_audio.call("confirmar")
	_esconder_opcoes()
	opcao_escolhida.emit(escolhida)


func _unhandled_input(evento: InputEvent) -> void:
	if not _ativo:
		return

	if _em_escolhas:
		if evento.is_action_pressed("ui_up") or _tecla_pressionada(evento, KEY_W):
			_indice_opcao = wrapi(_indice_opcao - 1, 0, _opcoes.size())
			if _audio != null and _audio.has_method("hover"):
				_audio.call("hover")
			_atualizar_visual_opcoes()
			get_viewport().set_input_as_handled()
		elif evento.is_action_pressed("ui_down") or _tecla_pressionada(evento, KEY_S):
			_indice_opcao = wrapi(_indice_opcao + 1, 0, _opcoes.size())
			if _audio != null and _audio.has_method("hover"):
				_audio.call("hover")
			_atualizar_visual_opcoes()
			get_viewport().set_input_as_handled()
		elif evento.is_action_pressed("ui_accept"):
			_confirmar_opcao(_indice_opcao)
			get_viewport().set_input_as_handled()
		return

	var confirmou := evento.is_action_pressed("ui_accept")
	if evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT:
		confirmou = true
	if not confirmou:
		return
	get_viewport().set_input_as_handled()

	if _digitando:
		_completar_texto()
	else:
		_proxima_fala()


func _tecla_pressionada(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


func _proxima_fala() -> void:
	if indice >= 0:
		fala_concluida.emit(indice)
	indice += 1
	if indice >= falas.size():
		_encerrar()
		return

	var fala: Dictionary = falas[indice]
	nome.text = String(fala.get("nome", ""))
	retrato.texture = Personagem.retrato_de(String(fala.get("quem", "")), fala.get("expressao", "neutro"))
	retrato.get_parent().visible = retrato.texture != null and not fala.get("sem_retrato", false)
	nome.visible = nome.text != ""
	texto.text = String(fala.get("texto", ""))
	texto.visible_characters = 0
	_ultimo_caractere = 0
	# Voz do personagem; narracao ("* Voce ...") usa o narrador.
	_voz = "narrador" if fala.get("sem_retrato", false) else String(fala.get("quem", "narrador"))
	seta.visible = false
	_digitando = true
	fala_iniciada.emit(indice, fala)

	if _tween != null and _tween.is_valid():
		_tween.kill()
	var total := texto.text.length()
	var vel := velocidade_texto
	var tam_fonte := 15 if total <= 130 else (13 if total <= 200 else 12)
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg != null:
		var grande: Variant = cfg.call("config_get", "acessibilidade.texto_grande")
		if grande is bool and grande:
			tam_fonte += 2
			vel *= 1.5
	texto.add_theme_font_size_override("font_size", tam_fonte)
	texto.add_theme_constant_override("line_spacing", 8 if tam_fonte <= 14 else 10)
	# Reinicia altura minima do painel para ele crescer para cima so quando necessario.
	painel.offset_top = -208.0
	painel.offset_bottom = -24.0
	var duracao := maxf(total / vel, 0.05)
	_tween = create_tween()
	_tween.tween_method(_ao_digitar, 0, total, duracao)
	_tween.finished.connect(_texto_completo)


## Mostra os caracteres ate `n` e toca um blip de voz a cada 2 letras (sem espacos).
func _ao_digitar(n: int) -> void:
	texto.visible_characters = n
	if n <= _ultimo_caractere:
		return
	_ultimo_caractere = n
	var letra := texto.text.substr(n - 1, 1)
	if n % 2 == 0 and letra != " " and letra != "\n" and _audio != null and _audio.has_method("voz"):
		_audio.call("voz", _voz)


func _completar_texto() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	texto.visible_characters = -1
	_texto_completo()


func _texto_completo() -> void:
	texto.visible_characters = -1
	_digitando = false
	seta.visible = true
	texto_completo.emit(indice)
	if _audio != null and _audio.has_method("clique"):
		_audio.call("clique")


func _encerrar() -> void:
	_ativo = false
	if not _em_escolhas:
		visible = false
	dialogo_concluido.emit()


func esta_ativa() -> bool:
	return _ativo
