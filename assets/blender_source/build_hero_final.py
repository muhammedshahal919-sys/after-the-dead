from pathlib import Path
import bpy, math, os
from mathutils import Vector

PROJECT = str(Path(__file__).resolve().parents[2])
SOURCE_BLEND = os.path.join(PROJECT, 'assets', 'vroid', 'AfterTheDead_Hero_Animated.blend')
OUT_BLEND = os.path.join(PROJECT, 'assets', 'blender_source', 'AfterTheDead_Hero_Final.blend')
OUT_GLB = os.path.join(PROJECT, 'build', 'Hero_final_test.glb')
PREVIEW = os.path.join(PROJECT, 'build', 'hero_final_outfit_preview_v5.png')

bpy.ops.wm.open_mainfile(filepath=SOURCE_BLEND)
rig = bpy.data.objects.get('AfterTheDead_Rig')
if not rig or rig.type != 'ARMATURE':
    raise RuntimeError('Rigged VRoid armature missing')
for obj in list(bpy.data.objects):
    if obj.name.startswith(('FinalJacket_', 'FinalSleeve_', 'FinalStripe_', 'FinalShirt_', 'FinalCollar_', 'FinalButton_', 'FinalPocket_', 'FinalCuff_', 'FinalShoe_', 'FinalLace_', 'FinalPants_')):
        bpy.data.objects.remove(obj, do_unlink=True)

# Game-ready garment materials chosen to match the dark school jacket reference.
def make_mat(name, color, metallic=0.0, roughness=0.7):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color, 1.0)
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    m.use_backface_culling = False
    return m

jacket = make_mat('Hero | Midnight School Jacket', (0.002, 0.0025, 0.004), 0.05, 0.78)
jacket_edge = make_mat('Hero | Jacket Edge', (0.006, 0.007, 0.01), 0.05, 0.72)
shirt = make_mat('Hero | Warm White Shirt', (0.82, 0.84, 0.88), 0.0, 0.92)
piping = make_mat('Hero | Ivory Piping', (0.78, 0.81, 0.86), 0.05, 0.58)
brass = make_mat('Hero | Brass Buttons', (0.56, 0.36, 0.13), 0.78, 0.28)
shoe = make_mat('Hero | Off-white Sneakers', (0.74, 0.76, 0.78), 0.06, 0.62)
sole = make_mat('Hero | Grey Rubber Sole', (0.22, 0.24, 0.28), 0.02, 0.92)
lace = make_mat('Hero | Shoe Laces', (0.84, 0.86, 0.88), 0.02, 0.82)


def bind_to_bone(obj, bone_name):
    if bone_name not in rig.data.bones:
        raise RuntimeError('Required bone missing: ' + bone_name)
    # Put all garment vertices in rig space before skinning. Each tailored piece
    # is rigid to one named bone, so sleeves, cuffs and shoes follow the rig cleanly.
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')
    mod = obj.modifiers.new('Hero Rig', 'ARMATURE')
    mod.object = rig
    obj.parent = rig
    obj['garment_bone'] = bone_name
    return obj


def mesh_obj(name, verts, faces, material, bone_name, smooth=False):
    mesh = bpy.data.meshes.new(name + 'Mesh')
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if material:
        mesh.materials.append(material)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    # Orient normals consistently for open front panels and ribbons.
    try:
        import bmesh
        bm=bmesh.new(); bm.from_mesh(mesh); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(mesh); bm.free()
    except Exception as exc:
        print('Normal warning', name, str(exc))
    return bind_to_bone(obj, bone_name)


def ellipsoid(name, center, scale, material, bone_name, segments=32, rings=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=center)
    obj=bpy.context.object; obj.name=name
    obj.scale=scale
    for p in obj.data.polygons: p.use_smooth=True
    obj.data.materials.append(material)
    return bind_to_bone(obj,bone_name)


def make_ribbon(name, points, radius, material, bone_name):
    curve=bpy.data.curves.new(name+'Curve','CURVE'); curve.dimensions='3D'; curve.resolution_u=12
    curve.bevel_depth=radius; curve.bevel_resolution=3; curve.resolution_u=12
    spl=curve.splines.new('POLY'); spl.points.add(len(points)-1)
    for p,co in zip(spl.points,points): p.co=(co[0],co[1],co[2],1.0)
    obj=bpy.data.objects.new(name,curve); bpy.context.collection.objects.link(obj)
    obj.data.materials.append(material)
    bpy.context.view_layer.objects.active=obj; obj.select_set(True)
    bpy.ops.object.convert(target='MESH'); obj=bpy.context.object; obj.name=name; obj.select_set(False)
    for p in obj.data.polygons: p.use_smooth=True
    return bind_to_bone(obj,bone_name)

