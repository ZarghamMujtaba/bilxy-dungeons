"""Generate five separate Godot-importable NPC GLBs in Blender 3.6+.

Run:
  blender --background --python five_npc_generator.py

Outputs one .blend plus five .glb files beside this script. Each figure includes a
simple humanoid rig, Idle/Walk starter clips, and its signature props. This is a
procedural visual prototype with realistic-ish proportions and layered silhouettes,
not a polished photoreal asset or a fully skinned production character.
"""
import bpy, math, os, random
from mathutils import Vector
OUT=os.path.dirname(os.path.abspath(__file__))

bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)

def material(name,color,metal=0.0,rough=0.75):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=(*color,1); p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=rough
    return m

# Shared finish palette
indigo=material('Indigo cloth',(0.055,0.075,0.15)); blue=material('Blue cloth',(0.10,0.18,0.28)); brown=material('Weathered leather',(0.17,0.095,0.052)); dark=material('Dark cloth',(0.045,0.052,0.065)); linen=material('Weathered linen',(0.60,0.52,0.39)); gold=material('Aged brass',(0.48,0.29,0.10),0.68,0.32); steel=material('Forged steel',(0.22,0.28,0.33),0.8,0.27); skin=material('Skin',(0.55,0.34,0.24)); skin2=material('Warm skin',(0.68,0.45,0.32)); grayhair=material('Silver hair',(0.48,0.52,0.55)); blackhair=material('Dark hair',(0.04,0.035,0.03)); red=material('Oxide red',(0.30,0.075,0.045)); green=material('Forest green',(0.10,0.20,0.12)); pale=material('Pale linen',(0.76,0.69,0.56)); jade=material('Jade',(0.10,0.38,0.28),0.18,0.25); glow=material('Potion glow',(0.15,0.85,0.39),0.1,0.2); charcoal=material('Charcoal',(0.08,0.08,0.085));

def assign(o,m): o.data.materials.append(m); return o
def uv(n,loc,sc,m,seg=12,rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,location=loc); o=bpy.context.object; o.name=n; o.scale=sc; assign(o,m); bpy.ops.object.shade_smooth(); return o
def ico(n,loc,sc,m):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=loc); o=bpy.context.object; o.name=n; o.scale=sc; assign(o,m); bpy.ops.object.shade_flat(); return o
def cube(n,loc,sc,m,bev=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc); o=bpy.context.object; o.name=n; o.dimensions=sc; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); assign(o,m)
    if bev: mod=o.modifiers.new('Worn edges','BEVEL'); mod.width=bev; mod.segments=1; o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return o
def cyl(n,loc,r,d,m,v=10,axis='Z'):
    bpy.ops.mesh.primitive_cylinder_add(vertices=v,radius=r,depth=d,location=loc); o=bpy.context.object; o.name=n; assign(o,m)
    if axis=='Y': o.rotation_euler[0]=math.pi/2
    if axis=='X': o.rotation_euler[1]=math.pi/2
    return o
def rod(n,a,b,r,m,v=9,r2=None):
    a,b=Vector(a),Vector(b); d=b-a; bpy.ops.mesh.primitive_cone_add(vertices=v,radius1=r,radius2=(r if r2 is None else r2),depth=d.length,location=(a+b)/2); o=bpy.context.object; o.name=n; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); assign(o,m); return o
def mesh(n,verts,faces,m):
    me=bpy.data.meshes.new(n); me.from_pydata(verts,[],faces); me.materials.append(m); ob=bpy.data.objects.new(n,me); bpy.context.collection.objects.link(ob); return ob

