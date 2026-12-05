BILXYDUNGEONS - 3D HERO PACK (Godot 4 / Blender ready)
=======================================================
models/  6 rigged, animated .glb heroes
  hero_male_survivor / hero_male_knight / hero_male_wanderer      (male, face built from your reference photos)
  hero_female_survivor / hero_female_knight / hero_female_wanderer

Each .glb contains: full humanoid skeleton (21 bones, Godot/VRM humanoid names: Hips, Spine, Chest, Neck, Head,
LeftUpperArm, LeftLowerArm, LeftHand, LeftUpperLeg ...), skinned mesh with PBR materials, weapon attached to RightHand,
and 6 animations: idle-loop, walk-loop, run-loop, attack, hurt, death.
Height ~1.8 m (female ~1.7 m), facing +Z, feet on the ground at origin.

GODOT 4 SETUP
1. Copy the models/ folder into your project, Godot imports the .glb automatically (animations ending in -loop become looping).
2. Make a scene: CharacterBody3D > CollisionShape3D (capsule ~0.35 radius, 1.8 height) + instance of the .glb renamed "Model".
3. Attach godot/player.gd to the CharacterBody3D and add Input Map actions:
   move_forward, move_back, move_left, move_right, run, attack.
   (player.gd is untested in your project - tweak names/speeds as needed.)
4. Mixamo / other animations: bones use standard humanoid names, so in Import > Skeleton3D > Retarget use the
   built-in BoneMap "SkeletonProfileHumanoid" and Godot will retarget Mixamo animations onto these heroes.

BLENDER
File > Import > glTF 2.0 opens every model with armature + animations (Action Editor). From there you can sculpt,
add detail, new clothing, shape keys for the face, and re-export to Godot.

NOTE: these are low/mid-poly procedural base meshes (~9k verts) with flat-ish colour materials - a solid rigged
starting point for gameplay and testing, NOT GTA-level final art. For final realism: refine in Blender/ZBrush,
add PBR textures, or build faces with MetaHuman / Character Creator / Daz and keep this rig + animation logic.
