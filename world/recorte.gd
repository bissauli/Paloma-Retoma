class_name Recorte
extends Node
## Lo que casi no se ve cuesta menos. Se revisa de a poco: cada cosa, unas 4 veces por segundo.
## - Sombras: la gente, las palomas NPC y los animales lejanos no van al mapa de sombras (en todas las
##   plataformas).
## - Oclusión (sólo en la web): la plantilla web de Godot viene sin occlusion culling, así que acá se
##   esconde a mano lo que un edificio tapa: gente, palomas NPC, autos y carteles. Se tiran rayos de la
##   cámara contra las mismas cajas que usa la oclusión en la PC (ver Ciudad._ocluir), que son más chicas
##   que los edificios: ante la duda, se dibuja. Sólo se esconde si TODOS los puntos mirados están
##   tapados, y nunca lo cercano ni lo que está fuera de cuadro (así al girar la cámara no aparece de golpe).

const CAPA_OCLUSORES := 256         ## Capa de física de las cajas que tapan (no la usa nada más)
const SOMBRA_GENTE := 40.0          ## Más lejos que esto (m), la persona no proyecta sombra
const SOMBRA_PALOMA := 22.0         ## Una paloma mide 35 cm: su sombra se pierde mucho antes
const SOMBRA_ANIMAL := 30.0         ## Perros y gatos
const OCLUIR_DESDE := 18.0          ## Lo más cercano no se esconde nunca
const ALCANCE_CARTEL := 75.0        ## Más lejos los carteles ya no se dibujan (visibility_range)
const VUELTA_S := 0.25              ## En cuánto se revisa todo

## Para probar la oclusión fuera de la web
static var forzar_oclusion := false

var _cola: Array[Node] = []
var _i := 0
var _consulta := PhysicsRayQueryParameters3D.new()
var _ocluir := hace_oclusion()


static func hace_oclusion() -> bool:
	return forzar_oclusion or OS.has_feature("web")


func _ready() -> void:
	_consulta.collision_mask = CAPA_OCLUSORES


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _i >= _cola.size():
		_juntar()
	if _cola.is_empty():
		return
	var cuantos := mini(ceili(_cola.size() * minf(delta, 0.05) / VUELTA_S), _cola.size() - _i)
	var desde := cam.global_position
	var costado := cam.global_basis.x
	var espacio := cam.get_world_3d().direct_space_state
	for k in cuantos:
		var n: Node = _cola[_i + k]
		# Las de otras vistas (retratos y vistas previas, con su propio mundo) no se tocan
		if not is_instance_valid(n) or n.get_viewport() != get_viewport():
			continue
		if n is ModeloHumano:
			_persona(n as ModeloHumano, cam, desde, costado, espacio)
		elif n is PalomaNPC:
			_paloma(n as PalomaNPC, cam, desde, costado, espacio)
		elif n is Animal:
			var cerca := desde.distance_squared_to((n as Animal).global_position) < SOMBRA_ANIMAL * SOMBRA_ANIMAL
			(n as Animal).proyectar_sombra(cerca and Ajustes.sombras_dinamicas())
		elif n is Auto:
			_auto(n as Auto, cam, desde, espacio)
		elif n is Label3D:
			_cartel(n as Label3D, cam, desde, espacio)
	_i += cuantos


func _juntar() -> void:
	_i = 0
	var arbol := get_tree()
	_cola.assign(arbol.get_nodes_in_group(&"cuerpos_humanos"))
	_cola.append_array(arbol.get_nodes_in_group(&"palomas_npc"))
	_cola.append_array(arbol.get_nodes_in_group(&"animales"))
	if _ocluir:
		_cola.append_array(arbol.get_nodes_in_group(&"autos"))
		_cola.append_array(arbol.get_nodes_in_group(&"carteles_ciudad"))


func _persona(m: ModeloHumano, cam: Camera3D, desde: Vector3, costado: Vector3,
		espacio: PhysicsDirectSpaceState3D) -> void:
	if not m.is_visible_in_tree():
		return
	var p := m.global_position
	var d2 := desde.distance_squared_to(p)
	var tapada := false
	if _ocluir and d2 > OCLUIR_DESDE * OCLUIR_DESDE and cam.is_position_in_frustum(p + Vector3.UP):
		var medio := p + Vector3.UP * 0.9
		tapada = _tapado(espacio, desde, [p + Vector3.UP * 1.9, medio + costado * 0.9, medio - costado * 0.9])
	m.tapar(tapada)
	m.proyectar_sombra(d2 < SOMBRA_GENTE * SOMBRA_GENTE and Ajustes.sombras_dinamicas())


func _paloma(paloma: PalomaNPC, cam: Camera3D, desde: Vector3, costado: Vector3,
		espacio: PhysicsDirectSpaceState3D) -> void:
	if paloma.modelo == null or not paloma.is_visible_in_tree():
		return
	var p := paloma.global_position
	var d2 := desde.distance_squared_to(p)
	var tapada := false
	if _ocluir and d2 > OCLUIR_DESDE * OCLUIR_DESDE and cam.is_position_in_frustum(p):
		var medio := p + Vector3.UP * 0.2
		tapada = _tapado(espacio, desde, [p + Vector3.UP * 0.6, medio + costado * 0.6, medio - costado * 0.6])
	paloma.modelo.tapar(tapada)
	paloma.modelo.proyectar_sombra(d2 < SOMBRA_PALOMA * SOMBRA_PALOMA and Ajustes.sombras_dinamicas())


func _auto(a: Auto, cam: Camera3D, desde: Vector3, espacio: PhysicsDirectSpaceState3D) -> void:
	var p := a.global_position
	var tapado := false
	if desde.distance_squared_to(p) > OCLUIR_DESDE * OCLUIR_DESDE and cam.is_position_in_frustum(p + Vector3.UP):
		var techo := p + Vector3.UP * (a.alto + 0.3)
		var punta := a.adelante() * (a.largo / 2.0 + 0.5)
		tapado = _tapado(espacio, desde, [techo, techo + punta, techo - punta])
	a.visible = not tapado


func _cartel(l: Label3D, cam: Camera3D, desde: Vector3, espacio: PhysicsDirectSpaceState3D) -> void:
	var p := l.global_position
	var d2 := desde.distance_squared_to(p)
	if d2 > ALCANCE_CARTEL * ALCANCE_CARTEL:
		return
	var tapado := false
	if d2 > OCLUIR_DESDE * OCLUIR_DESDE and cam.is_position_in_frustum(p):
		var lado := l.global_basis.x * 2.0
		tapado = _tapado(espacio, desde, [p, p + lado, p - lado])
	l.visible = not tapado


## ¿Todos los puntos están detrás de algo que tapa?
func _tapado(espacio: PhysicsDirectSpaceState3D, desde: Vector3, puntos: Array[Vector3]) -> bool:
	_consulta.from = desde
	for p in puntos:
		_consulta.to = p
		if espacio.intersect_ray(_consulta).is_empty():
			return false
	return true
