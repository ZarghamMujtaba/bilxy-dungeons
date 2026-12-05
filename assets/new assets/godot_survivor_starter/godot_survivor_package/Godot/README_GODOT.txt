GODOT 4 IMPORT QUICK START

The ZIP contains the Blender generator and reference material images. The .glb is not
prebuilt because Blender is not installed in the generation workspace.

1) Run BlenderGenerator/lowpoly_survivor_generator.py with Blender 3.6+.
2) Copy the resulting lowpoly_survivor_mage.glb into your Godot project (e.g. res://assets/).
3) Let Godot import the GLB, then instance its imported scene in your level.
4) Inspect AnimationPlayer for Idle, Walk, Run, Jump, Crouch, Gather,
   Unarmed_Attack, Hit_Reaction and Death. Set desired looping in Godot's import panel.
5) Use a CharacterBody3D for actual gameplay motion; the clips do not implement input,
   collision, state transitions or root-motion gameplay.

The PNGs in Textures are visual palette/tile references. The current Blender-generated
model uses solid material colors and has no baked UV texture maps, so these PNGs are
not auto-applied to the model. For a production project, add UVs and bind maps in Blender.