def make_rig(prefix):
    ad=bpy.data.armatures.new(prefix+'_Armature'); rig=bpy.data.objects.new(prefix+'_Rig',ad); bpy.context.collection.objects.link(rig); bpy.context.view_layer.objects.active=rig; rig.select_set(True); bpy.ops.object.mode_set(mode='EDIT')
    bones=[('root',(0,0,.1),(0,0,.85),None),('spine',(0,0,.85),(0,0,1.75),'root'),('head',(0,0,1.75),(0,0,2.55),'spine'),('arm.L',(-.25,0,1.58),(-.57,0,1.05),'spine'),('arm.R',(.25,0,1.58),(.57,0,1.05),'spine'),('leg.L',(-.15,0,.83),(-.16,0,.15),'root'),('leg.R',(.15,0,.83),(.16,0,.15),'root')]
    for n,h,t,p in bones:
        b=ad.edit_bones.new(n); b.head=h; b.tail=t
        if p: b.parent=ad.edit_bones[p]
    bpy.ops.object.mode_set(mode='OBJECT'); rig.select_set(False); return rig

def attach(o,rig,bn):
    w=o.matrix_world.copy(); o.parent=rig; o.parent_type='BONE'; o.parent_bone=bn; o.matrix_world=w; return o

def add_body(prefix,rig,coat,under,sk,ha,build=1.0,beard=False,glasses=False):
    # Layered tunic/coat, trousers, boots, head and outerwear
    attach(uv(prefix+'_torso',(0,0,1.42),(.34*build,.23,.44),under),rig,'spine')
    attach(cube(prefix+'_outer_robe',(0,.015,1.18),(.76*build,.38,1.18),coat,.10),rig,'root')
    attach(cube(prefix+'_inner_front',(0,-.197,1.29),(.24*build,.028,.86),under,.025),rig,'root')
    for s in (-1,1):
        attach(uv(prefix+'_shoulder',(s*.34,0,1.56),(.18*build,.21,.20),coat),rig,'spine')
        attach(rod(prefix+'_sleeve',(s*.35,0,1.55),(s*.57,-.01,1.15),.14*build,coat,9,.11*build),rig,'arm.'+('L' if s<0 else 'R'))
        attach(uv(prefix+'_hand',(s*.59,-.035,1.02),(.085,.07,.11),sk,10,6),rig,'arm.'+('L' if s<0 else 'R'))
        attach(rod(prefix+'_trouser',(s*.16,0,.85),(s*.17,0,.15),.135*build,dark,9,.10),rig,'leg.'+('L' if s<0 else 'R'))
        attach(uv(prefix+'_boot',(s*.17,-.09,.10),(.14,.24,.10),brown),rig,'leg.'+('L' if s<0 else 'R'))
        attach(cube(prefix+'_lapel',(s*.12,-.215,1.61),(.15,.045,.34),under,.02),rig,'spine')
    attach(uv(prefix+'_neck',(0,0,1.84),(.11,.11,.18),sk),rig,'head')
    attach(uv(prefix+'_face',(0,-.01,2.13),(.23,.205,.29),sk),rig,'head')
    attach(uv(prefix+'_hair_cap',(0,.025,2.35),(.25,.23,.18),ha),rig,'head')
    for s in (-1,1):
        attach(uv(prefix+'_eye',(s*.085,-.205,2.17),(.025,.014,.02),charcoal,8,5),rig,'head')
        attach(uv(prefix+'_ear',(s*.23,0,2.12),(.045,.055,.07),sk,8,5),rig,'head')
    if beard:
        attach(uv(prefix+'_beard',(0,-.13,1.96),(.16,.12,.22),ha),rig,'head')
        for s in (-1,1): attach(uv(prefix+'_moustache',(s*.065,-.22,2.04),(.09,.045,.055),ha),rig,'head')
    if glasses:
        for s in (-1,1):
            attach(cube(prefix+'_spectacle_rim',(s*.083,-.225,2.16),(.13,.024,.10),gold,.025),rig,'head')
            attach(cube(prefix+'_lens',(s*.083,-.24,2.16),(.098,.012,.068),blue,.01),rig,'head')
        attach(cube(prefix+'_bridge',(0,-.245,2.16),(.04,.018,.018),gold),rig,'head')
    attach(cube(prefix+'_belt',(0,-.02,.99),(.72,.44,.09),brown,.025),rig,'root')
    attach(cube(prefix+'_buckle',(0,-.245,.99),(.13,.035,.11),gold,.01),rig,'root')

