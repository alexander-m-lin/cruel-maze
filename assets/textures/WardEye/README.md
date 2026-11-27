# The ward eye's textures

Made by `tools/textures/ward_eye.py` (the sclera, the first iris and pupil) and
`tools/textures/ward_eye_fire.py` (the fiery eyeball and iris, slit pupil and lids), each run as
`python3 <script> assets/textures/WardEye`, and uploaded with the Studio MCP's `upload_image`. `ServerStorage/WardEyes.luau` (`buildEye`) uses them.

| File | Asset | Size | Used on |
|---|---|---|---|
| `fire_ball.png` | rbxassetid://90400896290097 | 1024 x 512 | the `Eye` ball: a SpecialMesh of Roblox's classic sphere (rbxassetid://1185246, 0.69 studs across at Scale 1), whose picture middle faces -Z (front, white-hot, where the pupil is) |
| `sclera.png` | rbxassetid://89500774510725 | 1024 x 512 | not used now: the first, white veined eyeball |
| `iris_fire.png` | rbxassetid://71538032475251 | 256 x 256 | not used now: a fiery iris disc (from before the whole ball was fire) |
| `pupil_slit.png` | rbxassetid://85674823761928 | 128 x 256 | the Decal on the (invisible) `Pupil` block, squashed into a thin slit (it turns with the ball) |
| `lid.png` | rbxassetid://74840407917904 | 1024 x 512 | `LidUpper` and `LidLower` (sphere SpecialMeshes like the eye's): black leathery folds |
| `iris.png` | rbxassetid://126304403347285 | 256 x 256 | not used now: the first, purple-tinted iris |
| `pupil.png` | rbxassetid://117849194939445 | 128 x 128 | not used now: the first, round pupil |
| `uvtest.png` | rbxassetid://103863636401165 | 512 x 256 | not used: a test pattern for seeing how a mesh wraps a picture |

The generated mesh (Roblox's mesh generation) failed moderation, and the Creator Store eyes were
plain balls, so the eye is the classic sphere wearing these pictures. New uploads need Roblox
moderation before other players see them.
