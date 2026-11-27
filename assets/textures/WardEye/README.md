# The ward eye's textures

Made by `tools/textures/ward_eye.py` (`python3 tools/textures/ward_eye.py assets/textures/WardEye`)
and uploaded with the Studio MCP's `upload_image`. `ServerStorage/WardEyes.luau` (`buildEye`) uses them.

| File | Asset | Size | Used on |
|---|---|---|---|
| `sclera.png` | rbxassetid://89500774510725 | 1024 x 512 | the `Eye` ball: a SpecialMesh of Roblox's classic sphere (rbxassetid://1185246, 0.69 studs across at Scale 1), whose picture middle faces -Z (front) |
| `iris.png` | rbxassetid://126304403347285 | 256 x 256 | the `Fibres` Decal on the neon `Iris` cylinder, tinted dark purple |
| `pupil.png` | rbxassetid://117849194939445 | 128 x 128 | the Decal on the (invisible) `Pupil` cylinder, black |
| `uvtest.png` | rbxassetid://103863636401165 | 512 x 256 | not used: a test pattern for seeing how a mesh wraps a picture |

The generated mesh (Roblox's mesh generation) failed moderation, and the Creator Store eyes were
plain balls, so the eye is the classic sphere wearing these pictures. New uploads need Roblox
moderation before other players see them.