# Tailored jacket shell with an open front, extending from the waist to a raised collar.
levels=[
    (0.96,0.14,0.12),(1.01,0.16,0.135),(1.09,0.17,0.14),
    (1.20,0.17,0.13),(1.31,0.165,0.11),(1.40,0.15,0.08),(1.455,0.11,0.06)
]
steps=48; angles=[]
for i in range(steps):
    a=(2.0*math.pi*i)/steps
    # Leave a center opening on the front so the light shirt remains visible.
    front_gap=abs(((a - 3.0*math.pi/2.0 + math.pi)%(2.0*math.pi))-math.pi)
    if front_gap>0.50: angles.append(a)
verts=[]
for z,rx,ry in levels:
    for a in angles:
        verts.append((rx*math.cos(a), -0.01 + ry*math.sin(a), z))
faces=[]
for row in range(len(levels)-1):
    for col in range(len(angles)-1):
        a=row*len(angles)+col; b=a+1; c=(row+1)*len(angles)+col+1; d=(row+1)*len(angles)+col
        faces.extend([(a,b,c),(a,c,d)])
# Close top and bottom rings with capped strips while leaving the front split open.
for j in range(1,len(angles)-1):
    faces.append((0,j,j+1))
    base=(len(levels)-1)*len(angles)
    faces.append((base,base+j+1,base+j))
mesh_obj('FinalJacket_TailoredShell',verts,faces,jacket,'J_Bip_C_Spine',True)

# Soft white shirt visible through the center opening, slightly curved to the torso.
shirt_verts=[]; shirt_faces=[]
cols=8; rows=10
for r in range(rows+1):
    z=0.99+(1.445-0.99)*r/rows
    half=0.075 + 0.010*math.sin((z-0.99)/(1.445-0.99)*math.pi)
    for c in range(cols+1):
        x=-half+2*half*c/cols
        y=-0.17 + 0.07*((z-0.99)/(1.445-0.99)) + 0.02*(abs(x)/0.12)**1.7
        shirt_verts.append((x,y,z))
for r in range(rows):
    for c in range(cols):
        a=r*(cols+1)+c; b=a+1; d=(r+1)*(cols+1)+c; e=d+1
        shirt_faces.extend([(a,d,e),(a,e,b)])
mesh_obj('FinalShirt_OpenFront',shirt_verts,shirt_faces,shirt,'J_Bip_C_Spine',False)

# Dark angular lapels and piping along the open jacket edge.
for side, bone in [(-1.0,'J_Bip_C_Spine'),(1.0,'J_Bip_C_Spine')]:
    # Raised lapel panels overlap the white shirt in a V shape.
    pts=[(side*0.035,-0.13,1.442),(side*0.10,-0.11,1.405),(side*0.07,-0.13,1.32),(side*0.02,-0.13,1.36)]
    mesh_obj('FinalJacket_Lapel_'+str(side),pts,[(0,1,2,3)],jacket,bone,False)
    make_ribbon('FinalJacket_LapelPiping_'+str(side),[
        (side*0.035,-0.14,1.442),(side*0.09,-0.13,1.405),(side*0.065,-0.14,1.32)
    ],0.0045,piping,bone)
# Two fitted front panels give the shell a proper open school-jacket silhouette.
for side in [-1.0,1.0]:
    panel_verts=[]
    for z,outer_x,inner_x in [(1.42,0.13,0.062),(1.28,0.16,0.065),(1.14,0.155,0.067),(1.00,0.135,0.068)]:
        y=-0.105-(1.42-z)*0.18
        panel_verts.extend([(side*outer_x,y,z),(side*inner_x,y-0.012,z)])
    panel_faces=[]
    for row in range(3):
        a=row*2
        panel_faces.append((a,a+1,a+3,a+2))
    mesh_obj('FinalJacket_FrontPanel_'+str(side),panel_verts,panel_faces,jacket,'J_Bip_C_Spine',False)
