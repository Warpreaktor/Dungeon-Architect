class_name DamageRange
extends Resource

@export_range(0, 1000000, 1, "or_greater") var minimum: int = 0
@export_range(0, 1000000, 1, "or_greater") var maximum: int = 0


static func between(lower: int, upper: int) -> DamageRange:
	var result := DamageRange.new()
	result.minimum = maxi(0, lower)
	result.maximum = maxi(result.minimum, upper)
	return result


static func fixed(value: int) -> DamageRange:
	return between(value, value)


static func resolve(configured: DamageRange, fallback: int) -> DamageRange:
	return configured if configured != null else fixed(fallback)


func validation_error() -> String:
	if minimum < 0 or maximum < minimum:
		return "Invalid damage range"
	return ""


func with_bonus(bonus: int) -> DamageRange:
	return between(minimum + bonus, maximum + bonus)


func scaled(multiplier: float) -> DamageRange:
	assert(is_finite(multiplier) and multiplier >= 0.0)
	return between(floori(minimum * multiplier), floori(maximum * multiplier))


func average() -> float:
	return (float(minimum) + float(maximum)) / 2.0


func roll(rng: RandomNumberGenerator) -> int:
	assert(validation_error().is_empty())
	if minimum == maximum:
		return minimum
	if rng == null:
		return floori(average())
	return rng.randi_range(minimum, maximum)
