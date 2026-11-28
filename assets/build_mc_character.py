from pathlib import Path
import bpy
import math
import os
from mathutils import Vector

# Rebuild the hero as a smooth, anime-styled and fully animated game character.
ASSET_DIR = str(Path(__file__).resolve().parent)
OUT = os.path.join(ASSET_DIR, 'blender_source', 'mc_character_rigged.blend')

for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

def material(name, color, metallic=0.0, roughness=0.72, emission=None):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color, 1.0)
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    if emission:
        bsdf.inputs['Emission Color'].default_value = (*emission, 1.0)
        bsdf.inputs['Emission Strength'].default_value = 0.7
    return mat

JACKET = material('Jacket | charcoal black', (0.035, 0.04, 0.055))
PANTS = material('Trousers | near black', (0.025, 0.03, 0.045))
SHIRT = material('Shirt | warm white', (0.82, 0.83, 0.86))
TRIM = material('Jacket trim | ivory', (0.82, 0.84, 0.9), metallic=0.15)
RIBBON = material('Varsity ribbing | cool ivory', (0.72, 0.76, 0.84), metallic=0.05)
ACCENT = material('Varsity emblem | muted gold', (0.67, 0.48, 0.18), metallic=0.35, roughness=0.42)
SKIN = material('Skin | light neutral', (0.72, 0.53, 0.43))
HAIR = material('Hair | dark brown', (0.045, 0.027, 0.025))
HAIR_HIGHLIGHT = material('Hair | warm strand highlights', (0.12, 0.065, 0.045), roughness=0.42)
EYE_WHITE = material('Eyes | warm ivory', (0.92, 0.89, 0.84))
EYES = material('Eyes | golden amber', (0.95, 0.57, 0.12), metallic=0.08, roughness=0.3, emission=(0.12, 0.045, 0.005))
PUPIL = material('Eyes | deep brown pupil', (0.035, 0.024, 0.022), roughness=0.26)
HIGHLIGHT = material('Eyes | catchlight', (1.0, 0.96, 0.86), emission=(0.3, 0.27, 0.2))
SHOES = material('Sneakers | white', (0.86, 0.87, 0.9))
SWORD = material('Sword | worn steel', (0.46, 0.58, 0.72), metallic=0.72, roughness=0.28)
LEATHER = material('Sword grip | dark leather', (0.12, 0.055, 0.035))

def mesh_obj(name, mesh, loc, mat, scale=None, bevel=0.0):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if bevel and mesh.name.startswith('Cube'):
        mod = obj.modifiers.new('Soft tailored edges', 'BEVEL')
        mod.width = bevel
        mod.segments = 5
        obj.modifiers.new('Weighted corner normals', 'WEIGHTED_NORMAL')
    return obj

def cube(name, loc, dims, mat, bevel=0.04):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new('Soft tailored edges', 'BEVEL')
        mod.width = bevel
        mod.segments = 5
        obj.modifiers.new('Weighted corner normals', 'WEIGHTED_NORMAL')
    return obj