# High collar, silver piping, and button row.
for side in [-1.0,1.0]:
    panel=[(side*0.02,-0.065,1.425),(side*0.075,-0.052,1.44),(side*0.065,-0.054,1.505),(side*0.025,-0.068,1.50)]
    mesh_obj('FinalCollar_Stand_'+str(side),panel,[(0,1,2,3)],jacket,'J_Bip_C_Neck',False)
    make_ribbon('FinalCollar_WhitePiping_'+str(side),[
        (side*0.022,-0.072,1.50),(side*0.067,-0.063,1.505),(side*0.07,-0.06,1.44)
    ],0.004,piping,'J_Bip_C_Neck')
for idx,z in enumerate([1.34,1.23,1.12,1.01]):
    button_y=-0.06-(1.34-z)*0.22
    ellipsoid('FinalButton_'+str(idx),(0.12,button_y,z),(0.009,0.006,0.009),brass,'J_Bip_C_Spine',20,12)
    # Small shirt studs down the exposed placket.
    ellipsoid('FinalShirtStud_'+str(idx),(-0.045,-0.186,z-0.025),(0.004,0.003,0.004),jacket_edge,'J_Bip_C_Spine',12,8)
# Chest welt pocket and waist pockets add tailored seams.
for side in [-1.0,1.0]:
    make_ribbon('FinalPocketWelt_'+str(side),[(side*0.12,-0.085,1.26),(side*0.16,-0.075,1.26)],0.004,piping,'J_Bip_C_Spine')
    make_ribbon('FinalWaistPocket_'+str(side),[(side*0.10,-0.13,1.04),(side*0.145,-0.11,1.04)],0.003,jacket_edge,'J_Bip_C_Spine')

# Full-length sleeves built as separate rigged pieces, with paired ivory stripes.
for side, prefix, upper_bone, lower_bone, hand_bone in [
    (-1.0,'R','J_Bip_R_UpperArm','J_Bip_R_LowerArm','J_Bip_R_Hand'),
    (1.0,'L','J_Bip_L_UpperArm','J_Bip_L_LowerArm','J_Bip_L_Hand')]:
    ellipsoid('FinalSleeve_Upper_'+prefix,(side*0.265,0.0,1.414),(0.112,0.055,0.050),jacket,upper_bone,32,20)
    ellipsoid('FinalSleeve_Forearm_'+prefix,(side*0.49,0.0,1.414),(0.115,0.052,0.048),jacket,lower_bone,32,20)
    ellipsoid('FinalCuff_'+prefix,(side*0.616,0.0,1.414),(0.026,0.05,0.045),jacket_edge,hand_bone,28,16)
# White high-top sneakers with rubber soles, eyelets and crossing laces.
for side,prefix,foot_bone in [(-1.0,'R','J_Bip_R_Foot'),(1.0,'L','J_Bip_L_Foot')]:
    bpy.ops.mesh.primitive_cube_add(size=1,location=(side*0.085,-0.045,0.075))
    shoe_obj=bpy.context.object; shoe_obj.name='FinalShoe_Upper_'+prefix; shoe_obj.dimensions=(0.09,0.22,0.06)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    shoe_bevel=shoe_obj.modifiers.new('Soft sneaker shape','BEVEL'); shoe_bevel.width=0.022; shoe_bevel.segments=4
    bpy.context.view_layer.objects.active=shoe_obj; bpy.ops.object.modifier_apply(modifier=shoe_bevel.name)
    for poly in shoe_obj.data.polygons: poly.use_smooth=True
    shoe_obj.data.materials.append(shoe); bind_to_bone(shoe_obj,foot_bone)
    # Sole is an elliptical rounded box with slightly darker rubber underneath.
    bpy.ops.mesh.primitive_cube_add(size=1,location=(side*0.085,-0.045,0.012))
    obj=bpy.context.object; obj.name='FinalShoe_Sole_'+prefix; obj.dimensions=(0.105,0.235,0.02)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel=obj.modifiers.new('Rounded rubber edge','BEVEL'); bevel.width=0.018; bevel.segments=3
    bpy.context.view_layer.objects.active=obj; bpy.ops.object.modifier_apply(modifier=bevel.name)
    obj.data.materials.append(sole); bind_to_bone(obj,foot_bone)
    # Lace eyelets and woven crossings sit on the toe-facing (-Y) shoe surface.
    for lace_idx in range(4):
        z=0.105-lace_idx*0.018; y=-0.12+lace_idx*0.035
        ellipsoid('FinalShoe_Eyelet_'+prefix+'_'+str(lace_idx),(side*0.085,y,z),(0.007,0.005,0.007),brass,foot_bone,12,8)
    for lace_idx in range(3):
        z=0.112-lace_idx*0.021; y=-0.112+lace_idx*0.035
        make_ribbon('FinalLace_'+prefix+'_'+str(lace_idx),[
            (side*0.060,y-0.012,z),(side*0.085,y,z+0.004),(side*0.110,y+0.012,z)
        ],0.003,lace,foot_bone)

