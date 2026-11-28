class_name PrecalentarShaders
extends SubViewport
## Compila los shaders del mundo mientras está el menú, para que la transición al juego no se trabe.
## Con el renderer Compatibility (OpenGL / WebGL) cada material se compila la primera vez que se
## dibuja: el primer plano del menú sólo ve a la paloma, y al alejarse la cámara aparecía toda la
## plaza de golpe (cuadros de 100-250 ms en PC sin caché, varios segundos en el teléfono).
## Este viewport no se muestra en pantalla: comparte el mundo 3D con la escena y lo dibuja desde
## varios puntos de vista (detrás de la paloma, alrededor a la altura del suelo y desde arriba),
## más algunas mallas sueltas con los materiales que se crean recién durante la partida.
## Los programas compilados quedan para toda la ventana. Al terminar se borra solo.

signal terminado

const ALTURA_VISTA := 1.6


## "jugador": la paloma (los puntos de vista salen de ahí). "camara_juego": la cámara orbital.
func precalentar(jugador: Node3D, camara_juego: Camera3D) -> void:
	world_3d = jugador.get_viewport().world_3d
	size = Vector2i(320, 180)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = jugador.get_viewport().msaa_3d
	positional_shadow_atlas_size = jugador.get_viewport().positional_shadow_atlas_size
	var cam := Camera3D.new()
	cam.far = 600.0
	cam.fov = 75.0
	add_child(cam)
	cam.current = true
	var muestras := _agregar_muestras(cam)

	var centro := jugador.global_position
	var vistas: Array[Transform3D] = []
	if camara_juego:
		vistas.append(camara_juego.global_transform)
	for i in 6:
		var a := TAU * i / 6.0
		var desde := centro + Vector3.UP * ALTURA_VISTA
		var hacia := desde + Vector3(sin(a), -0.08, cos(a))
		vistas.append(Transform3D.IDENTITY.translated(desde).looking_at(hacia, Vector3.UP))
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var desde := centro + Vector3(sin(a) * 60.0, 45.0, cos(a) * 60.0)
		vistas.append(Transform3D.IDENTITY.translated(desde).looking_at(centro, Vector3.UP))
	# Recorrido por toda la ciudad (394 x 222 m): lo que está lejos de la paloma queda fuera del alcance de
	# dibujo en las vistas de arriba, y sus materiales y mallas se compilaban recién al llegar a cada zona
	# (los tirones al entrar a la plaza o cambiar de zona). Dos vistas por punto, mirando a este y oeste.
	for gx in range(-150, 151, 100):
		for gz in range(-80, 81, 80):
			for sentido in [1.0, -1.0]:
				var desde := Vector3(gx, 30.0, gz)
				var hacia := desde + Vector3(sentido * 40.0, -22.0, 0.0)
				vistas.append(Transform3D.IDENTITY.translated(desde).looking_at(hacia, Vector3.UP))
	var arriba := centro + Vector3.UP * 140.0
	vistas.append(Transform3D.IDENTITY.translated(arriba).looking_at(centro, Vector3.FORWARD))
	var de_ciudad := vistas.size()
	# Adentro de cada sala: lo de adentro se esconde con la paloma lejos y las paredes lo tapan desde
	# afuera (oclusión), así que ninguna vista de arriba lo dibujaba. La primera vez que se entraba a una
	# sala la partida se trababa más de un segundo. Dos vistas por sala: hacia el fondo con la luz de la
	# sala, y hacia la fachada con la luz con sombra (la de la cinemática).
	var salas: Array[CasaEnterable] = []
	for n in get_tree().get_nodes_in_group("casa_enterable"):
		if n is CasaEnterable:
			salas.append(n)
	for c in salas:
		var z := c.fondo / 2.0 - CasaEnterable.ESPESOR - 0.4
		var desde := c.global_transform * Vector3(0.0, 2.2, z)
		vistas.append(Transform3D.IDENTITY.translated(desde).looking_at(c.global_transform * Vector3(0.0, 0.8, -z), Vector3.UP))
		desde = c.global_transform * Vector3(0.0, 2.2, -z)
		vistas.append(Transform3D.IDENTITY.translated(desde).looking_at(c.global_transform * Vector3(0.0, 0.8, z), Vector3.UP))

	CasaEnterable.precalentando = true
	for i in vistas.size():
		cam.global_transform = vistas[i]
		# Las muestras sólo en la última vista de la ciudad (a 140 m de altura): ahí no las ve ninguna otra cámara
		muestras.visible = i == de_ciudad - 1
		if i >= de_ciudad:
			_preparar_sala(salas[(i - de_ciudad) / 2], (i - de_ciudad) % 2 == 1)
		# Un cuadro por vista (process_frame también llega sin renderer, en las pruebas headless)
		await get_tree().process_frame
	CasaEnterable.precalentando = false
	CasaEnterable.precalentar_sombra = false
	terminado.emit()
	queue_free()


