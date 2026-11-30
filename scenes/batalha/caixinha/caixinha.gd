extends Node2D
## Fase de esquiva da batalha.
##
## Suporta:
##  - Movimento por Setas, WASD ou controle;
##  - Estados da patinha (calma, estressada, aliviada);
##  - Contracao dinamica da caixa (dor abdominal), bloqueio lateral (obstrucao)
##    e Zona de Conforto Termico com shader de calor (Minigame 4);
##  - Ondas Azul (fique parado), Laranja (continue movendo) e Petiscos coletaveis (Minigame 3).

signal fase_sobrevivida()
signal vida_zerada()
signal dano_recebido()
signal petisco_coletado()

const SHADER_ZONA_TERMICA: Shader = preload("res://shaders/zona_termica.gdshader")
const TEX_PATINHA_ESTRESSE := "res://assets/patinha/patinha_estressada.png"
const TEX_PATINHA_ALIVIADA := "res://assets/patinha/patinha_aliviada.png"
const TEX_PATINHA_CAPIVARA := "res://assets/patinha/patinha_capivara.png"

@export var velocidade := 215.0
@export var tempo_invulneravel := 0.9

@export var iniciar_automatico := true
@export var repetir_fase := true
@export var abrir_modal_derrota := true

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
var _movendo := false
var _tween_piscar: Tween
var _textura_base: Texture2D
var _escala_base := Vector2(0.082, 0.08)
var _estado_patinha := "normal"
var _efeito_caixa := ""          # "" | "contrair" | "bloqueio_lateral" | "zona_termica"
var _subtitulo_fase := "Desvie!"
var _tempo_efeito := 0.0
var _tempo_fora_zona := 0.0
var _centro_zona := Vector2.ZERO
var _raio_zona := 76.0
var _faixa_bloqueio: ColorRect
var _overlay_termico: ColorRect
var _mat_termico: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_limites_base = Rect2(caixa.position, caixa.size)
	if _limites_base.size.x <= 0.0 or _limites_base.size.y <= 0.0:
		_limites_base = Rect2(365.0, 276.0, 550.0, 300.0)
	_limites = _limites_base
	_centro_zona = _limites_base.get_center()

	if patinha.texture != null:
		_textura_base = patinha.texture
		_escala_base = patinha.scale
		_atualizar_metade_patinha()

	_criar_efeitos_caixa()

	area_patinha.area_entered.connect(_on_area_patinha_area_entered)
	hud_saude.vida_zerada.connect(_on_vida_zerada)
	emissor.subtitulo_fase_alterado.connect(_on_subtitulo_alterado)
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


func _criar_efeitos_caixa() -> void:
	_faixa_bloqueio = ColorRect.new()
	_faixa_bloqueio.color = Color(0.851, 0.424, 0.424, 0.42)
	_faixa_bloqueio.visible = false
	_faixa_bloqueio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa.add_child(_faixa_bloqueio)

	_overlay_termico = ColorRect.new()
	_overlay_termico.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_termico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_termico.visible = false
	_mat_termico = ShaderMaterial.new()
	_mat_termico.shader = SHADER_ZONA_TERMICA
	_overlay_termico.material = _mat_termico
	caixa.add_child(_overlay_termico)
	caixa.move_child(_overlay_termico, 0)


func _atualizar_metade_patinha() -> void:
	if patinha.texture != null:
		_metade_patinha = patinha.texture.get_size() * patinha.scale * 0.5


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


func iniciar_esquiva(padrao := "", duracao := -1.0, intensidade := 1.0) -> void:
	_ativo = true
	_invulneravel = 0.0
	_tempo_efeito = 0.0
	_tempo_fora_zona = 0.0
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
	_overlay_termico.visible = false
	emissor.definir_limites(_limites)


func _on_subtitulo_alterado(subtitulo: String) -> void:
	_subtitulo_fase = subtitulo if subtitulo != "" else "Desvie!"


func _on_efeito_fase_alterado(efeito_caixa: String, _efeito_shader: String) -> void:
	_efeito_caixa = efeito_caixa
	_tempo_efeito = 0.0
	_tempo_fora_zona = 0.0
	if efeito_caixa == "":
		_restaurar_caixa()
	elif efeito_caixa == "zona_termica":
		_overlay_termico.visible = true
		_raio_zona = 92.0 if _modo_assistido() else 74.0


func _physics_process(delta: float) -> void:
	if not _ativo:
		return

	var passo := minf(delta, 0.05)
	_tempo_efeito += passo
	_atualizar_efeito_caixa(passo)

	if _invulneravel > 0.0:
		_invulneravel = maxf(_invulneravel - passo, 0.0)
		if _invulneravel <= 0.0:
			patinha.modulate.a = 1.0

	var direcao := _ler_movimento()
	_movendo = direcao.length_squared() > 0.01
	var vel_atual := velocidade * (1.1 if _estado_patinha == "aliviada" else 1.0)
	patinha.position += direcao * vel_atual * passo

	if _estado_patinha == "estressada" and not _reduzir_movimento():
		patinha.offset = Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2))
	else:
		patinha.offset = Vector2.ZERO

	var minimo := _limites.position + _metade_patinha
	var maximo := _limites.end - _metade_patinha
	patinha.position.x = clampf(patinha.position.x, minimo.x, maxf(minimo.x, maximo.x))
	patinha.position.y = clampf(patinha.position.y, minimo.y, maxf(minimo.y, maximo.y))

	# Checa sobreposicao continua para ondas Azul (fique parado) e Laranja (continue movendo).
	for area in area_patinha.get_overlapping_areas():
		_avaliar_contato(area)


