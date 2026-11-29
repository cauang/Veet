extends Node2D
## Fase de esquiva da batalha.
##
## A patinha se move dentro da caixa (Setas, WASD ou controle) desviando dos
## projeteis que representam sintomas. Suporta estados da patinha (calma,
## estressada, aliviada), contracao dinamica da caixa (dor abdominal),
## bloqueio lateral (obstrucao) e modo assistido de acessibilidade.

signal fase_sobrevivida()
signal vida_zerada()
signal dano_recebido()

const TEX_PATINHA_ESTRESSE := "res://assets/patinha/patinha_estressada.png"
const TEX_PATINHA_ALIVIADA := "res://assets/patinha/patinha_aliviada.png"
const TEX_PATINHA_CAPIVARA := "res://assets/patinha/patinha_capivara.png"

@export var velocidade := 215.0
@export var tempo_invulneravel := 0.9

## No prototipo a cena roda sozinha para testar a esquiva em sequencia.
@export var iniciar_automatico := true
@export var repetir_fase := true

@onready var caixa: ColorRect = $Caixa
@onready var patinha: Sprite2D = $Patinha
@onready var area_patinha: Area2D = $Patinha/AreaPatinha
@onready var colisao_patinha: CollisionShape2D = $Patinha/AreaPatinha/CollisionShape2D
@onready var hud_saude = $HudSaude
@onready var emissor = $Caixa/EmissorProjeteis
@onready var fim_de_jogo = $CamadaFimDeJogo/FimDeJogo

var dica_derrota := ""

var _limites_base := Rect2()
var _limites := Rect2()
var _metade_patinha := Vector2.ZERO
var _invulneravel := 0.0
var _ativo := true
var _tween_piscar: Tween
var _textura_base: Texture2D
var _escala_base := Vector2(0.082, 0.08)
var _estado_patinha := "normal"   # "normal" | "estressada" | "aliviada"
var _efeito_caixa := ""           # "" | "contrair" | "bloqueio_lateral"
var _tempo_efeito := 0.0
var _faixa_bloqueio: ColorRect
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_limites_base = Rect2(caixa.position, caixa.size)
	if _limites_base.size.x <= 0.0 or _limites_base.size.y <= 0.0:
		_limites_base = Rect2(365.0, 276.0, 550.0, 300.0)
	_limites = _limites_base

	if patinha.texture != null:
		_textura_base = patinha.texture
		_escala_base = patinha.scale
		_atualizar_metade_patinha()

	_criar_faixa_bloqueio()

	area_patinha.area_entered.connect(_on_area_patinha_area_entered)
	hud_saude.vida_zerada.connect(_on_vida_zerada)
	emissor.fase_iniciada.connect(_on_fase_iniciada)
	emissor.efeito_fase_alterado.connect(_on_efeito_fase_alterado)
	emissor.tempo_alterado.connect(_on_tempo_alterado)
	emissor.fase_terminou.connect(_on_fase_terminou)
	emissor.definir_limites(_limites)
	fim_de_jogo.tentar_novamente.connect(_on_tentar_novamente)
	fim_de_jogo.voltar_ao_menu.connect(_on_voltar_ao_menu)

	if iniciar_automatico:
		emissor.iniciar_fase()
	else:
		_ativo = false
		patinha.visible = false


func _criar_faixa_bloqueio() -> void:
	_faixa_bloqueio = ColorRect.new()
	_faixa_bloqueio.color = Color(0.851, 0.424, 0.424, 0.42)
	_faixa_bloqueio.visible = false
	_faixa_bloqueio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.add_child(_faixa_bloqueio)


func _atualizar_metade_patinha() -> void:
	if patinha.texture != null:
		_metade_patinha = patinha.texture.get_size() * patinha.scale * 0.5


