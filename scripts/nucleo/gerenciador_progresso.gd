extends Node
## Estado global da campanha semanal e persistencia de progresso (autoload "GerenciadorProgresso").
##
## Carrega a grade da semana em data/casos/semana.json, mantem a fila de casos
## do dia, notas (S/A/B/C/D), confianca dos tutores, pistas acumuladas e
## ferramentas desbloqueadas, salvando em saves/progresso.json durante o
## desenvolvimento (ou user://saves/progresso.json em builds exportados).

signal progresso_alterado()

const CAMINHO_SEMANA := "res://data/casos/semana.json"
const PASTA_BATALHAS := "res://data/batalha/"
const VERSAO_SAVE := 1
const ARQUIVO_SAVE := "progresso.json"

var campanha: Dictionary = {}
var dias_ativos: Array[Dictionary] = []
var estado: Dictionary = {}


func _ready() -> void:
	recarregar_campanha()
	estado = _estado_padrao()
	carregar()


# ------------------------------------------------------------------ campanha

## Le data/casos/semana.json e monta a lista de dias com casos disponiveis.
func recarregar_campanha() -> void:
	campanha = _ler_json(CAMINHO_SEMANA)
	dias_ativos.clear()

	var dias_brutos: Variant = campanha.get("dias", [])
	if not (dias_brutos is Array):
		return

	for item in dias_brutos:
		if not (item is Dictionary):
			continue
		var dia: Dictionary = item.duplicate(true)
		var casos_disponiveis: Array[String] = []
		var casos_brutos: Variant = dia.get("casos", [])
		if casos_brutos is Array:
			for caso_id in casos_brutos:
				var id := String(caso_id)
				if _caso_existe(id):
					casos_disponiveis.append(id)
		if not casos_disponiveis.is_empty():
			dia["casos"] = casos_disponiveis
			dias_ativos.append(dia)


func _caso_existe(caso_id: String) -> bool:
	return caso_id != "" and FileAccess.file_exists(PASTA_BATALHAS + caso_id + ".json")


# ------------------------------------------------------------------ estado

func _estado_padrao() -> Dictionary:
	var ferramentas_iniciais: Array[String] = []
	var brutas: Variant = campanha.get("ferramentas_iniciais", ["estetoscopio", "termometro"])
	if brutas is Array:
		for f in brutas:
			ferramentas_iniciais.append(String(f))

	return {
		"versao": VERSAO_SAVE,
		"atualizado_em": "",
		"em_andamento": false,
		"dia_indice": 0,
		"caso_indice": 0,
		"etapa": "introducao",
		"semana_concluida": false,
		"ferramentas": ferramentas_iniciais,
		"confianca_tutores": {},
		"pistas_acumuladas": {},
		"triagem_atual": _triagem_vazia(),
		"resultados_casos": [],
		"resultados_dias": {},
		"desbloqueios": [],
	}


func _triagem_vazia() -> Dictionary:
	return {
		"caso_id": "",
		"tutor_id": "",
		"estresse_inicial": 0,
		"delta_confianca": 0,
		"pistas_iniciais": [],
		"hipoteses_iniciais": [],
		"resumo_anamnese": "",
	}


## Inicia uma nova semana do zero e ja persiste o estado inicial.
func iniciar_nova_semana() -> String:
	recarregar_campanha()
	estado = _estado_padrao()
	estado["em_andamento"] = true
	estado["dia_indice"] = 0
	estado["caso_indice"] = 0
	estado["etapa"] = _primeira_etapa_do_dia(0)
	salvar()
	progresso_alterado.emit()
	return String(estado["etapa"])


## Retorna a etapa atual salva (para o botao CONTINUAR).
func etapa_atual() -> String:
	return String(estado.get("etapa", "introducao"))


func tem_save_em_andamento() -> bool:
	if not FileAccess.file_exists(caminho_save()):
		return false
	if not bool(estado.get("em_andamento", false)):
		return false
	if bool(estado.get("semana_concluida", false)):
		return false
	return not dias_ativos.is_empty()


## Texto curto para exibir no menu (ex.: "Segunda-feira · Fibonacci").
func resumo_save_curto() -> String:
	var dia := dia_atual()
	if dia.is_empty():
		return ""
	var nome_dia := String(dia.get("nome", ""))
	var etapa := etapa_atual()
	if etapa == "resumo":
		return "%s · Resumo" % nome_dia
	var nome_caso := _nome_paciente(caso_atual_id())
	if nome_caso == "":
		return nome_dia
	return "%s · %s" % [nome_dia, nome_caso]


