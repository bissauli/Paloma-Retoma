class_name CatalogoMisiones
extends RefCounted
## La cadena de misiones de la historia (datos, sin lógica; la lógica está en el autoload Misiones).
## Van en orden: cada una pide la anterior completada (ver "requiere"), y el objetivo del HUD sigue ese
## orden hasta el balcón (ver GameState.actualizar_objetivo).
## MISIONES[id] = {
##   titulo, resumen     lo que se lee en el diario de misiones
##   dador               id del personaje que la da (el que muestra el "!" hasta que se acepta)
##   entrega             id del personaje a quien se vuelve para cobrar (opcional: sin esto se
##                       completa sola al cumplir los objetivos)
##   requiere            condiciones para que esté disponible (ver ReglasDialogo), opcional
##   hablar, volver      objetivo del HUD antes de aceptarla y cuando está lista
##   objetivos           [{tipo, texto, meta, clave?, destino?}]
##       tipo "evento":  cuenta las veces que el juego avisa Misiones.notificar(clave) desde que
##                       se aceptó (ej. "miga" cada vez que se come una miga)
##       tipo "bandada": se cumple mientras la bandada tenga "meta" palomas o más
##       tipo "carga":   se cumple mientras la paloma lleve "clave" en el pico (si lo pierde antes de
##                       entregarlo, la misión vuelve a estar activa)
##       destino:        grupo del mundo al que apunta la brújula mientras ese objetivo falta (al
##                       estar lista apunta al personaje de "entrega")
##   recompensa          {comida: N}
## }

const MISIONES := {
	"migas_rosa": {
		"titulo": "Migas para Doña Rosa",
		"resumen": "Doña Rosa te ve muy flaca y muy sola: comé cinco migas y sumá tres palomas a tu bandada.",
		"dador": "dona_rosa",
		"entrega": "dona_rosa",
		"requiere": ["tutorial"],
		"hablar": "Hablá con Doña Rosa, en el Cabildo",
		"volver": "Volvé con Doña Rosa, en el Cabildo",
		"objetivos": [
			{"tipo": "evento", "clave": "miga", "meta": 5, "texto": "Comé migas", "destino": "dona_rosa"},
			{"tipo": "bandada", "meta": 3, "texto": "Arrullá para sumar palomas", "destino": "punto_catedral"},
		],
		"recompensa": {"comida": 3},
	},
	"asado_ruffus": {
		"titulo": "Un asado para Tío Ruffus",
		"resumen": "Tío Ruffus está viejito y con hambre: llevale en el pico un buen pedazo de asado de la parrilla del Obelisco.",
		"dador": "tio_ruffus",
		"entrega": "tio_ruffus",
		"requiere": ["tutorial", "mision:migas_rosa:completada"],
		"hablar": "Visitá a Tío Ruffus, el perro del Cabildo",
		"volver": "Llevale el asado a Tío Ruffus, en el Cabildo",
		"objetivos": [{"tipo": "carga", "clave": "asado", "meta": 1,
			"texto": "Agarrá el asado de la parrilla del Obelisco", "destino": "parrilla"}],
		"recompensa": {"comida": 6},
	},
	"respeto_remate": {
		"titulo": "El respeto de Don Remate",
		"resumen": "Don Remate sólo respeta a quien tiene banda: levantá el choripán de la avenida y juntá quince palomas.",
		"dador": "don_remate",
		"entrega": "don_remate",
		"requiere": ["tutorial", "mision:asado_ruffus:completada"],
		"hablar": "Visitá a Don Remate, en la guarida de los BadJokes",
		"volver": "Volvé con Don Remate, en la guarida de los BadJokes",
		"objetivos": [
			{"tipo": "bandada", "meta": 5, "texto": "Juntá 5 palomas para poder con el choripán", "destino": "punto_catedral"},
			{"tipo": "evento", "clave": "choripan", "meta": 1, "texto": "Levantá el choripán de la avenida", "destino": "punto_choripan"},
			{"tipo": "bandada", "meta": 15, "texto": "Agrandá tu bandada", "destino": "punto_catedral"},
		],
		"recompensa": {"comida": 15},
	},
}


static func mision(id: String) -> Dictionary:
	return MISIONES.get(id, {})
