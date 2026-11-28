# The effect kit's textures

White shapes on transparency, tinted in the game. `StarterPlayerScripts/FxKit.luau` holds their IDs
and draws them: mostly as a Decal on a flat invisible part (`FxKit.flat`/`place`/`tint`/`pulse`), a
few on camera-facing Beams (`light_shaft`, `lightning`), a BillboardGui (`star`), a SurfaceGui
(`thorn_ring`, wearing away) or a ScreenGui (`FxKit.screenRing`). A picture's right (+u) is the way
an effect points (the fan's opening, the arrow's tip).

All made by `tools/textures/fx_kit.py` (`python3 tools/textures/fx_kit.py assets/textures/Fx [name ...]`).

| File | Asset | Size | Used for |
|---|---|---|---|
| `chevron_ring.png` | rbxassetid://119596731001293 | 512 x 512 | Detonation warning |
| `circuit_ring.png` | rbxassetid://104360539707041 | 512 x 512 | EMP edge |
| `claw_arrow.png` | rbxassetid://123694852901725 | 384 x 256 | Living Nightmare pointers |
| `claws.png` | rbxassetid://113094230924085 | 256 x 256 | Devour target (locked on) |
| `coil_ring.png` | rbxassetid://137148574967889 | 512 x 512 | Flourish edge |
| `crush_glyph.png` | rbxassetid://92258664521231 | 512 x 512 | Crush landing (edge and ticks; his head, `Minotaur/charge_horns`, goes in the middle) |
| `fan_scan.png` | rbxassetid://126410696493806 | 512 x 1024 | Kai Scanner cone |
| `floor_cracks.png` | rbxassetid://112204374016188 | 512 x 512 | cracks Crush leaves |
| `ink_ring.png` | rbxassetid://127026379869016 | 512 x 512 | Instill Fear wave |
| `light_shaft.png` | rbxassetid://116186396191352 | 256 x 256 | Treasure Hunt pillar |
| `lightning.png` | rbxassetid://100576654609606 | 512 x 128 | EMP arcs |
| `pulse_ring.png` | rbxassetid://96037720272165 | 512 x 512 | every expanding pulse; monster pings, ward-destroy pulse |
| `reticle.png` | rbxassetid://135961079038701 | 256 x 256 | Crush aim, Flash aim, Devour target |
| `ring_dashed.png` | rbxassetid://96855290708772 | 512 x 512 | Crush range, Flash range |
| `ring_edge.png` | rbxassetid://84039569149325 | 512 x 512 | Crush closing ring |
| `star.png` | rbxassetid://138775197891087 | 128 x 128 | stun stars, ping centre |
| `thorn_ring.png` | rbxassetid://135224629731178 | 256 x 256 | dread ring |
| `warn_fill.png` | rbxassetid://126204558056962 | 512 x 512 | area fills (Crush, Flourish, EMP, Detonation) |

Uploaded 2026-11-26 with the Studio MCP's `upload_image` (served from this folder with
`python3 -m http.server`). New uploads need Roblox moderation before they load, even in Studio at
first.
