"""Low-poly survival mage character generator for Blender 3.6+.

Run:
  blender --background --python lowpoly_survivor_generator.py

Creates lowpoly_survivor_mage.blend and lowpoly_survivor_mage.glb beside this script.
The starting character is unarmed (no staff). It includes a starter humanoid rig
and named animation clips for a Godot-friendly glTF import. Stylized low-poly
interpretation; polish/validation is still recommended before production.
"""
import bpy, math, os
from mathutils import Vector

OUT_DIR = os.path.dirname(os.path.abspath(__file__))
BLEND_PATH = os.path.join(OUT_DIR, 'lowpoly_survivor_mage.blend')
GLB_PATH = os.path.join(OUT_DIR, 'lowpoly_survivor_mage.glb')

# Clear scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.materials, bpy.data.meshes, bpy.data.curves, bpy.data.armatures):
    pass

# Palette: midnight navy, frost blue, arctic fur, steel, warm brass, arcane crystal

def mat(name, color, metallic=0.0, rough=0.75, emission=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (*color, 1)
    p.inputs['Metallic'].default_value = metallic
    p.inputs['Roughness'].default_value = rough
    if emission:
        p.inputs['Emission Color'].default_value = (*color, 1)
        p.inputs['Emission Strength'].default_value = emission
    return m

navy = mat('Midnight navy | coat', (0.035,0.065,0.12))
navy2 = mat('Blue black | panels', (0.065,0.105,0.18))
blue = mat('Frost blue | shirt', (0.12,0.28,0.43))
steel = mat('Cold steel', (0.18,0.26,0.34), 0.55, 0.35)
fur = mat('Arctic fur', (0.72,0.78,0.82))
furshade = mat('Fur shadow', (0.42,0.51,0.61))
brass = mat('Warm brass', (0.55,0.31,0.10), 0.7, 0.3)
leather = mat('Dark leather', (0.16,0.105,0.075))
skin = mat('Warm skin', (0.67,0.43,0.31))
hair = mat('Charcoal hair', (0.025,0.035,0.055))
hairhi = mat('Hair facets', (0.075,0.10,0.15))
glass = mat('Glasses | steel', (0.3,0.42,0.5), 0.75, 0.22)
crystal = mat('Arcane crystal | luminous cyan', (0.04,0.52,0.95), 0.25, 0.2, 1.2)
crystal2 = mat('Crystal facets | ice', (0.35,0.85,1.0), 0.15, 0.18, 0.7)
stone = mat('Display plinth | slate', (0.12,0.17,0.22), 0.2, 0.6)

# Helpers
def assign(obj, material):
    if material: obj.data.materials.append(material)
    return obj

def uv(name, loc, scale, material, seg=10, rings=6):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, location=loc)
    o=bpy.context.object; o.name=name; o.scale=scale; assign(o,material)
    bpy.ops.object.shade_flat(); return o

def ico(name, loc, scale, material, subdivisions=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=loc)
    o=bpy.context.object; o.name=name; o.scale=scale; assign(o,material); bpy.ops.object.shade_flat(); return o

def cube(name, loc, scale, material, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o=bpy.context.object; o.name=name; o.dimensions=scale; bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); assign(o,material)
    if bevel:
        mod=o.modifiers.new('Soft low-poly edges','BEVEL'); mod.width=bevel; mod.segments=1
        o.modifiers.new('Weighted corner normals','WEIGHTED_NORMAL')
    return o

def cyl(name, loc, radius, depth, material, vertices=8, axis='Z'):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    o=bpy.context.object; o.name=name; assign(o,material)
    if axis=='Y': o.rotation_euler[0]=math.pi/2
    elif axis=='X': o.rotation_euler[1]=math.pi/2
    bpy.ops.object.shade_flat(); return o

def cone_between(name, a, b, r1, r2, material, vertices=7):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=r1, radius2=r2, depth=d.length, location=(a+b)/2)
    o=bpy.context.object; o.name=name; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); assign(o,material); bpy.ops.object.shade_flat(); return o

