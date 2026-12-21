# Issues

## Task 1
- **Outside is heavy when every instance is its own node.** The test scene drew 1.4–3.2 million primitives (shadow passes included)
  and 324–889 draw calls on Mobile, 600–1350 on Compatibility. Task3 should use MultiMesh for trees, ferns, bushes and rocks, limit
  the shadow distance and check the frame rate. The frame rate itself was not measured.
- **Not tested on Android or in a browser**, only on Windows with both renderers (Mobile and Compatibility).
- **Collision was checked with ray probes, not with a walking character**: bridge, path, border, ring-2 barrier, stairs, doors.
- **Light limit:** Godot applies at most 8 omni lights per mesh on Mobile (and by default on Compatibility). Keep that in mind for the
  large meshes: castle_walls, the bridge, big floors.
- One-sided invisible walls: welding removed the back faces of the border, so it blocked from one side only. Fixed in
  `lib_geo.col_faces`; the probes hit it from inside on both sides now.
- `stairs_grand_*` had a small collision gap at the landing. Fixed with a level strip.
- Lamp glass, flames and the chandelier look nearly white with the test exposure. Task3 tunes glow and exposure.
- Moat: seen from low angles at the side, the window reflections break into hard orange specks. Lower `glow_strength` if it distracts.
- Hanging chandelier height, moon and sky are not part of the kit; the sky in the previews is a stand-in.
- The Blender exporter prints "More than one shader node tex image": harmless.
- glTF import in Blender packs textures; `library.py` unpacks them again (44 MB → 13 MB).

## Task 2
- **Not tested on Android or in a browser**, and the frame rate was not measured. Checked on Windows (Intel UHD 620), Mobile and Compatibility.
- **Selena's 2048 textures on mobile:** Godot's import has no size per platform. Task5 can set `process/size_limit=1024` on `selena_*.jpg` and
  `rifle_*.jpg` for the Android build, or ship 1024 everywhere.
- Mobile renders the cursed fur lighter than Compatibility under the same light. `CreatureVisuals` uses `darken` 0.80 and 0.66 for them; tune it with the final night light.
- Small remaining slides while a foot is on the ground (per frame, measured in Godot): Selena run 0.04 m, squirrel run 0.07 m, hare run 0.03 m, the rest ≤ 0.02 m.
- Dead bodies are put on a flat floor: on a slope a side may float or sink a few centimetres.
- Mouths do not open (no jaw bone), so roar and bite are head and body movement only. Felix has `stretch` instead of `yawn`.
- The hedgehog is slow (0.75 m/s) because its legs are 6 cm long. Playing `run` at `speed_scale` 2 gives 1.5 m/s.
- `cast`, `death` and `joy` of Selena keep some footwork of the captured motion.
- Seven Blender EEVEE renders at once hung on the integrated GPU: render the strips one after another.
- Eyes do not close (no eyelids): the sleeping hare, squirrel and hedgehog sit with open eyes. The old `jump` lands with the hind paws a few cm in the air.
- `lunge_m`: hare and squirrel leap ahead inside `attack` and come back, so keep the collision body where it is during the clip.
