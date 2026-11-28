extends Node
## Benchmark de juego: varias situaciones reales (caminar, volar con la bandada llena, cruzar la ciudad,
## vista aérea, noche con tormenta y adentro de las salas). Por cada una imprime el cuadro típico y los
## peores (p99, p99.9, el máximo), cuántos cuadros se pasan de 6,94 ms (144 FPS) y de 16,7 ms (60 FPS),
## cuánto es de procesador y de placa, y los dibujos.
##
##   godot --path . res://tests/bench_juego.tscn --disable-vsync --resolution 2560x1440 -- [calidad=0|1|2]
##       [comic=0|1] [bandada=N] [solo=caminando,bandada,...] [escala=1.0] [fps=144] [gpu]

var _calidad := 2
var _comic := true
var _bandada := 60
var _solo: PackedStringArray = []
var _escala := 0.0
var _tiempos_gpu := false   ## Medir lo que tarda el motor en dibujar (distorsiona la medición)
var _fps := 0          ## Tope de FPS (0 = sin tope)
var _main: Node
var _jugador: PalomaJugador
var _vp: RID
var _t_fis := 0      ## us gastados en los scripts de física de este cuadro
var _t_proc := 0     ## us gastados en los scripts de cada cuadro
var _marca := 0


## Dos de estos, uno que corre primero y otro último, miden cuánto tardan todos los scripts del medio.
class Sonda extends Node:
	var banco: Node
	var final := false

	func _physics_process(_d: float) -> void:
		if final:
			banco._t_fis += Time.get_ticks_usec() - banco._marca
		else:
			banco._marca = Time.get_ticks_usec()

	func _process(_d: float) -> void:
		if final:
			banco._t_proc += Time.get_ticks_usec() - banco._marca
		else:
			banco._marca = Time.get_ticks_usec()


func _ready() -> void:
	for final in [false, true]:
		var s := Sonda.new()
		s.banco = self
		s.final = final
		s.process_priority = 1000000 if final else -1000000
		s.process_physics_priority = s.process_priority
		add_child(s)
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("calidad="):
			_calidad = int(v)
		elif a.begins_with("comic="):
			_comic = v != "0"
		elif a.begins_with("bandada="):
			_bandada = int(v)
		elif a.begins_with("solo="):
			_solo = v.split(",")
		elif a == "gpu":
			_tiempos_gpu = true
		elif a.begins_with("fps="):
			_fps = int(v)
		elif a.begins_with("escala="):
			_escala = float(v)
	Ajustes.calidad = _calidad
	Ajustes.calidad_manual = true     # Que el ajuste automático no cambie nada en medio de la medición
	Ajustes.estilo_comic = _comic
	Ajustes.estilo_pixel = false
	Ajustes.filtro = -1
	if not OS.has_feature("web"):
		Ajustes.resolucion = Vector2i.ZERO
		Engine.max_fps = _fps
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameState.guardado_habilitado = false
	# El mismo mapa y el mismo azar en cada corrida: si no, dos mediciones no se pueden comparar
	seed(1234)
	OS.set_environment("PALOMA_SEMILLA", "7")
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	if OS.has_feature("web"):
		PantallaCarga.ocultar_web()
	for i in 20:
		await get_tree().process_frame
	Ajustes._aplicar_graficos()
	if not OS.has_feature("web"):
		Ajustes._aplicar_resolucion()
	if _escala > 0.0:
		get_viewport().scaling_3d_scale = _escala
	EstiloComic.aplicar()
	Filtros.aplicar()
	_vp = get_viewport().get_viewport_rid()
	# Ojo: pedir los tiempos de dibujado frena la placa en cada cuadro (en la web, ~10 ms): sólo a pedido
	if _tiempos_gpu:
		RenderingServer.viewport_set_measure_render_time(_vp, true)
	_jugador = GameState.jugador
	_jugador.camara.camara.current = true
	# Los shaders de toda la ciudad, como en el menú del juego
	var pre := PrecalentarShaders.new()
	add_child(pre)
	pre.precalentar(_jugador, _jugador.camara.camara)
	await pre.terminado
	for i in 120:
		await get_tree().process_frame
	var tam := DisplayServer.window_get_size()
	print("BJ config calidad=%d comic=%s ventana=%dx%d escala3d=%.2f fisica=%dHz" % [Ajustes.calidad, Ajustes.estilo_comic,
		tam.x, tam.y, get_viewport().scaling_3d_scale, Engine.physics_ticks_per_second])

	if _toca("caminando"):
		await _caminando()
	(_main.get_node("Bandada") as Bandada).restaurar(_bandada)
	for i in 240:
		await get_tree().process_frame
	if _toca("bandada"):
		await _volar("bandada", 12.0, func(t: float) -> Vector3:
			return Vector3(cos(t * 0.5) * 30.0, 9.0, sin(t * 0.5) * 20.0))
	if _toca("recorrido"):
		await _volar("recorrido", 30.0, _punto_recorrido)
	if _toca("aerea"):
		await _volar("aerea", 10.0, func(t: float) -> Vector3:
			return Vector3(cos(t * 0.3) * 70.0, 45.0, sin(t * 0.3) * 50.0))
	if _toca("tormenta"):
		var cielo := (get_tree().get_first_node_in_group("sol") as Node).get_parent() as Cielo
		cielo.forzar_clima(Cielo.Clima.TORMENTA, true)
		GameState.hora_dia = 22.0
		for i in 120:
			await get_tree().process_frame
		await _volar("tormenta", 12.0, func(t: float) -> Vector3:
			return Vector3(cos(t * 0.5) * 30.0, 8.0, sin(t * 0.5) * 22.0))
		GameState.hora_dia = Config.HORA_INICIO
		cielo.forzar_clima(0, true)
	if _toca("interiores"):
		await _interiores()
	print("BJ FIN")
	if not OS.has_feature("web"):
		get_tree().quit()