def add_idle_walk(rig):
    rig.animation_data_create()
    for name,end,frames in [('Idle',48,[(1,0),(24,.025),(48,0)]),('Walk',24,[(1,0),(7,.35),(13,0),(19,-.35),(24,0)])]:
        a=bpy.data.actions.new(name); rig.animation_data.action=a
        for pb in rig.pose.bones:
            pb.rotation_mode='XYZ'; pb.rotation_euler=(0,0,0); pb.keyframe_insert(data_path='rotation_euler',frame=1,group=pb.name); pb.keyframe_insert(data_path='rotation_euler',frame=end,group=pb.name)
        if name=='Idle':
            pb=rig.pose.bones.get('spine'); pb.rotation_euler.y=frames[1][1]; pb.keyframe_insert(data_path='rotation_euler',frame=24,group='spine')
        else:
            for f,v in frames[1:-1]:
                for bn,mul in [('leg.L',1),('leg.R',-1),('arm.L',-0.7),('arm.R',0.7)]:
                    pb=rig.pose.bones.get(bn); pb.rotation_euler.x=v*mul; pb.keyframe_insert(data_path='rotation_euler',frame=f,group=bn)
    rig.animation_data.action=bpy.data.actions.get('Idle')

def add_hair_bun(rig,matr):
    attach(uv('Topknot',(0,.06,2.52),(.12,.12,.15),matr),rig,'head')
    for i in range(7):
        a=i*math.tau/7; attach(uv('Hair strand',(.19*math.cos(a),.06+.16*math.sin(a),2.28),(.045,.12,.22),matr,8,5),rig,'head')

def prop_staff(rig):
    x=-.82
    attach(cyl('Elder staff shaft',(x,-.04,1.27),.045,2.35,brown,9),rig,'root')
    for z in (.42,.51,1.85,1.96): attach(cyl('Brass staff binding',(x,-.04,z),.06,.06,gold,9),rig,'root')
    attach(ico('Blue staff gem',(x,-.04,2.57),(.13,.12,.20),glow),rig,'root')
    for s in (-1,1): attach(rod('Staff gem prong',(x,-.04,2.38),(x+s*.13,-.04,2.51),.035,gold,7,.012),rig,'root')
    attach(cube('Old lore book',(.39,-.22,1.02),(.28,.16,.36),brown,.025),rig,'root')
    attach(cube('Book clasp',(.39,-.315,1.03),(.04,.018,.22),gold),rig,'root')
    for i in range(3): attach(uv('Prayer bead',(i*.07-.07,-.28,1.72),(.04,.04,.04),gold,8,5),rig,'spine')

def prop_merchant(rig):
    for x in (-.36,.36):
        attach(cube('Merchant satchel',(x,-.19,1.01),(.22,.19,.28),brown,.04),rig,'root')
        attach(cube('Satchel flap',(x,-.30,1.11),(.23,.025,.10),linen,.015),rig,'root')
    attach(cyl('Trade coin pouch',(.43,-.18,.83),.10,.16,gold,10),rig,'root')
    # hanging trade tokens
    for i in range(4): attach(cyl('Trade token',(-.34+i*.12,-.25,.77),.035,.018,gold,12,axis='Y'),rig,'root')
    # compact folding display tray (portable prop, not a whole environment)
    tray=cube('Portable merchant tray',(0,.35,.62),(.85,.40,.10),brown,.025)
    for i in range(5): attach(ico('Gem stock',(-.30+i*.15,.28,.73),(.05,.05,.06),[glow,jade,gold,steel,red][i]),rig,'root')
    attach(tray,rig,'root')

