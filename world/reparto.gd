class_name Reparto
extends RefCounted
## Para repartir trabajo entre cuadros. Los cuadros que traen un paso de física son los largos (todos los
## scripts del paso caen juntos): lo que no tiene que pasar justo ahí (rearmar poses, que los autos
## decidan a qué velocidad ir...) se deja para un cuadro sin paso, o a lo sumo para el siguiente.

static var _cuadro := -1
static var _pasos := -1
static var _hubo := false


## ¿En este cuadro se corrió algún paso de física? (Llamar desde _process.)
static func hubo_paso() -> bool:
	var cuadro := Engine.get_process_frames()
	if cuadro != _cuadro:
		var pasos := Engine.get_physics_frames()
		_hubo = pasos != _pasos
		_pasos = pasos
		_cuadro = cuadro
	return _hubo
