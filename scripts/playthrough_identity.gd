class_name PlaythroughIdentity
extends RefCounted


static func create(prefix: String) -> String:
	return prefix + Crypto.new().generate_random_bytes(16).hex_encode()


static func is_valid(value: Variant, prefix: String) -> bool:
	if not value is String or not value.begins_with(prefix):
		return false
	var suffix: String = value.trim_prefix(prefix)
	return suffix.length() == 32 and suffix.is_valid_hex_number(false) and suffix == suffix.to_lower()
