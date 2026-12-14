#!/usr/bin/env python3
"""Apply the Lost Spirit dispersion changes to a Dungeon Architect checkout.
No commits, binary changes, or network operations. Requires Python 3.10+.
"""
from pathlib import Path
import argparse
import struct
import sys
import textwrap

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('repository', nargs='?', default='.')
parser.add_argument('--check', action='store_true', help='Validate all input paths and edit anchors without writing')
args = parser.parse_args()
root = Path(args.repository).resolve()
changes = {}

def get(path):
    if path not in changes:
        changes[path] = (root / path).read_text(encoding='utf-8')
    return changes[path]

def replace(path, old, new):
    data = get(path)
    if data.count(old) != 1:
        raise ValueError(f'{path}: expected exactly one matching edit anchor: {old[:100]!r}')
    changes[path] = data.replace(old, new, 1)

def add(path, data):
    if (root / path).exists():
        raise ValueError(f'{path}: already exists; refusing to overwrite')
    changes[path] = data

def block(s):
    return textwrap.dedent(s).lstrip('\n')

def dimensions(path):
    with (root / path).open('rb') as f:
        h = f.read(24)
    if h[:8] != b'\x89PNG\r\n\x1a\n' or h[12:16] != b'IHDR':
        raise ValueError(f'Not a PNG: {path}')
    return struct.unpack('>II', h[16:24])

if not (root / 'project.godot').is_file():
    sys.exit('Pass the root of the Dungeon Architect Godot project.')

# Data, damage resolution, status descriptions.
p = 'scripts/ability_effect_definition.gd'
anchor = '@export_range(0, 100, 1) var incoming_damage_reduction_percent: int = 0\n'
replace(p, anchor, anchor + '@export_range(0.0, 10.0, 0.01) var incoming_physical_damage_multiplier: float = 1.0\n@export_range(0.0, 10.0, 0.01) var incoming_magic_damage_multiplier: float = 1.0\n')
anchor = '\tif kind == Kind.APPLY_STATUS and duration_ticks == 0:'
replace(p, anchor, '''\tif not is_finite(incoming_physical_damage_multiplier) or not is_finite(incoming_magic_damage_multiplier) or incoming_physical_damage_multiplier < 0.0 or incoming_magic_damage_multiplier < 0.0:
\t\treturn "Некорректный множитель входящего урона"
\tif kind != Kind.APPLY_STATUS and (incoming_physical_damage_multiplier != 1.0 or incoming_magic_damage_multiplier != 1.0):
\t\treturn "Множители входящего урона требуют состояния"
''' + anchor)

p = 'scripts/battle_status_rules.gd'
anchor = 'static func can_apply(statuses: Dictionary, effect: AbilityEffectDefinition, allow_refresh: bool = true) -> bool:'
helper = '''static func incoming_damage_multiplier(statuses: Dictionary, delivery: int) -> float:
\tvar key: String
\tmatch delivery:
\t\tAbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageDelivery.RANGED:
\t\t\tkey = "incoming_physical_damage_multiplier"
\t\tAbilityDefinition.DamageDelivery.MAGIC:
\t\t\tkey = "incoming_magic_damage_multiplier"
\t\t_:
\t\t\treturn 1.0
\tvar result: float = 1.0
\tfor status in statuses.values():
\t\tresult *= pow(float(status.get(key, 1.0)), maxi(int(status.get("stacks", 1)), 1))
\treturn result


static func incoming_damage_description(physical: float, magic: float) -> PackedStringArray:
\tvar parts := PackedStringArray()
\tif not is_equal_approx(physical, 1.0):
\t\tparts.append("Получаемый физический урон: ×%s" % DescriptionTemplate.number(physical))
\tif not is_equal_approx(magic, 1.0):
\t\tparts.append("Получаемый магический урон: ×%s" % DescriptionTemplate.number(magic))
\treturn parts


'''
replace(p, anchor, helper + anchor)
anchor = '\t\t"incoming_damage_reduction_percent": effect.incoming_damage_reduction_percent,\n'
replace(p, anchor, anchor + '\t\t"incoming_physical_damage_multiplier": effect.incoming_physical_damage_multiplier,\n\t\t"incoming_magic_damage_multiplier": effect.incoming_magic_damage_multiplier,\n')
anchor = '\tvar counter: float = float(status.get("counter_damage_multiplier", 0.0))'
replace(p, anchor, '''\tfor line in incoming_damage_description(pow(float(status.get("incoming_physical_damage_multiplier", 1.0)), stacks), pow(float(status.get("incoming_magic_damage_multiplier", 1.0)), stacks)):
\t\tparts.append(line)
''' + anchor)

