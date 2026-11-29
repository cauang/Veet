extends Area2D
## Projetil ou coletavel da fase de esquiva.
##
## Suporta:
##  - Projeteis comuns de sintomas (gota, racao, coceira, onda_dor, arranhao, calor, bloqueio, espiral);
##  - Onda Azul ("parado"): so causa dano se a patinha estiver se movendo;
##  - Onda Laranja ("movendo"): so causa dano se a patinha estiver parada;
##  - Petisco/Coracao coletavel ("coletavel"): encostar cura +1 Vinculo ou reduz Estresse!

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
	"onda_azul": Color(0.45, 0.82, 1.0),         # azul calma (fique parado)
	"onda_laranja": Color(1.0, 0.62, 0.25),      # laranja agitacao (continue movendo)
	"petisco": Color(0.659, 0.90, 0.729),        # verde-menta coletavel
}

var direcao := Vector2.DOWN
var velocidade := 160.0
var tempo_de_vida := 6.0
var oscilacao := 0.0
var frequencia := 0.0
var estilo := "padrao"
var ricochetes_restantes := 0
var velocidade_angular := 0.0
## Regra de dano: "sempre" | "se_movendo" (onda azul) | "se_parado" (onda laranja) | "coletavel"
var regra := "sempre"
var altura_onda := 0.0

@onready var imagem: Sprite2D = $Imagem
@onready var colisao: CollisionShape2D = $CollisionShape2D

var _ativo := false
var _idade := 0.0
var _base_global := Vector2.ZERO
var _eixo_oscilacao := Vector2.RIGHT
var _limites_caixa := Rect2()
var _limites_saida := Rect2()
var _usando_desenho_procedural := false
var _textura_padrao: Texture2D
var _forma_circulo: CircleShape2D
var _forma_retangulo: RectangleShape2D
static var _cache_texturas: Dictionary = {}


func _ready() -> void:
	add_to_group("projetil")
	if imagem != null:
		_textura_padrao = imagem.texture
	_forma_circulo = CircleShape2D.new()
	_forma_circulo.radius = 7.0
	_forma_retangulo = RectangleShape2D.new()
	_forma_retangulo.size = Vector2(14.0, 280.0)
	_parar()


func esta_ativo() -> bool:
	return _ativo


func eh_coletavel() -> bool:
	return regra == "coletavel"


## Coloca o projetil (ou onda/petisco) em movimento. Recebe coordenadas globais.
func ativar(origem: Vector2, nova_direcao: Vector2, nova_velocidade: float, duracao: float,
		limites_saida: Rect2, nova_oscilacao := 0.0, nova_frequencia := 0.0,
		novo_estilo := "padrao", limites_caixa := Rect2(), ricochetes := 0,
		vel_angular := 0.0, nova_regra := "sempre", nova_altura_onda := 0.0) -> void:
	direcao = nova_direcao.normalized()
	if direcao == Vector2.ZERO and nova_regra != "coletavel":
		direcao = Vector2.DOWN

	velocidade = maxf(nova_velocidade, 0.0)
	tempo_de_vida = maxf(duracao, 0.1)
	oscilacao = nova_oscilacao
	frequencia = nova_frequencia
	estilo = novo_estilo if novo_estilo != "" else "padrao"
	ricochetes_restantes = maxi(ricochetes, 0)
	velocidade_angular = vel_angular
	regra = nova_regra
	altura_onda = nova_altura_onda
	_limites_saida = limites_saida
	_limites_caixa = limites_caixa

	_idade = 0.0
	_base_global = origem
	_eixo_oscilacao = direcao.orthogonal() if direcao != Vector2.ZERO else Vector2.RIGHT
	global_position = origem
	rotation = 0.0
	_configurar_forma_e_visual()

	_ativo = true
	visible = true
	set_deferred("monitorable", true)
	set_physics_process(true)
	queue_redraw()


func desativar() -> void:
	_parar()


func _parar() -> void:
	_ativo = false
	visible = false
	set_deferred("monitorable", false)
	set_physics_process(false)
	global_position = Vector2(-10000.0, -10000.0)


