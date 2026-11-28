extends Node
## Busca tirones (cuadros lentos) la primera vez que pasa algo, después del precalentado de la carga:
## entrar a cada sala, llevar cada comida en el pico, cada baile y gesto, y golpear y romper objetos.
## Con el renderer Compatibility cada material nuevo se compila la primera vez que se dibuja: si algo
## no estaba en el precalentado, acá aparece como un cuadro de decenas de milisegundos.
## Con ventana (no headless). Para medir "en frío", borrar antes user://shader_cache. Con "quieta" sólo
## se queda parada 80 s (para separar los tirones de la partida de los de las cosas nuevas).
##
##   godot --path . res://tests/tirones.tscn -- [umbral=40] [quieta]

var _umbral := 40.0          ## ms: un cuadro más lento que esto es un tirón
var _main: Node
var _jugador: PalomaJugador
var _cam: Camera3D
var _t_ant := 0
var _peor := 0.0
var _tirones := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("umbral="):
			_umbral = float(a.get_slice("=", 1))
	GameState.guardado_habilitado = false
	seed(1234)
	OS.set_environment("PALOMA_SEMILLA", "7")
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	for i in 20:
		await get_tree().process_frame
	_jugador = GameState.jugador
	_jugador.camara.camara.current = true
	var t0 := Time.get_ticks_msec()
	var pre := PrecalentarShaders.new()
	add_child(pre)
	pre.precalentar(_jugador, _jugador.camara.camara)
	await pre.terminado
	print("TI precalentado: %d ms" % (Time.get_ticks_msec() - t0))
	for i in 60:
		await get_tree().process_frame
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true
	_jugador.set_physics_process(false)

	if "quieta" in OS.get_cmdline_user_args():
		await _medir("quieta 80 s", 4800)
		get_tree().quit()
		return
	await _salas()
	await _cargas()
	await _bailes()
	await _golpes()
	print("TI FIN tirones=%d peor=%.1f ms" % [_tirones, _peor])
	get_tree().quit()


## Cuadros lentos mientras corre "paso" durante "cuadros" cuadros.
func _medir(nombre: String, cuadros: int, paso := Callable()) -> void:
	var peor := 0.0
	_t_ant = Time.get_ticks_usec()
	for i in cuadros:
		if paso.is_valid():
			paso.call(i)
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		var ms := (ahora - _t_ant) / 1000.0
		_t_ant = ahora
		peor = maxf(peor, ms)
	_peor = maxf(_peor, peor)
	if peor > _umbral:
		_tirones += 1
		print("TI TIRON %-40s %.1f ms  (t=%.1f s)" % [nombre, peor, Time.get_ticks_msec() / 1000.0])


func _salas() -> void:
	var salas := get_tree().get_nodes_in_group("casa_enterable")
	print("TI salas: %d" % salas.size())
	for n in salas:
		var c := n as CasaEnterable
		_jugador.global_position = c.global_transform * Vector3(0, 0.5, 0)
		await _medir("sala %s (%s)" % [c.nombre, c.tema], 20, func(i: int) -> void:
			var a := i * 0.4
			_cam.global_position = c.global_transform * Vector3(sin(a * 0.3) * 1.5, 2.2, 1.5)
			_cam.look_at(c.global_transform * Vector3(0, 0.8, -1.0)))


func _delante(d := 1.2) -> void:
	_jugador.global_position = Vector3(0, 0.2, 0)
	_cam.global_position = _jugador.global_position + Vector3(0, 0.6, d)
	_cam.look_at(_jugador.global_position + Vector3.UP * 0.2)


func _cargas() -> void:
	_delante()
	for tipo in ["medialuna", "papa", "factura", "asado", ""]:
		GameState.set_carga(tipo)
		await _medir("carga %s" % tipo, 10)
	for tipo in ["miga", "medialuna", "papa", "factura", "choripan"]:
		Comida.soltar(_main, tipo, _jugador.global_position + Vector3(0.4, 0, 0.3), 3.0)
		await _medir("comida suelta %s" % tipo, 10)


func _bailes() -> void:
	_delante(1.6)
	_jugador.set_physics_process(true)
	for b: StringName in Coreografia.ORDEN + [Coreografia.BANO, Coreografia.FINAL]:
		_jugador.modelo.bailar(b)
		await _medir("baile %s" % b, 20)
		_jugador.modelo.dejar_de_bailar()
	_jugador.modelo.picotear()
	await _medir("picotear", 20)
	_jugador.modelo.arrullar()
	await _medir("arrullar", 20)
	_jugador.arrullar()
	await _medir("arrullo (anillo)", 30)
	_jugador.aletazo()
	await _medir("aletazo", 20)
	_jugador.despegar()
	await _medir("despegar", 30)
	_jugador.set_physics_process(false)


func _golpes() -> void:
	var vistos := {}
	for n in get_tree().get_nodes_in_group("golpeables"):
		var g := n as Golpeable
		if g == null or vistos.has(g.tipo):
			continue
		vistos[g.tipo] = true
		_jugador.global_position = g.global_position + Vector3(0, 0, 1.0)
		_cam.global_position = g.global_position + Vector3(0, 0.8, 1.4)
		_cam.look_at(g.global_position)
		await _medir("acercarse a %s" % g.tipo, 20)
		g.golpear(Vector3.FORWARD)
		await _medir("golpear %s" % g.tipo, 20)
		g.romper()
		await _medir("romper %s" % g.tipo, 20)
	print("TI tipos golpeables: %s" % [vistos.keys()])