p = 'scripts/ability_executor.gd'
anchor = '\tvar reduced_raw: int = floori(float(raw) * (1.0 - float(clampi(reduction, 0, 100)) / BattleMath.PERCENT_SCALE))'
replace(p, anchor, '''\tvar incoming_multiplier: float = BattleStatusRules.incoming_damage_multiplier(target.statuses, delivery)
\tvar typed_raw: int = floori(float(raw) * incoming_multiplier)
\tvar reduced_raw: int = floori(float(raw) * incoming_multiplier * (1.0 - float(clampi(reduction, 0, 100)) / BattleMath.PERCENT_SCALE))''')
anchor = '\t\t"ability_id": ability_id, "raw_damage": raw, "damage": taken,\n'
replace(p, anchor, anchor + '\t\t"damage_delivery": delivery, "incoming_damage_multiplier": incoming_multiplier,\n')
replace(p, 'else maxi(raw - taken, 0)), "hp_after": target.health,', 'else maxi(typed_raw - taken, 0)), "hp_after": target.health,')

p = 'scripts/ability_mechanics_text.gd'
anchor = '\t\t\tif effect.incoming_damage_reduction_percent > 0:\n\t\t\t\tlines.append("Снижение входящего урона: %s%%" % DescriptionTemplate.number(effect.incoming_damage_reduction_percent))\n'
replace(p, anchor, anchor + '\t\t\tlines.append_array(BattleStatusRules.incoming_damage_description(effect.incoming_physical_damage_multiplier, effect.incoming_magic_damage_multiplier))\n')

add('abilities/lost_spirit_dispersion.tres', block('''
[gd_resource type="Resource" script_class="AbilityDefinition" load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/ability_definition.gd" id="1_script"]
[ext_resource type="Script" path="res://scripts/ability_effect_definition.gd" id="2_effect"]

[sub_resource type="Resource" id="Incorporeality"]
script = ExtResource("2_effect")
kind = 3
recipient = 0
status_id = "lost_spirit_incorporeality"
status_label = "Бесплотность"
status_clock = 7
duration_ticks = 3
incoming_physical_damage_multiplier = 0.5
incoming_magic_damage_multiplier = 1.25
battle_only = true

[resource]
script = ExtResource("1_script")
ability_id = "lost_spirit_dispersion"
ai_pattern_id = "random_unaffected_target"
display_name = "Рассеивание"
description = "Снижает физ урон и увеличивает маг урон"
category = 1
target = 0
effects = Array[Resource]([SubResource("Incorporeality")])
resource_costs = {"energy": 0}
'''))
p = 'monsters/lost_spirit.tres'
replace(p, '"otherworldly_wail", "lost_spirit_memory_absorption"])', '"otherworldly_wail", "lost_spirit_memory_absorption", "lost_spirit_dispersion"])')
p = 'scripts/battle_status_presenter.gd'
anchor = '\t"oblivion": preload("res://assets/icons/stats/24x24/magic.png"),\n'
replace(p, anchor, anchor + '\t"lost_spirit_incorporeality": preload("res://assets/icons/stats/24x24/magic.png"),\n')

# Pose metadata and shader lifecycle.
p = 'scripts/combat_visual_pose.gd'
anchor = '@export var suppress_impact_visual: bool = false\n'
replace(p, anchor, anchor + '@export var pose_shader: Shader\n@export var pose_shader_parameters: Dictionary = {}\n@export var preserve_on_hurt: bool = false\n')

