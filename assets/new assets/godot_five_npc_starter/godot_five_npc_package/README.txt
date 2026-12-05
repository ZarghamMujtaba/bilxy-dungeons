FIVE NPC GODOT STARTER PACK

NPCs: Elder Scholar, Merchant, Blacksmith, Healer, Ranger.
Signature props are included in each NPC export (staff/book/beads; portable trade goods;
hammer/anvil; herbs/potions; bow/quiver/map). Each has starter Idle and Walk clips.
Reference sheets are included in References/ for visual direction.

BUILD THE MODELS
1. Install Blender 3.6 or newer.
2. Run BlenderGenerator/five_npc_generator.py, for example:
   blender --background --python BlenderGenerator/five_npc_generator.py
3. The script writes five GLBs and five_npc_collection.blend beside itself:
   elder_scholar.glb, merchant.glb, blacksmith.glb, healer.glb, ranger.glb
4. Copy the GLBs into your Godot project's res://assets/ folder and let Godot import them.
   Open each imported scene and inspect the AnimationPlayer for Idle and Walk.

IMPORTANT LIMITATION
These are procedural Blender starter models with human-like proportions, layered clothing,
facial details and signature prop silhouettes. They are not photorealistic reconstructions
of the reference sheets and are not production-final. Components are separate rigid
bone-parented pieces, not a fully weighted deforming mesh. Blender is not installed in
the generation workspace, so GLBs are produced when you run the script locally.
The reference images are concept guidance only; they are not 3D geometry or textures.
