extends Control
## Sala de Triagem (Anamnese ramificada em DAG).
##
## Carrega data/dialogos/triagem_<caso_id>.json, posiciona o tutor do caso no
## palco e conduz a conversa ramificada (secao 5 da Narrativa). As escolhas do
## jogador alteram a Confianca do tutor, o Estresse inicial do paciente e as
## pistas/hipoteses enviadas para a batalha e para o Prontuario via
## GerenciadorProgresso.registrar_triagem().
##
## Tambem aceita arquivos lineares ({"falas": [...]}) por compatibilidade.

const DIALOGO_PADRAO := "res://data/dialogos/triagem_fibonacci.json"
const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")

@onready var protagonista: Personagem = %Protagonista
@onready var helena: Personagem = %Helena
@onready var tutor: Personagem = %Tutor
@onready var caixa: CaixaDialogo = %CaixaDialogo

var _personagens: Dictionary = {}
var _dados: Dictionary = {}
var _nos: Dictionary = {}
var _no_atual_id := ""
var _no_atual: Dictionary = {}
var _hub_origem_id := ""
var _escolhas_feitas: Dictionary = {}      # hub_id -> Array[String] de opcoes ja usadas
var _escolhas_restantes: Dictionary = {}   # hub_id -> int

var _caso_id := "fibonacci"
var _tutor_id := "euler"
var _estresse_inicial := 2
var _delta_confianca := 0
var _pistas_iniciais: Array[String] = []
var _hipoteses_iniciais: Array[String] = []
var _encerrada := false
var _em_dag := false

var _lbl_cabecalho: Label
var _lbl_status: Label
var _lbl_aviso: Label
var _tween_aviso: Tween


func _ready() -> void:
	_caso_id = GerenciadorProgresso.caso_atual_id() if GerenciadorCenas.em_fluxo() else "fibonacci"
	var caminho := _caminho_dialogo(_caso_id)
	_dados = _ler_json(caminho)

	_tutor_id = String(_dados.get("tutor_id", "euler"))
	_estresse_inicial = clampi(int(_dados.get("estresse_inicial_base", 2)), 0, 10)
	tutor.id = _tutor_id

	_personagens = {
		"protagonista": protagonista,
		"helena": helena,
		_tutor_id: tutor,
	}

	helena.virado_para_esquerda = false
	tutor.virado_para_esquerda = true
	tutor.position.x = 1500.0

	_criar_hud_triagem()
	_atualizar_hud()

	caixa.fala_iniciada.connect(_on_fala_iniciada)
	caixa.texto_completo.connect(_on_texto_completo)
	caixa.dialogo_concluido.connect(_on_bloco_falas_concluido)
	caixa.opcao_escolhida.connect(_on_opcao_escolhida)

	await get_tree().create_timer(0.6).timeout
	await tutor.andar_ate(960.0, 230.0)
	tutor.virado_para_esquerda = true

	if _dados.has("nos") and _dados["nos"] is Dictionary:
		_em_dag = true
		_nos = _dados["nos"]
		var inicio := String(_dados.get("inicio", "chegada"))
		_ir_para_no(inicio)
	else:
		_em_dag = false
		caixa.tocar_arquivo(caminho)


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_action_pressed("ui_cancel"):
		_encerrar()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ HUD

func _criar_hud_triagem() -> void:
	var barra := PanelContainer.new()
	barra.anchor_left = 0.0
	barra.anchor_right = 1.0
	barra.offset_left = 24.0
	barra.offset_top = 14.0
	barra.offset_right = -24.0
	barra.offset_bottom = 72.0
	barra.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.03, 0.04, 0.07, 0.88)
	estilo.border_color = Color(0.89, 0.8, 0.64, 0.9)
	estilo.set_border_width_all(2)
	barra.add_theme_stylebox_override("panel", estilo)

	var margem := MarginContainer.new()
	margem.add_theme_constant_override("margin_left", 16)
	margem.add_theme_constant_override("margin_right", 16)
	margem.add_theme_constant_override("margin_top", 8)
	margem.add_theme_constant_override("margin_bottom", 8)
	barra.add_child(margem)

	var pilha := VBoxContainer.new()
	pilha.add_theme_constant_override("separation", 6)
	margem.add_child(pilha)

	_lbl_cabecalho = Label.new()
	_lbl_cabecalho.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_cabecalho.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lbl_cabecalho.add_theme_font_override("font", FONTE)
	_lbl_cabecalho.add_theme_font_size_override("font_size", 11)
	_lbl_cabecalho.add_theme_color_override("font_color", Color(0.949, 0.839, 0.459))
	pilha.add_child(_lbl_cabecalho)

	_lbl_status = Label.new()
	_lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_status.add_theme_font_override("font", FONTE)
	_lbl_status.add_theme_font_size_override("font_size", 9)
	_lbl_status.add_theme_color_override("font_color", Color(0.89, 0.8, 0.64))
	pilha.add_child(_lbl_status)

	add_child(barra)

	_lbl_aviso = Label.new()
	_lbl_aviso.anchor_left = 0.5
	_lbl_aviso.anchor_right = 0.5
	_lbl_aviso.offset_left = -460.0
	_lbl_aviso.offset_top = 82.0
	_lbl_aviso.offset_right = 460.0
	_lbl_aviso.offset_bottom = 122.0
	_lbl_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_aviso.add_theme_font_override("font", FONTE)
	_lbl_aviso.add_theme_font_size_override("font_size", 10)
	_lbl_aviso.add_theme_color_override("font_color", Color(0.659, 0.835, 0.729))
	_lbl_aviso.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_lbl_aviso.add_theme_constant_override("shadow_offset_x", 2)
	_lbl_aviso.add_theme_constant_override("shadow_offset_y", 2)
	_lbl_aviso.modulate.a = 0.0
	_lbl_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl_aviso)


