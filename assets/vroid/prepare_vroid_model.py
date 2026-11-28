from pathlib import Path
import bpy, math, os

PROJECT = str(Path(__file__).resolve().parents[2])
SOURCE = os.path.join(PROJECT, 'assets', 'blender_source', 'mc_character_rigged.blend')
OUT_BLEND = os.path.join(PROJECT, 'assets', 'vroid', 'AfterTheDead_Hero_Animated.blend')
OUT_GLB = os.path.join(PROJECT, 'assets', 'vroid', 'mc_character.glb')
rig = bpy.data.objects.get('Armature')
if not rig or rig.type != 'ARMATURE':
    raise RuntimeError('Imported VRM armature named Armature was not found')

# Keep only the VRoid armature and its visible skinned meshes, excluding the
# older blockout character and VRM collider helpers.
keep = {rig}
keep.update(child for child in rig.children if child.type == 'MESH')
for obj in list(bpy.data.objects):
    if obj not in keep:
        bpy.data.objects.remove(obj, do_unlink=True)
rig.name = 'AfterTheDead_Rig'
rig.data.name = 'AfterTheDead_Skeleton'
rig.rotation_mode = 'XYZ'
rig.location = (0.0, 0.0, 0.0)
rig.rotation_euler = (0.0, 0.0, 0.0)
rig.scale = (1.0, 1.0, 1.0)
rig.show_in_front = False
rig.display_type = 'TEXTURED'
for obj in keep:
    if obj != rig:
        obj.name = {'Body':'Hero_Body', 'Face.001':'Hero_Face', 'Hair':'Hero_Hair'}.get(obj.name, obj.name)
        obj.hide_set(False)
        obj.hide_render = False

# Ensure source textures remain available and embedded in both deliverables.
for image in bpy.data.images:
    if image.source == 'FILE' and not image.packed_file:
        try:
            image.pack()
        except Exception as e:
            print('Texture pack warning:', image.name, str(e))

# Remove stale clips from the blockout rig so only these actions are exported.
for old_action in list(bpy.data.actions):
    bpy.data.actions.remove(old_action, do_unlink=True)

# Create small, in-place humanoid clips on the VRM humanoid bones.
pose = rig.pose.bones
required = ['J_Bip_C_Hips','J_Bip_C_Spine','J_Bip_C_Chest','J_Bip_C_Head',
            'J_Bip_L_UpperArm','J_Bip_L_LowerArm','J_Bip_R_UpperArm','J_Bip_R_LowerArm',
            'J_Bip_L_UpperLeg','J_Bip_L_LowerLeg','J_Bip_R_UpperLeg','J_Bip_R_LowerLeg']
missing = [name for name in required if name not in pose]
if missing:
    raise RuntimeError('VRM human bones missing: ' + ', '.join(missing))

anim = rig.animation_data_create()

def reset_pose():
    for bone_name in required:
        pb = pose[bone_name]
        pb.rotation_mode = 'XYZ'
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    # VRoid's default bind pose is a T-pose; lower both arms into a relaxed A-pose.
    pose['J_Bip_L_UpperArm'].rotation_euler[2] = -1.10
    pose['J_Bip_R_UpperArm'].rotation_euler[2] = 1.10
    pose['J_Bip_L_LowerArm'].rotation_euler[2] = -0.08
    pose['J_Bip_R_LowerArm'].rotation_euler[2] = 0.08

def add_action(name, frames, pose_fn, loop=False):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    anim.action = action
    for frame in frames:
        bpy.context.scene.frame_set(frame)
        reset_pose()
        pose_fn(frame)
        for bone_name in required:
            pb = pose[bone_name]
            pb.keyframe_insert(data_path='rotation_euler', frame=frame, group=bone_name)
        # Subtle secondary head movement is keyed only on idle.
        if name == 'Idle':
            pose['J_Bip_C_Head'].keyframe_insert(data_path='rotation_euler', frame=frame, group='Head')
    return action

def idle_pose(frame):
    phase = math.sin((frame - 1) * math.pi / 24.0)
    pose['J_Bip_C_Spine'].rotation_euler[0] = 0.012 * phase
    pose['J_Bip_C_Chest'].rotation_euler[0] = -0.018 * phase
    pose['J_Bip_C_Head'].rotation_euler[2] = 0.018 * phase
    pose['J_Bip_L_UpperArm'].rotation_euler[0] = 0.012 * phase
    pose['J_Bip_R_UpperArm'].rotation_euler[0] = -0.012 * phase

def run_pose(frame):
    phase = math.sin((frame - 1) * math.pi / 8.0)
    lift = max(0.0, math.cos((frame - 1) * math.pi / 4.0))
    pose['J_Bip_L_UpperLeg'].rotation_euler[0] = 0.42 * phase
    pose['J_Bip_R_UpperLeg'].rotation_euler[0] = -0.42 * phase
    pose['J_Bip_L_LowerLeg'].rotation_euler[0] = 0.30 * max(0.0, -phase)
    pose['J_Bip_R_LowerLeg'].rotation_euler[0] = 0.30 * max(0.0, phase)
    pose['J_Bip_L_UpperArm'].rotation_euler[2] = -1.10 + 0.12 * phase
    pose['J_Bip_R_UpperArm'].rotation_euler[2] = 1.10 + 0.12 * phase
    pose['J_Bip_L_LowerArm'].rotation_euler[0] = -0.18 - 0.12 * lift
    pose['J_Bip_R_LowerArm'].rotation_euler[0] = -0.18 - 0.12 * (1.0 - lift)
    pose['J_Bip_C_Chest'].rotation_euler[2] = 0.025 * phase

def attack_pose(frame):
    if frame <= 2:
        amount = 0.0
    elif frame <= 5:
        amount = (frame - 2) / 3.0
    elif frame <= 8:
        amount = 1.0 - (frame - 5) / 3.0 * 1.8
    elif frame <= 11:
        amount = -0.8 + (frame - 8) / 3.0 * 0.8
    else:
        amount = 0.0
    pose['J_Bip_R_UpperArm'].rotation_euler[0] = -0.35 * amount
    pose['J_Bip_R_UpperArm'].rotation_euler[2] = 1.10 - 0.80 * amount
    pose['J_Bip_R_LowerArm'].rotation_euler[0] = -0.62 * max(amount, 0.0) + 0.25 * max(-amount, 0.0)
    pose['J_Bip_C_Chest'].rotation_euler[2] = 0.16 * amount
    pose['J_Bip_C_Spine'].rotation_euler[2] = 0.10 * amount

idle = add_action('Idle', [1, 13, 25], idle_pose)
run = add_action('Run', [1, 5, 9, 13, 17], run_pose)
attack = add_action('SwordAttack', [1, 2, 5, 8, 11, 14], attack_pose)
anim.action = idle
bpy.context.scene.frame_start = 1
bpy.context.scene.frame_end = 25
bpy.context.scene.frame_set(1)

# Save an editable project and export only the VRoid rig and skinned meshes.
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
bpy.ops.object.select_all(action='DESELECT')
for obj in keep:
    obj.select_set(True)
bpy.context.view_layer.objects.active = rig
if not hasattr(bpy.ops, 'export_scene') or not hasattr(bpy.ops.export_scene, 'gltf'):
    raise RuntimeError('Blender glTF export operator is unavailable')
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True,
    export_skins=True, export_animations=True, export_animation_mode='ACTIONS',
    export_apply=False, export_yup=True, export_current_frame=False)
print('EXPORTED', OUT_GLB, 'with actions:', [idle.name, run.name, attack.name], 'and mesh roots:', [o.name for o in keep if o.type == 'MESH'])