p = 'scripts/battle_figure_animator.gd'
anchor = 'var _status_canvas_size: Vector2\n'
replace(p, anchor, anchor + 'var _shader_pose: CombatVisualPose\nvar _pose_effect_material: ShaderMaterial\nvar _pose_effect_tween: Tween\n')
anchor = 'func _show_status_pose() -> bool:'
replace(p, anchor, '''func _apply_pose_shader(pose: CombatVisualPose) -> void:
\tif _shader_pose == pose:
\t\treturn
\tif _pose_effect_tween != null and _pose_effect_tween.is_valid():
\t\t_pose_effect_tween.kill()
\t_pose_effect_tween = null
\t_shader_pose = pose
\t_pose_effect_material = null
\t_pose_sprite.material = figure.material
\tif pose == null or pose.pose_shader == null:
\t\treturn
\t_pose_effect_material = ShaderMaterial.new()
\t_pose_effect_material.shader = pose.pose_shader
\tfor key in pose.pose_shader_parameters:
\t\t_pose_effect_material.set_shader_parameter(key, pose.pose_shader_parameters[key])
\t_pose_sprite.material = _pose_effect_material


func react_to_status_hit(event: Dictionary) -> void:
\tif profile == null or _rig_defeated or BattleImpactProfile.is_miss(event):
\t\treturn
\tvar pose := profile.resolve_status_pose(active_status_poses)
\tif pose == null or not pose.preserve_on_hurt or pose.pose_shader == null:
\t\treturn
\tif state != IDLE and state != HURT:
\t\treturn
\tif not _show_status_pose() or _pose_effect_material == null:
\t\treturn
\tif _pose_effect_tween != null and _pose_effect_tween.is_valid():
\t\t_pose_effect_tween.kill()
\tvar magical := int(event.get("damage_delivery", -1)) == AbilityDefinition.DamageDelivery.MAGIC
\t_pose_effect_material.set_shader_parameter("hit_pulse", 1.0)
\t_pose_effect_material.set_shader_parameter("magic_flash", 1.0 if magical else 0.0)
\t_pose_effect_tween = figure.create_tween()
\t_pose_effect_tween.tween_method(_fade_pose_hit, 1.0, 0.0, 0.42)


func _fade_pose_hit(value: float) -> void:
\tif _pose_effect_material != null:
\t\t_pose_effect_material.set_shader_parameter("hit_pulse", value)


''' + anchor)
anchor = '\tif pose.rig_scene != null and not pose.has_scene_layout() and _show_status_rig(pose):\n\t\tcurrent_pose = pose\n\t\treturn true\n'
replace(p, anchor, anchor.replace('\t\treturn true','\t\t_apply_pose_shader(pose)\n\t\treturn true'))
anchor = '\tif _can_sample_rig(pose) and _show_live_canvas(pose.rig_animation):\n\t\tcurrent_pose = pose\n\t\treturn true\n'
replace(p, anchor, anchor.replace('\t\treturn true','\t\t_apply_pose_shader(pose)\n\t\treturn true'))
anchor = '\tcurrent_pose = pose\n\t_pose_sprite.texture = texture\n'
replace(p, anchor, '\tcurrent_pose = pose\n\t_apply_pose_shader(pose)\n\t_pose_sprite.texture = texture\n')
anchor = '\tcurrent_pose = _resolve_pose(next_state, ability_id)\n\tif state != IDLE and is_instance_valid(_status_player):'
replace(p, anchor, '''\tcurrent_pose = _resolve_pose(next_state, ability_id)
\tif state == HURT:
\t\tvar status_pose := profile.resolve_status_pose(active_status_poses)
\t\tif status_pose != null and status_pose.preserve_on_hurt and _show_status_pose():
\t\t\treturn
\tif state != IDLE and is_instance_valid(_status_player):''')
# A missing action-specific pose (e.g. block) must still respect the status idle fallback.
anchor = '\t\tif _show_status_pose():\n\t\t\treturn\n\t\t_restore_rig_idle()'
replace(p, anchor, '\t\tif _show_status_pose():\n\t\t\treturn\n\t\t_apply_pose_shader(null)\n\t\t_restore_rig_idle()')
anchor = '\tif _can_sample_rig(current_pose):\n\t\tif state == HURT'
replace(p, anchor, '\t_apply_pose_shader(current_pose)\n\tif _can_sample_rig(current_pose):\n\t\tif state == HURT')
anchor = 'func dispose() -> void:\n\t_clear_status_rig()'
replace(p, anchor, 'func dispose() -> void:\n\tif is_instance_valid(_pose_sprite):\n\t\t_apply_pose_shader(null)\n\t_clear_status_rig()')
anchor = '\tvar target_pose: CombatVisualPose = target.current_pose if not target.held_ability_id.is_empty() or (hurt_state == IDLE and not target.active_status_poses.is_empty()) else (target._resolve_pose(hurt_state) if target.profile != null else null)'
replace(p, anchor, '''\tvar target_status_pose: CombatVisualPose = target.profile.resolve_status_pose(target.active_status_poses) if target.profile != null else null
\tvar keep_status_pose := target_status_pose != null and target_status_pose.preserve_on_hurt
\tvar target_pose: CombatVisualPose = target_status_pose if keep_status_pose else (target.current_pose if not target.held_ability_id.is_empty() or (hurt_state == IDLE and not target.active_status_poses.is_empty()) else (target._resolve_pose(hurt_state) if target.profile != null else null))''')
anchor = '\tvar pose_size: Vector2 = _pose_size(pose)\n\tvar offset: Vector2 = CombatVisualPose.point_offset(point, pose_size, figure.flip_h)'
replace(p, anchor, '''\tif pose.rig_scene == _status_rig_scene and is_instance_valid(_status_viewport) and _status_bounds.has_area():
\t\tvar size := BattleRigCanvas.display_size(reference_height, profile, pose, _status_bounds)
\t\tvar anchor := BattleRigCanvas.display_anchor(pose, pose.rig_canvas_size, _status_bounds, figure.flip_h)
\t\tvar local_point := (point * pose.rig_canvas_size - _status_bounds.position) / _status_bounds.size
\t\treturn home + ground + (CombatVisualPose.point_offset(local_point, size, figure.flip_h) - anchor * size) * _idle_scale * scale_multiplier
''' + anchor)
anchor = '\t\tvar pose_size: Vector2 = _pose_size(current_pose)\n\t\tlocal = ground + CombatVisualPose.point_offset(point, pose_size, figure.flip_h) - CombatVisualPose.point_offset(current_pose.ground_anchor, pose_size, figure.flip_h)'
replace(p, anchor, '''\t\tif current_pose.rig_scene == _status_rig_scene and is_instance_valid(_status_viewport) and _status_bounds.has_area():
\t\t\tvar local_point := (point * current_pose.rig_canvas_size - _status_bounds.position) / _status_bounds.size
\t\t\tlocal = _pose_sprite.position + CombatVisualPose.point_offset(local_point, _pose_sprite.size, figure.flip_h)
\t\telse:
\t\t\tvar pose_size: Vector2 = _pose_size(current_pose)
\t\t\tlocal = ground + CombatVisualPose.point_offset(point, pose_size, figure.flip_h) - CombatVisualPose.point_offset(current_pose.ground_anchor, pose_size, figure.flip_h)''')