def mesh_obj(name, verts, faces, material):
    me=bpy.data.meshes.new(name+'Mesh'); me.from_pydata(verts,[],faces); me.materials.append(material); me.update()
    ob=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(ob); return ob

# Armature with game-friendly humanoid hierarchy
arm_data=bpy.data.armatures.new('SurvivorMage_Rig')
rig=bpy.data.objects.new('Survivor Mage | Humanoid Rig',arm_data); bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active=rig; rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
def bone(name, head, tail, parent=None):
    b=arm_data.edit_bones.new(name); b.head=head; b.tail=tail
    if parent: b.parent=arm_data.edit_bones[parent]
    return b
bone('root',(0,0,0.12),(0,0,0.75))
bone('spine',(0,0,0.75),(0,0,1.75),'root')
bone('head',(0,0,1.75),(0,0,2.72),'spine')
bone('upper_arm.L',(-0.24,0,1.62),(-0.57,0,1.23),'spine')
bone('forearm.L',(-0.57,0,1.23),(-0.73,-0.03,0.93),'upper_arm.L')
bone('hand.L',(-0.73,-0.03,0.93),(-0.78,-0.06,0.75),'forearm.L')
bone('upper_arm.R',(0.24,0,1.62),(0.56,0,1.24),'spine')
bone('forearm.R',(0.56,0,1.24),(0.68,-0.02,0.95),'upper_arm.R')
bone('hand.R',(0.68,-0.02,0.95),(0.70,-0.05,0.77),'forearm.R')
bone('thigh.L',(-0.16,0,0.82),(-0.17,0,0.43),'root')
bone('shin.L',(-0.17,0,0.43),(-0.18,0,0.12),'thigh.L')
bone('foot.L',(-0.18,0,0.12),(-0.18,-0.20,0.08),'shin.L')
bone('thigh.R',(0.16,0,0.82),(0.17,0,0.43),'root')
bone('shin.R',(0.17,0,0.43),(0.18,0,0.12),'thigh.R')
bone('foot.R',(0.18,0,0.12),(0.18,-0.20,0.08),'shin.R')
bpy.ops.object.mode_set(mode='OBJECT'); rig.select_set(False)

# Keep each low-poly part rigidly attached to a bone. This makes a useful
# starter rig with cleanly separated game-asset parts and editable hierarchy.
def attach(obj, bone_name):
    world=obj.matrix_world.copy(); obj.parent=rig; obj.parent_type='BONE'; obj.parent_bone=bone_name
    obj.matrix_world=world
    return obj

def part(obj, b): return attach(obj,b)

# Body / checked shirt / belt
part(uv('Shirt torso',(0,0,1.43),(0.32,0.20,0.43),blue,8,5),'spine')
part(cube('Shirt placket',(0,-0.205,1.48),(0.045,0.022,0.46),steel),'spine')
for z in (1.35,1.46,1.57):
    for x in (-0.13,0.13): part(cube('Shirt check',(x,-0.211,z),(0.055,0.018,0.035),navy2),'spine')
part(cube('Waist belt',(0,-0.015,1.02),(0.67,0.44,0.11),leather),'root')
part(cube('Belt buckle',(0,-0.246,1.02),(0.13,0.035,0.12),brass),'root')

# Long angular coat shell: front and back pieces, faceted trapezoid panels.
# front faces toward -Y. Broad panels flare slightly toward the ankle.
def coat_panel(name, x0, x1, material, y=-0.17, ztop=1.37, zbot=0.12):
    # a tapered, shallow garment panel with visible polygon facets
    verts=[(x0,y,ztop),(x1,y,ztop),(x1*1.28,y+0.035,zbot),(x0*1.28,y+0.035,zbot),
           ((x0+x1)/2,y-0.035,ztop-0.12),((x0+x1)/2*1.28,y-0.02,(ztop+zbot)/2)]
    faces=[(0,4,5),(4,1,5),(1,2,5),(2,3,5),(3,0,5),(0,1,4)]
    return part(mesh_obj(name,verts,faces,material),'root')
