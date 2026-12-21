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