## Ajusta visual e hitbox da patinha conforme Estresse e acao de Carinho (GDD 2.3.1).
func definir_estado_patinha(estresse: int, aliviada := false, eh_capivara := false) -> void:
	if aliviada:
		_estado_patinha = "aliviada"
	elif estresse >= 6:
		_estado_patinha = "estressada"
	else:
		_estado_patinha = "normal"

	var forma := colisao_patinha.shape as CircleShape2D
	var caminho_custom := ""
	if eh_capivara and ResourceLoader.exists(TEX_PATINHA_CAPIVARA):
		caminho_custom = TEX_PATINHA_CAPIVARA
	elif _estado_patinha == "estressada" and ResourceLoader.exists(TEX_PATINHA_ESTRESSE):
		caminho_custom = TEX_PATINHA_ESTRESSE
	elif _estado_patinha == "aliviada" and ResourceLoader.exists(TEX_PATINHA_ALIVIADA):
		caminho_custom = TEX_PATINHA_ALIVIADA

	if caminho_custom != "":
		patinha.texture = load(caminho_custom)
		patinha.scale = Vector2(1.8, 1.8) if eh_capivara else Vector2(1.5, 1.5)
	else:
		patinha.texture = _textura_base
		patinha.scale = _escala_base * (1.2 if eh_capivara else 1.0)

	match _estado_patinha:
		"aliviada":
			patinha.modulate = Color(1.0, 0.94, 0.65, 1.0)
			if forma != null:
				forma.radius = 7.5
		"estressada":
			patinha.modulate = Color(1.0, 0.62, 0.62, 1.0)
			if forma != null:
				forma.radius = 13.0
		_:
			patinha.modulate = Color.WHITE
			if forma != null:
				forma.radius = 10.0

	_atualizar_metade_patinha()


## Comeca a fase de esquiva (turno do paciente) no modo por turnos.
func iniciar_esquiva(padrao := "", duracao := -1.0, intensidade := 1.0) -> void:
	_ativo = true
	_invulneravel = 0.0
	_tempo_efeito = 0.0
	_restaurar_caixa()
	patinha.modulate.a = 1.0
	patinha.visible = true
	patinha.position = _limites.get_center()
	emissor.iniciar_fase(padrao, duracao, intensidade)


func encerrar_esquiva() -> void:
	_ativo = false
	patinha.visible = false
	emissor.parar_fase()
	_restaurar_caixa()
	hud_saude.esconder_tempo()


func _restaurar_caixa() -> void:
	_efeito_caixa = ""
	_limites = _limites_base
	caixa.position = _limites_base.position
	caixa.size = _limites_base.size
	_faixa_bloqueio.visible = false
	emissor.definir_limites(_limites)


func _on_efeito_fase_alterado(efeito_caixa: String, _efeito_shader: String) -> void:
	_efeito_caixa = efeito_caixa
	_tempo_efeito = 0.0
	if efeito_caixa == "":
		_restaurar_caixa()


func _physics_process(delta: float) -> void:
	if not _ativo:
		return

	var passo := minf(delta, 0.05)
	_tempo_efeito += passo
	_atualizar_efeito_caixa()

	if _invulneravel > 0.0:
		_invulneravel = maxf(_invulneravel - passo, 0.0)
		if _invulneravel <= 0.0:
			patinha.modulate.a = 1.0

	var direcao := _ler_movimento()
	var vel_atual := velocidade * (1.1 if _estado_patinha == "aliviada" else 1.0)
	patinha.position += direcao * vel_atual * passo

	# Tremor sutil quando o paciente esta muito estressado (respeita acessibilidade).
	if _estado_patinha == "estressada" and not _reduzir_movimento():
		patinha.offset = Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2))
	else:
		patinha.offset = Vector2.ZERO

	# Impede que a patinha saia da area livre da caixa.
	var minimo := _limites.position + _metade_patinha
	var maximo := _limites.end - _metade_patinha
	patinha.position.x = clampf(patinha.position.x, minimo.x, maxf(minimo.x, maximo.x))
	patinha.position.y = clampf(patinha.position.y, minimo.y, maxf(minimo.y, maximo.y))