func _configurar_forma_e_visual() -> void:
	# Ajusta colisao para ondas verticais (azul/laranja) vs circulo padrao/petisco.
	if altura_onda > 0.0:
		_forma_retangulo.size = Vector2(14.0, altura_onda)
		colisao.shape = _forma_retangulo
		imagem.visible = false
		_usando_desenho_procedural = true
		return

	_forma_circulo.radius = 11.0 if regra == "coletavel" else 7.0
	colisao.shape = _forma_circulo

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
		imagem.visible = false
		_usando_desenho_procedural = true


func _physics_process(delta: float) -> void:
	if not _ativo:
		return

	var passo := minf(delta, 0.05)
	_idade += passo

	if regra == "coletavel":
		# Petisco/coracao flutua suavemente no lugar e pisca nos ultimos 0.8s.
		global_position = _base_global + Vector2(0.0, sin(_idade * 5.0) * 4.0)
		var restante := tempo_de_vida - _idade
		modulate.a = 0.45 + 0.55 * absf(sin(_idade * 14.0)) if restante < 0.8 else 1.0
		queue_redraw()
		if _idade >= tempo_de_vida:
			modulate.a = 1.0
			_parar()
		return

	modulate.a = 1.0
	if velocidade_angular != 0.0:
		direcao = direcao.rotated(velocidade_angular * passo)
		_eixo_oscilacao = direcao.orthogonal()
	_base_global += direcao * velocidade * passo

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

	if oscilacao > 0.0 and frequencia > 0.0:
		global_position = _base_global + _eixo_oscilacao * sin(_idade * frequencia) * oscilacao
	else:
		global_position = _base_global

	if estilo in ["arranhao", "coceira", "espiral"]:
		rotation += passo * 5.0

	if _idade >= tempo_de_vida or not _limites_saida.has_point(global_position):
		_parar()


func _draw() -> void:
	if not _usando_desenho_procedural or not _ativo:
		return

	var cor: Color = CORES_ESTILO.get(estilo, CORES_ESTILO["padrao"])
	var contorno := Color(0.165, 0.141, 0.125, 1.0)
	var brilho := Color(1.0, 0.992, 0.969, 0.95)

	if altura_onda > 0.0:
		# Feixe luminoso vertical (Azul = fique parado; Laranja = mova-se!).
		var meia := altura_onda * 0.5
		draw_rect(Rect2(-12, -meia, 24, altura_onda), Color(cor.r, cor.g, cor.b, 0.25))
		draw_rect(Rect2(-7, -meia, 14, altura_onda), Color(cor.r, cor.g, cor.b, 0.82))
		draw_rect(Rect2(-2, -meia, 4, altura_onda), brilho)
		return

	match estilo:
		"petisco":
			# Coracao verde-menta brilhante (coletavel benefico!).
			draw_circle(Vector2.ZERO, 13.0, Color(cor.r, cor.g, cor.b, 0.22))
			var pts := PackedVector2Array([
				Vector2(0, 8), Vector2(-9, -1), Vector2(-8, -7),
				Vector2(-3, -8), Vector2(0, -4), Vector2(3, -8),
				Vector2(8, -7), Vector2(9, -1),
			])
			draw_colored_polygon(pts, cor)
			draw_polyline(pts + PackedVector2Array([pts[0]]), contorno, 2.0)
			draw_rect(Rect2(-5, -5, 3, 2), brilho)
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
			draw_line(Vector2(-7, -7), Vector2(7, 7), contorno, 4.0)
			draw_line(Vector2(7, -7), Vector2(-7, 7), contorno, 4.0)
			draw_line(Vector2(-6, -6), Vector2(6, 6), cor, 2.0)
			draw_line(Vector2(6, -6), Vector2(-6, 6), cor, 2.0)
			draw_rect(Rect2(-2, -2, 4, 4), brilho)
		"arranhao":
			for desloc in [-4.0, 0.0, 4.0]:
				draw_line(Vector2(-6, desloc - 4), Vector2(6, desloc + 4), contorno, 3.5)
				draw_line(Vector2(-5, desloc - 3), Vector2(5, desloc + 3), cor, 2.0)
		"onda_dor":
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
