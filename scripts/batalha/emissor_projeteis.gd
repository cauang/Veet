extends Node2D
## Emissor dos projeteis da fase de esquiva.
##
## Le um padrao de ataque de data/padroes_ataque/*.json, cria os projetis em
## pool e controla a duracao da fase. Suporta trajetorias de queda, reta,
## diagonal, foco_local (dor localizada), espiral (rotacao 2D) e ricochete,
## alem de sinalizar efeitos na caixa de batalha (ex.: contracao, bloqueio).

signal fase_iniciada(id: String, nome: String)
signal subtitulo_fase_alterado(subtitulo: String)
signal efeito_fase_alterado(efeito_caixa: String, efeito_shader: String)
signal tempo_alterado(restante: float, total: float)
signal fase_terminou()

const CENA_PROJETIL: PackedScene = preload("res://scenes/batalha/projeteis/projetil.tscn")
const PASTA_PADROES := "res://data/padroes_ataque/"
const MARGEM := 14.0
const POOL_PADRAO := 48

@export var padroes: PackedStringArray = ["ondas_dor", "gotas_cistite", "ziguezague", "rajada_diagonal"]
@export var duracao_fase := 10.0
@export var tamanho_pool := POOL_PADRAO
## Dificuldade aumenta levemente a cada fase sobrevivida (capada).
@export var dificuldade_progressiva := true

var _limites := Rect2()
var _projeteis: Array[Area2D] = []
var _emissoes: Array[Dictionary] = []
var _indice_padrao := 0
var _proximo_lado := 1
var _angulo_espiral := 0.0
var _duracao_atual := 10.0
var _tempo_restante := 0.0
var _fase_ativa := false
var _rng := RandomNumberGenerator.new()
var _fases_concluidas := 0
var _multiplicador_velocidade := 1.0
var _multiplicador_intervalo := 1.0


func _ready() -> void:
	_rng.randomize()
	_criar_pool()


## A caixinha informa os limites da area de jogo (em coordenadas globais).
func definir_limites(area: Rect2) -> void:
	_limites = area


## `forcar_id`: usa esse padrao (em vez do rodizio). `duracao` > 0 troca o tempo da fase.
## `intensidade` > 1 deixa os projeteis mais rapidos e frequentes (ex.: estresse alto).
func iniciar_fase(forcar_id := "", duracao := -1.0, intensidade := 1.0) -> void:
	if _fase_ativa:
		return

	if _limites.size.x <= 0.0 or _limites.size.y <= 0.0:
		_limites = Rect2(365.0, 276.0, 550.0, 300.0)

	if padroes.is_empty():
		push_warning("EmissorProjeteis: nenhum padrao de ataque configurado.")
		return

	var id: String = padroes[_indice_padrao % padroes.size()]
	_indice_padrao = (_indice_padrao + 1) % padroes.size()
	if forcar_id != "":
		id = forcar_id

	_atualizar_dificuldade()
	_multiplicador_velocidade *= intensidade
	_multiplicador_intervalo = maxf(_multiplicador_intervalo / intensidade, 0.45)

	# Modo assistido (acessibilidade): reduz velocidade e densidade dos projeteis.
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg != null:
		var assistido: Variant = cfg.call("config_get", "acessibilidade.modo_assistido")
		if assistido is bool and assistido:
			_multiplicador_velocidade *= 0.72
			_multiplicador_intervalo *= 1.32

	var definicao := _carregar_definicao(id)
	if definicao.is_empty():
		definicao = _definicao_padrao()

	_duracao_atual = maxf(1.0, float(definicao.get("duracao", duracao_fase)))
	if duracao > 0.0:
		_duracao_atual = duracao
	_angulo_espiral = 0.0
	_preparar_emissoes(definicao)
	_tempo_restante = _duracao_atual
	_fase_ativa = true

	var nome := String(definicao.get("nome", id))
	var efeito_caixa := String(definicao.get("efeito_caixa", ""))
	var efeito_shader := String(definicao.get("efeito_shader", ""))
	var subtitulo := String(definicao.get("subtitulo", "Desvie!"))
	subtitulo_fase_alterado.emit(subtitulo)
	efeito_fase_alterado.emit(efeito_caixa, efeito_shader)
	fase_iniciada.emit(id, nome)
	tempo_alterado.emit(_tempo_restante, _duracao_atual)


