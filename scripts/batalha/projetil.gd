extends Area2D
## Projetil da fase de esquiva.
##
## Atravessa a caixa de batalha seguindo a trajetoria definida pelo emissor.
## Cada sintoma tem uma identidade visual (estilo): se existir PNG especifico
## em assets/patinha/proj_<estilo>.png ele e carregado automaticamente; caso
## contrario, um sprite pixel-art geometrico proprio e desenhado em _draw()
## respeitando a paleta do jogo. Os projeteis sao reciclados em pool.

const MAPA_TEXTURAS := {
	"gota": "res://assets/patinha/proj_gota.png",
	"racao": "res://assets/patinha/proj_racao.png",
	"coceira": "res://assets/patinha/proj_faisca_coceira.png",
	"onda_dor": "res://assets/patinha/proj_onda_dor.png",
	"calor": "res://assets/patinha/proj_calor.png",
	"arranhao": "res://assets/patinha/proj_arranhao.png",
	"bloqueio": "res://assets/patinha/proj_bloqueio.png",
}

const CORES_ESTILO := {
	"padrao": Color(0.95, 0.89, 0.78),
	"onda_dor": Color(0.851, 0.424, 0.424),      # vermelho-aviso
	"gota": Color(0.620, 0.773, 0.878),          # azul-pastel
	"coceira": Color(0.949, 0.839, 0.459),       # amarelo-luz
	"racao": Color(0.725, 0.545, 0.369),         # madeira
	"arranhao": Color(0.890, 0.604, 0.357),      # laranja-gato
	"calor": Color(0.95, 0.55, 0.36),            # calor/febre
	"bloqueio": Color(0.553, 0.576, 0.627),      # cinza-gato
	"espiral": Color(0.910, 0.706, 0.722),       # rosa-cha
}

var direcao := Vector2.DOWN
var velocidade := 160.0
var tempo_de_vida := 6.0
var oscilacao := 0.0
var frequencia := 0.0
var estilo := "padrao"
var ricochetes_restantes := 0
var velocidade_angular := 0.0

@onready var imagem: Sprite2D = $Imagem

var _ativo := false
var _idade := 0.0
var _base_global := Vector2.ZERO
var _eixo_oscilacao := Vector2.RIGHT
var _limites_caixa := Rect2()
var _limites_saida := Rect2()
var _usando_desenho_procedural := false
var _textura_padrao: Texture2D
static var _cache_texturas: Dictionary = {}


func _ready() -> void:
	add_to_group("projetil")
	if imagem != null:
		_textura_padrao = imagem.texture
	_parar()


## True enquanto o projetil esta atravessando a caixa.
func esta_ativo() -> bool:
	return _ativo


## Coloca o projetil em movimento. Recebe coordenadas globais.
func ativar(origem: Vector2, nova_direcao: Vector2, nova_velocidade: float, duracao: float,
		limites_saida: Rect2, nova_oscilacao := 0.0, nova_frequencia := 0.0,
		novo_estilo := "padrao", limites_caixa := Rect2(), ricochetes := 0,
		vel_angular := 0.0) -> void:
	direcao = nova_direcao.normalized()
	if direcao == Vector2.ZERO:
		direcao = Vector2.DOWN

	velocidade = maxf(nova_velocidade, 1.0)
	tempo_de_vida = maxf(duracao, 0.1)
	oscilacao = nova_oscilacao
	frequencia = nova_frequencia
	estilo = novo_estilo if novo_estilo != "" else "padrao"
	ricochetes_restantes = maxi(ricochetes, 0)
	velocidade_angular = vel_angular
	_limites_saida = limites_saida
	_limites_caixa = limites_caixa

	_idade = 0.0
	_base_global = origem
	_eixo_oscilacao = direcao.orthogonal()
	global_position = origem
	rotation = 0.0
	_aplicar_visual_estilo()

	_ativo = true
	visible = true
	# Pode ser chamado de dentro de um sinal de fisica (area_entered).
	set_deferred("monitorable", true)
	set_physics_process(true)
	queue_redraw()


## Tira o projetil de circulacao para voltar ao pool.
func desativar() -> void:
	_parar()


func _parar() -> void:
	_ativo = false
	visible = false
	set_deferred("monitorable", false)
	set_physics_process(false)
	global_position = Vector2(-10000.0, -10000.0)


func _aplicar_visual_estilo() -> void:
	var caminho := String(MAPA_TEXTURAS.get(estilo, ""))
	if caminho != "" and ResourceLoader.exists(caminho):
		if not _cache_texturas.has(caminho):
			_cache_texturas[caminho] = load(caminho)
		imagem.texture = _cache_texturas[caminho]
		imagem.visible = true
		imagem.scale = Vector2(1.5, 1.5)
		_usando_desenho_procedural = false
	elif estilo == "padrao":
		imagem.texture = _textura_padrao
		imagem.visible = true
		imagem.scale = Vector2(0.05, 0.05)
		_usando_desenho_procedural = false
	else:
		# Forma pixel-art propria por sintoma (ate os PNGs finais serem gerados).
		imagem.visible = false
		_usando_desenho_procedural = true