def sphere(name, loc, dims, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj

def capsule(name, loc, radius, depth, mat, axis='Z'):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (radius, radius, depth)
    if axis == 'X':
        obj.rotation_euler[1] = math.pi / 2
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj

def tapered_lock(name, base, tip, radius, mat):
    direction = Vector(tip) - Vector(base)
    bpy.ops.mesh.primitive_cone_add(
        vertices=10,
        radius1=radius,
        radius2=0.006,
        depth=direction.length,
        location=(Vector(base) + Vector(tip)) * 0.5,
    )
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj

def swept_hair_lock(name, points, radius, mat):
    control = [Vector(point) for point in points]
    centers = []
    for step in range(7):
        t = step / 6.0
        segment = min(int(t * (len(control) - 1)), len(control) - 2)
        local_t = t * (len(control) - 1) - segment
        p0 = control[max(segment - 1, 0)]
        p1 = control[segment]
        p2 = control[segment + 1]
        p3 = control[min(segment + 2, len(control) - 1)]
        point = 0.5 * ((2.0 * p1) + (-p0 + p2) * local_t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * local_t**2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * local_t**3)
        centers.append(point)
    scales = [0.025, 0.58, 0.88, 1.0, 0.88, 0.58, 0.025]
    sides = 12
    vertices = []
    faces = []
    for ring, center in enumerate(centers):
        tangent = (centers[min(ring + 1, len(centers) - 1)] - centers[max(ring - 1, 0)]).normalized()
        side = tangent.cross(Vector((0, 1, 0)))
        if side.length < 0.05:
            side = tangent.cross(Vector((1, 0, 0)))
        side.normalize()
        depth = side.cross(tangent).normalized()
        for index in range(sides):
            angle = 2.0 * math.pi * index / sides
            point = center + side * (math.cos(angle) * radius * scales[ring]) + depth * (math.sin(angle) * radius * scales[ring] * 0.76)
            vertices.append(tuple(point))
    for ring in range(len(centers) - 1):
        for index in range(sides):
            a = ring * sides + index
            b = ring * sides + (index + 1) % sides
            c = (ring + 1) * sides + (index + 1) % sides
            d = (ring + 1) * sides + index
            faces.append((a, b, c, d))
    faces.append(tuple(range(sides - 1, -1, -1)))
    faces.append(tuple((len(centers) - 1) * sides + index for index in range(sides)))
    mesh = bpy.data.meshes.new(name + ' | swept mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj

def tailored_torso(name, profile, mat):
    sides = 24
    vertices = []
    faces = []
    for z, radius_x, radius_y in profile:
        for index in range(sides):
            angle = 2.0 * math.pi * index / sides
            vertices.append((math.cos(angle) * radius_x, math.sin(angle) * radius_y, z))
    for ring in range(len(profile) - 1):
        for index in range(sides):
            a = ring * sides + index
            b = ring * sides + (index + 1) % sides
            c = (ring + 1) * sides + (index + 1) % sides
            d = (ring + 1) * sides + index
            faces.append((a, b, c, d))
    faces.append(tuple(range(sides - 1, -1, -1)))
    faces.append(tuple((len(profile) - 1) * sides + index for index in range(sides)))
    mesh = bpy.data.meshes.new(name + ' | tailored mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj

def jacket_panel(name, outline, y_front, mat):
    count = len(outline)
    y_back = y_front + 0.012
    center_x = sum(point[0] for point in outline) / count
    center_z = sum(point[1] for point in outline) / count
    vertices = [(x, y_front, z) for x, z in outline]
    vertices.append((center_x, y_front, center_z))
    vertices += [(x, y_back, z) for x, z in outline]
    vertices.append((center_x, y_back, center_z))
    back_center = 2 * count + 1
    faces = []
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((count, nxt, index))
        faces.append((back_center, count + 1 + index, count + 1 + nxt))
        faces.append((index, nxt, count + 1 + nxt, count + 1 + index))
    mesh = bpy.data.meshes.new(name + ' | fabric mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj

def sword_blade(name, x, y, z0, z1, width, thickness, mat):
    outline = [(-width * 0.43, z0), (-width * 0.50, z0 + 0.10),
               (-width * 0.50, z1 - 0.14), (0.0, z1),
               (width * 0.50, z1 - 0.14), (width * 0.50, z0 + 0.10),
               (width * 0.43, z0)]
    vertices = [(x + px, y + py, z) for py in (-thickness * 0.5, thickness * 0.5) for px, z in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(range(n, 2 * n))]
    for i in range(n):
        faces.append((i, (i + 1) % n, (i + 1) % n + n, i + n))
    mesh = bpy.data.meshes.new(name + ' | forged mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bevel = obj.modifiers.new('Worn blade edge', 'BEVEL')
    bevel.width = 0.012
    bevel.segments = 2
    obj.modifiers.new('Blade normals', 'WEIGHTED_NORMAL')
    return obj

def angled_sword_blade(name, outline, y, thickness, mat):
    # 2D silhouette lets the starter blade hang down and away from the hand,
    # like the reference pose, instead of standing upright beside the body.
    vertices = [(x, y + py, z) for py in (-thickness * 0.5, thickness * 0.5) for x, z in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(range(n, 2 * n))]
    for i in range(n):
        faces.append((i, (i + 1) % n, (i + 1) % n + n, i + n))
    mesh = bpy.data.meshes.new(name + ' | forged mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bevel = obj.modifiers.new('Worn blade edge', 'BEVEL')
    bevel.width = 0.012
    bevel.segments = 2
    obj.modifiers.new('Blade normals', 'WEIGHTED_NORMAL')
    return obj

def anatomical_limb(name, start, end, radius_x, radius_y, mat):
    start_v = Vector(start)
    direction = Vector(end) - start_v
    forward = direction.normalized()
    side = forward.cross(Vector((0, 1, 0)))
    if side.length < 0.05:
        side = forward.cross(Vector((1, 0, 0)))
    side.normalize()
    depth = side.cross(forward).normalized()
    profile = [(0.0, 0.58), (0.09, 0.82), (0.25, 1.0), (0.56, 0.93), (0.82, 0.80), (0.96, 0.68), (1.0, 0.58)]
    sides = 16
    vertices = []
    faces = []
    for along, shape in profile:
        center = start_v + direction * along
        for index in range(sides):
            angle = 2.0 * math.pi * index / sides
            point = center + side * (math.cos(angle) * radius_x * shape) + depth * (math.sin(angle) * radius_y * shape)
            vertices.append(tuple(point))
    for ring in range(len(profile) - 1):
        for index in range(sides):
            a = ring * sides + index
            b = ring * sides + (index + 1) % sides
            c = (ring + 1) * sides + (index + 1) % sides
            d = (ring + 1) * sides + index
            faces.append((a, b, c, d))
    faces.append(tuple(range(sides - 1, -1, -1)))
    faces.append(tuple((len(profile) - 1) * sides + index for index in range(sides)))
    mesh = bpy.data.meshes.new(name + ' | anatomy mesh')
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj

parts = []
def add(obj, bone):
    parts.append((obj, bone))

# Torso, open jacket panels, shirt, lapels and collar stripes. The jacket is a
# soft tailored silhouette instead of a box, matching the supplied character art.
add(tailored_torso('Jacket body', [
    (0.96, 0.245, 0.17), (1.02, 0.31, 0.20), (1.18, 0.35, 0.22),
    (1.48, 0.39, 0.23), (1.63, 0.37, 0.22), (1.72, 0.27, 0.18),
    (1.77, 0.20, 0.14),
], JACKET), 'Spine')
add(jacket_panel('White shirt | left half', [(-0.145, 1.70), (-0.065, 1.70), (0.0, 1.59), (0.0, 1.12), (-0.16, 1.12)], -0.255, SHIRT), 'Spine')
add(jacket_panel('White shirt | right half', [(0.065, 1.70), (0.145, 1.70), (0.16, 1.12), (0.0, 1.12), (0.0, 1.59)], -0.255, SHIRT), 'Spine')
# Stand collar around the neck, with a pair of small ivory tabs from the art.
add(cube('High uniform collar', (0, 0.035, 1.72), (0.34, 0.25, 0.19), JACKET, 0.035), 'Spine')
for side in (-1, 1):
    tab = cube('Collar tab', (side * 0.09, -0.105, 1.77), (0.025, 0.018, 0.09), RIBBON, 0.006)
    tab.rotation_euler[1] = side * -0.14
    add(tab, 'Spine')
for side in (-1, 1):
    panel_points = [
        (side * 0.14, 1.75), (side * 0.28, 1.66), (side * 0.26, 1.46),
        (side * 0.22, 1.07), (side * 0.12, 1.05), (side * 0.08, 1.48),
    ]
    add(jacket_panel('Open varsity jacket front', panel_points, -0.278, JACKET), 'Spine')
    add(sphere('Jacket button', (side * 0.22, -0.304, 1.30), (0.035, 0.018, 0.035), TRIM), 'Spine')
    add(cube('Jacket hem stripe', (side * 0.22, -0.294, 1.00), (0.18, 0.018, 0.035), TRIM, 0.008), 'Spine')
    # A second narrow line turns the simple dark jacket into the striped varsity jacket from the reference.
    collar_stripe = cube('Collar piping', (side * 0.085, -0.307, 1.65), (0.025, 0.018, 0.18), RIBBON, 0.008)
    collar_stripe.rotation_euler[1] = -side * 0.38
    add(collar_stripe, 'Spine')
    add(cube('Pocket welt', (side * 0.235, -0.302, 1.22), (0.14, 0.018, 0.025), RIBBON, 0.006), 'Spine')
    add(cube('Cuff ribbing', (side * 0.57, -0.09, 1.25), (0.19, 0.018, 0.035), RIBBON, 0.008), 'Forearm.' + ('L' if side < 0 else 'R'))
    add(cube('Cuff accent', (side * 0.57, -0.09, 1.29), (0.19, 0.018, 0.018), TRIM, 0.006), 'Forearm.' + ('L' if side < 0 else 'R'))

# A small, restrained embroidered varsity mark sits off-centre on the jacket.
add(sphere('Chest emblem', (0.235, -0.306, 1.48), (0.035, 0.012, 0.045), ACCENT), 'Spine')
for button_z in (1.40, 1.25, 1.10):
    add(sphere('Jacket snap', (0.0, -0.304, button_z), (0.026, 0.014, 0.026), TRIM), 'Spine')

# Head, fringe, hair cap and golden eyes (the face points toward -Y).
add(tailored_torso('Tapered anime face', [
    (1.73, 0.075, 0.105), (1.78, 0.125, 0.155), (1.88, 0.17, 0.185),
    (2.02, 0.19, 0.19), (2.14, 0.17, 0.17), (2.24, 0.11, 0.11),
], SKIN), 'Head')
add(capsule('Neck', (0, 0.0, 1.78), 0.09, 0.12, SKIN), 'Head')
for side in (-1, 1):
    add(sphere('Ear', (side * 0.213, -0.005, 1.98), (0.10, 0.10, 0.16), SKIN), 'Head')
add(sphere('Hair cap', (0, 0.015, 2.17), (0.45, 0.40, 0.33), HAIR), 'Head')
# Layered pointed locks give the fringe and crown the silhouette in the supplied anime portrait.
for index, (x, z, tip_x, tip_z, radius) in enumerate([
    (-0.22, 2.20, -0.29, 2.05, 0.075), (-0.14, 2.22, -0.20, 2.00, 0.08),
    (-0.05, 2.23, -0.105, 2.045, 0.075), (0.05, 2.23, 0.105, 2.035, 0.075),
    (0.15, 2.21, 0.20, 2.01, 0.08), (0.23, 2.18, 0.29, 2.06, 0.075),
    (-0.29, 2.18, -0.38, 2.13, 0.065), (0.29, 2.18, 0.38, 2.13, 0.065),
]):
    base = (x, -0.17, z)
    tip = (tip_x, -0.285, tip_z)
    middle = ((x + tip_x) * 0.5, -0.265, (z + tip_z) * 0.5 + 0.025)
    before_tip = ((x + tip_x * 2.0) / 3.0, -0.292, (z + tip_z * 2.0) / 3.0)
    add(swept_hair_lock('Anime fringe lock %02d' % index, [base, middle, before_tip, tip], radius * 0.55, HAIR), 'Head')
# Swept crown layers break up the rounded cap and give the hair the layered,
# tousled silhouette of the supplied design.
for index, (base_x, tip_x, lift) in enumerate([
    (-0.36, -0.20, 0.10), (-0.28, -0.08, 0.15), (-0.17, 0.02, 0.18),
    (-0.04, 0.14, 0.17), (0.10, 0.24, 0.13), (0.24, 0.34, 0.08),
]):
    add(swept_hair_lock('Layered crown lock %02d' % index,
        [(base_x, 0.08, 2.18), (base_x * 0.42, -0.03, 2.29 + lift * 0.18),
         (tip_x * 0.72, -0.14, 2.32 + lift * 0.34), (tip_x, -0.21, 2.27 + lift * 0.25)],
        0.055, HAIR), 'Head')
# Fine chestnut strands catch the light without changing the hair's dark color.
for side in (-1, 1):
    add(swept_hair_lock('Chestnut hair streak',
        [(side * 0.30, 0.025, 2.34), (side * 0.17, -0.17, 2.38),
         (side * 0.04, -0.29, 2.31), (side * -0.04, -0.30, 2.22)],
        0.013, HAIR_HIGHLIGHT), 'Head')
for side in (-1, 1):
    add(sphere('Side hair volume', (side * 0.205, -0.01, 2.03), (0.15, 0.27, 0.34), HAIR), 'Head')
    add(swept_hair_lock('Long side lock', [(side * 0.22, -0.04, 2.03), (side * 0.24, -0.08, 1.96), (side * 0.25, -0.10, 1.87), (side * 0.25, -0.10, 1.80)], 0.045, HAIR), 'Head')
    add(sphere('Eye white', (side * 0.095, -0.179, 1.99), (0.12, 0.03, 0.062), EYE_WHITE), 'Head')
    add(sphere('Golden iris', (side * 0.095, -0.202, 1.99), (0.052, 0.022, 0.054), EYES), 'Head')
    add(sphere('Dark pupil', (side * 0.095, -0.22, 1.99), (0.025, 0.014, 0.037), PUPIL), 'Head')
    add(sphere('Eye catchlight', (side * 0.080, -0.237, 2.008), (0.014, 0.009, 0.016), HIGHLIGHT), 'Head')
    add(swept_hair_lock('Tapered brow', [(side * 0.045, -0.195, 2.067), (side * 0.10, -0.197, 2.085), (side * 0.15, -0.184, 2.078)], 0.012, HAIR), 'Head')
add(cube('Small mouth', (0, -0.184, 1.84), (0.06, 0.012, 0.009), HAIR, 0.004), 'Head')
add(sphere('Nose bridge', (0, -0.19, 1.92), (0.028, 0.038, 0.075), SKIN), 'Head')
add(sphere('Nose tip', (0, -0.214, 1.90), (0.036, 0.03, 0.03), SKIN), 'Head')

# Sleeves, hands, trousers and white sneakers.
for side, suffix in ((-1, 'L'), (1, 'R')):
    add(anatomical_limb('Upper sleeve.' + suffix, (side * 0.36, 0, 1.61), (side * 0.50, -0.005, 1.34), 0.12, 0.11, JACKET), 'UpperArm.' + suffix)
    add(anatomical_limb('Lower sleeve.' + suffix, (side * 0.50, -0.005, 1.34), (side * 0.63, -0.015, 1.12), 0.095, 0.09, JACKET), 'Forearm.' + suffix)
    add(sphere('Hand.' + suffix, (side * 0.63, -0.015, 1.10), (0.16, 0.13, 0.18), SKIN), 'Hand.' + suffix)
    for finger_index in range(4):
        finger_x = side * (0.575 + finger_index * 0.035)
        finger_length = 0.085 + (0.025 if finger_index in (1, 2) else 0.0)
        add(anatomical_limb('Finger %d.' % finger_index + suffix,
            (finger_x, -0.045, 1.07), (finger_x + side * 0.005, -0.075, 1.07 - finger_length),
            0.018, 0.018, SKIN), 'Hand.' + suffix)
    add(anatomical_limb('Thumb.' + suffix,
        (side * 0.69, -0.025, 1.12), (side * 0.73, -0.07, 1.05), 0.024, 0.022, SKIN), 'Hand.' + suffix)
    # Narrow satin double stripes run along each sleeve like the reference jacket.
    for offset in (-0.035, 0.005):
        add(anatomical_limb('Sleeve stripe upper.' + suffix,
            (side * (0.36 + offset), -0.105, 1.59),
            (side * (0.50 + offset), -0.105, 1.35), 0.012, 0.009, RIBBON), 'UpperArm.' + suffix)
        add(anatomical_limb('Sleeve stripe lower.' + suffix,
            (side * (0.50 + offset), -0.105, 1.34),
            (side * (0.63 + offset), -0.105, 1.13), 0.011, 0.008, RIBBON), 'Forearm.' + suffix)
    add(anatomical_limb('Trouser leg.' + suffix, (side * 0.19, 0.015, 0.97), (side * 0.19, 0.015, 0.53), 0.12, 0.13, PANTS), 'Thigh.' + suffix)
    add(anatomical_limb('Lower trouser.' + suffix, (side * 0.19, 0.015, 0.54), (side * 0.19, 0.015, 0.15), 0.09, 0.095, PANTS), 'Shin.' + suffix)
    add(cube('Sneaker sole.' + suffix, (side * 0.19, -0.09, 0.035), (0.26, 0.43, 0.07), RIBBON, 0.03), 'Foot.' + suffix)
    add(cube('White sneaker.' + suffix, (side * 0.19, -0.09, 0.105), (0.25, 0.42, 0.15), SHOES, 0.07), 'Foot.' + suffix)
    for lace_index in range(4):
        lace = cube('Sneaker lace.' + suffix, (side * 0.19, -0.245 + lace_index * 0.065, 0.165), (0.13, 0.018, 0.012), TRIM, 0.006)
        lace.rotation_euler[2] = 0.10 if lace_index % 2 else -0.10
        add(lace, 'Foot.' + suffix)

# Worn steel starter sword, held low with its point angled toward the ground.
add(angled_sword_blade('Sword blade', [(0.61, 1.04), (0.67, 0.96), (0.365, 0.55), (0.03, 0.18), (0.305, 0.63)], -0.12, 0.035, SWORD), 'Hand.R')
guard = cube('Sword crossguard', (0.64, -0.12, 1.10), (0.34, 0.075, 0.07), SWORD, 0.025)
guard.rotation_euler[1] = -0.18
add(guard, 'Hand.R')
grip = cube('Sword grip', (0.66, -0.12, 1.23), (0.075, 0.075, 0.22), LEATHER, 0.02)
grip.rotation_euler[1] = -0.18
add(grip, 'Hand.R')

# Character skeleton. Body pieces are bone-parented so the prototype animates cleanly.
arm_data = bpy.data.armatures.new('MC_Rig')
rig = bpy.data.objects.new('MC_Rig', arm_data)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
specs = {
    'Root': ((0, 0, 0.05), (0, 0, 0.95), None),
    'Spine': ((0, 0, 0.88), (0, 0, 1.69), 'Root'),
    'Head': ((0, 0, 1.62), (0, 0, 2.12), 'Spine'),
    'UpperArm.L': ((-0.31, 0, 1.58), (-0.51, 0, 1.31), 'Spine'),
    'Forearm.L': ((-0.51, 0, 1.31), (-0.63, 0, 1.12), 'UpperArm.L'),
    'Hand.L': ((-0.63, 0, 1.12), (-0.67, 0, 1.02), 'Forearm.L'),
    'UpperArm.R': ((0.31, 0, 1.58), (0.51, 0, 1.31), 'Spine'),
    'Forearm.R': ((0.51, 0, 1.31), (0.63, 0, 1.12), 'UpperArm.R'),
    'Hand.R': ((0.63, 0, 1.12), (0.67, 0, 1.02), 'Forearm.R'),
    'Thigh.L': ((-0.19, 0, 0.98), (-0.19, 0, 0.52), 'Root'),
    'Shin.L': ((-0.19, 0, 0.52), (-0.19, 0, 0.16), 'Thigh.L'),
    'Foot.L': ((-0.19, 0, 0.16), (-0.19, -0.25, 0.08), 'Shin.L'),
    'Thigh.R': ((0.19, 0, 0.98), (0.19, 0, 0.52), 'Root'),
    'Shin.R': ((0.19, 0, 0.52), (0.19, 0, 0.16), 'Thigh.R'),
    'Foot.R': ((0.19, 0, 0.16), (0.19, -0.25, 0.08), 'Shin.R'),
}

# The source drawing has a lean, long-legged proportion. Stretch the legs and
# lower torso while keeping the head size stable, then apply that same change
# to the skeleton so every mesh remains attached during all three animations.
def anime_proportion(point):
    x, y, z = point
    z = z * 1.24 if z < 1.5 else 1.86 + (z - 1.5) * 1.08 if z < 1.8 else z + 0.384
    return (x * 0.92, y, z)

for obj, _bone_name in parts:
    matrix = obj.matrix_world.copy()
    for vertex in obj.data.vertices:
        world_point = matrix @ vertex.co
        point = anime_proportion(world_point)
        vertex.co = point
    obj.location = (0, 0, 0)
    obj.rotation_euler = (0, 0, 0)
    obj.scale = (1, 1, 1)

specs = {
    name: (anime_proportion(head), anime_proportion(tail), parent)
    for name, (head, tail, parent) in specs.items()
}
bones = {}
for name, (head, tail, parent) in specs.items():
    bone = arm_data.edit_bones.new(name)
    bone.head, bone.tail = head, tail
    if parent:
        bone.parent = arm_data.edit_bones[parent]
    bones[name] = bone
bpy.ops.object.mode_set(mode='OBJECT')
rig.show_in_front = True
rig.display_type = 'WIRE'

for obj, bone_name in parts:
    world = obj.matrix_world.copy()
    obj.parent = rig
    obj.parent_type = 'BONE'
    obj.parent_bone = bone_name
    obj.matrix_world = world

# Three short reusable actions for Godot: looping idle, run cycle, and sword slash.
def make_action(name, frame_values, pose_function):
    action = bpy.data.actions.new(name)
    # Keep each clip alive when Blender replaces the active action on the rig.
    # The glTF exporter can then include all three named clips.
    action.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = action
    for frame in frame_values:
        bpy.context.scene.frame_set(frame)
        for pb in rig.pose.bones:
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = (0, 0, 0)
        pose_function(frame)
        for pb in rig.pose.bones:
            if pb.name != 'Root':
                pb.keyframe_insert(data_path='rotation_euler', frame=frame, group=pb.name)
    return action

def idle_pose(frame):
    phase = math.sin((frame - 1) * math.pi / 24)
    rig.pose.bones['Head'].rotation_euler[1] = 0.025 * phase
    rig.pose.bones['Spine'].rotation_euler[0] = 0.012 * phase
    rig.pose.bones['UpperArm.L'].rotation_euler[0] = 0.025 * phase
    rig.pose.bones['UpperArm.R'].rotation_euler[0] = -0.025 * phase

def run_pose(frame):
    phase = math.sin((frame - 1) * math.pi / 8)
    rig.pose.bones['Thigh.L'].rotation_euler[0] = 0.52 * phase
    rig.pose.bones['Thigh.R'].rotation_euler[0] = -0.52 * phase
    rig.pose.bones['Shin.L'].rotation_euler[0] = max(0, -phase) * 0.42
    rig.pose.bones['Shin.R'].rotation_euler[0] = max(0, phase) * 0.42
    rig.pose.bones['UpperArm.L'].rotation_euler[0] = -0.42 * phase
    rig.pose.bones['UpperArm.R'].rotation_euler[0] = 0.24 * phase
    rig.pose.bones['Spine'].rotation_euler[1] = 0.035 * phase

def attack_pose(frame):
    amount = {1: 0.0, 4: -0.2, 7: -1.15, 10: 0.48, 14: 0.0}[frame]
    rig.pose.bones['UpperArm.R'].rotation_euler[0] = amount * 0.68
    rig.pose.bones['Forearm.R'].rotation_euler[0] = -0.55 if frame in (7, 10) else 0.0
    rig.pose.bones['Spine'].rotation_euler[1] = 0.22 if frame == 7 else (-0.10 if frame == 10 else 0.0)

idle = make_action('Idle', [1, 13, 25], idle_pose)
run = make_action('Run', [1, 5, 9, 13, 17], run_pose)
attack = make_action('SwordAttack', [1, 4, 7, 10, 14], attack_pose)
rig.animation_data.action = idle
rig['animation_names'] = 'Idle, Run, SwordAttack'

# Stage the character in a clean front view and save this as a new source file.
for obj in list(bpy.data.objects):
    if obj.type == 'CAMERA' or obj.type == 'LIGHT':
        bpy.data.objects.remove(obj, do_unlink=True)
scene = bpy.context.scene
scene.frame_start = 1
scene.frame_end = 25
scene.frame_set(1)
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.wm.save_as_mainfile(filepath=OUT)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(ASSET_DIR, 'mc_character.glb'),
    export_format='GLB',
    export_animations=True,
    export_animation_mode='ACTIONS',
)
print('Created rigged MC with Idle, Run, and SwordAttack actions:', OUT)