p = 'scripts/battle_view.gd'
anchor = '\tvar hp_damage: int = BattleImpactProfile.hp_damage(event)\n\tvar equipment_only := bool(event.get("equipment_damage_only", false))'
replace(p, anchor, '''\tvar status_animator: BattleFigureAnimator = _impact_animators.get(target_id)
\tif status_animator != null:
\t\tstatus_animator.react_to_status_hit(event)
''' + anchor)

# Shared shader; all values here are visual parameters only.
shader = '''shader_type canvas_item;

uniform float base_amount : hint_range(0.0, 1.0) = 0.08;
uniform float periodic_amount : hint_range(0.0, 1.0) = 0.65;
uniform float wave_period : hint_range(0.1, 10.0) = 3.3;
uniform float hit_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float magic_flash : hint_range(0.0, 1.0) = 0.0;
varying vec4 figure_tint;

void vertex() {
    figure_tint = COLOR;
}

vec4 sample_layer(sampler2D source, vec2 uv) {
    float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
    vec4 texel = texture(source, clamp(uv, vec2(0.0), vec2(1.0)));
    texel.a *= inside;
    return texel;
}

void fragment() {
    float wave = pow(max(0.0, sin(TIME * 6.2831853 / wave_period)), 10.0);
    float strength = clamp(base_amount + periodic_amount * wave + hit_pulse * 0.9, 0.0, 1.0);
    float jitter = sin(UV.y * 24.0 + TIME * 33.0) * hit_pulse * magic_flash * 0.018;
    float offset = (0.004 + 0.030 * strength) * (0.7 + 0.3 * sin(UV.y * 11.0 + TIME * 2.0));
    vec2 uv = UV + vec2(jitter, 0.0);
    vec4 middle = sample_layer(TEXTURE, uv);
    vec4 left = sample_layer(TEXTURE, uv + vec2(offset, offset * 0.23));
    vec4 right = sample_layer(TEXTURE, uv - vec2(offset, offset * 0.33));
    vec4 outer = sample_layer(TEXTURE, uv + vec2(-offset * 1.8, offset * 0.5));
    float main_weight = 1.0 - strength * 0.45;
    float echo_weight = strength * 0.24;
    float far_weight = strength * 0.13;
    float alpha = middle.a * main_weight + (left.a + right.a) * echo_weight + outer.a * far_weight;
    vec3 rgb = middle.rgb * middle.a * main_weight + (left.rgb * left.a + right.rgb * right.a) * echo_weight + outer.rgb * outer.a * far_weight;
    rgb /= max(alpha, 0.0001);
    rgb = mix(rgb, vec3(0.84, 0.98, 1.0), hit_pulse * magic_flash * 0.60);
    COLOR = vec4(rgb, clamp(alpha, 0.0, 1.0)) * figure_tint;
}
'''
add('shaders/combat_dispersion.gdshader', shader)