func _physics_process(delta: float) -> void:
	if not _ativo:
		return

	var passo := minf(delta, 0.05)
	_idade += passo
	if velocidade_angular != 0.0:
		direcao = direcao.rotated(velocidade_angular * passo)
		_eixo_oscilacao = direcao.orthogonal()
	_base_global += direcao * velocidade * passo

	# Ricochete dentro da caixa (padroes caoticos / chefes).
	if ricochetes_restantes > 0 and _limites_caixa.size.x > 0.0:
		var margem := 8.0
		if _base_global.x <= _limites_caixa.position.x + margem and direcao.x < 0.0:
			direcao.x = absf(direcao.x)
			ricochetes_restantes -= 1
		elif _base_global.x >= _limites_caixa.end.x - margem and direcao.x > 0.0:
			direcao.x = -absf(direcao.x)
			ricochetes_restantes -= 1
		if _base_global.y <= _limites_caixa.position.y + margem and direcao.y < 0.0:
			direcao.y = absf(direcao.y)
			ricochetes_restantes -= 1
		elif _base_global.y >= _limites_caixa.end.y - margem and direcao.y > 0.0:
			direcao.y = -absf(direcao.y)
			ricochetes_restantes -= 1
		_eixo_oscilacao = direcao.orthogonal()

	# O zigue-zague oscila em volta da reta, sem acumular desvio.
	if oscilacao > 0.0 and frequencia > 0.0:
		global_position = _base_global + _eixo_oscilacao * sin(_idade * frequencia) * oscilacao
	else:
		global_position = _base_global

	if estilo == "arranhao" or estilo == "coceira" or estilo == "espiral":
		rotation += passo * 5.0

	if _idade >= tempo_de_vida or not _limites_saida.has_point(global_position):
		_parar()


func _draw() -> void:
	if not _usando_desenho_procedural or not _ativo:
		return

	var cor: Color = CORES_ESTILO.get(estilo, CORES_ESTILO["padrao"])
	var contorno := Color(0.165, 0.141, 0.125, 1.0)  # #2A2420 preto-suave
	var brilho := Color(1.0, 0.992, 0.969, 0.9)      # #FFFDF7 branco-suave

	match estilo:
		"gota":
			var pts := PackedVector2Array([Vector2(0, -9), Vector2(6, 1), Vector2(4, 7), Vector2(-4, 7), Vector2(-6, 1)])
			draw_colored_polygon(pts, cor)
			draw_polyline(pts + PackedVector2Array([pts[0]]), contorno, 2.0)
			draw_rect(Rect2(-2, 0, 2, 3), brilho)
		"racao":
			draw_circle(Vector2.ZERO, 7.5, contorno)
			draw_circle(Vector2.ZERO, 5.5, cor)
			draw_rect(Rect2(-3, -2, 6, 2), Color(0.294, 0.227, 0.180))
			draw_rect(Rect2(-2, -4, 2, 2), brilho)
		"coceira":
			# Estrela/faisca em X facil de distinguir
			draw_line(Vector2(-7, -7), Vector2(7, 7), contorno, 4.0)
			draw_line(Vector2(7, -7), Vector2(-7, 7), contorno, 4.0)
			draw_line(Vector2(-6, -6), Vector2(6, 6), cor, 2.0)
			draw_line(Vector2(6, -6), Vector2(-6, 6), cor, 2.0)
			draw_rect(Rect2(-2, -2, 4, 4), brilho)
		"arranhao":
			# Tres riscos de garra (abscesso / dor localizada)
			for desloc in [-4.0, 0.0, 4.0]:
				draw_line(Vector2(-6, desloc - 4), Vector2(6, desloc + 4), contorno, 3.5)
				draw_line(Vector2(-5, desloc - 3), Vector2(5, desloc + 3), cor, 2.0)
		"onda_dor":
			# Losango pulsante de dor abdominal
			var pts := PackedVector2Array([Vector2(0, -8), Vector2(9, 0), Vector2(0, 8), Vector2(-9, 0)])
			draw_colored_polygon(pts, cor)
			draw_polyline(pts + PackedVector2Array([pts[0]]), contorno, 2.0)
			draw_rect(Rect2(-2, -2, 4, 4), brilho)
		"calor":
			draw_circle(Vector2.ZERO, 8.0, Color(cor.r, cor.g, cor.b, 0.35))
			draw_circle(Vector2.ZERO, 5.5, cor)
			draw_circle(Vector2.ZERO, 2.5, brilho)
		"bloqueio":
			draw_rect(Rect2(-7, -7, 14, 14), contorno)
			draw_rect(Rect2(-5, -5, 10, 10), cor)
			draw_rect(Rect2(-3, -3, 3, 3), brilho)
		_:
			draw_circle(Vector2.ZERO, 7.0, contorno)
			draw_circle(Vector2.ZERO, 5.0, cor)
			draw_rect(Rect2(-2, -2, 2, 2), brilho)