func _ler_movimento() -> Vector2:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v == Vector2.ZERO:
		var x := float(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)))
		var y := float(int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
		v = Vector2(x, y)
		if v.length() > 1.0:
			v = v.normalized()
	return v


func _atualizar_efeito_caixa(passo: float) -> void:
	match _efeito_caixa:
		"contrair":
			var aperto := (0.5 - 0.5 * cos(_tempo_efeito * 1.4)) * 42.0
			var nova_pos := _limites_base.position + Vector2(aperto, aperto * 0.45)
			var novo_tam := _limites_base.size - Vector2(aperto * 2.0, aperto * 0.9)
			caixa.position = nova_pos
			caixa.size = novo_tam
			_limites = Rect2(nova_pos, novo_tam)
			emissor.definir_limites(_limites)
		"bloqueio_lateral":
			var progresso := clampf(_tempo_efeito / 10.0, 0.0, 1.0)
			var largura_bloq := lerpf(24.0, _limites_base.size.x * 0.36, progresso)
			_faixa_bloqueio.visible = true
			_faixa_bloqueio.position = Vector2(_limites_base.size.x - largura_bloq, 0.0)
			_faixa_bloqueio.size = Vector2(largura_bloq, _limites_base.size.y)
			_limites = Rect2(_limites_base.position, Vector2(_limites_base.size.x - largura_bloq, _limites_base.size.y))
			emissor.definir_limites(_limites)
		"zona_termica":
			# Circulo fresco se move suavemente pela caixa; ficar fora tempo demais queima (dano).
			var u := 0.5 + 0.28 * sin(_tempo_efeito * 0.65)
			var v := 0.5 + 0.24 * cos(_tempo_efeito * 0.52)
			_centro_zona = Vector2(
				_limites_base.position.x + _limites_base.size.x * u,
				_limites_base.position.y + _limites_base.size.y * v
			)
			var proporcao := _limites_base.size.x / maxf(_limites_base.size.y, 1.0)
			_mat_termico.set_shader_parameter("centro_uv", Vector2(u, v))
			_mat_termico.set_shader_parameter("raio_uv", _raio_zona / maxf(_limites_base.size.y, 1.0))
			_mat_termico.set_shader_parameter("proporcao", proporcao)
			_mat_termico.set_shader_parameter("reduzir_efeitos", 1.0 if _reduzir_movimento() else 0.0)

			var dist := patinha.position.distance_to(_centro_zona)
			if dist > _raio_zona:
				_tempo_fora_zona += passo
				var limite_calor := 2.2 if _modo_assistido() else 1.45
				if _tempo_fora_zona >= limite_calor and _invulneravel <= 0.0:
					_tempo_fora_zona = 0.0
					_aplicar_dano()
			else:
				_tempo_fora_zona = maxf(_tempo_fora_zona - passo * 2.0, 0.0)


func _reduzir_movimento() -> bool:
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg == null:
		return false
	var val: Variant = cfg.call("config_get", "acessibilidade.reduzir_tremores")
	return val is bool and val


func _modo_assistido() -> bool:
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg == null:
		return false
	var val: Variant = cfg.call("config_get", "acessibilidade.modo_assistido")
	return val is bool and val


func _on_area_patinha_area_entered(area: Area2D) -> void:
	_avaliar_contato(area)


func _avaliar_contato(area: Area2D) -> void:
	if not _ativo or not area.is_in_group("projetil"):
		return
	if area.has_method("esta_ativo") and not area.esta_ativo():
		return

	# Petisco / coracao coletavel benefico!
	if area.has_method("eh_coletavel") and area.eh_coletavel():
		area.desativar()
		_coletar_petisco()
		return

	if _invulneravel > 0.0:
		return

	var regra := String(area.get("regra")) if area.get("regra") != null else "sempre"
	if regra == "se_movendo" and not _movendo:
		return  # Onda azul: ficar parado evita dano!
	if regra == "se_parado" and _movendo:
		return  # Onda laranja: continuar se movendo evita dano!

	_aplicar_dano()


func _coletar_petisco() -> void:
	var audio := get_node_or_null("/root/GerenciadorAudio")
	if audio != null and audio.has_method("bonus"):
		audio.call("bonus")
	if hud_saude.vida_atual < hud_saude.vida_maxima:
		hud_saude.curar(1)
	petisco_coletado.emit()
	var t := create_tween()
	t.tween_property(caixa, "modulate", Color(0.75, 1.0, 0.85), 0.08)
	t.tween_property(caixa, "modulate", Color.WHITE, 0.16)


func _aplicar_dano() -> void:
	if not hud_saude.receber_dano(1):
		return

	var inv := tempo_invulneravel * (1.5 if _modo_assistido() else 1.0)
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

	var base := position
	var tremor := create_tween()
	tremor.tween_property(self, "position", base + Vector2(6, -3), 0.03)
	tremor.tween_property(self, "position", base + Vector2(-5, 3), 0.04)
	tremor.tween_property(self, "position", base + Vector2(3, -1), 0.04)
	tremor.tween_property(self, "position", base, 0.04)


# ---------------------------------------------------------------- fases

func _on_fase_iniciada(_id: String, nome: String) -> void:
	hud_saude.mostrar_fase(nome, _subtitulo_fase)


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

	if not abrir_modal_derrota:
		return
	await get_tree().create_timer(0.6).timeout
	if is_inside_tree():
		fim_de_jogo.abrir(dica_derrota)


func _on_tentar_novamente() -> void:
	GerenciadorCenas.reiniciar_etapa()


func _on_voltar_ao_menu() -> void:
	GerenciadorCenas.voltar_ao_menu()
