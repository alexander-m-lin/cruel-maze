# Our own meshes

Each is made by a script and uploaded through Open Cloud (the Studio MCP's `open_cloud_invoke`, `POST /assets/v1/assets`, needs the `asset:read` and `asset:write` scopes). Its MeshPart is kept in the place so scripts can clone it.

| File | Made by | Uploaded as | Kept in the place as | Used for |
|---|---|---|---|---|
| `ward_sphere.glb` | `tools/textures/ward_sphere_glb.py` | Model 134105579835549 (mesh rbxassetid://85882651161019) | `ServerStorage.WardSphereMesh` | The ward eye (see `assets/textures/WardEye/README.md`) |
| `rounded_block.glb` | `tools/meshes/rounded_block_glb.py` | Model 75044809837361 (mesh rbxassetid://125217558126950) | `ServerStorage.RoundedBlockMesh` | The Weeping Effigy's pieces: a unit block with rounded edges (radius 0.15 of a side), stretched to each piece's size, in Limestone |