# Static casting scenes follow the existing CombatPoseScene ground-anchor convention.
assets = 'assets/combat_poses/lost_spirit/spririt_dispersion'
scenes = 'scenes/characters/lost_spirit/combat/dispersion'
for name in ['wind_up', 'strike']:
    asset = f'{assets}/spirit_dispersion_{name}.png'
    width, height = dimensions(asset)
    scale = 1000 / height
    sw = width * scale
    add(f'{scenes}/{name}.tscn', f'''[gd_scene format=3]

[ext_resource type="Script" path="res://scripts/combat_pose_scene.gd" id="1_layout"]
[ext_resource type="Texture2D" path="res://{asset}" id="2_art"]

[node name="CombatPose" type="Node2D"]
script = ExtResource("1_layout")

[node name="Artwork" type="Sprite2D" parent="."]
position = Vector2({-sw * 0.52:.6f}, -1000)
scale = Vector2({scale:.8f}, {scale:.8f})
texture = ExtResource("2_art")
centered = false
flip_h = true

[node name="Ground" type="Marker2D" parent="."]
unique_name_in_owner = true

[node name="Hit" type="Marker2D" parent="."]
unique_name_in_owner = true
position = Vector2(0, -600)

[node name="Effect" type="Marker2D" parent="."]
unique_name_in_owner = true
position = Vector2(0, -520)
''')

# An independently animated root, head, and three trail bones. Fixed pose canvas
# matches the spirit's existing rig; the animated silhouettes stay inside it.
rig_assets = [f'{assets}/spirit_dispersion_rig/{name}.png' for name in ['head', 'ghost_tape', 'ghost_tape_2', 'ghost_tape_3']]
for asset in rig_assets:
    dimensions(asset)
rig = '[gd_scene load_steps=7 format=3]\n\n'
for i, asset in enumerate(rig_assets, 1):
    rig += f'[ext_resource type="Texture2D" path="res://{asset}" id="{i}_part"]\n'
