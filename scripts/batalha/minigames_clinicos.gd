extends Control
## Minigames clinicos interativos dentro da caixa de batalha (550x300).
##
## Implementa 3 modalidades distintas e orientadas a dados:
##  - "lanterna_clinica": busca focos escondidos no escuro com shader radial 2D;
##  - "ritmo_ecg": sincroniza o batimento/respiracao na onda de ECG;
##  - "procedimento_final": guia a patinha pelos 4 passos dourados ate carimbar a alta.
##
## Todos aceitam Mouse E Teclado (WASD/Setas + Espaco/Enter) e respeitam acessibilidade.

signal concluido(sucesso: bool, bonus: Dictionary)

const FONTE: Font = preload("res://assets/fontes/PressStart2P-Regular.ttf")
const SHADER_LANTERNA: Shader = preload("res://shaders/lanterna_clinica.gdshader")

const COR_MENTA := Color(0.659, 0.835, 0.729)
const COR_OURO := Color(0.949, 0.839, 0.459)
const COR_ALERTA := Color(0.851, 0.424, 0.424)
const COR_CREME := Color(0.957, 0.922, 0.851)

var _ativo := false
var _tipo := ""
var _tempo_restante := 0.0
var _tempo_total := 8.0
var _audio: Node
var _rng := RandomNumberGenerator.new()

# UI interna no topo da caixa
var _lbl_dica: Label
var _lbl_tempo: Label
var _lbl_feedback: Label
var _tween_fb: Tween
var _overlay_lanterna: ColorRect
var _mat_lanterna: ShaderMaterial

# Cursor interno (compartilhado entre Lanterna e Procedimento Final)
var _pos_cursor := Vector2(275.0, 150.0)
var _usando_mouse := false

# Estado: Lanterna Clinica
var _alvos_lanterna: Array[Dictionary] = []
var _alvos_moveis := false
var _raio_luz := 76.0

# Estado: Ritmo ECG
var _ecg_x := 0.0
var _ecg_vel := 280.0
var _ecg_acertos := 0
var _ecg_batidas := 0
var _ecg_max_batidas := 4
var _ecg_ja_tentou_batida := false
var _ecg_flash := 0.0

# Estado: Procedimento Final
var _passos_proc: Array[Dictionary] = []
var _passo_atual := 0
var _rastro: Array[Vector2] = []
var _particulas: Array[Dictionary] = []


func _ready() -> void:
	_rng.randomize()
	_audio = get_node_or_null("/root/GerenciadorAudio")
	visible = false
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_construir_camadas()


func _construir_camadas() -> void:
	# Overlay escuro com cone de luz radial (usado so na Lanterna Clinica).
	_overlay_lanterna = ColorRect.new()
	_overlay_lanterna.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_lanterna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_lanterna.visible = false
	_mat_lanterna = ShaderMaterial.new()
	_mat_lanterna.shader = SHADER_LANTERNA
	_overlay_lanterna.material = _mat_lanterna
	add_child(_overlay_lanterna)

	# Cabecalho compacto dentro da caixa.
	_lbl_dica = Label.new()
	_lbl_dica.position = Vector2(14, 10)
	_lbl_dica.size = Vector2(440, 22)
	_lbl_dica.add_theme_font_override("font", FONTE)
	_lbl_dica.add_theme_font_size_override("font_size", 9)
	_lbl_dica.add_theme_color_override("font_color", COR_OURO)
	_lbl_dica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl_dica)

	_lbl_tempo = Label.new()
	_lbl_tempo.position = Vector2(456, 10)
	_lbl_tempo.size = Vector2(80, 22)
	_lbl_tempo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_tempo.add_theme_font_override("font", FONTE)
	_lbl_tempo.add_theme_font_size_override("font_size", 10)
	_lbl_tempo.add_theme_color_override("font_color", COR_CREME)
	_lbl_tempo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl_tempo)

	_lbl_feedback = Label.new()
	_lbl_feedback.position = Vector2(30, 256)
	_lbl_feedback.size = Vector2(490, 28)
	_lbl_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_feedback.add_theme_font_override("font", FONTE)
	_lbl_feedback.add_theme_font_size_override("font_size", 11)
	_lbl_feedback.add_theme_color_override("font_color", COR_MENTA)
	_lbl_feedback.modulate.a = 0.0
	_lbl_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl_feedback)