## Interrompe a fase sem emitir fase_terminou (usado quando a vida zera).
func parar_fase() -> void:
	_fase_ativa = false
	for projetil in _projeteis:
		projetil.desativar()
	efeito_fase_alterado.emit("", "")


func _process(delta: float) -> void:
	if not _fase_ativa:
		return

	var passo := minf(delta, 0.1)
	_tempo_restante = maxf(_tempo_restante - passo, 0.0)
	tempo_alterado.emit(_tempo_restante, _duracao_atual)

	if _tempo_restante <= 0.0:
		_encerrar_fase()
		return

	for emissao in _emissoes:
		emissao["proximo"] = float(emissao["proximo"]) - passo
		if float(emissao["proximo"]) <= 0.0:
			_emitir(emissao)
			var intervalo := float(emissao.get("intervalo", 1.0)) * _multiplicador_intervalo
			var variacao := float(emissao.get("intervalo_variacao", 0.0)) * _multiplicador_intervalo
			emissao["proximo"] = maxf(0.06, intervalo + _rng.randf_range(-variacao, variacao))


func _encerrar_fase() -> void:
	if not _fase_ativa:
		return

	_fase_ativa = false
	_fases_concluidas += 1
	for projetil in _projeteis:
		projetil.desativar()

	efeito_fase_alterado.emit("", "")
	tempo_alterado.emit(0.0, _duracao_atual)
	fase_terminou.emit()


# ------------------------------------------------------------------- pool

func _criar_pool() -> void:
	var quantidade := maxi(tamanho_pool, 4)
	for i in range(quantidade):
		_projeteis.append(_novo_projetil())


func _novo_projetil() -> Area2D:
	var projetil: Area2D = CENA_PROJETIL.instantiate()
	add_child(projetil)
	projetil.desativar()
	return projetil


func _pegar_projetil() -> Area2D:
	for projetil in _projeteis:
		if not projetil.esta_ativo():
			return projetil

	var novo := _novo_projetil()
	_projeteis.append(novo)
	return novo


# --------------------------------------------------------------- emissao