coat_panel('Coat front | left skirt',-0.29,-0.035,navy)
coat_panel('Coat front | right skirt',0.035,0.29,navy2)
# Rear coat cape/hem, broad silhouette
verts=[(-0.34,0.14,1.40),(0.34,0.14,1.40),(0.43,0.19,0.12),(0,0.22,0.10),(-0.43,0.19,0.12),(0,0.12,0.67)]
faces=[(0,1,5),(1,2,5),(2,3,5),(3,4,5),(4,0,5)]
part(mesh_obj('Long rear coat | faceted hem',verts,faces,navy),'root')
# Lapels, seams, straps, buckles
for s in (-1,1):
    lap=part(cube('Angular coat lapel',(s*0.15,-0.225,1.63),(0.16,0.055,0.42),navy2,0.018),'spine'); lap.rotation_euler[1]=s*0.18
    part(cube('Coat seam',(s*0.26,-0.206,0.73),(0.025,0.025,0.85),steel),'root')
    strap=part(cube('Cross-body utility strap',(s*0.12,-0.245,1.18),(0.075,0.035,0.62),leather,0.01),'spine'); strap.rotation_euler[1]=s*0.28
    part(cube('Strap clasp',(s*0.13,-0.27,1.08),(0.10,0.025,0.09),brass),'spine')
# Fur collar, triangular tufts around shoulders
part(uv('Fur collar base',(0,0,1.79),(0.43,0.26,0.16),furshade,9,4),'spine')
for i in range(11):
    x=-0.39+i*0.078
    # angular overlapping tufts
    part(cone_between('Fur collar tuft',(x,-0.12,1.83),(x*1.08,-0.14,1.65+0.06*(i%2)),0.09,0.006,fur,5),'spine')

# Head, ears, neck, hair and face; face points forward (-Y)
part(cyl('Neck',(0,0,1.86),0.105,0.22,skin,8),'head')
part(uv('Face',(0,-0.015,2.16),(0.24,0.22,0.31),skin,10,7),'head')
for s in (-1,1):
    part(uv('Ear',(s*0.235,-0.005,2.18),(0.055,0.075,0.09),skin,7,4),'head')
    part(uv('Eye',(s*0.088,-0.218,2.22),(0.027,0.018,0.025),hair,8,5),'head')
    part(uv('Eye glint',(s*0.088,-0.235,2.226),(0.008,0.006,0.008),fur,6,4),'head')
# nose / brows / mouth
part(ico('Nose',(0,-0.238,2.15),(0.035,0.045,0.065),skin,1),'head')
for s in (-1,1):
    brow=part(cube('Eyebrow',(s*0.09,-0.225,2.275),(0.09,0.025,0.025),hair),'head'); brow.rotation_euler[1]=s*0.08
part(cube('Mouth',(0,-0.224,2.035),(0.075,0.012,0.012),leather),'head')
# messy faceted hair cap and individual spikes
part(ico('Hair cap',(0,0.005,2.40),(0.27,0.24,0.19),hair,2),'head')
for i in range(13):
    x=-0.25+i*0.041
    z=2.43+0.055*math.sin(i*1.7)
    p=part(ico('Hair clump',(x,-0.09,z),(0.10,0.15,0.10),hair if i%3 else hairhi,1),'head')
# Glasses: two rims and bridge, positioned in front
for s in (-1,1):
    rim=part(cube('Glasses frame',(s*0.088,-0.245,2.215),(0.15,0.025,0.12),glass,0.025),'head')
    # open lens look created by dark inset, with bars making frame readable
    part(cube('Glasses lens',(s*0.088,-0.262,2.215),(0.115,0.009,0.083),navy2,0.012),'head')
    part(cube('Glasses top rim',(s*0.088,-0.272,2.274),(0.15,0.018,0.018),glass),'head')
    part(cube('Glasses bottom rim',(s*0.088,-0.272,2.156),(0.15,0.018,0.018),glass),'head')