func iniciar(tipo: String, config := {}) -> void:
	_tipo = tipo
	_ativo = true
	_usando_mouse = false
	_pos_cursor = size * 0.5
	_particulas.clear()
	_rastro.clear()
	_overlay_lanterna.visible = false
	_lbl_feedback.modulate.a = 0.0
	visible = true

	var assistido := _modo_assistido()

	match _tipo:
		"lanterna_clinica":
			_tempo_total = 11.5 if assistido else 9.5
			_tempo_restante = _tempo_total
			_alvos_moveis = bool(config.get("moveis", false))
			_raio_luz = 92.0 if assistido else 74.0
			_overlay_lanterna.visible = true
			_lbl_dica.text = "LANTERNA · Ilumine os 3 focos escondidos!"
			_montar_alvos_lanterna()
		"ritmo_ecg":
			_tempo_total = 9.0
			_tempo_restante = _tempo_total
			_ecg_x = 24.0
			_ecg_vel = 235.0 if assistido else 295.0
			_ecg_acertos = 0
			_ecg_batidas = 0
			_ecg_max_batidas = 4
			_ecg_ja_tentou_batida = false
			_ecg_flash = 0.0
			_lbl_dica.text = "ESTETOSCÓPIO · Aperte ESPAÇO/CLIQUE no pico!"
		"procedimento_final":
			_tempo_total = 9.5 if assistido else 7.5
			_tempo_restante = _tempo_total
			_passo_atual = 0
			_lbl_dica.text = "TRATAMENTO · Siga os pontos 1 → 2 → 3 → 4!"
			_montar_passos_procedimento()
		_:
			_encerrar(true, {})
			return

	queue_redraw()


func cancelar() -> void:
	_ativo = false
	visible = false
	_overlay_lanterna.visible = false


func _montar_alvos_lanterna() -> void:
	_alvos_lanterna.clear()
	var faixas := [
		Rect2(75, 65, 130, 170),
		Rect2(215, 65, 120, 170),
		Rect2(355, 65, 130, 170),
	]
	for i in range(3):
		var r: Rect2 = faixas[i]
		var pos := Vector2(
			_rng.randf_range(r.position.x, r.end.x),
			_rng.randf_range(r.position.y, r.end.y)
		)
		var ang := _rng.randf() * TAU
		_alvos_lanterna.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * (38.0 if _alvos_moveis else 0.0),
			"progresso": 0.0,
			"encontrado": false,
		})


func _montar_passos_procedimento() -> void:
	_passos_proc.clear()
	var nomes := ["LIMPAR", "TRATAR", "PROTEGER", "ALTA!"]
	var posicoes := [
		Vector2(96.0, 210.0),
		Vector2(215.0, 102.0),
		Vector2(345.0, 206.0),
		Vector2(458.0, 118.0),
	]
	for i in range(nomes.size()):
		_passos_proc.append({
			"pos": posicoes[i],
			"rotulo": nomes[i],
			"feito": false,
		})


# ------------------------------------------------------------------ entrada e loop

func _gui_input(evento: InputEvent) -> void:
	if not _ativo:
		return
	if evento is InputEventMouseMotion:
		_usando_mouse = true
		_pos_cursor = evento.position.clamp(Vector2(16, 40), size - Vector2(16, 16))
	elif evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT:
		if _tipo == "ritmo_ecg":
			_tentar_batida_ecg()
			accept_event()


func _unhandled_input(evento: InputEvent) -> void:
	if not _ativo:
		return
	if _tipo == "ritmo_ecg":
		if evento.is_action_pressed("ui_accept") or _eh_tecla(evento, KEY_SPACE):
			_tentar_batida_ecg()
			get_viewport().set_input_as_handled()


func _eh_tecla(evento: InputEvent, tecla: Key) -> bool:
	return evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == tecla


func _process(delta: float) -> void:
	if not _ativo:
		return

	var passo := minf(delta, 0.05)
	_tempo_restante = maxf(_tempo_restante - passo, 0.0)
	_lbl_tempo.text = "%0.1fs" % _tempo_restante

	_atualizar_particulas(passo)

	match _tipo:
		"lanterna_clinica":
			_processar_lanterna(passo)
		"ritmo_ecg":
			_processar_ecg(passo)
		"procedimento_final":
			_processar_procedimento(passo)

	queue_redraw()


