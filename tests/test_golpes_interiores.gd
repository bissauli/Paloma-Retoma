extends Node
## En la ciudad de verdad (main.tscn), adentro de cada sala: la paloma se para delante de una de las
## cosas que se pueden tirar (Golpeable), da un aletazo como la jugadora y se revisa que:
## - la sala tenga cosas para tirar (los locales y las cocinas de los departamentos),
## - el aletazo la tire,
## - caiga y quede adentro de la sala, sin atravesar el piso ni las paredes.
## godot --headless --path . res://tests/test_golpes_interiores.tscn

var fallas := 0


func _ready() -> void:
	GameState.guardado_habilitado = false
	OS.set_environment("PALOMA_SEMILLA", "7")
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 30:
		await get_tree().physics_frame
	var j := GameState.jugador
	j.controlable = false
	GameState.invulnerable = 1.0e9
	var salas := get_tree().get_nodes_in_group("casa_enterable")
	var con_cosas := 0
	var golpeadas := 0
	for n in salas:
		var c := n as CasaEnterable
		var cosas: Array[Golpeable] = []
		if c.sala_nodo:
			for g in c.sala_nodo.find_children("*", "Golpeable", true, false):
				cosas.append(g)
		if c.tema in PlanoLocal.OBJETOS or c.tema == "cocina":
			if cosas.is_empty():
				_falla("%s (%s): no tiene nada para tirar" % [c.nombre, c.tema])
				continue
		if cosas.is_empty():
			continue
		con_cosas += 1
		var g := cosas[0]
		var origen := g.global_position
		# La paloma a 0,4 m, mirando a la cosa, a la altura justa para que el ala la alcance
		var hacia := (c.global_position - origen) * Vector3(1, 0, 1)
		var desde := origen + hacia.normalized() * 0.4
		desde.y = origen.y - 0.3
		j.global_position = desde
		j.velocity = Vector3.ZERO
		var d := origen - desde
		j._rumbo = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		j.aletazo()
		for i in 20:
			await get_tree().physics_frame
		if not g.golpeado:
			_falla("%s (%s): el aletazo no tiró el/la %s" % [c.nombre, c.tema, g.tipo])
			continue
		golpeadas += 1
		for i in 90:
			await get_tree().physics_frame
		var local := c.to_local(g.global_position)
		var piso := c.to_local(c.sala_nodo.global_position).y
		var hx := c.ancho / 2.0
		var hz := c.fondo / 2.0
		if not g.roto and (absf(local.x) > hx or absf(local.z) > hz or local.y < piso - 0.3):
			_falla("%s (%s): el/la %s salió de la sala (quedó en %s)" % [c.nombre, c.tema, g.tipo, local])
	print("salas: %d, con cosas: %d, tiradas: %d" % [salas.size(), con_cosas, golpeadas])
	if con_cosas == 0:
		_falla("ninguna sala tiene cosas para tirar")
	print("[%s] golpes en los interiores: %d fallas" % ["OK" if fallas == 0 else "FALLA", fallas])
	get_tree().quit(1 if fallas > 0 else 0)


func _falla(texto: String) -> void:
	fallas += 1
	print("  FALLA: " + texto)
