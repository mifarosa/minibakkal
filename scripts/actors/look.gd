extends RefCounted
## How employees look: clothes by role, hair and skin by the number each person got when hired.

const Models := preload("res://scripts/core/models.gd")

const HAIRS := ["6b4226", "2b1d16", "c68642", "8f3b1f", "f2d28c", "3a2f4a"]
const CAPS := ["ffd23f", "ff6b6b", "39c6ad", "ff9a2e", "f78fb3", "fbf7ef"]
const STYLES := ["bun", "short", "long"]
const FACE_BOX := AABB(Vector3(-0.44, 0.98, -0.3), Vector3(0.88, 0.94, 0.6))  # head and shoulders
const VARIANTS := 90  # looks repeat after this many


static func _args(role: String, look: int) -> Array:
	var l := look % VARIANTS
	var hair := Color(HAIRS[l % HAIRS.size()])
	var style: String = STYLES[(l / 6 + l) % STYLES.size()]
	var skin: Color = Models.SKIN_TONES[(l * 2) % Models.SKIN_TONES.size()]  # three in a row all differ
	match role:
		"cashier":
			return [Color("5fd453"), hair, style, skin, "bowtie", Color("2f3e5c")]
		"driver":
			return [Color("39a08c"), Color(CAPS[(l + 3) % CAPS.size()]), "cap", skin, "", Color("54463c")]
		"manager":
			return [Color("4a4f7a"), hair, style, skin, "bowtie", Color("2b2f45")]
	return [Color("4aa3f0"), Color(CAPS[l % CAPS.size()]), "cap", skin, "apron", Color("3b4a6b")]


static func keys(role: String, look: int) -> Dictionary:
	return Models.person_keys.callv(_args(role, look))


## The whole person; portraits only show FACE_BOX of it.
static func face(role: String, look: int) -> Array:
	return Models.person_parts(keys(role, look))


static func face_key(p: Dictionary) -> String:
	return "face:%s:%d" % [p["role"], int(p["look"]) % VARIANTS]


static func dress(person: Node3D, role: String, look: int) -> void:
	person.build.callv(_args(role, look))
