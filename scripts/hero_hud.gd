class_name HeroHUD
extends MarginContainer

signal status_info_requested(title: String, description: String)
signal character_requested(member: HeroState)

@onready var _party_row: HBoxContainer = $PartyRow
var _slots: Array[PartyPortraitSlot] = []
var _session: GameSession


func _ready() -> void:
	minimum_size_changed.connect(reset_size)


func set_session(session: GameSession) -> void:
	if _session != session:
		if _session != null:
			_session.item_durability_changed.disconnect(_on_durability_changed)
		_session = session
		if _session != null:
			_session.item_durability_changed.connect(_on_durability_changed)
	_refresh_party()


func _refresh_party() -> void:
	var members: Array[HeroState] = []
	if _session != null:
		members = _session.party_members()
	set_party(members)


func _on_durability_changed(_instance_id: String) -> void:
	_refresh_party()


func _exit_tree() -> void:
	if _session != null:
		_session.item_durability_changed.disconnect(_on_durability_changed)
		_session = null


func set_hero(hero: HeroState) -> void:
	var members: Array[HeroState] = []
	if hero != null:
		members.append(hero)
	set_party(members)


func set_party(members: Array[HeroState]) -> void:
	if _party_row == null:
		return
	var count: int = mini(members.size(), GameSession.MAX_PARTY_SIZE)
	while _slots.size() < count:
		var slot := preload("res://scenes/ui/gameplay/components/party_portrait_slot.tscn").instantiate() as PartyPortraitSlot
		_party_row.add_child(slot)
		slot.status_info_requested.connect(_forward_status_info)
		slot.character_requested.connect(func(member: HeroState) -> void: character_requested.emit(member))
		_slots.append(slot)
	for i in range(_slots.size()):
		if i < count:
			_slots[i].display_member(members[i])
		else:
			_slots[i].display_member(null)


func show_damage(member: HeroState, hp: int, armor: int) -> void:
	for slot in _slots:
		if slot.show_damage(member, hp, armor):
			return


func flash_hero(member_index: int) -> void:
	if member_index >= 0 and member_index < _slots.size() and _slots[member_index].visible:
		_slots[member_index].flash_damage()


func _forward_status_info(title: String, description: String) -> void:
	status_info_requested.emit(title, description)