func dia_atual() -> Dictionary:
	if dias_ativos.is_empty():
		return {}
	var idx := clampi(int(estado.get("dia_indice", 0)), 0, dias_ativos.size() - 1)
	return dias_ativos[idx]


func dia_atual_id() -> String:
	return String(dia_atual().get("id", "segunda"))


func periodo_atual() -> String:
	return String(dia_atual().get("periodo", "noite"))


func casos_do_dia_atual() -> Array[String]:
	var resultado: Array[String] = []
	var lista: Variant = dia_atual().get("casos", [])
	if lista is Array:
		for item in lista:
			resultado.append(String(item))
	return resultado


func caso_atual_id() -> String:
	var casos := casos_do_dia_atual()
	if casos.is_empty():
		return "fibonacci"
	var idx := clampi(int(estado.get("caso_indice", 0)), 0, casos.size() - 1)
	return casos[idx]


func tem_proximo_caso_no_dia() -> bool:
	var casos := casos_do_dia_atual()
	return int(estado.get("caso_indice", 0)) + 1 < casos.size()


func tem_proximo_dia() -> bool:
	return int(estado.get("dia_indice", 0)) + 1 < dias_ativos.size()


func introducao_do_dia_atual() -> String:
	return String(dia_atual().get("introducao", ""))


func _primeira_etapa_do_dia(indice_dia: int) -> String:
	if indice_dia < 0 or indice_dia >= dias_ativos.size():
		return "home"
	var intro := String(dias_ativos[indice_dia].get("introducao", ""))
	if intro != "" and FileAccess.file_exists(intro):
		return "introducao"
	return "triagem"


# ------------------------------------------------------------------ transicoes

## Avanca o estado da campanha e devolve o nome da proxima rota do GerenciadorCenas.
func avancar_etapa() -> String:
	var etapa := etapa_atual()
	var proxima := "home"

	match etapa:
		"introducao":
			proxima = "triagem"
		"triagem":
			proxima = "batalha"
		"batalha":
			if tem_proximo_caso_no_dia():
				estado["caso_indice"] = int(estado.get("caso_indice", 0)) + 1
				estado["triagem_atual"] = _triagem_vazia()
				proxima = "triagem"
			else:
				_consolidar_dia_atual()
				proxima = "resumo"
		"resumo":
			if tem_proximo_dia():
				var proximo_dia := int(estado.get("dia_indice", 0)) + 1
				estado["dia_indice"] = proximo_dia
				estado["caso_indice"] = 0
				estado["triagem_atual"] = _triagem_vazia()
				proxima = _primeira_etapa_do_dia(proximo_dia)
			else:
				estado["semana_concluida"] = true
				estado["em_andamento"] = false
				proxima = "final"
		"final":
			estado["semana_concluida"] = true
			estado["em_andamento"] = false
			proxima = "home"
		_:
			proxima = "home"

	estado["etapa"] = proxima
	salvar()
	progresso_alterado.emit()
	return proxima


# ------------------------------------------------------------------ triagem e casos

## Guarda o que foi descoberto na triagem para ser lido pela batalha e prontuario.
func registrar_triagem(dados: Dictionary) -> void:
	var triagem := _triagem_vazia()
	for chave in triagem.keys():
		if dados.has(chave):
			triagem[chave] = dados[chave]
	triagem["caso_id"] = String(dados.get("caso_id", caso_atual_id()))
	estado["triagem_atual"] = triagem

	var tutor_id := String(triagem.get("tutor_id", ""))
	var delta := int(triagem.get("delta_confianca", 0))
	if tutor_id != "" and delta != 0:
		alterar_confianca(tutor_id, delta)

	salvar()
	progresso_alterado.emit()


func obter_triagem_atual() -> Dictionary:
	var t: Variant = estado.get("triagem_atual", {})
	if t is Dictionary and String(t.get("caso_id", "")) == caso_atual_id():
		return t
	return _triagem_vazia()


## Registra o resultado de um atendimento (chamado pela batalha ao terminar).
func registrar_resultado_caso(dados: Dictionary) -> void:
	var registro := dados.duplicate(true)
	var caso_id := String(registro.get("paciente_id", caso_atual_id()))
	registro["paciente_id"] = caso_id
	registro["dia_id"] = dia_atual_id()
	if not registro.has("nota") or String(registro["nota"]) == "":
		registro["nota"] = calcular_nota(registro)

	var lista: Array = estado.get("resultados_casos", [])
	# Se o jogador repetiu o mesmo caso no mesmo dia, substitui o registro anterior.
	var atualizado := false
	for i in lista.size():
		var item: Variant = lista[i]
		if item is Dictionary and String(item.get("paciente_id", "")) == caso_id \
				and String(item.get("dia_id", "")) == dia_atual_id():
			lista[i] = registro
			atualizado = true
			break
	if not atualizado:
		lista.append(registro)
	estado["resultados_casos"] = lista
	salvar()
	progresso_alterado.emit()