func _ler_movimento() -> Vector2:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v == Vector2.ZERO:
		var x := float(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)))
		var y := float(int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
		v = Vector2(x, y)
		if v.length() > 1.0:
			v = v.normalized()
	return v


func _atualizar_efeito_caixa() -> void:
	match _efeito_caixa:
		"contrair":
			# Dor abdominal: a caixa contrai e relaxa em ondas lentas.
			var aperto := (0.5 - 0.5 * cos(_tempo_efeito * 1.4)) * 42.0
			var nova_pos := _limites_base.position + Vector2(aperto, aperto * 0.45)
			var novo_tam := _limites_base.size - Vector2(aperto * 2.0, aperto * 0.9)
			caixa.position = nova_pos
			caixa.size = novo_tam
			_limites = Rect2(nova_pos, novo_tam)
			emissor.definir_limites(_limites)
		"bloqueio_lateral":
			# Obstrucao: uma barreira cresce gradualmente da direita para a esquerda.
			var progresso := clampf(_tempo_efeito / 10.0, 0.0, 1.0)
			var largura_bloq := lerpf(24.0, _limites_base.size.x * 0.36, progresso)
			_faixa_bloqueio.visible = true
			_faixa_bloqueio.position = Vector2(_limites_base.size.x - largura_bloq, 0.0)
			_faixa_bloqueio.size = Vector2(largura_bloq, _limites_base.size.y)
			_limites = Rect2(_limites_base.position, Vector2(_limites_base.size.x - largura_bloq, _limites_base.size.y))
			emissor.definir_limites(_limites)


func _reduzir_movimento() -> bool:
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg == null:
		return false
	var val: Variant = cfg.call("config_get", "acessibilidade.reduzir_tremores")
	return val is bool and val


# Quando a patinha encosta em um projetil.
func _on_area_patinha_area_entered(area: Area2D) -> void:
	if not _ativo or _invulneravel > 0.0:
		return

	if not area.is_in_group("projetil"):
		return

	if not hud_saude.receber_dano(1):
		return

	var inv := tempo_invulneravel
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg != null:
		var assistido: Variant = cfg.call("config_get", "acessibilidade.modo_assistido")
		if assistido is bool and assistido:
			inv *= 1.5
	_invulneravel = inv
	_piscar_patinha()
	_feedback_dano()
	dano_recebido.emit()


func _piscar_patinha() -> void:
	if _tween_piscar != null and _tween_piscar.is_valid():
		_tween_piscar.kill()

	_tween_piscar = create_tween().set_loops(4)
	_tween_piscar.tween_property(patinha, "modulate:a", 0.25, 0.09)
	_tween_piscar.tween_property(patinha, "modulate:a", 1.0, 0.09)


func _feedback_dano() -> void:
	var audio := get_node_or_null("/root/GerenciadorAudio")
	if audio != null and audio.has_method("dano"):
		audio.call("dano")
	elif audio != null and audio.has_method("clique"):
		audio.call("clique")

	if _reduzir_movimento():
		return

	var tween := create_tween()
	tween.tween_property(caixa, "modulate", Color(1.0, 0.55, 0.55), 0.06)
	tween.tween_property(caixa, "modulate", Color.WHITE, 0.12)

	# Screen-shake curto na caixa de batalha.
	var base := position
	var tremor := create_tween()
	tremor.tween_property(self, "position", base + Vector2(6, -3), 0.03)
	tremor.tween_property(self, "position", base + Vector2(-5, 3), 0.04)
	tremor.tween_property(self, "position", base + Vector2(3, -1), 0.04)
	tremor.tween_property(self, "position", base, 0.04)


# ---------------------------------------------------------------- fases

func _on_fase_iniciada(_id: String, nome: String) -> void:
	hud_saude.mostrar_fase(nome)


func _on_tempo_alterado(restante: float, _total: float) -> void:
	hud_saude.mostrar_tempo(restante)


func _on_fase_terminou() -> void:
	if not _ativo:
		return

	fase_sobrevivida.emit()
	hud_saude.esconder_tempo()

	if iniciar_automatico and repetir_fase:
		await get_tree().create_timer(1.2).timeout
		if _ativo:
			emissor.iniciar_fase()
	else:
		_ativo = false


func _on_vida_zerada() -> void:
	if not _ativo:
		return

	_ativo = false
	emissor.parar_fase()
	_restaurar_caixa()
	hud_saude.esconder_tempo()
	vida_zerada.emit()
	var audio := get_node_or_null("/root/GerenciadorAudio")
	if audio != null:
		audio.call("derrota")

	await get_tree().create_timer(0.6).timeout
	if is_inside_tree():
		fim_de_jogo.abrir(dica_derrota)


func _on_tentar_novamente() -> void:
	GerenciadorCenas.reiniciar_etapa()


func _on_voltar_ao_menu() -> void:
	GerenciadorCenas.voltar_ao_menu()