part(cube('Glasses bridge',(0,-0.275,2.215),(0.045,0.018,0.018),glass),'head')

# Arms / articulated silhouette, cuffs and gloves
for s, side in ((-1,'L'),(1,'R')):
    part(uv('Shoulder coat',(s*0.34,0,1.58),(0.19,0.20,0.22),navy2,8,5),'spine')
    sleeve=part(cone_between('Upper coat sleeve',(s*0.38,0,1.55),(s*0.57,-0.005,1.23),0.15,0.12,navy,8),'upper_arm.'+side)
    part(cyl('Sleeve cuff',(s*0.58,-0.005,1.20),0.125,0.12,steel,8),'forearm.'+side)
    part(cone_between('Forearm glove',(s*0.59,-0.01,1.17),(s*0.69,-0.06,0.91),0.115,0.085,navy2,7),'forearm.'+side)
    part(uv('Glove hand',(s*0.70,-0.06,0.86),(0.09,0.09,0.12),leather,7,4),'hand.'+side)

# Legs and white angular boots, visible below coat
for s, side in ((-1,'L'),(1,'R')):
    part(cone_between('Trousers',(s*0.16,0,0.86),(s*0.17,0,0.16),0.13,0.105,blue,7),'thigh.'+side)
    part(cyl('Boot cuff',(s*0.17,-0.01,0.19),0.12,0.11,steel,7),'shin.'+side)
    part(uv('Frost white boot',(s*0.18,-0.09,0.09),(0.15,0.26,0.10),fur,8,4),'foot.'+side)

# Utility pouches and survival kit on belt
for x,z in ((-0.34,0.92),(0.34,0.92)):
    part(cube('Utility pouch',(x,-0.12,z),(0.16,0.17,0.24),leather,0.025),'root')
    part(cube('Pouch flap',(x,-0.215,z+0.055),(0.16,0.025,0.08),navy2,0.01),'root')
    part(cube('Pouch clasp',(x,-0.233,z+0.05),(0.035,0.012,0.025),brass),'root')
part(cube('Survival kit case',(0.36,0.10,0.78),(0.16,0.14,0.23),navy2,0.02),'root')
part(cube('Kit label',(0.36,0.023,0.78),(0.08,0.012,0.07),steel),'root')
# Small hanging charms
for s in (-1,1):
    part(cyl('Belt ring',(s*0.25,-0.25,0.88),0.035,0.025,brass,8,axis='Y'),'root')

# The player character starts unarmed. The staff is intentionally omitted from
# both the scene and the exported character so it cannot appear at game start.

# Display base, separate from character and hidden from game export by collection name.
# Kept in scene so the asset resembles the presentation reference.
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.78, depth=0.12, location=(0,0,0.00))
base=bpy.context.object; base.name='Presentation plinth | optional'; assign(base,stone)
bev=base.modifiers.new('Cut stone edge','BEVEL'); bev.width=0.045; bev.segments=1
base.modifiers.new('Plinth normals','WEIGHTED_NORMAL')
# Scattered small frost stones
for x,y in ((-0.48,-0.28),(0.43,0.18),(0.05,0.49)):
    ico('Frost stone',(x,y,0.075),(0.13,0.10,0.045),furshade,1)

# Animation clips. The character uses separate rigid low-poly parts parented to
# the skeleton bones; these clips animate the bones for a practical starter set.
# All clips are exported as distinct glTF animations for Godot's AnimationPlayer.

