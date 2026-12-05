LOW-POLY SURVIVAL MAGE — BLENDER / GODOT STARTER ASSET

Included file
- lowpoly_survivor_generator.py — procedural Blender scene and asset generator.

The player character is UNARMED at spawn: the crystal staff is intentionally omitted
from both the character scene and exported character GLB. Add an equipped weapon later
as a separate pickup/equipment scene in Godot.

What it builds
- Stylized low-poly survivor with faceted long coat, pale fur collar, glasses,
  checked blue shirt, tousled dark hair, utility pouches, belt and boots.
- Humanoid skeleton and starter clips: Idle, Walk, Run, Jump, Crouch, Gather,
  Unarmed_Attack, Hit_Reaction and Death.
- Optional presentation plinth, camera and lights in the Blender scene.
- Palette materials: midnight navy, frost blue, arctic fur, steel, brass and crystal.

Generate the files
1. Install Blender 3.6 or newer.
2. Run:
     blender --background --python lowpoly_survivor_generator.py
3. The script writes these files beside itself:
     lowpoly_survivor_mage.blend
     lowpoly_survivor_mage.glb

Import into Godot 4
1. Copy lowpoly_survivor_mage.glb into your Godot project's res:// folder.
2. Let Godot import it, then open the imported scene or instance it in your level.
3. The GLB should expose the skeleton and animation clips. Select the imported
   scene's AnimationPlayer to inspect/use the clips. Set Idle/Walk/Run to loop in
   Godot's animation import settings if the importer has not enabled looping.
4. Use a CharacterBody3D and script movement separately; these clips animate the
   presentation only and do not provide gameplay input, root-motion movement,
   hitboxes, state transitions, or interaction logic.

Important production notes
- This is a visual starter, not a validated production-ready Godot character. The
  current model uses rigid parts parented to bones, rather than a fully weighted
  deforming mesh. It is useful for a first prototype and basic posing, but a polished
  game character should be consolidated/skinned, tested in your exact Godot version,
  and given proper loop points, retargeting, collision, LODs and gameplay state logic.
- The attached image is a visual guide; this is an original low-poly interpretation,
  not a pixel-perfect reconstruction.
- Blender was not available in this workspace, so the .blend and .glb are produced
  when you run the generator locally.