func _mover_cursor_teclado(passo: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dir == Vector2.ZERO:
		var x := float(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)))
		var y := float(int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
		dir = Vector2(x, y).normalized()
	if dir != Vector2.ZERO:
		_usando_mouse = false
		_pos_cursor += dir * 280.0 * passo
		_pos_cursor = _pos_cursor.clamp(Vector2(18, 42), size - Vector2(18, 18))


# ------------------------------------------------------------------ 1) Lanterna Clinica

func _processar_lanterna(passo: float) -> void:
	_mover_cursor_teclado(passo)

	var uv := Vector2(_pos_cursor.x / maxf(size.x, 1.0), _pos_cursor.y / maxf(size.y, 1.0))
	_mat_lanterna.set_shader_parameter("foco_uv", uv)
	_mat_lanterna.set_shader_parameter("raio_uv", _raio_luz / maxf(size.y, 1.0))
	_mat_lanterna.set_shader_parameter("proporcao", size.x / maxf(size.y, 1.0))

	var velocidade_scan := 1.75 if _modo_assistido() else 1.25
	var encontrados := 0
	for alvo in _alvos_lanterna:
		if bool(alvo["encontrado"]):
			encontrados += 1
			continue

		if _alvos_moveis:
			var p: Vector2 = alvo["pos"]
			var v: Vector2 = alvo["vel"]
			p += v * passo
			if p.x < 40.0 or p.x > size.x - 40.0:
				v.x = -v.x
			if p.y < 58.0 or p.y > size.y - 38.0:
				v.y = -v.y
			alvo["pos"] = p.clamp(Vector2(40, 58), size - Vector2(40, 38))
			alvo["vel"] = v

		var dist := _pos_cursor.distance_to(alvo["pos"])
		if dist <= _raio_luz * 0.72:
			alvo["progresso"] = minf(float(alvo["progresso"]) + passo * velocidade_scan, 1.0)
			if float(alvo["progresso"]) >= 1.0:
				alvo["encontrado"] = true
				encontrados += 1
				_gerar_particulas(alvo["pos"], COR_OURO, 10)
				_tocar("bonus")
				_feedback("FOCO IDENTIFICADO! (%d/3)" % encontrados, COR_OURO)
		else:
			alvo["progresso"] = maxf(float(alvo["progresso"]) - passo * 0.4, 0.0)

	if encontrados >= _alvos_lanterna.size():
		_encerrar(true, {"progresso": 5, "estresse": -1, "mensagem": "Exame preciso com a lanterna!"})
	elif _tempo_restante <= 0.0:
		_encerrar(encontrados >= 2, {"estresse": -1 if encontrados >= 2 else 0})


# ------------------------------------------------------------------ 2) Ritmo ECG

func _processar_ecg(passo: float) -> void:
	_ecg_flash = maxf(_ecg_flash - passo * 3.0, 0.0)
	_ecg_x += _ecg_vel * passo

	if _ecg_x > size.x - 24.0:
		_ecg_x = 24.0
		_ecg_batidas += 1
		_ecg_ja_tentou_batida = false
		if _ecg_batidas >= _ecg_max_batidas:
			var sucesso := _ecg_acertos >= 2
			_encerrar(sucesso, {
				"estresse": -1 if sucesso else 0,
				"vinculo": 1 if _ecg_acertos >= 3 else 0,
			})
			return

	if _tempo_restante <= 0.0:
		var sucesso := _ecg_acertos >= 2
		_encerrar(sucesso, {"estresse": -1 if sucesso else 0})


func _tentar_batida_ecg() -> void:
	if _ecg_ja_tentou_batida:
		return
	_ecg_ja_tentou_batida = true

	var centro_x := size.x * 0.5
	var tolerancia := 58.0 if _modo_assistido() else 44.0
	var dist := absf(_ecg_x - centro_x)
	if dist <= tolerancia:
		_ecg_acertos += 1
		_ecg_flash = 1.0
		_gerar_particulas(Vector2(centro_x, size.y * 0.52), COR_MENTA, 12)
		_tocar("bip_ecg")
		var texto_fb := "PERFEITO! (%d/%d)" % [_ecg_acertos, _ecg_max_batidas] if dist <= tolerancia * 0.45 else "NO RITMO! (%d/%d)" % [_ecg_acertos, _ecg_max_batidas]
		_feedback(texto_fb, COR_MENTA)
	else:
		_tocar("clique")
		_feedback("FORA DO PICO...", COR_ALERTA)


# ------------------------------------------------------------------ 5) Procedimento Final

func _processar_procedimento(passo: float) -> void:
	_mover_cursor_teclado(passo)
	if _rastro.is_empty() or _rastro[_rastro.size() - 1].distance_to(_pos_cursor) > 5.0:
		_rastro.append(_pos_cursor)
		if _rastro.size() > 26:
			_rastro.pop_front()

	if _passo_atual < _passos_proc.size():
		var alvo: Dictionary = _passos_proc[_passo_atual]
		var raio_alvo := 38.0 if _modo_assistido() else 30.0
		if _pos_cursor.distance_to(alvo["pos"]) <= raio_alvo:
			alvo["feito"] = true
			_gerar_particulas(alvo["pos"], COR_OURO, 14)
			_passo_atual += 1
			if _passo_atual >= _passos_proc.size():
				_tocar("carimbo")
				_feedback("ALTA CARIMBADA COM PRECISÃO!", COR_OURO)
				_encerrar(true, {"vinculo": 1})
				return
			else:
				_tocar("bonus")
				_feedback("PASSO %d/%d CONCLUÍDO!" % [_passo_atual, _passos_proc.size()], COR_MENTA)

	if _tempo_restante <= 0.0:
		_encerrar(true, {})


# ------------------------------------------------------------------ desenho

func _draw() -> void:
	if not _ativo:
		return

	match _tipo:
		"lanterna_clinica":
			_desenhar_lanterna()
		"ritmo_ecg":
			_desenhar_ecg()
		"procedimento_final":
			_desenhar_procedimento()

	# Particulas pixel-art
	for pt in _particulas:
		var c: Color = pt["cor"]
		c.a = clampf(float(pt["vida"]), 0.0, 1.0)
		draw_rect(Rect2(pt["pos"] - Vector2(2, 2), Vector2(4, 4)), c)


func _desenhar_lanterna() -> void:
	# Desenha os focos clinicos (so visiveis dentro do raio da lanterna!).
	for alvo in _alvos_lanterna:
		var p: Vector2 = alvo["pos"]
		var feito: bool = alvo["encontrado"]
		var dist := _pos_cursor.distance_to(p)
		if not feito and dist > _raio_luz * 1.05:
			continue

		var vis := 1.0 if feito else clampf(1.0 - dist / (_raio_luz * 1.05), 0.15, 1.0)
		var cor_alvo := COR_MENTA if feito else Color(COR_ALERTA.r, COR_ALERTA.g, COR_ALERTA.b, vis)
		draw_circle(p, 11.0, Color(0.16, 0.14, 0.12, vis))
		draw_circle(p, 8.0, cor_alvo)
		if _alvos_moveis and not feito:
			# Pinguinhos escuros simbolizando carrapatos
			draw_circle(p + Vector2(-4, -3), 2.5, Color(0.18, 0.12, 0.1, vis))
			draw_circle(p + Vector2(4, 2), 2.5, Color(0.18, 0.12, 0.1, vis))

		var prog := float(alvo["progresso"])
		if prog > 0.0 and not feito:
			draw_arc(p, 18.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 24, COR_OURO, 3.0)
		elif feito:
			draw_arc(p, 16.0, 0.0, TAU, 24, COR_MENTA, 2.5)

	# Mira sutil da lanterna
	draw_arc(_pos_cursor, 10.0, 0.0, TAU, 20, Color(COR_OURO, 0.75), 1.5)


func _desenhar_ecg() -> void:
	var cy := size.y * 0.52
	var cx := size.x * 0.5
	var tol := 58.0 if _modo_assistido() else 44.0

	# Faixa alvo central
	draw_rect(Rect2(cx - tol, 52.0, tol * 2.0, size.y - 104.0), Color(COR_MENTA.r, COR_MENTA.g, COR_MENTA.b, 0.14 + _ecg_flash * 0.25))
	draw_line(Vector2(cx - tol, 52.0), Vector2(cx - tol, size.y - 52.0), Color(COR_MENTA, 0.45), 2.0)
	draw_line(Vector2(cx + tol, 52.0), Vector2(cx + tol, size.y - 52.0), Color(COR_MENTA, 0.45), 2.0)

	# Linha base do ECG com complexo QRS no centro
	var pts := PackedVector2Array([
		Vector2(24, cy),
		Vector2(cx - 56, cy),
		Vector2(cx - 38, cy - 16),
		Vector2(cx - 24, cy),
		Vector2(cx - 12, cy + 16),
		Vector2(cx, cy - 64),
		Vector2(cx + 14, cy + 44),
		Vector2(cx + 28, cy),
		Vector2(cx + 50, cy - 14),
		Vector2(cx + 68, cy),
		Vector2(size.x - 24, cy),
	])
	draw_polyline(pts, Color(COR_MENTA, 0.28), 6.0, true)
	draw_polyline(pts, COR_MENTA, 2.5, true)

	# Cursor luminoso percorrendo o ECG
	var y_cursor := _altura_ecg(_ecg_x, pts)
	draw_circle(Vector2(_ecg_x, y_cursor), 14.0, Color(COR_OURO, 0.28))
	draw_circle(Vector2(_ecg_x, y_cursor), 6.5, Color(1, 1, 1, 0.95))

	# Indicador de batidas acertadas
	for i in range(_ecg_max_batidas):
		var bx := cx - 45.0 + float(i) * 30.0
		var cor_dot := COR_MENTA if i < _ecg_acertos else Color(0.4, 0.45, 0.5, 0.5)
		draw_circle(Vector2(bx, 68.0), 6.0, cor_dot)


func _altura_ecg(x: float, pts: PackedVector2Array) -> float:
	for i in range(1, pts.size()):
		if x <= pts[i].x:
			var seg := maxf(pts[i].x - pts[i - 1].x, 0.001)
			var t := clampf((x - pts[i - 1].x) / seg, 0.0, 1.0)
			return lerpf(pts[i - 1].y, pts[i].y, t)
	return size.y * 0.52


func _desenhar_procedimento() -> void:
	# Linhas conectoras entre os 4 passos
	for i in range(_passos_proc.size() - 1):
		var a: Vector2 = _passos_proc[i]["pos"]
		var b: Vector2 = _passos_proc[i + 1]["pos"]
		var concluido_seg := i < _passo_atual
		draw_line(a, b, COR_OURO if concluido_seg else Color(0.6, 0.55, 0.45, 0.45), 3.0 if concluido_seg else 2.0)

	# Rastro luminoso do cursor
	if _rastro.size() >= 2:
		draw_polyline(PackedVector2Array(_rastro), Color(COR_OURO, 0.6), 3.0, true)

	# Checkpoints 1..4
	for i in range(_passos_proc.size()):
		var item: Dictionary = _passos_proc[i]
		var p: Vector2 = item["pos"]
		var feito: bool = item["feito"]
		var atual := i == _passo_atual
		var cor := COR_MENTA if feito else (COR_OURO if atual else Color(0.55, 0.52, 0.48, 0.8))
		var raio := 22.0 if atual else 18.0
		if atual:
			draw_circle(p, raio + 8.0, Color(COR_OURO, 0.22))
		draw_circle(p, raio, Color(0.06, 0.07, 0.1, 0.95))
		draw_arc(p, raio, 0.0, TAU, 24, cor, 3.0)
		draw_string(FONTE, p + Vector2(-5, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cor)
		draw_string(FONTE, p + Vector2(-42, 36), String(item["rotulo"]), HORIZONTAL_ALIGNMENT_CENTER, 84, 8, cor)

	# Cursor dourado
	draw_circle(_pos_cursor, 9.0, Color(COR_OURO, 0.35))
	draw_circle(_pos_cursor, 5.0, Color(1, 1, 1, 0.95))


# ------------------------------------------------------------------ utilitarios

func _gerar_particulas(origem: Vector2, cor: Color, qtd: int) -> void:
	for _i in range(qtd):
		var ang := _rng.randf() * TAU
		var vel := _rng.randf_range(40.0, 120.0)
		_particulas.append({
			"pos": origem,
			"vel": Vector2(cos(ang), sin(ang)) * vel,
			"vida": 0.65,
			"cor": cor,
		})


func _atualizar_particulas(passo: float) -> void:
	for i in range(_particulas.size() - 1, -1, -1):
		var pt: Dictionary = _particulas[i]
		pt["pos"] = pt["pos"] + pt["vel"] * passo
		pt["vida"] = float(pt["vida"]) - passo * 1.4
		if float(pt["vida"]) <= 0.0:
			_particulas.remove_at(i)


func _feedback(msg: String, cor: Color) -> void:
	_lbl_feedback.text = msg
	_lbl_feedback.add_theme_color_override("font_color", cor)
	_lbl_feedback.modulate.a = 1.0
	if _tween_fb != null and _tween_fb.is_valid():
		_tween_fb.kill()
	_tween_fb = create_tween()
	_tween_fb.tween_interval(0.9)
	_tween_fb.tween_property(_lbl_feedback, "modulate:a", 0.0, 0.35)


func _encerrar(sucesso: bool, bonus: Dictionary) -> void:
	if not _ativo:
		return
	_ativo = false
	_overlay_lanterna.visible = false
	await get_tree().create_timer(0.45).timeout
	if not is_inside_tree():
		return
	visible = false
	concluido.emit(sucesso, bonus)


func _modo_assistido() -> bool:
	var cfg := get_node_or_null("/root/GerenciadorConfiguracoes")
	if cfg == null:
		return false
	var val: Variant = cfg.call("config_get", "acessibilidade.modo_assistido")
	return val is bool and val


func _tocar(nome: String) -> void:
	if _audio != null and _audio.has_method(nome):
		_audio.call(nome)