func _emitir(emissao: Dictionary) -> void:
	var tipo := String(emissao.get("tipo", "queda"))
	var estilo := String(emissao.get("estilo", "padrao"))
	var velocidade := float(emissao.get("velocidade", 160.0))
	var variacao_velocidade := float(emissao.get("velocidade_variacao", 0.0))
	velocidade += _rng.randf_range(-variacao_velocidade, variacao_velocidade)
	velocidade = maxf(velocidade * _multiplicador_velocidade, 40.0)

	var oscilacao := float(emissao.get("oscilacao", 0.0))
	var frequencia := float(emissao.get("frequencia", 0.0))
	var ricochetes := int(emissao.get("ricochetes", 0))
	var vel_angular := float(emissao.get("velocidade_angular", 0.0))

	match tipo:
		"onda_azul", "onda_laranja":
			# Feixe que varre a caixa inteira: Azul = fique parado; Laranja = continue se movendo!
			var entra_esq := _lado_horizontal(emissao)
			var x_onda := _limites.position.x - MARGEM if entra_esq > 0 else _limites.end.x + MARGEM
			var y_centro := _limites.get_center().y
			var dir_onda := Vector2.RIGHT if entra_esq > 0 else Vector2.LEFT
			var regra_onda := "se_movendo" if tipo == "onda_azul" else "se_parado"
			var proj := _pegar_projetil()
			proj.ativar(
				Vector2(x_onda, y_centro),
				dir_onda,
				velocidade,
				_tempo_de_travessia(dir_onda, velocidade),
				_retangulo_saida(),
				0.0,
				0.0,
				tipo,
				_limites,
				0,
				0.0,
				regra_onda,
				_limites.size.y
			)
			return
		"petisco":
			# Coracao/petisco verde-menta benefico dentro da caixa.
			var px := _valor_faixa(emissao, "x")
			var py := _valor_faixa(emissao, "y")
			var proj_p := _pegar_projetil()
			proj_p.ativar(
				Vector2(px, py),
				Vector2.ZERO,
				0.0,
				float(emissao.get("duracao_item", 3.4)),
				_retangulo_saida(),
				0.0,
				0.0,
				"petisco",
				_limites,
				0,
				0.0,
				"coletavel",
				0.0
			)
			return
		"foco_local":
			# Rajada concentrada apontando para um ponto focal na caixa (dor localizada / abscesso).
			var alvo_rel: Array = emissao.get("alvo", [0.5, 0.5])
			var alvo := Vector2(
				_limites.position.x + _limites.size.x * float(alvo_rel[0]),
				_limites.position.y + _limites.size.y * float(alvo_rel[1])
			)
			var rajada := maxi(int(emissao.get("rajada", 3)), 1)
			var angulo_base := _rng.randf() * TAU
			var raio_spawn := maxf(_limites.size.x, _limites.size.y) * 0.55 + MARGEM
			for k in range(rajada):
				var ang := angulo_base + (TAU * float(k) / float(rajada))
				var origem := alvo + Vector2(cos(ang), sin(ang)) * raio_spawn
				var direcao := (alvo - origem).normalized()
				_disparar(origem, direcao, velocidade, oscilacao, frequencia, estilo, ricochetes, vel_angular)
			return
		"espiral":
			# Disparos rotacionados por matriz 2D (destaque CG).
			var bracos := maxi(int(emissao.get("bracos", 3)), 1)
			var passo_ang := float(emissao.get("passo_angulo", 0.45))
			var origem_rel: Array = emissao.get("origem", [0.5, 0.1])
			var origem := Vector2(
				_limites.position.x + _limites.size.x * float(origem_rel[0]),
				_limites.position.y + _limites.size.y * float(origem_rel[1])
			)
			for b in range(bracos):
				var ang := _angulo_espiral + (TAU * float(b) / float(bracos))
				var direcao := Vector2(cos(ang), sin(ang))
				_disparar(origem, direcao, velocidade, oscilacao, frequencia, estilo, ricochetes, vel_angular)
			_angulo_espiral = fmod(_angulo_espiral + passo_ang, TAU)
			return
		"ricochete":
			var lado := _lado_horizontal(emissao)
			var x := _limites.position.x + 12.0 if lado > 0 else _limites.end.x - 12.0
			var y := _valor_faixa(emissao, "y")
			var ang := _rng.randf_range(-0.65, 0.65)
			var direcao := Vector2(float(lado), 0.0).rotated(ang).normalized()
			_disparar(Vector2(x, y), direcao, velocidade, oscilacao, frequencia, estilo, maxi(ricochetes, 2), vel_angular)
			return

	var origem := Vector2.ZERO
	var direcao := Vector2.DOWN

	match tipo:
		"reta":
			var entra_pela_esquerda := _lado_horizontal(emissao)
			var y := _valor_faixa(emissao, "y")
			if entra_pela_esquerda > 0:
				origem = Vector2(_limites.position.x - MARGEM, y)
				direcao = Vector2.RIGHT
			else:
				origem = Vector2(_limites.end.x + MARGEM, y)
				direcao = Vector2.LEFT
		"diagonal":
			var lado := _lado_horizontal(emissao)
			var x := _limites.position.x - MARGEM if lado > 0 else _limites.end.x + MARGEM
			origem = Vector2(x, _limites.position.y - MARGEM)
			direcao = Vector2(1.0, 1.0).normalized() if lado > 0 else Vector2(-1.0, 1.0).normalized()
		_:
			var x := _valor_faixa(emissao, "x")
			origem = Vector2(x, _limites.position.y - MARGEM)
			direcao = Vector2.DOWN

	_disparar(origem, direcao, velocidade, oscilacao, frequencia, estilo, ricochetes, vel_angular)


func _disparar(origem: Vector2, direcao: Vector2, velocidade: float, oscilacao: float,
		frequencia: float, estilo: String, ricochetes: int, vel_angular: float) -> void:
	var projetil := _pegar_projetil()
	var duracao := _tempo_de_travessia(direcao, velocidade) * (2.2 if ricochetes > 0 else 1.0)
	projetil.ativar(
		origem,
		direcao,
		velocidade,
		duracao,
		_retangulo_saida(),
		oscilacao,
		frequencia,
		estilo,
		_limites,
		ricochetes,
		vel_angular
	)