rig += '\n[sub_resource type="Animation" id="FloatLoop"]\nresource_name = "dispersion_loop"\nlength = 4.0\nloop_mode = 1\n'
tracks = [
    ('Skeleton2D/Float:position', ['Vector2(350, 425)', 'Vector2(350, 412)', 'Vector2(350, 425)', 'Vector2(350, 438)', 'Vector2(350, 425)']),
    ('Skeleton2D/Float/Head:rotation', ['0.0', '0.035', '0.0', '-0.035', '0.0']),
    ('Skeleton2D/Float/TapeA:rotation', ['-0.045', '0.055', '0.075', '-0.055', '-0.045']),
    ('Skeleton2D/Float/TapeB:rotation', ['0.05', '-0.08', '-0.04', '0.08', '0.05']),
    ('Skeleton2D/Float/TapeC:rotation', ['-0.06', '-0.02', '0.08', '0.025', '-0.06']),
]
for i, (path, values) in enumerate(tracks):
    rig += f'''tracks/{i}/type = "value"
tracks/{i}/imported = false
tracks/{i}/enabled = true
tracks/{i}/path = NodePath("{path}")
tracks/{i}/interp = 2
tracks/{i}/loop_wrap = true
tracks/{i}/keys = {{"times": PackedFloat32Array(0, 1, 2, 3, 4), "transitions": PackedFloat32Array(1, 1, 1, 1, 1), "update": 0, "values": [{', '.join(values)}]}}
'''
rig += '''
[sub_resource type="AnimationLibrary" id="Animations"]
_data = {&"dispersion_loop": SubResource("FloatLoop")}

[node name="DispersionRig" type="Node2D"]

[node name="Skeleton2D" type="Skeleton2D" parent="."]

[node name="Float" type="Bone2D" parent="Skeleton2D"]
position = Vector2(350, 425)
rest = Transform2D(1, 0, 0, 1, 350, 425)
'''
# (bone name, local pivot, sprite center relative to pivot, texture width, z-index, alpha)
parts = [
    ('TapeC', (26, 160), (-70, 32), 460, -3, 0.68, 4),
    ('TapeB', (38, 90), (-65, 27), 490, -2, 0.78, 3),
    ('TapeA', (57, 8), (-79, 45), 530, -1, 0.88, 2),
    ('Head', (32, -130), (-10, 0), 515, 1, 1.0, 1),
]
for name, (x,y), (sx,sy), width, z, alpha, index in parts:
    w, _ = dimensions(rig_assets[index - 1])
    scale = width / w
    rig += f'''
[node name="{name}" type="Bone2D" parent="Skeleton2D/Float"]
position = Vector2({x}, {y})
rest = Transform2D(1, 0, 0, 1, {x}, {y})
auto_calculate_length_and_angle = false
length = 45.0

[node name="Artwork" type="Sprite2D" parent="Skeleton2D/Float/{name}"]
z_index = {z}
position = Vector2({sx}, {sy})
scale = Vector2({scale:.8f}, {scale:.8f})
modulate = Color(1, 1, 1, {alpha})
texture = ExtResource("{index}_part")
flip_h = true
'''
rig += '''
[node name="AnimationPlayer" type="AnimationPlayer" parent="."]
libraries = {&"": SubResource("Animations")}
autoplay = "dispersion_loop"
'''
add(f'{scenes}/dispersion_rig.tscn', rig)

p = 'combat_visuals/lost_spirit.tres'
anchor = '[ext_resource type="PackedScene" path="res://scenes/battle_soul_absorption.tscn" id="soul_absorption"]\n'
replace(p, anchor, anchor + f'''[ext_resource type="PackedScene" path="res://{scenes}/wind_up.tscn" id="scene_Dispersion_wind_up"]
[ext_resource type="PackedScene" path="res://{scenes}/strike.tscn" id="scene_Dispersion_strike"]
[ext_resource type="PackedScene" path="res://{scenes}/dispersion_rig.tscn" id="scene_Dispersion_rig"]
[ext_resource type="Shader" path="res://shaders/combat_dispersion.gdshader" id="dispersion_shader"]
''')
anchor = '[resource]\nscript = ExtResource("1_profile")'
replace(p, anchor, '''[sub_resource type="Resource" id="Dispersion_wind_up"]
script = ExtResource("2_pose")
rig_scene = ExtResource("scene_Dispersion_wind_up")

[sub_resource type="Resource" id="Dispersion_strike"]
script = ExtResource("2_pose")
rig_scene = ExtResource("scene_Dispersion_strike")
pose_shader = ExtResource("dispersion_shader")
pose_shader_parameters = {"base_amount": 0.35, "periodic_amount": 0.65, "wave_period": 0.27}

[sub_resource type="Resource" id="Dispersion_idle"]
script = ExtResource("2_pose")
rig_scene = ExtResource("scene_Dispersion_rig")
rig_canvas_size = Vector2(680, 797)
rig_animation = &"dispersion_loop"
ground_anchor = Vector2(0.55, 1)
hit_anchor = Vector2(0.67, 0.37)
effect_anchor = Vector2(0.67, 0.37)
pose_shader = ExtResource("dispersion_shader")
preserve_on_hurt = true

[sub_resource type="Resource" id="Dispersion_poses"]
script = ExtResource("1_4id7i")
wind_up = SubResource("Dispersion_wind_up")
strike = SubResource("Dispersion_strike")

''' + anchor)
anchor = '"lost_spirit_memory_absorption": SubResource("Memory_poses"),\n'
replace(p, anchor, anchor + '"lost_spirit_dispersion": SubResource("Dispersion_poses"),\n')
anchor = 'idle = SubResource("Pose_idle")\n'
replace(p, anchor, 'status_poses = Dictionary[String, ExtResource("2_pose")]({"lost_spirit_incorporeality": SubResource("Dispersion_idle")})\n' + anchor)