func _atualizar_hud() -> void:
	var nome_dia := String(GerenciadorProgresso.dia_atual().get("nome", "Segunda-feira"))
	var paciente_nome := String(_dados.get("paciente_nome", _caso_id.capitalize()))
	var tutor_nome := String(_dados.get("tutor_nome", _tutor_id.capitalize()))
	_lbl_cabecalho.text = "TRIAGEM · %s — %s (%s)" % [nome_dia, paciente_nome, tutor_nome]

	var conf_total := GerenciadorProgresso.confianca_de(_tutor_id) + _delta_confianca
	var sinal_conf := "+" if conf_total > 0 else ""
	_lbl_status.text = "Confiança: %s%d  |  Estresse inicial: %d/10  |  Pistas: %d" % [
		sinal_conf, conf_total, _estresse_inicial, _pistas_iniciais.size()
	]


func _mostrar_aviso(mensagem: String, cor := Color(0.659, 0.835, 0.729)) -> void:
	if mensagem == "":
		return
	_lbl_aviso.text = mensagem
	_lbl_aviso.add_theme_color_override("font_color", cor)
	_lbl_aviso.modulate.a = 1.0
	if _tween_aviso != null and _tween_aviso.is_valid():
		_tween_aviso.kill()
	_tween_aviso = create_tween()
	_tween_aviso.tween_interval(2.0)
	_tween_aviso.tween_property(_lbl_aviso, "modulate:a", 0.0, 0.5)


# ------------------------------------------------------------------ DAG

func _ir_para_no(no_id: String) -> void:
	if no_id == "" or not _nos.has(no_id):
		_encerrar()
		return
	_no_atual_id = no_id
	_no_atual = _nos[no_id]

	var falas: Variant = _no_atual.get("falas", [])
	if falas is Array and not falas.is_empty():
		caixa.iniciar(falas)
	else:
		_apos_falas_do_no()


func _on_bloco_falas_concluido() -> void:
	if not _em_dag:
		_encerrar()
		return
	_apos_falas_do_no()


func _apos_falas_do_no() -> void:
	# Se este no possui opcoes (hub de perguntas), mostra as opcoes ainda disponiveis.
	var opcoes_brutas: Variant = _no_atual.get("opcoes", [])
	if opcoes_brutas is Array and not opcoes_brutas.is_empty():
		var disponiveis := _opcoes_disponiveis(_no_atual_id, opcoes_brutas)
		var max_escolhas := int(_no_atual.get("max_escolhas", 1))
		if not _escolhas_restantes.has(_no_atual_id):
			_escolhas_restantes[_no_atual_id] = max_escolhas
		var restantes := int(_escolhas_restantes[_no_atual_id])

		if restantes > 0 and not disponiveis.is_empty():
			var titulo_base := String(_no_atual.get("titulo_opcoes", "Escolha sua pergunta na anamnese"))
			if max_escolhas > 1:
				titulo_base += " (%d restante%s)" % [restantes, "s" if restantes > 1 else ""]
			_hub_origem_id = _no_atual_id
			caixa.mostrar_opcoes(disponiveis, titulo_base)
			return

		var apos := String(_no_atual.get("proximo_apos_escolhas", _no_atual.get("proximo", "")))
		_ir_para_no(apos)
		return

	# Se este no e a resposta de uma pergunta de hub, pode voltar ao hub caso ainda haja perguntas.
	if bool(_no_atual.get("voltar_ao_hub", false)) and _hub_origem_id != "":
		var restantes := int(_escolhas_restantes.get(_hub_origem_id, 0))
		if restantes > 0:
			var hub: Dictionary = _nos.get(_hub_origem_id, {})
			var opcoes_hub := _opcoes_disponiveis(_hub_origem_id, hub.get("opcoes", []))
			if not opcoes_hub.is_empty():
				_no_atual_id = _hub_origem_id
				_no_atual = hub
				var titulo := String(hub.get("titulo_opcoes", "Escolha outra pergunta"))
				titulo += " (%d restante%s)" % [restantes, "s" if restantes > 1 else ""]
				caixa.mostrar_opcoes(opcoes_hub, titulo)
				return
		var hub_fim: Dictionary = _nos.get(_hub_origem_id, {})
		var proximo_hub := String(hub_fim.get("proximo_apos_escolhas", _no_atual.get("proximo", "")))
		_hub_origem_id = ""
		_ir_para_no(proximo_hub)
		return

	var proximo := String(_no_atual.get("proximo", ""))
	_ir_para_no(proximo)