func _lado_horizontal(emissao: Dictionary) -> int:
	var lado := String(emissao.get("lado", "alternar"))
	if lado == "esquerda":
		return 1
	if lado == "direita":
		return -1

	var atual := _proximo_lado
	_proximo_lado = -_proximo_lado
	return atual


func _valor_faixa(emissao: Dictionary, eixo: String) -> float:
	var faixa = emissao.get("posicao", [0.1, 0.9])
	var inicio := 0.1
	var fim := 0.9

	if faixa is Array and faixa.size() >= 2:
		inicio = clampf(float(faixa[0]), 0.0, 1.0)
		fim = clampf(float(faixa[1]), 0.0, 1.0)

	if inicio > fim:
		var troca := inicio
		inicio = fim
		fim = troca

	var t := _rng.randf_range(inicio, fim)
	if eixo == "x":
		return _limites.position.x + _limites.size.x * t
	return _limites.position.y + _limites.size.y * t


func _tempo_de_travessia(direcao: Vector2, velocidade: float) -> float:
	var largura := _limites.size.x + MARGEM * 2.0
	var altura := _limites.size.y + MARGEM * 2.0
	var distancia := maxf(largura, altura)

	if absf(direcao.x) > 0.1 and absf(direcao.y) > 0.1:
		distancia = sqrt(largura * largura + altura * altura)
	elif absf(direcao.x) >= absf(direcao.y):
		distancia = largura
	else:
		distancia = altura

	return distancia / maxf(velocidade, 1.0) + 0.45


func _retangulo_saida() -> Rect2:
	return Rect2(_limites.position, _limites.size).grow(MARGEM + 48.0)


# ------------------------------------------------------------ dificuldade

func _atualizar_dificuldade() -> void:
	if not dificuldade_progressiva:
		_multiplicador_velocidade = 1.0
		_multiplicador_intervalo = 1.0
		return

	var nivel := mini(_fases_concluidas, 8)
	_multiplicador_velocidade = 1.0 + float(nivel) * 0.045
	_multiplicador_intervalo = maxf(1.0 - float(nivel) * 0.04, 0.72)


# ---------------------------------------------------------------- padroes

func _carregar_definicao(id: String) -> Dictionary:
	var caminho := PASTA_PADROES + id + ".json"
	if not FileAccess.file_exists(caminho):
		push_warning("Padrao de ataque nao encontrado: " + caminho)
		return {}

	var arquivo := FileAccess.open(caminho, FileAccess.READ)
	if arquivo == null:
		return {}

	var texto := arquivo.get_as_text()
	arquivo.close()

	var dados = JSON.parse_string(texto)
	if dados is Dictionary:
		return dados

	push_warning("Padrao de ataque invalido: " + caminho)
	return {}


func _preparar_emissoes(definicao: Dictionary) -> void:
	_emissoes.clear()
	var lista = definicao.get("emissoes", [])
	if not (lista is Array):
		return

	for item in lista:
		if not (item is Dictionary):
			continue
		var emissao: Dictionary = item.duplicate(true)
		emissao["proximo"] = _rng.randf_range(0.2, 0.55)
		_emissoes.append(emissao)

	# Quando o padrao habilita petiscos coletaveis, gera um coracao verde periodicamente.
	if bool(definicao.get("petiscos", false)):
		_emissoes.append({
			"tipo": "petisco",
			"intervalo": 3.8,
			"intervalo_variacao": 0.6,
			"posicao": [0.18, 0.82],
			"duracao_item": 3.4,
			"proximo": 2.4,
		})


func _definicao_padrao() -> Dictionary:
	return {
		"duracao": duracao_fase,
		"emissoes": [
			{
				"tipo": "queda",
				"estilo": "padrao",
				"intervalo": 0.8,
				"intervalo_variacao": 0.2,
				"velocidade": 200.0,
				"velocidade_variacao": 20.0,
				"posicao": [0.1, 0.9],
			}
		],
	}