def add_clip(name, end_frame, poses):
    action=bpy.data.actions.new(name)
    rig.animation_data_create(); rig.animation_data.action=action
    # Key every bone at the start and end so each clip has a stable full-body pose.
    pbones=rig.pose.bones
    for pb in pbones:
        pb.rotation_mode='XYZ'; pb.rotation_euler=(0,0,0); pb.location=(0,0,0)
        pb.keyframe_insert(data_path='rotation_euler', frame=1, group=pb.name)
        pb.keyframe_insert(data_path='location', frame=1, group=pb.name)
        pb.keyframe_insert(data_path='rotation_euler', frame=end_frame, group=pb.name)
        pb.keyframe_insert(data_path='location', frame=end_frame, group=pb.name)
    for frame, pose in poses.items():
        for bn, rot in pose.items():
            pb=pbones.get(bn)
            if pb:
                pb.rotation_mode='XYZ'; pb.rotation_euler=rot
                pb.keyframe_insert(data_path='rotation_euler', frame=frame, group=bn)
    for fc in action.fcurves:
        for kp in fc.keyframe_points: kp.interpolation='BEZIER'
    action['loop_hint']=name in {'Idle','Walk','Run'}
    return action

# Angular values are intentionally restrained; tune timing/poses to the game's style.
add_clip('Idle',48,{12:{'spine':(0.015,0,0.025),'head':(-0.015,0,-0.02)},
                      24:{'spine':(0,0,0),'head':(0,0,0)},
                      36:{'spine':(-0.012,0,-0.02),'head':(0.012,0,0.015)}})
add_clip('Walk',24,{7:{'upper_arm.L':(-0.28,0,0.08),'upper_arm.R':(0.28,0,-0.08),'thigh.L':(0.36,0,0),'thigh.R':(-0.36,0,0),'forearm.L':(-0.12,0,0),'forearm.R':(0.12,0,0)},
                       13:{'upper_arm.L':(0.28,0,-0.08),'upper_arm.R':(-0.28,0,0.08),'thigh.L':(-0.36,0,0),'thigh.R':(0.36,0,0)},
                       19:{'upper_arm.L':(-0.28,0,0.08),'upper_arm.R':(0.28,0,-0.08),'thigh.L':(0.36,0,0),'thigh.R':(-0.36,0,0)}})
add_clip('Run',20,{6:{'spine':(-0.10,0,0),'upper_arm.L':(-0.48,0,0.12),'upper_arm.R':(0.48,0,-0.12),'forearm.L':(-0.28,0,0),'forearm.R':(0.28,0,0),'thigh.L':(0.58,0,0),'thigh.R':(-0.58,0,0)},
                       11:{'spine':(-0.06,0,0),'upper_arm.L':(0.48,0,-0.12),'upper_arm.R':(-0.48,0,0.12),'thigh.L':(-0.58,0,0),'thigh.R':(0.58,0,0)},
                       16:{'spine':(-0.10,0,0),'upper_arm.L':(-0.48,0,0.12),'upper_arm.R':(0.48,0,-0.12),'thigh.L':(0.58,0,0),'thigh.R':(-0.58,0,0)}})
add_clip('Jump',30,{5:{'thigh.L':(0.25,0,0),'thigh.R':(0.25,0,0),'upper_arm.L':(-0.65,0,0),'upper_arm.R':(-0.65,0,0),'spine':(-0.08,0,0)},
                       14:{'thigh.L':(-0.12,0,0),'thigh.R':(-0.12,0,0),'upper_arm.L':(-0.45,0,0),'upper_arm.R':(-0.45,0,0)},
                       22:{'thigh.L':(0.30,0,0),'thigh.R':(0.30,0,0),'spine':(0.08,0,0)}})
add_clip('Crouch',24,{8:{'thigh.L':(-0.55,0,0),'thigh.R':(-0.55,0,0),'spine':(0.22,0,0),'head':(-0.08,0,0)},
                          16:{'thigh.L':(-0.55,0,0),'thigh.R':(-0.55,0,0),'spine':(0.22,0,0),'head':(-0.08,0,0)}})
add_clip('Gather',36,{8:{'spine':(-0.12,0,0),'upper_arm.R':(-0.75,0,0.10),'forearm.R':(-0.75,0,0)},
                          20:{'spine':(-0.20,0,0),'upper_arm.R':(-0.95,0,0.15),'forearm.R':(-0.95,0,0)},
                          29:{'spine':(-0.10,0,0),'upper_arm.R':(-0.45,0,0.08),'forearm.R':(-0.45,0,0)}})
