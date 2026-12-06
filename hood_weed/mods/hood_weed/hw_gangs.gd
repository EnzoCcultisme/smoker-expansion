extends "res://scripts/autoload/gangs.gd"
## Gangs étendu par hood_weed : la commande en gros de Bones (Castel) est retirée.
## Décision d'enzo : l'économie du mod remplace l'acheteur en gros ; la suite (v2) sera des
## livraisons en gros armées. Le contact Bones reste (il n'a juste plus ce travail).
## Une commande déjà en cours dans une sauvegarde peut encore être livrée.

const BLOCKED_JOBS := [&"kastel_dealer_bulk"]

func job_available(job_id: StringName) -> bool:
	if BLOCKED_JOBS.has(job_id):
		return false
	return super.job_available(job_id)
