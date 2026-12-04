extends Node3D
## A character rig made from baked parts: a torso with the head, two arms and two legs that swing.

const Models := preload("res://scripts/core/models.gd")

var body: Node3D  # torso and arms, bobs while walking
var torso: MeshInstance3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var hand_anchor: Node3D  # where carried things are held

var phase := 0.0
var carry := 0.0  # 0 = arms swing, 1 = arms forward holding something
var _t := 0.0
var _hop := 0.0


func build(shirt: Color, hair: Color, style: String, skin: Color, accessory := "", pants := Color("3b4a6b")) -> void:
	var keys := Models.person_keys(shirt, hair, style, skin, accessory, pants)
	body = Node3D.new()
	add_child(body)
	torso = Models.make(keys["torso"])
	body.add_child(torso)
	arm_l = _limb(keys["arm"], Vector3(-0.37, 1.1, 0), body)
	arm_r = _limb(keys["arm"], Vector3(0.37, 1.1, 0), body)
	leg_l = _limb(keys["leg"], Vector3(-0.15, 0.36, 0), self)
	leg_r = _limb(keys["leg"], Vector3(0.15, 0.36, 0), self)
	hand_anchor = Node3D.new()
	hand_anchor.position = Vector3(0, 0.95, 0.5)
	body.add_child(hand_anchor)


func _limb(key: String, pos: Vector3, parent: Node3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	pivot.add_child(Models.make(key))
	return pivot


## speed01: 0 standing still .. 1 full speed. carrying: arms held forward.
func animate(delta: float, speed01: float, carrying: bool) -> void:
	_t += delta
	speed01 = clampf(speed01, 0.0, 1.2)
	phase += delta * (4.0 + 8.0 * speed01) * (1.0 if speed01 > 0.05 else 0.0)
	var amp := clampf(speed01 * 1.4, 0.0, 1.0)
	var swing := sin(phase) * 0.75 * amp
	leg_l.rotation.x = swing
	leg_r.rotation.x = -swing
	carry = move_toward(carry, 1.0 if carrying else 0.0, delta * 7.0)
	var arm_swing := swing * 0.85 * (1.0 - carry)
	var hold := -1.3 * carry
	arm_l.rotation.x = hold - arm_swing
	arm_r.rotation.x = hold + arm_swing
	arm_l.rotation.z = -0.1 * (1.0 - carry)
	arm_r.rotation.z = 0.1 * (1.0 - carry)
	var bob := absf(sin(phase)) * 0.07 * amp
	var breathe := sin(_t * 2.4) * 0.012 * (1.0 - amp)
	_hop = move_toward(_hop, 0.0, delta * 2.5)
	body.position.y = bob + breathe + sin(_hop * PI) * 0.35
	body.rotation.x = 0.07 * amp
	body.scale = Vector3(1.0 - breathe * 0.5, 1.0 + breathe, 1.0 - breathe * 0.5)


## Little jump of joy.
func hop() -> void:
	_hop = 1.0