add_clip('Unarmed_Attack',28,{6:{'spine':(0,0,0.18),'upper_arm.R':(-0.85,0,0.25),'forearm.R':(-0.65,0,0)},
                                  13:{'spine':(0,0,-0.20),'upper_arm.R':(-1.15,0,-0.20),'forearm.R':(-0.20,0,0)},
                                  20:{'spine':(0,0,0.08),'upper_arm.R':(-0.30,0,0),'forearm.R':(-0.20,0,0)}})
add_clip('Hit_Reaction',20,{5:{'spine':(0.12,0,0.16),'head':(0.10,0,0.08),'upper_arm.L':(-0.35,0,-0.15),'upper_arm.R':(-0.35,0,0.15)},
                                12:{'spine':(-0.08,0,-0.08),'head':(-0.05,0,0)}})
add_clip('Death',48,{12:{'spine':(0.20,0,0),'head':(0.12,0,0),'thigh.L':(-0.25,0,0),'thigh.R':(-0.25,0,0)},
                          28:{'spine':(0.55,0,0),'head':(0.25,0,0),'thigh.L':(-0.65,0,0),'thigh.R':(-0.65,0,0),'upper_arm.L':(0.50,0,0.20),'upper_arm.R':(0.50,0,-0.20)},
                          48:{'spine':(0.70,0,0),'head':(0.30,0,0),'thigh.L':(-0.75,0,0),'thigh.R':(-0.75,0,0),'upper_arm.L':(0.65,0,0.25),'upper_arm.R':(0.65,0,-0.25)}})
# Leave Idle active when the native scene opens.
rig.animation_data.action=bpy.data.actions.get('Idle')

# Set origin and useful scene units, select rig for easy inspection
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.render.engine='BLENDER_EEVEE_NEXT' if hasattr(bpy.types,'EEVEE_NEXT') else 'BLENDER_EEVEE'
scene.render.resolution_x=900; scene.render.resolution_y=900; scene.render.resolution_percentage=100
scene.world.color=(0.035,0.045,0.07)
# camera and lights for a convenient render
bpy.ops.object.camera_add(location=(4.6,-7.5,3.0)); cam=bpy.context.object; cam.name='Preview Camera'
target=Vector((0,0,1.32)); cam.rotation_euler=(target-Vector(cam.location)).to_track_quat('-Z','Y').to_euler(); cam.data.type='ORTHO'; cam.data.ortho_scale=4.15; scene.camera=cam
for name,loc,power,size in [('Key',(3,-4,5),650,4),('Fill',(-4,-2,3),380,3),('Rim',(0,3,4),800,3)]:
    bpy.ops.object.light_add(type='AREA', location=loc); l=bpy.context.object; l.name=name+' Light'; l.data.energy=power; l.data.shape='DISK'; l.data.size=size; l.rotation_euler=(target-Vector(loc)).to_track_quat('-Z','Y').to_euler()
scene.render.image_settings.file_format='PNG'
scene.render.filepath=os.path.join(OUT_DIR,'lowpoly_survivor_preview.png')
# Organize all parts in collections, preserving a simple export selection.
# Keep helper camera/lights/base for scene preview; GLB exports the unarmed character + rig + clips.
# Save native file first.
bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); bpy.context.view_layer.objects.active=rig
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
# Export character parts with rig, excluding camera, lights and presentation base.
export_objs=[o for o in bpy.context.scene.objects if o.type not in {'CAMERA','LIGHT'} and o.name not in {'Presentation plinth | optional'} and not o.name.startswith('Frost stone')]
bpy.ops.object.select_all(action='DESELECT')
for o in export_objs: o.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=GLB_PATH, export_format='GLB', use_selection=True, export_yup=True, export_animations=True, export_animation_mode='ACTIONS', export_skins=True)
print('Created:', BLEND_PATH, GLB_PATH)
