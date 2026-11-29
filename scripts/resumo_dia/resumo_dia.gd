extends Control
## Resumo do Dia: consolida todos os casos resolvidos no expediente, mostra
## nota do dia, confianca dos tutores, ferramentas desbloqueadas e feedback da
## Dra. Helena. Segue para o proximo dia ou para a tela de Final da Semana.

const COR_NORMAL := Color(0.89, 0.8, 0.64)
const COR_SEL := Color(0.949, 0.839, 0.459)
const CORES_NOTA := {
	"S": Color(0.949, 0.839, 0.459),
	"A": Color(0.659, 0.835, 0.729),
	"B": Color(0.62, 0.77, 0.88),
	"C": Color(0.91, 0.71, 0.72),
	"D": Color(0.851, 0.424, 0.424),
}
const NOMES_FERRAMENTAS := {
	"estetoscopio": "Estetoscópio",
	"termometro": "Termômetro Clínico",
	"lanterna_clinica": "Lanterna Clínica",
}

@onready var caso: Label = %Caso
@onready var nota: Label = %Nota
@onready var vinculo: Label = %Vinculo
@onready var pistas: Label = %Pistas
@onready var erros: Label = %Erros
@onready var estresse: Label = %Estresse
@onready var mensagem: Label = $Painel/Margem/Coluna/Mensagem
@onready var btn_novamente: Button = %BtnNovamente
@onready var btn_menu: Button = %BtnMenu

var _botoes: Array[Button] = []
var _indice := 0
var _pronto := false
var _audio: Node


func _ready() -> void:
	_audio = get_node_or_null("/root/GerenciadorAudio")
	_preencher_resumo()

	_botoes = [btn_novamente, btn_menu]
	btn_novamente.pressed.connect(_ativar.bind(0))
	btn_menu.pressed.connect(_ativar.bind(1))
	btn_novamente.mouse_entered.connect(_selecionar.bind(0))
	btn_menu.mouse_entered.connect(_selecionar.bind(1))
	_marcar()

	await get_tree().create_timer(0.7).timeout
	_pronto = true
	if _audio != null and _audio.has_method("bonus"):
		_audio.call("bonus")


func _preencher_resumo() -> void:
	var dia := GerenciadorProgresso.dia_atual()
	var casos_dia := GerenciadorProgresso.resultados_do_dia()

	if casos_dia.is_empty():
		# Fallback quando a cena e testada isolada com F6.
		var d: Dictionary = GerenciadorCenas.dados_partida
		if d.is_empty():
			d = GerenciadorProgresso.ultimo_resultado()
		if not d.is_empty():
			casos_dia = [d]

	var nome_dia := String(dia.get("nome", "Expediente"))
	var tema_dia := String(dia.get("tema", ""))
	caso.text = "%s%s" % [nome_dia, " — " + tema_dia if tema_dia != "" else ""]

	var soma_pontos := 0
	var total_pistas := 0
	var total_erros := 0
	var resumo_casos: Array[String] = []
	for c in casos_dia:
		soma_pontos += int(c.get("pontos", 0))
		total_pistas += int(c.get("pistas", 0))
		total_erros += int(c.get("erros", 0))
		resumo_casos.append("%s (%s)" % [String(c.get("paciente", "-")), String(c.get("nota", "-"))])

	var media := int(round(float(soma_pontos) / maxf(float(casos_dia.size()), 1.0)))
	var letra := GerenciadorProgresso.nota_por_pontos(media) if not casos_dia.is_empty() else "-"
	nota.text = letra
	nota.add_theme_color_override("font_color", CORES_NOTA.get(letra, COR_SEL))

	vinculo.text = "Atendimentos: " + (", ".join(resumo_casos) if not resumo_casos.is_empty() else "-")
	pistas.text = "Pistas reunidas no dia: %d" % total_pistas
	erros.text = "Erros clínicos no dia: %d" % total_erros

	var desbloqueios_txt := _texto_desbloqueios(dia)
	if desbloqueios_txt != "":
		estresse.text = "Desbloqueado: " + desbloqueios_txt
		estresse.add_theme_color_override("font_color", COR_SEL)
	else:
		var ultimo := GerenciadorProgresso.ultimo_resultado()
		estresse.text = "Estresse final: %s/10" % ultimo.get("estresse", "-")

	mensagem.text = _feedback_helena(letra)

	if GerenciadorCenas.em_fluxo():
		if GerenciadorProgresso.tem_proximo_dia():
			btn_novamente.text = "PRÓXIMO DIA"
		else:
			btn_novamente.text = "VER FINAL DA SEMANA"
	else:
		btn_novamente.text = "JOGAR DE NOVO"


func _texto_desbloqueios(dia: Dictionary) -> String:
	var itens: Variant = dia.get("desbloqueia_ferramentas", [])
	if not (itens is Array) or itens.is_empty():
		return ""
	var nomes: Array[String] = []
	for f in itens:
		var id := String(f)
		nomes.append(String(NOMES_FERRAMENTAS.get(id, id.capitalize())))
	return ", ".join(nomes)


func _feedback_helena(letra: String) -> String:
	match letra:
		"S":
			return "Dra. Helena: \"Plantão impecável, residente! Os tutores e os pacientes confiaram em você.\""
		"A":
			return "Dra. Helena: \"Ótimo raciocínio clínico hoje. Continue ouvindo os tutores e observando os padrões!\""
		"B":
			return "Dra. Helena: \"Bom trabalho! Alguns detalhes podem melhorar, mas os pacientes saíram bem.\""
		"C":
			return "Dra. Helena: \"Foi um plantão difícil. Revise as pistas no Prontuário antes de tratar.\""
		_:
			return "Dra. Helena: \"Não desanime — na clínica escola aprendemos a cada atendimento.\""


func _unhandled_input(evento: InputEvent) -> void:
	if not _pronto:
		return
	if evento.is_action_pressed("ui_left") or evento.is_action_pressed("ui_right") \
			or _eh_tecla(evento, KEY_A) or _eh_tecla(evento, KEY_D):
		var passo := 1 if (evento.is_action_pressed("ui_right") or _eh_tecla(evento, KEY_D)) else -1
		_selecionar(wrapi(_indice + passo, 0, _botoes.size()))
	elif evento.is_action_pressed("ui_accept"):
		_ativar(_indice)
	else:
		return
	get_viewport().set_input_as_handled()


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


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
		if GerenciadorCenas.em_fluxo():
			GerenciadorCenas.avancar()
		else:
			GerenciadorCenas.iniciar_jogo()
	else:
		GerenciadorCenas.voltar_ao_menu()
