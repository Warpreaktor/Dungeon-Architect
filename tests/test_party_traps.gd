extends SceneTree


func _initialize() -> void:
	var dungeon := DungeonMap.create_blank(10, 6)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("trap", 3, 2, {"trap_id": "spikes"}))
	var trap_entity: Dictionary = dungeon.entities_at(3, 2)[0]
	var play := GameSession.start_for(dungeon)
	assert(play != null)
	assert(play.party_members().size() == 1)
	assert(play.add_party_member("greb"))
	assert(play.add_party_member("varg"))
	assert(play.add_party_member("greb"))
	assert(play.party_members().size() == GameSession.MAX_PARTY_SIZE)
	assert(not play.add_party_member("varg"))
	assert(not play.add_party_member("missing_hero"))

	var trap: TrapDefinition = TrapCatalog.from_entity(trap_entity)
	var members: Array[HeroState] = play.party_members()
	var starting_health: Array[int] = []
	for i in range(members.size()):
		var member: HeroState = members[i]
		member.perception = trap.detection_difficulty - 1
		member.agility = 0 if i % 2 == 0 else trap.avoidance_difficulty
		starting_health.append(member.health)
	var probe := RandomNumberGenerator.new()
	var expected_hits: Array[int] = []
	var damage_by_member: Array[int] = []
	for seed_value in range(100):
		probe.seed = seed_value
		expected_hits.clear()
		damage_by_member.clear()
		for i in range(members.size()):
			if probe.randi_range(1, trap.check_die_sides) + members[i].effective_agility() < trap.avoidance_difficulty:
				expected_hits.append(i)
				damage_by_member.append(trap.effective_direct_damage_range().roll(probe))
			else:
				damage_by_member.append(0)
		if expected_hits == [0, 2]:
			play.trap_random.seed = seed_value
			break
	assert(expected_hits == [0, 2])
	assert(play.move_by(1, 0))
	assert(play.is_trap_disarmed(trap_entity))
	assert(play.trap_random.state == probe.state)
	for i in range(members.size()):
		assert(members[i].health == starting_health[i] - damage_by_member[i])
		assert(members[i].overworld_statuses.has("bleeding") == expected_hits.has(i))
	var hit_events: Array[Dictionary] = play.take_party_damage_events()
	assert(hit_events.size() == expected_hits.size())
	for i in range(hit_events.size()):
		assert(int(hit_events[i]["hero_index"]) == expected_hits[i])
	assert(play.take_party_damage_events().is_empty())
	for tick in range(1, trap.overworld_status_ticks + 1):
		for step in range(trap.overworld_status_interval_steps):
			assert(play.move_by(-1 if step % 2 == 0 else 1, 0))
		for i in range(members.size()):
			if expected_hits.has(i):
				damage_by_member[i] += trap.effective_overworld_status_damage_range().roll(probe)
			assert(members[i].health == starting_health[i] - damage_by_member[i])
		assert(play.trap_random.state == probe.state)
	for member in members:
		assert(not member.overworld_statuses.has("bleeding"))

	var follow_up := GameSession.start_for(dungeon)
	assert(follow_up.add_party_member("greb"))
	follow_up.hero.health = 0
	follow_up.move_by(1, 0)
	assert(follow_up.hero.health > 0)
	assert(follow_up.party_members().size() == 1)
	assert(follow_up.fallen_heroes.size() == 1)
	assert(follow_up.fallen_heroes[0].health == 0)

	quit()
