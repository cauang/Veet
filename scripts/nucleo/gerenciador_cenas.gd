extends Node
## Rotas e transicoes do jogo (autoload "GerenciadorCenas").
##
## Centraliza os caminhos das cenas e delega a ordem dos dias e casos ao
## GerenciadorProgresso, para que nenhuma cena precise conhecer a proxima.
## Cada cena do fluxo chama GerenciadorCenas.avancar() quando termina.

const ROTAS := {
	"home": "res://scenes/home/tela_home.tscn",
	"selecao_modo": "res://scenes/home/selecao_modo.tscn",
	"minigames": "res://scenes/minigames/modo_minigames.tscn",
	"introducao": "res://scenes/introducao/introducao.tscn",
	"triagem": "res://scenes/triagem/triagem.tscn",
	"batalha": "res://scenes/batalha/batalha.tscn",
	"resumo": "res://scenes/resumo_dia/resumo_dia.tscn",
	"final": "res://scenes/final_semana/final_semana.tscn",
}

const DURACAO_FADE := 0.4

## true enquanto o jogador esta dentro de uma campanha iniciada pela Home
## (e nao rodando uma cena isolada com F6).
var _em_fluxo := false
## Mantido por compatibilidade com cenas que leem o ultimo resultado diretamente.
var dados_partida: Dictionary = {}
var _ocupado := false
var _cortina: ColorRect


func _ready() -> void:
	_criar_cortina()


func _criar_cortina() -> void:
	if _cortina != null:
		return
	var camada := CanvasLayer.new()
	camada.layer = 100
	add_child(camada)

	_cortina = ColorRect.new()
	_cortina.color = Color(0.02, 0.03, 0.05, 1.0)
	_cortina.modulate.a = 0.0
	_cortina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cortina.set_anchors_preset(Control.PRESET_FULL_RECT)
	camada.add_child(_cortina)


## true quando a cena atual foi aberta pelo fluxo do jogo (e nao rodando solta com F6).
func em_fluxo() -> bool:
	return _em_fluxo


## Inicia uma nova semana (chamado por JOGAR / NOVO JOGO na Home ou Resumo).
## `cortina_ja_fechada` = true quando a cena de origem ja escureceu a tela.
func iniciar_jogo(cortina_ja_fechada := false) -> void:
	_em_fluxo = true
	dados_partida = {}
	var primeira_rota := GerenciadorProgresso.iniciar_nova_semana()
	ir_para(primeira_rota, cortina_ja_fechada)


## Retoma a semana a partir do ultimo ponto salvo em saves/.
func continuar_jogo(cortina_ja_fechada := false) -> void:
	if not GerenciadorProgresso.carregar() or not GerenciadorProgresso.tem_save_em_andamento():
		iniciar_jogo(cortina_ja_fechada)
		return
	_em_fluxo = true
	dados_partida = GerenciadorProgresso.ultimo_resultado()
	var rota := GerenciadorProgresso.etapa_atual()
	if not ROTAS.has(rota):
		rota = "triagem"
	ir_para(rota, cortina_ja_fechada)


## Vai para a proxima etapa do fluxo (proximo caso, resumo do dia, proximo dia ou Home).
func avancar(cortina_ja_fechada := false) -> void:
	if not _em_fluxo:
		voltar_ao_menu(cortina_ja_fechada)
		return
	var proxima := GerenciadorProgresso.avancar_etapa()
	if proxima == "home" or not ROTAS.has(proxima):
		voltar_ao_menu(cortina_ja_fechada)
		return
	ir_para(proxima, cortina_ja_fechada)


func voltar_ao_menu(cortina_ja_fechada := false) -> void:
	_em_fluxo = false
	ir_para("home", cortina_ja_fechada)


## Recarrega a etapa atual (ex.: "tentar novamente" depois do fim de jogo).
func reiniciar_etapa() -> void:
	get_tree().reload_current_scene()


func ir_para(rota: String, cortina_ja_fechada := false) -> void:
	if _ocupado:
		return
	if not ROTAS.has(rota):
		push_error("GerenciadorCenas: rota desconhecida '%s'" % rota)
		return

	_criar_cortina()
	_ocupado = true
	if cortina_ja_fechada:
		_cortina.modulate.a = 1.0
	else:
		var entrada := create_tween()
		entrada.tween_property(_cortina, "modulate:a", 1.0, DURACAO_FADE).set_trans(Tween.TRANS_SINE)
		await entrada.finished

	get_tree().change_scene_to_file(ROTAS[rota])
	# Cada cena tem a sua musica; a Home controla a propria (e para a atual).
	var audio := get_node_or_null("/root/GerenciadorAudio")
	if audio != null and rota != "home":
		audio.call("tocar_musica_cena", rota)
	elif audio != null:
		audio.call("parar_musica", 0.6)
	await get_tree().process_frame
	await get_tree().process_frame

	var saida := create_tween()
	saida.tween_property(_cortina, "modulate:a", 0.0, DURACAO_FADE).set_trans(Tween.TRANS_SINE)
	await saida.finished
	_ocupado = false