# Subtle seams on the trousers, attached to the leg segments.
for side,prefix,upper_bone,lower_bone in [(-1.0,'R','J_Bip_R_UpperLeg','J_Bip_R_LowerLeg'),(1.0,'L','J_Bip_L_UpperLeg','J_Bip_L_LowerLeg')]:
    make_ribbon('FinalPants_OuterSeam_'+prefix,[(side*0.14, -0.105,0.90),(side*0.145,-0.10,0.68)],0.0025,jacket_edge,upper_bone)
    make_ribbon('FinalPants_LowerSeam_'+prefix,[(side*0.145,-0.095,0.52),(side*0.14,-0.09,0.19)],0.0025,jacket_edge,lower_bone)

# Set the saved Blender project to a clean idle pose and select the complete avatar.
scene=bpy.context.scene; scene.frame_set(1)
if rig.animation_data and bpy.data.actions.get('Idle'):
    rig.animation_data.action=bpy.data.actions['Idle']
    if rig.animation_data.action_slot is None and len(bpy.data.actions['Idle'].slots):
        rig.animation_data.action_slot=bpy.data.actions['Idle'].slots[0]
    scene.frame_set(1)
for obj in bpy.context.selected_objects: obj.select_set(False)
rig.select_set(True)
for obj in rig.children:
    if obj.type=='MESH': obj.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
bpy.ops.export_scene.gltf(filepath=OUT_GLB,export_format='GLB',use_selection=True,export_skins=True,
    export_animations=True,export_animation_mode='ACTIONS',export_apply=True,export_yup=True)
print('HERO_FINAL_EXPORTED',OUT_GLB,'garment_meshes',sum(1 for o in bpy.data.objects if o.name.startswith('Final')))

# Render a review portrait from the authored front (-Y) in an idle stance.
scene.render.engine='BLENDER_EEVEE'; scene.render.resolution_x=900; scene.render.resolution_y=1200; scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'; scene.render.film_transparent=False
scene.world.color=(0.16,0.16,0.19); scene.view_settings.view_transform='AgX'
pts=[]
for obj in [o for o in scene.objects if o.type=='MESH' and not o.name.startswith('Collider')]:
    for c in obj.bound_box: pts.append(obj.matrix_world@Vector(c))
center=Vector((0.0,0.0,0.85))
cam_data=bpy.data.cameras.new('HeroReviewCamera'); cam=bpy.data.objects.new('HeroReviewCamera',cam_data); scene.collection.objects.link(cam)
cam.location=(0,-7,0.9); cam.rotation_euler=(Vector(center)-cam.location).to_track_quat('-Z','Y').to_euler(); cam.data.type='ORTHO'; cam.data.ortho_scale=2.15; scene.camera=cam
for o in [o for o in scene.objects if o.type=='LIGHT']: bpy.data.objects.remove(o,do_unlink=True)
for name,loc,power,size,color in [('Key',(3,-4,4),1000,4,(1.0,.82,.68)),('Fill',(-3,-3,2),850,3,(.55,.7,1.0)),('Rim',(0,3,3),1200,2.5,(.45,.25,1.0))]:
    ld=bpy.data.lights.new(name,'AREA'); lo=bpy.data.objects.new(name,ld); scene.collection.objects.link(lo); lo.location=loc; ld.energy=power; ld.shape='DISK'; ld.size=size; lo.rotation_euler=(Vector(center)-lo.location).to_track_quat('-Z','Y').to_euler()
scene.render.filepath=PREVIEW
bpy.ops.render.render(write_still=True)
print('HERO_PREVIEW',PREVIEW)
