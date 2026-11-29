# Our own meshes

Each is made by a script and uploaded through Open Cloud (the Studio MCP's `open_cloud_invoke`, `POST /assets/v1/assets`, needs the `asset:read` and `asset:write` scopes). Its MeshPart is kept in the place so scripts can clone it.

| File | Made by | Uploaded as | Kept in the place as | Used for |
|---|---|---|---|---|
| `ward_sphere.glb` | `tools/textures/ward_sphere_glb.py` | Model 134105579835549 (mesh rbxassetid://85882651161019) | `ServerStorage.WardSphereMesh` | The ward eye (see `assets/textures/WardEye/README.md`) |
| `rounded_block.glb` | `tools/meshes/rounded_block_glb.py` | Model 75044809837361 (mesh rbxassetid://125217558126950) | `ServerStorage.RoundedBlockMesh` | The Weeping Effigy's pieces: a unit block with rounded edges (radius 0.15 of a side), stretched to each piece's size, in Limestone |
| `effigy.glb` (+ `effigy_joints.json`) | `tools/meshes/effigy_meshy_blender.py` from `Effigy1.fbx` (Meshy image-to-3D, untextured) | Model 132079187469046 | `ServerStorage.EffigyMeshes` (the 15 MeshParts as imported, 6 studs tall); rigged as `ServerStorage.ModelConcepts.EffigyConceptMeshy` | The Weeping Effigy: 15 R15-named stone pieces cut at the joints, capped, with joint balls; the rig scales them to 12.1 studs and joins them with R15-named Motor6Ds (frames axis-aligned, so R15 animations play on it) |