func _opcoes_disponiveis(hub_id: String, opcoes_brutas: Array) -> Array:
	var usadas: Array = _escolhas_feitas.get(hub_id, [])
	var saida: Array = []
	for item in opcoes_brutas:
		if item is Dictionary and not usadas.has(String(item.get("id", ""))):
			saida.append(item)
	return saida


func _on_opcao_escolhida(opcao: Dictionary) -> void:
	var op_id := String(opcao.get("id", ""))
	if _hub_origem_id != "":
		var usadas: Array = _escolhas_feitas.get(_hub_origem_id, [])
		if op_id != "" and not usadas.has(op_id):
			usadas.append(op_id)
		_escolhas_feitas[_hub_origem_id] = usadas
		_escolhas_restantes[_hub_origem_id] = maxi(int(_escolhas_restantes.get(_hub_origem_id, 1)) - 1, 0)

	_aplicar_efeitos(opcao.get("efeitos", {}))

	var proximo := String(opcao.get("proximo", ""))
	var texto_jogador := String(opcao.get("texto_jogador", ""))
	if texto_jogador != "" and proximo != "" and _nos.has(proximo):
		var no_destino: Dictionary = _nos[proximo].duplicate(true)
		var falas_destino: Array = []
		falas_destino.append({
			"quem": "protagonista",
			"nome": "Residente",
			"expressao": "falando",
			"anim": "falar",
			"texto": texto_jogador,
		})
		for f in no_destino.get("falas", []):
			falas_destino.append(f)
		_no_atual_id = proximo
		_no_atual = no_destino
		caixa.iniciar(falas_destino)
		return

	_ir_para_no(proximo)


func _aplicar_efeitos(efeitos: Variant) -> void:
	if not (efeitos is Dictionary) or efeitos.is_empty():
		return

	var avisos: Array[String] = []
	var cor := Color(0.659, 0.835, 0.729)
	var audio := get_node_or_null("/root/GerenciadorAudio")

	var pista := String(efeitos.get("pista", ""))
	if pista != "" and not _pistas_iniciais.has(pista):
		_pistas_iniciais.append(pista)
		avisos.append("+ Pista: " + pista)
		if audio != null and audio.has_method("bonus"):
			audio.call("bonus")

	var hipotese := String(efeitos.get("hipotese", ""))
	if hipotese != "" and not _hipoteses_iniciais.has(hipotese):
		_hipoteses_iniciais.append(hipotese)
		avisos.append("+ Hipótese: " + hipotese)

	var d_conf := int(efeitos.get("confianca", 0))
	if d_conf != 0:
		_delta_confianca += d_conf
		avisos.append("Confiança %s%d" % ["+" if d_conf > 0 else "", d_conf])
		if d_conf < 0:
			cor = Color(0.91, 0.55, 0.52)

	var d_est := int(efeitos.get("estresse", 0))
	if d_est != 0:
		_estresse_inicial = clampi(_estresse_inicial + d_est, 0, 10)
		avisos.append("Estresse inicial %s%d" % ["+" if d_est > 0 else "", d_est])
		if d_est > 0:
			cor = Color(0.91, 0.55, 0.52)

	_atualizar_hud()
	if not avisos.is_empty():
		_mostrar_aviso("  ·  ".join(avisos), cor)


# ------------------------------------------------------------------ animacao de palco

func _on_fala_iniciada(_indice: int, fala: Dictionary) -> void:
	var quem: Node = _personagens.get(String(fala.get("quem", "")))
	for p: Personagem in _personagens.values():
		if p != quem:
			p.tocar("idle")
	if quem != null:
		(quem as Personagem).tocar(String(fala.get("anim", "falar")))


func _on_texto_completo(_indice: int) -> void:
	for p: Personagem in _personagens.values():
		p.tocar("idle")


func _encerrar() -> void:
	if _encerrada:
		return
	_encerrada = true
	if GerenciadorCenas.em_fluxo():
		GerenciadorProgresso.registrar_triagem({
			"caso_id": _caso_id,
			"tutor_id": _tutor_id,
			"estresse_inicial": _estresse_inicial,
			"delta_confianca": _delta_confianca,
			"pistas_iniciais": _pistas_iniciais.duplicate(),
			"hipoteses_iniciais": _hipoteses_iniciais.duplicate(),
		})
	await get_tree().create_timer(0.3).timeout
	GerenciadorCenas.avancar()


# ------------------------------------------------------------------ utilitarios

func _caminho_dialogo(caso_id: String) -> String:
	var candidato := "res://data/dialogos/triagem_%s.json" % caso_id
	if FileAccess.file_exists(candidato):
		return candidato
	return DIALOGO_PADRAO


func _ler_json(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(caminho))
	return parsed if parsed is Dictionary else {}