func resultados_do_dia(dia_id := "") -> Array[Dictionary]:
	var alvo := dia_atual_id() if dia_id == "" else dia_id
	var saida: Array[Dictionary] = []
	var lista: Variant = estado.get("resultados_casos", [])
	if lista is Array:
		for item in lista:
			if item is Dictionary and String(item.get("dia_id", "")) == alvo:
				saida.append(item)
	return saida


func ultimo_resultado() -> Dictionary:
	var lista: Variant = estado.get("resultados_casos", [])
	if lista is Array and not lista.is_empty():
		var ultimo: Variant = lista[lista.size() - 1]
		if ultimo is Dictionary:
			return ultimo
	return {}


func _consolidar_dia_atual() -> void:
	var dia := dia_atual()
	var dia_id := String(dia.get("id", "segunda"))
	var casos := resultados_do_dia(dia_id)

	var soma_pontos := 0
	for c in casos:
		soma_pontos += int(c.get("pontos", 0))
	var media := int(round(float(soma_pontos) / maxf(float(casos.size()), 1.0)))

	var resumo_dia := {
		"dia_id": dia_id,
		"nome": String(dia.get("nome", dia_id)),
		"tema": String(dia.get("tema", "")),
		"casos": casos.size(),
		"media_pontos": media,
		"nota_dia": nota_por_pontos(media),
	}

	var dias_salvos: Dictionary = estado.get("resultados_dias", {})
	dias_salvos[dia_id] = resumo_dia
	estado["resultados_dias"] = dias_salvos

	# Desbloqueia ferramentas previstas para o fim do dia.
	var desbloqueios: Variant = dia.get("desbloqueia_ferramentas", [])
	if desbloqueios is Array:
		for ferramenta in desbloqueios:
			desbloquear_ferramenta(String(ferramenta))


# ------------------------------------------------------------------ confianca, pistas e ferramentas

func alterar_confianca(tutor_id: String, delta: int) -> int:
	if tutor_id == "":
		return 0
	var mapa: Dictionary = estado.get("confianca_tutores", {})
	var atual := int(mapa.get(tutor_id, 0))
	var novo := clampi(atual + delta, -3, 5)
	mapa[tutor_id] = novo
	estado["confianca_tutores"] = mapa
	return novo


func confianca_de(tutor_id: String) -> int:
	var mapa: Variant = estado.get("confianca_tutores", {})
	if mapa is Dictionary:
		return int(mapa.get(tutor_id, 0))
	return 0


func adicionar_pista_acumulada(pista: String, dia_id := "") -> void:
	if pista == "":
		return
	var alvo := dia_atual_id() if dia_id == "" else dia_id
	var mapa: Dictionary = estado.get("pistas_acumuladas", {})
	var lista: Array = mapa.get(alvo, [])
	if not lista.has(pista):
		lista.append(pista)
	mapa[alvo] = lista
	estado["pistas_acumuladas"] = mapa


func pistas_acumuladas_do_dia(dia_id := "") -> Array[String]:
	var alvo := dia_atual_id() if dia_id == "" else dia_id
	var saida: Array[String] = []
	var mapa: Variant = estado.get("pistas_acumuladas", {})
	if mapa is Dictionary and mapa.get(alvo) is Array:
		for p in mapa[alvo]:
			saida.append(String(p))
	return saida


func desbloquear_ferramenta(id: String) -> void:
	if id == "":
		return
	var lista: Array = estado.get("ferramentas", [])
	if not lista.has(id):
		lista.append(id)
	estado["ferramentas"] = lista


func tem_ferramenta(id: String) -> bool:
	var lista: Variant = estado.get("ferramentas", [])
	return lista is Array and lista.has(id)


func ferramentas_disponiveis() -> Array[String]:
	var saida: Array[String] = []
	var lista: Variant = estado.get("ferramentas", [])
	if lista is Array:
		for f in lista:
			saida.append(String(f))
	return saida


# ------------------------------------------------------------------ notas e finais (Narrativa 8)