func _toca(nombre: String) -> bool:
	return _solo.is_empty() or nombre in _solo


func _process(_delta: float) -> void:
	GameState.invulnerable = 1.0e9   # Que nadie atrape a la paloma mientras se mide


func _caminando() -> void:
	_jugador.controlable = true
	_jugador.global_position = Vector3(-30, 0.3, 6)
	_jugador.reset_physics_interpolation()
	_jugador.camara.yaw = -PI / 2.0
	_jugador.camara.reubicar()
	for i in 60:
		await get_tree().process_frame
	Input.action_press("mover_adelante")
	await _medir("caminando", 10.0, func(t: float) -> void:
		_jugador.camara.yaw = -PI / 2.0 + sin(t * 0.7) * 1.2)
	Input.action_release("mover_adelante")


## Vuela la paloma por la trayectoria "camino" (segundos -> posición), con la cámara del juego detrás.
func _volar(nombre: String, segundos: float, camino: Callable) -> void:
	_jugador.set_physics_process(false)
	_jugador.estado = PalomaJugador.Estado.AIRE
	_poner(camino, 0.0)
	_jugador.reset_physics_interpolation()
	_jugador.camara.reubicar()
	for i in 90:
		await get_tree().process_frame
	await _medir(nombre, segundos, func(t: float) -> void: _poner(camino, t))
	_jugador.set_physics_process(true)


func _poner(camino: Callable, t: float) -> void:
	var p: Vector3 = camino.call(t)
	var v: Vector3 = (camino.call(t + 0.1) - p) / 0.1
	_jugador.global_position = p
	_jugador.velocity = v
	if Vector2(v.x, v.z).length() > 0.5:
		_jugador.camara.yaw = atan2(-v.x, -v.z)
		_jugador.camara.pitch = -0.3


## Serpentina por toda la ciudad a 22 m/s, alternando alto y bajo.
func _punto_recorrido(t: float) -> Vector3:
	var largo := 300.0
	var d := t * 22.0
	var pasada := int(d / largo)
	var k := fmod(d, largo) / largo
	if pasada % 2 == 1:
		k = 1.0 - k
	return Vector3(lerpf(-150.0, 150.0, k), 22.0 if pasada % 2 == 0 else 14.0, -60.0 + pasada * 55.0)