# Regression test, to run in the full Godot project.
add('tests/test_lost_spirit_dispersion.gd', '''extends SceneTree


func _initialize() -> void:
\tcall_deferred("_run")


func _fighter(id: String, team: String) -> BattleParticipant:
\tvar actor := BattleParticipant.new()
\tactor.participant_id = id
\tactor.team_id = team
\tactor.max_health = 1000
\tactor.health = 1000
\treturn actor


func _run() -> void:
\tvar definition := MonsterCatalog.get_monster("lost_spirit")
\tvar ability := AbilityCatalog.get_ability("lost_spirit_dispersion")
\tassert(ability != null and ability.validation_error().is_empty())
\tassert(definition.personal_ability_ids.has(ability.ability_id))
\tassert(ability.target == AbilityDefinition.Target.SELF)
\tassert(ability.category == AbilityDefinition.Category.DEFENSE)
\tvar effect: AbilityEffectDefinition = ability.effects[0]
\tassert(effect.battle_only and effect.status_clock == AbilityEffectDefinition.Clock.ROUND)
\tassert(effect.duration_ticks == 3 and not effect.rolls_status_hit)
\tvar spirit := _fighter("enemy", "enemies")
\tvar hero := _fighter("hero", "heroes")
\tvar context := BattleContext.new({"enemy": spirit, "hero": hero}, RandomNumberGenerator.new())
\tassert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["enemy"])
\tassert(spirit.apply_status(effect, 1, "enemy", 1))
\tassert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability).is_empty())
\tvar expected := {AbilityDefinition.DamageDelivery.MELEE: 10, AbilityDefinition.DamageDelivery.RANGED: 10, AbilityDefinition.DamageDelivery.MAGIC: 25}
\tfor delivery in expected:
\t\tvar hit := AbilityExecutor.apply_damage(hero, spirit, 20, "", null, 0.0, 0, delivery, false)
\t\tassert(int(hit.damage) == expected[delivery])
\t\tassert(int(hit.blocked) == 0)
\t\tassert(spirit.statuses.has(effect.status_id))
\t\tassert(int(spirit.statuses[effect.status_id].ticks) == 3)
\tassert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, 1).is_empty())
\tfor round_number in [2, 3]:
\t\tassert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, round_number).is_empty())
\t\tassert(int(spirit.statuses[effect.status_id].ticks) == 4 - round_number)
\tassert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, 4).has(effect.status_id))
\tassert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["enemy"])
\tassert(AbilityExecutor.apply_damage(hero, spirit, 20, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false).damage == 20)
\tassert(is_equal_approx(BattleStatusRules.incoming_damage_multiplier({}, 999), 1.0))
\tvar profile: CombatVisualProfile = definition.combat_visual_profile
\tvar status_pose := profile.resolve_status_pose({effect.status_id: true})
\tassert(status_pose != null and status_pose.rig_scene != null and status_pose.pose_shader != null)
\tassert(status_pose.rig_canvas_size == profile.idle_rig_canvas_size)
\tassert(profile.resolve_pose(&"wind_up", ability.ability_id).rig_scene != null)
\tassert(profile.resolve_pose(&"strike", ability.ability_id).pose_shader != null)
\tvar rig := status_pose.rig_scene.instantiate()
\troot.add_child(rig)
\tassert(rig.get_node("Skeleton2D") is Skeleton2D)
\tassert(rig.get_node("AnimationPlayer").has_animation(status_pose.rig_animation))
\trig.queue_free()
\tawait process_frame
\tprint("Lost Spirit dispersion passed")
\tquit()
''')

if args.check:
    print(f'Validated {len(changes)} file changes; no files written.')
else:
    for path, data in changes.items():
        dest = root / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(data, encoding='utf-8', newline='\n')
        print(path)
    print(f'Prepared {len(changes)} file changes; no commits made.')