## La sala con todo lo de adentro a la vista y la luz prendida (con o sin sombra), en el acto: su
## _physics_process no corre en todos los cuadros.
func _preparar_sala(c: CasaEnterable, sombra: bool) -> void:
	if not is_instance_valid(c):
		return
	CasaEnterable.precalentar_sombra = sombra
	c._mostrar_interior(true)
	if c.luz:
		c.luz.visible = true
		c.luz.shadow_enabled = sombra


## Materiales que no existen hasta que pasa algo en la partida (el anillo del arrullo, las rayas
## de viento al volar, y la lluvia, el rayo y el arcoíris del cielo): una copia de cada uno delante
## de la cámara de precalentado.
func _agregar_muestras(cam: Camera3D) -> Node3D:
	var grupo := Node3D.new()
	grupo.visible = false
	cam.add_child(grupo)
	var anillo := StandardMaterial3D.new()
	anillo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	anillo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var viento := anillo.duplicate() as StandardMaterial3D
	viento.vertex_color_use_as_albedo = true
	viento.disable_receive_shadows = true
	var materiales: Array[Material] = [anillo, viento]
	var sol := get_tree().get_first_node_in_group("sol")
	if sol and sol.get_parent() is Cielo:
		materiales.append_array((sol.get_parent() as Cielo).materiales_ocultos())
	var x := -0.3 * (materiales.size() - 1)
	for m: Material in materiales:
		var mi := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3.ONE * 0.2
		mi.mesh = caja
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(x, 0.0, -2.0)
		grupo.add_child(mi)
		x += 0.6
	_muestras_de_luces(grupo)
	_muestras_de_efectos(grupo)
	return grupo


## Las salas prenden su luz recién con la paloma cerca (y con sombra durante la cinemática): la primera
## vez, cada material del mundo compila su versión "con luz local" y la partida se traba. Acá se dibujan
## esos materiales (de a dos, para la versión con instancias) bajo una luz sin sombra y otra con sombra.
func _muestras_de_luces(grupo: Node3D) -> void:
	var materiales: Array[Material] = [Construir.material(Color.WHITE), Construir.material_vertices(0.9),
		Kit.material()]
	var caja := BoxMesh.new()
	caja.size = Vector3.ONE * 0.1
	for i in materiales.size():
		for k in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = caja
			mi.material_override = materiales[i]
			mi.position = Vector3(-0.5 + i * 0.4 + k * 0.15, -0.5, -2.0)
			grupo.add_child(mi)
	for sombra in [false, true]:
		var luz := OmniLight3D.new()
		luz.omni_range = 3.0
		luz.shadow_enabled = sombra
		luz.position = Vector3(0.6 if sombra else -0.6, 0.0, -1.2)
		grupo.add_child(luz)


## De noche aparecen las luces falsas (sueltas y en grupo); en la partida, carteles que miran a la
## cámara y materiales sin luz que no están en el menú.
func _muestras_de_efectos(grupo: Node3D) -> void:
	var cuadro := QuadMesh.new()
	cuadro.size = Vector2.ONE * 0.1
	var suelta := MeshInstance3D.new()
	suelta.mesh = cuadro
	suelta.material_override = LucesNoche.material(0)
	suelta.position = Vector3(-0.4, 0.5, -2.0)
	grupo.add_child(suelta)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cuadro
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	var muchas := MultiMeshInstance3D.new()
	muchas.multimesh = mm
	muchas.material_override = LucesNoche.material(1)
	muchas.position = Vector3(-0.2, 0.5, -2.0)
	grupo.add_child(muchas)
	for encima in [false, true]:
		var texto := Label3D.new()
		texto.text = "."
		texto.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		texto.no_depth_test = encima
		texto.pixel_size = 0.002
		texto.position = Vector3(0.1 if encima else 0.0, 0.5, -2.0)
		grupo.add_child(texto)
	for transparente in [false, true]:
		var plano := StandardMaterial3D.new()
		plano.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plano.cull_mode = BaseMaterial3D.CULL_DISABLED
		if transparente:
			plano.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := MeshInstance3D.new()
		mi.mesh = cuadro
		mi.material_override = plano
		mi.position = Vector3(0.4 if transparente else 0.3, 0.5, -2.0)
		grupo.add_child(mi)