func _interiores() -> void:
	var salas := get_tree().get_nodes_in_group("casa_enterable")
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	_jugador.set_physics_process(false)
	var elegidas := []
	for i in 6:
		if not salas.is_empty():
			elegidas.append(salas[(i * salas.size()) / 6])
	await _medir("interiores", elegidas.size() * 2.0, func(t: float) -> void:
		var c := elegidas[mini(int(t / 2.0), elegidas.size() - 1)] as Node3D
		_jugador.global_position = c.global_transform * Vector3(0, 2.0, 0)
		var a := fmod(t, 2.0) * 0.8 - 0.8
		cam.global_position = c.global_transform * Vector3(sin(a) * 2.0, 2.6, cos(a) * 3.0)
		cam.look_at(c.global_transform * Vector3(0, 1.4, -1.0)))
	_jugador.set_physics_process(true)
	cam.queue_free()
	_jugador.camara.camara.current = true


func _medir(nombre: String, segundos: float, paso: Callable) -> void:
	var dts := PackedFloat64Array()
	var cuando := []
	var cpu := 0.0
	var gpu := 0.0
	var proc := 0.0
	var fis := 0.0
	var dibujos := 0.0
	var prim := 0.0
	var partes: Array = []    # [dt, física de scripts, cuadro de scripts, render CPU, pasos]
	await get_tree().process_frame
	_t_fis = 0
	_t_proc = 0
	var pasos_antes := Engine.get_physics_frames()
	var t0 := Time.get_ticks_usec()
	var antes := t0
	while true:
		paso.call((antes - t0) / 1.0e6)
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		var d := (ahora - antes) / 1000.0
		antes = ahora
		dts.append(d)
		if d > 6.94:
			cuando.append([d, (ahora - t0) / 1.0e6])
		var r_cpu := RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()
		cpu += r_cpu
		var pasos := Engine.get_physics_frames()
		partes.append([d, _t_fis / 1000.0, _t_proc / 1000.0, r_cpu, pasos - pasos_antes])
		pasos_antes = pasos
		_t_fis = 0
		_t_proc = 0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		dibujos += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if ahora - t0 >= segundos * 1.0e6:
			break
	var n := dts.size()
	var total := (antes - t0) / 1000.0
	var sobre144 := 0
	var sobre60 := 0
	var perdidos := 0    # Con tope: cuadros que llegan 1 ms o más tarde de lo que toca
	for d in dts:
		if _fps > 0 and d > 1000.0 / _fps + 1.0:
			perdidos += 1
		if d > 6.94:
			sobre144 += 1
		if d > 16.7:
			sobre60 += 1
	dts.sort()
	print("BJ %-10s fps=%d p50=%.2f p95=%.2f p99=%.2f p999=%.2f max=%.1f >6.9ms=%.2f%% >16.7ms=%.2f%% | render_cpu=%.2f gpu=%.2f proc=%.2f fis=%.2f | draws=%d prim=%dk" % [
		nombre, roundi(1000.0 * n / total), dts[n / 2], dts[int(n * 0.95)], dts[int(n * 0.99)], dts[int(n * 0.999)], dts[n - 1],
		100.0 * sobre144 / n, 100.0 * sobre60 / n, cpu / n, gpu / n, proc / n, fis / n, roundi(dibujos / n), roundi(prim / n / 1000.0)])
	# De qué están hechos los cuadros típicos y el 2 % más lento
	partes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for grupo: Array in [["tipico", partes.slice(n * 2 / 5, n * 3 / 5)], ["lento2%", partes.slice(n * 49 / 50)]]:
		var m := [0.0, 0.0, 0.0, 0.0, 0.0]
		var lista: Array = grupo[1]
		for p: Array in lista:
			for k in 5:
				m[k] += float(p[k]) / maxi(lista.size(), 1)
		print("BJ %-10s %-7s %.2f ms = fisica %.2f + scripts %.2f + render %.2f + resto %.2f (pasos %.2f)" % [nombre, grupo[0],
			m[0], m[1], m[2], m[3], m[0] - m[1] - m[2] - m[3], m[4]])
	if _fps > 0:
		print("BJ %-10s con tope de %d: tarde %.2f%% de los cuadros" % [nombre, _fps, 100.0 * perdidos / n])
	cuando.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var s := ""
	for c: Array in cuando.slice(0, 8):
		s += "%.1fms@%.1fs " % [c[0], c[1]]
	if s != "":
		print("BJ %-10s peores: %s" % [nombre, s])