## Calcula a nota S/A/B/C/D a partir das metricas do atendimento.
static func calcular_nota(dados: Dictionary) -> String:
	if bool(dados.get("interrompido", false)) or int(dados.get("vinculo", 1)) <= 0:
		return "D"
	if bool(dados.get("tratamento_parcial", false)):
		return "B"
	var pontos := int(dados.get("pontos", 0))
	return nota_por_pontos(pontos)


static func nota_por_pontos(pontos: int) -> String:
	if pontos >= 90:
		return "S"
	if pontos >= 75:
		return "A"
	if pontos >= 55:
		return "B"
	if pontos >= 35:
		return "C"
	return "D"


## Calcula o desfecho da semana conforme a secao 8.3 da Narrativa.
func calcular_final_semana() -> Dictionary:
	var casos: Variant = estado.get("resultados_casos", [])
	var contagem := {"S": 0, "A": 0, "B": 0, "C": 0, "D": 0}
	var capivara_curada := false

	if casos is Array:
		for c in casos:
			if not (c is Dictionary):
				continue
			var n := String(c.get("nota", "C"))
			if contagem.has(n):
				contagem[n] = int(contagem[n]) + 1
			if String(c.get("paciente_id", "")) == "capi" and n != "D":
				capivara_curada = true

	var total := maxi(int(contagem["S"]) + int(contagem["A"]) + int(contagem["B"]) + int(contagem["C"]) + int(contagem["D"]), 1)
	var final_id := "regular"
	if int(contagem["D"]) >= ceili(float(total) * 0.5):
		final_id = "ruim"
	elif float(int(contagem["S"]) + int(contagem["A"])) / float(total) >= 0.6 and (capivara_curada or not _caso_existe("capi")):
		final_id = "excelente"
	elif float(int(contagem["S"]) + int(contagem["A"]) + int(contagem["B"])) / float(total) >= 0.6:
		final_id = "bom"

	return {
		"id": final_id,
		"contagem": contagem,
		"capivara_curada": capivara_curada,
		"total_casos": total,
	}


# ------------------------------------------------------------------ persistencia (saves/)

## No desenvolvimento salva em res://saves/progresso.json; no build exportado usa user://saves/.
func caminho_save() -> String:
	if OS.has_feature("editor") or _pasta_saves_local_gravavel():
		return ProjectSettings.globalize_path("res://saves/" + ARQUIVO_SAVE)
	return "user://saves/" + ARQUIVO_SAVE


func _pasta_saves_local_gravavel() -> bool:
	var pasta := ProjectSettings.globalize_path("res://saves")
	return DirAccess.dir_exists_absolute(pasta)


func salvar() -> bool:
	var caminho := caminho_save()
	var pasta := caminho.get_base_dir()
	if not DirAccess.dir_exists_absolute(pasta):
		DirAccess.make_dir_recursive_absolute(pasta)

	estado["versao"] = VERSAO_SAVE
	estado["atualizado_em"] = Time.get_datetime_string_from_system()

	var arquivo := FileAccess.open(caminho, FileAccess.WRITE)
	if arquivo == null:
		push_warning("GerenciadorProgresso: nao foi possivel salvar em " + caminho)
		return false
	arquivo.store_string(JSON.stringify(estado, "\t"))
	arquivo.close()
	return true


func carregar() -> bool:
	var caminho := caminho_save()
	if not FileAccess.file_exists(caminho):
		return false
	var dados := _ler_json(caminho)
	if dados.is_empty():
		return false

	var base := _estado_padrao()
	for chave in dados.keys():
		base[chave] = dados[chave]
	estado = base

	# Garante indices validos caso a grade de casos tenha mudado entre versoes.
	if not dias_ativos.is_empty():
		estado["dia_indice"] = clampi(int(estado.get("dia_indice", 0)), 0, dias_ativos.size() - 1)
		var casos := casos_do_dia_atual()
		if not casos.is_empty():
			estado["caso_indice"] = clampi(int(estado.get("caso_indice", 0)), 0, casos.size() - 1)

	progresso_alterado.emit()
	return true


func apagar_save() -> void:
	var caminho := caminho_save()
	if FileAccess.file_exists(caminho):
		DirAccess.remove_absolute(caminho)
	estado = _estado_padrao()
	progresso_alterado.emit()


# ------------------------------------------------------------------ utilitarios

func _nome_paciente(caso_id: String) -> String:
	var dados := _ler_json(PASTA_BATALHAS + caso_id + ".json")
	return String(dados.get("nome", caso_id.capitalize()))


func _ler_json(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {}
	var texto := FileAccess.get_file_as_string(caminho)
	var parsed: Variant = JSON.parse_string(texto)
	return parsed if parsed is Dictionary else {}
