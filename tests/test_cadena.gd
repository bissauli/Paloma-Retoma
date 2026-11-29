extends Node
## Prueba automática de la historia completa en la ciudad de verdad (headless):
## godot --headless --path . res://tests/test_cadena.tscn
## Doña Rosa -> Tío Ruffus -> Don Remate -> balcón, hablando con cada uno con las opciones del
## diálogo, con el asado perdido en el camino y el choripán levantado de su carrito.

var fallas := 0
var j: PalomaJugador
var main: Node


func _ready() -> void:
	Ajustes.ARCHIVO = "user://prueba_cadena.cfg"
	GameState.guardado_habilitado = false
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 20:
		await get_tree().physics_frame
	j = GameState.jugador
	GameState.tutorial_hecho = true
	Misiones.desde_dict({})
	GameState.actualizar_objetivo()
	var bandada := main.get_node("Bandada") as Bandada

	_check("la historia empieza por Doña Rosa", Misiones.actual() == "migas_rosa" and _apunta(&"npc_dona_rosa"))
	_check("Ruffus y Remate todavía no ofrecen nada", Misiones.marcador("tio_ruffus") == ""
		and Misiones.marcador("don_remate") == "" and CatalogoDialogos.elegir("tio_ruffus") == "ruffus_antes")

	await _hablar("dona_rosa", [0, 0])
	_check("Rosa da su misión", Misiones.estado("migas_rosa") == "activa" and _apunta(&"dona_rosa"))
	for i in 5:
		GameState.comio_miga()
	_check("faltan las palomas: la brújula va a la Catedral", Misiones.estado("migas_rosa") == "activa" and _apunta(&"punto_catedral"))
	bandada.restaurar(3)
	await _frames(5)
	_check("con 5 migas y 3 palomas queda lista", Misiones.estado("migas_rosa") == "lista" and _apunta(&"npc_dona_rosa"))
	await _hablar("dona_rosa", [])
	_check("Rosa manda con Ruffus", Misiones.estado("migas_rosa") == "completada" and _apunta(&"npc_tio_ruffus")
		and Misiones.marcador("tio_ruffus") == "!")

	await _hablar("tio_ruffus", [0, 0])
	_check("Ruffus pide el asado", Misiones.estado("asado_ruffus") == "activa" and _apunta(&"parrilla"))
	await _picotear_comida("asado")
	_check("con el asado en el pico queda lista", GameState.carga == "asado" and Misiones.estado("asado_ruffus") == "lista"
		and _apunta(&"npc_tio_ruffus"))
	GameState.set_carga("")
	_check("si se cae, vuelve a activa y la brújula a la parrilla", Misiones.estado("asado_ruffus") == "activa"
		and _apunta(&"parrilla") and CatalogoDialogos.elegir("tio_ruffus") == "ruffus_recordatorio")
	GameState.set_carga("asado")
	await _hablar("tio_ruffus", [])
	_check("Ruffus cobra el asado y manda con Remate", Misiones.estado("asado_ruffus") == "completada"
		and GameState.carga == "" and _apunta(&"npc_don_remate") and Misiones.marcador("don_remate") == "!")

	await _hablar("don_remate", [0])
	_check("Remate da su misión", Misiones.estado("respeto_remate") == "activa")
	bandada.restaurar(2)     # 3 + 2 = 5
	await _frames(5)
	_check("con 5 palomas la brújula va al choripán", GameState.bandada == 5 and _apunta(&"punto_choripan"))
	await _picotear_comida("choripan")
	_check("el choripán cuenta", Misiones.pendiente("respeto_remate") == 2)
	bandada.restaurar(10)
	await _frames(5)
	_check("con 15 palomas queda lista", Misiones.estado("respeto_remate") == "lista" and _apunta(&"npc_don_remate"))
	await _hablar("don_remate", [])
	_check("Remate da su respeto y la historia termina", Misiones.estado("respeto_remate") == "completada"
		and Misiones.actual() == "" and _apunta(&"punto_catedral"))

	bandada.restaurar(15)
	await _frames(5)
	_check("con 30 palomas el objetivo es el balcón", GameState.bandada >= 30 and _apunta(&"balcon"))
	var balcon := get_tree().get_first_node_in_group("balcon") as Node3D
	GameState.invulnerable = 1.0e9
	j.global_position = balcon.global_position + Vector3.UP * 0.6
	j.velocity = Vector3.ZERO
	await _frames(240)
	_check("posarse en el balcón gana", GameState.partida_terminada)

	Misiones.desde_dict({})
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Ajustes.ARCHIVO))
	print("RESULTADO: ", "OK" if fallas == 0 else "%d FALLAS" % fallas)
	get_tree().quit(fallas)


## Se para al lado del personaje, abre la conversación, elige las opciones en orden y la termina.
func _hablar(personaje: String, opciones: Array) -> void:
	var npc := get_tree().get_first_node_in_group("npc_" + personaje) as Interlocutor
	GameState.invulnerable = 1.0e9
	j.controlable = true
	j.global_position = npc.global_position - Vector3.UP * npc.altura_marcador + Vector3(1.0, 0.4, 0.0)
	j.velocity = Vector3.ZERO
	for i in 180:
		await get_tree().physics_frame
		if Dialogos.cercano == npc:
			break
	if Dialogos.cercano != npc:
		_check("se puede hablar con " + personaje + " (paloma en %s, npc en %s)" % [j.global_position, npc.global_position], false)
		return
	Dialogos.interactuar()
	var pendientes := opciones.duplicate()
	for i in 600:      # La presentación del personaje (la primera vez) tarda unos segundos
		await get_tree().process_frame
		if not Dialogos.activo:
			return
		if Dialogos._nodo.is_empty():
			var e := InputEventAction.new()
			e.action = "interactuar"
			e.pressed = true
			if i % 20 == 0:
				Input.parse_input_event(e)
		elif not Dialogos._opciones.is_empty():
			Dialogos.elegir(pendientes.pop_front() if not pendientes.is_empty() else Dialogos._opciones.size() - 1)
		else:
			Dialogos.avanzar()
	_check("la conversación con " + personaje + " termina", false)


func _picotear_comida(tipo: String) -> void:
	for c in main.find_children("*", "Comida", true, false):
		var comida := c as Comida
		if comida.tipo == tipo and comida.activa:
			comida.picoteada(j)
			await _frames(3)
			return
	_check("hay %s en el mapa" % tipo, false)


## ¿La brújula marca ese lugar como destino principal?
func _apunta(grupo: StringName) -> bool:
	return GameState.destinos.any(func(d: Dictionary) -> bool:
		return d["grupo"] == grupo and d["principal"])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(nombre: String, ok: bool) -> void:
	if not ok:
		fallas += 1
	print("[%s] %s" % ["OK" if ok else "FALLA", nombre])