def prop_blacksmith(rig):
    attach(cube('Smith apron',(0,-.25,1.16),(.48,.045,.62),dark,.025),rig,'root')
    for z in (.91,1.14,1.37): attach(cube('Apron rivet',(0,-.282,z),(.035,.018,.035),gold),rig,'root')
    attach(cube('Forge hammer head',(-.79,-.04,2.02),(.22,.16,.15),steel,.035),rig,'root')
    attach(cyl('Forge hammer handle',(-.79,-.04,1.73),.045,.52,brown,8),rig,'root')
    # small anvil prop
    attach(cube('Anvil base',(.77,.04,.47),(.34,.30,.22),steel,.035),rig,'root')
    attach(cube('Anvil waist',(.77,.04,.62),(.19,.19,.15),steel,.025),rig,'root')
    attach(cube('Anvil face',(.77,.04,.74),(.46,.27,.12),steel,.03),rig,'root')
    attach(rod('Anvil horn',(.98,.04,.74),(1.22,.04,.74),.11,steel,8,.025),rig,'root')
    attach(uv('Goggle lenses',(-.12,-.22,2.39),(.13,.05,.07),gold,10,6),rig,'head')

def prop_healer(rig):
    for s in (-1,1):
        attach(cube('Herb pouch',(s*.37,-.12,.90),(.19,.18,.24),brown,.035),rig,'root')
        attach(uv('Potion vial',(s*.32,-.20,1.25),(.065,.065,.13),glow,10,6),rig,'spine')
        attach(cyl('Vial cork',(s*.32,-.20,1.39),.035,.045,brown,8),rig,'spine')
    attach(cube('Healer shoulder mantle',(0,.12,1.62),(.78,.34,.25),green,.09),rig,'spine')
    for i in range(7):
        x=-.30+i*.10; attach(uv('Leaf ornament',(x,-.24,1.56),(.035,.02,.12),jade,7,5),rig,'spine')
    attach(cube('Healer journal',(.39,-.18,1.04),(.22,.08,.30),linen,.015),rig,'root')

def prop_ranger(rig):
    # quiver and arrows
    attach(cyl('Back quiver',(.32,.20,1.75),.12,.75,brown,9),rig,'spine')
    for i in range(5):
        x=.24+i*.04; attach(cyl('Arrow shaft',(x,.18,2.17),.012,.62,linen,6),rig,'spine'); attach(ico('Arrowhead',(x,.18,2.49),(.025,.025,.07),steel),rig,'spine')
    # stylized bow on left
    attach(rod('Bow upper limb',(-.85,-.02,.88),(-.79,-.02,1.72),.035,brown,8,.05),rig,'root')
    attach(rod('Bow lower limb',(-.79,-.02,1.72),(-.85,-.02,2.50),.05,brown,8,.035),rig,'root')
    attach(rod('Bow string',(-.85,-.03,.88),(-.85,-.03,2.50),.008,linen,5),rig,'root')
    attach(cube('Folded map',(.40,-.21,1.02),(.26,.045,.22),pale,.01),rig,'root')
    attach(cube('Ranger shoulder strap',(.05,-.23,1.42),(.07,.03,.75),brown,.01),rig,'spine').rotation_euler[1]=-.35

def make_npc(name, coat, under, sk, hair, props, build=1.0, beard=False, glasses=False):
    before=set(bpy.context.scene.objects)
    rig=make_rig(name)
    add_body(name,rig,coat,under,sk,hair,build,beard,glasses)
    if name=='Elder_Scholar': add_hair_bun(rig,hair)
    props(rig)
    add_idle_walk(rig)
    created=[o for o in bpy.context.scene.objects if o not in before]
    # Export the NPC and attached signature props as its own GLB.
    bpy.ops.object.select_all(action='DESELECT')
    for o in created: o.select_set(True)
    bpy.context.view_layer.objects.active=rig
    path=os.path.join(OUT,name.lower()+'.glb')
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',use_selection=True,export_yup=True,export_animations=True,export_animation_mode='ACTIONS',export_skins=True)
    print('Wrote',path)

make_npc('Elder_Scholar',indigo,blue,skin,grayhair,prop_staff,0.92,True,True)
make_npc('Merchant',brown,red,skin2,blackhair,prop_merchant,1.02,True,True)
make_npc('Blacksmith',dark,linen,skin,blackhair,prop_blacksmith,1.12,True,False)
make_npc('Healer',green,pale,skin2,blackhair,prop_healer,0.94,False,False)
make_npc('Ranger',blue,dark,skin2,blackhair,prop_ranger,1.0,False,False)
# Save editable source scene with all five designs for review.
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,'five_npc_collection.blend'))
