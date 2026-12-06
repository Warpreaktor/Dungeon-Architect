extends RefCounted


static func prepare(session: GameSession) -> bool:
	var request := session.expedition.generation_request()
	if request.is_empty():
		return false
	if request.job.status == ExpeditionPreparation.READY:
		return true
	var result := ExpeditionPreparation.compute(request)
	return not result.is_empty() and session.adventure_publish_generation(session.expedition.revision, result)
