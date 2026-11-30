extends Control
## Controla a iluminacao por periodo do dia (manha, tarde, noite) no cenario da clinica.
##
## Aplica o shader shaders/iluminacao_periodo.gdshader sobre a base da clinica
## conforme o periodo do dia atual no GerenciadorProgresso.

const SHADER_PERIODO: Shader = preload("res://shaders/iluminacao_periodo.gdshader")
const MAPA_PERIODO := {
	"manha": 0,
	"tarde": 1,
	"noite": 2,
}

@onready var base: TextureRect = $Base

var _mat: ShaderMaterial


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER_PERIODO
	base.material = _mat
	aplicar_periodo(GerenciadorProgresso.periodo_atual())


func aplicar_periodo(periodo_nome: String) -> void:
	if _mat == null:
		return
	var codigo := int(MAPA_PERIODO.get(periodo_nome, 2))
	_mat.set_shader_parameter("periodo", codigo)
	_mat.set_shader_parameter("intensidade", 0.32 if codigo != 2 else 0.14)
