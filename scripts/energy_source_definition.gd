class_name EnergySourceDefinition
extends Resource

@export var display_name: String
@export var icon: Texture2D
@export_range(1, 999999, 1) var energy_amount: int
@export_range(1, 999999, 1) var uses: int
@export_enum("hero", "party") var recipient: String = "hero"
@export var initially_depleted: bool = false
