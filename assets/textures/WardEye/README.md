# The ward eye's textures

Made by `tools/textures/ward_eye.py` (the sclera, the first iris and pupil) and
`tools/textures/ward_eye_fire.py` (the fiery eyeball and iris, slit pupil and lids), each run as
`python3 <script> assets/textures/WardEye`, and uploaded with the Studio MCP's `upload_image`. `ServerStorage/WardEyes.luau` (`buildEye`) uses them.

The ward is two balls of the ward's own UV sphere: the glb is `assets/meshes/ward_sphere.glb` (made by
`tools/textures/ward_sphere_glb.py`), uploaded as Model 134105579835549 (mesh rbxassetid://85882651161019),
its MeshPart kept in the place as `ServerStorage.WardSphereMesh`. Its pictures are plain
latitude-longitude ones (u = 0.5 at the front); Roblox's importer turned the mesh half round, so
WardEyes and WardView turn the parts half round again. The pictures in use are painted by
`tools/textures/ward_eye_mesh.py` (`python3 tools/textures/ward_eye_mesh.py assets/textures/WardEye [name ...]`).

| File | Asset | Size | Used on |
|---|---|---|---|
| `eye_narrow.png` | rbxassetid://112941612239851 | 1024 x 512 | `Ball` (Neon): fire all over, a narrow diamond slit (following a survivor) |
| `eye_mid.png` | rbxassetid://114022553874481 | 1024 x 512 | not used now: a middling slit |
| `eye_wide.png` | rbxassetid://135356892756217 | 1024 x 512 | `Ball`: a wide slit (searching) |
| `eye_dead.png` | rbxassetid://121195213975248 | 1024 x 512 | `Ball` while disabled (Kai's EMP): the wide one burnt down to embers |
| `lid_open.png` | rbxassetid://71114138828030 | 1024 x 512 | `Lid` (Fabric, Transparency 0.02 so the see-through opening shows): black leathery skin, an almond opening across the front |
| `lid_half.png` | rbxassetid://77357283551128 | 1024 x 512 | `Lid`, mid-blink and while disabled |
| `lid_shut.png` | rbxassetid://94444152428881 | 1024 x 512 | `Lid`, shut: the whole ball |
| `rim.png` | rbxassetid://80930412006020 | 1024 x 1024 | the `Halo`'s Decal: a thin white ring (made by `tools/textures/ward_rim.py`), tinted ember red, the ward's faint outline |
| `uvcheck.png` | rbxassetid://114269972609990 | 1024 x 512 | not used: red at the front, green on top, blue on the right, for checking a mesh's picture lands the right way |

Older ones, not used now (kept for the record):

| File | Asset | Size | Used on |
|---|---|---|---|
| `fire_ball_narrow.png` | rbxassetid://102243850189282 | 1024 x 512 | the `Ball`: a SpecialMesh of Roblox's classic sphere (rbxassetid://1185246, 0.69 studs across at Scale 1), its picture middle facing -Z (front) and squeezed about 2.5 times across, rolled -17 degrees to stand the slit up. Fire with the narrowest slit painted on |
| `fire_ball_mid.png` | rbxassetid://125174177626476 | 1024 x 512 | the same, middling slit (WardView swaps the three) |
| `fire_ball_wide.png` | rbxassetid://76720697026387 | 1024 x 512 | the same, widest slit (also an EMP'd ward's) |
| `fire_ball.png` | rbxassetid://90400896290097 | 1024 x 512 | not used now: the fire with no slit (when the pupil was a separate flat part) |
| `sclera.png` | rbxassetid://89500774510725 | 1024 x 512 | not used now: the first, white veined eyeball |
| `iris_fire.png` | rbxassetid://71538032475251 | 256 x 256 | not used now: a fiery iris disc (from before the whole ball was fire) |
| `pupil_slit.png` | rbxassetid://85674823761928 | 128 x 256 | not used now: a flat slit pupil decal |
| `lid.png` | rbxassetid://74840407917904 | 1024 x 512 | `LidUpper` and `LidLower`, when WardEyes' `LIDS` is on (off for now): black leathery folds |
| `iris.png` | rbxassetid://126304403347285 | 256 x 256 | not used now: the first, purple-tinted iris |
| `pupil.png` | rbxassetid://117849194939445 | 128 x 128 | not used now: the first, round pupil |
| `uvtest.png` | rbxassetid://103863636401165 | 512 x 256 | not used: a test pattern for seeing how a mesh wraps a picture |

The generated mesh (Roblox's mesh generation) failed moderation, and the Creator Store eyes were
plain balls, so the eye is the classic sphere wearing these pictures. New uploads need Roblox
moderation before other players see them.
