-- THE EFFECT KIT: flat pictures for ability effects, in place of neon discs and rings built from
-- dozens of bar segments. Each is one invisible flat part with a Decal on top, tinted here. The
-- pictures are white shapes on transparency (assets/textures/Fx, made by tools/textures/fx_kit.py).
--
-- A decal doesn't glow like Neon, but a tint brighter than 1 (`glow`) makes it bright enough to read
-- the same way. One part replaces 40-72, and the edges are smooth instead of faceted.
--
--   local ring = FxKit.flat("CrushEdge", "crush_glyph", folder)
--   FxKit.place(ring, center, radius)           -- a ring's line at `radius` (see EDGE)
--   FxKit.tint(ring, RED, 1.8, 0.1)              -- colour, glow, transparency

local FxKit = {}

FxKit.IMAGES = {
	chevron_ring = "rbxassetid://119596731001293",
	circuit_ring = "rbxassetid://104360539707041",
	claw_arrow   = "rbxassetid://123694852901725",
	claws        = "rbxassetid://113094230924085",
	coil_ring    = "rbxassetid://137148574967889",
	crush_glyph  = "rbxassetid://139418265877612",
	fan_scan     = "rbxassetid://126410696493806",
	floor_cracks = "rbxassetid://112204374016188",
	ink_ring     = "rbxassetid://127026379869016",
	light_shaft  = "rbxassetid://116186396191352",
	lightning    = "rbxassetid://100576654609606",
	pulse_ring   = "rbxassetid://96037720272165",
	reticle      = "rbxassetid://135961079038701",
	ring_dashed  = "rbxassetid://96855290708772",
	ring_edge    = "rbxassetid://84039569149325",
	star         = "rbxassetid://138775197891087",
	thorn_ring   = "rbxassetid://135224629731178",
	warn_fill    = "rbxassetid://126204558056962",
}

-- Load them all as the game starts, so an effect isn't blank the first time it's used
task.spawn(function()
	local list = {}
	for _, id in FxKit.IMAGES do
		local d = Instance.new("Decal")
		d.Texture = id
		table.insert(list, d)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end)

-- A ring picture's line sits at this fraction of its half-width (room outside it for the glow), so
-- a ring of radius r is drawn 2r / EDGE across.
FxKit.EDGE = 0.9

-- A flat picture: an invisible part (lying flat, its top facing up) with the picture on top
function FxKit.flat(name, image, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 0.05, 1)
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Top
	d.Texture = FxKit.IMAGES[image] or image
	d.Parent = p
	p.Parent = parent
	return p
end

-- Lay it on the floor plane at `center`. `radius` is a ring's radius (the picture is scaled so its
-- line falls there); or give `size` (a Vector2, studs across X and Z) for a picture to fill exactly.
-- `yaw` turns it (radians about the vertical, as CFrame.Angles(0, yaw, 0)). At yaw 0 the picture's
-- right points along +X and its top along -Z (so turned by yaw, its right points along
-- (cos yaw, 0, -sin yaw)). (A decal on a part's top face lies the other way round, its right along
-- the part's -X: the part is turned half a turn to make up for it.)
function FxKit.place(p, center, radius, size, yaw)
	local across = size or Vector2.one * (2 * radius / FxKit.EDGE)
	p.Size = Vector3.new(math.max(across.X, 0.05), 0.05, math.max(across.Y, 0.05))
	p.CFrame = CFrame.new(center) * CFrame.Angles(0, (yaw or 0) + math.pi, 0)
end

-- Its colour, how much brighter than that colour (1 = as is; 1.5-2.5 reads like Neon), and
-- transparency (0 = solid)
function FxKit.tint(p, color, glow, transparency)
	local d = p:FindFirstChildOfClass("Decal")
	if not d then return end
	d.Color3 = Color3.new(color.R * (glow or 1), color.G * (glow or 1), color.B * (glow or 1))
	if transparency then d.Transparency = transparency end
end

function FxKit.decal(p)
	return p:FindFirstChildOfClass("Decal")
end

-- A ring running out from `center`: radius r0 to r1 over `seconds`, fading as it goes. Plays by
-- itself and cleans up. ("pulse_ring" by default: a bright leading edge with a fading wake.)
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
function FxKit.pulse(parent, center, r0, r1, seconds, color, glow, image, transparency)
	local p = FxKit.flat("Pulse", image or "pulse_ring", parent)
	FxKit.place(p, center, r0)
	FxKit.tint(p, color, glow or 2, transparency or 0)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local across = 2 * r1 / FxKit.EDGE
	TweenService:Create(p, info, { Size = Vector3.new(across, 0.05, across) }):Play()
	TweenService:Create(FxKit.decal(p), info, { Transparency = 1 }):Play()
	Debris:AddItem(p, seconds + 0.1)
	return p
end

-- A picture facing the camera, as a BillboardGui on `part` (for small things in the air: stars)
function FxKit.sprite(part, image, studs, color)
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromScale(studs, studs)
	g.LightInfluence = 0
	g.AlwaysOnTop = false
	g.Adornee = part
	local i = Instance.new("ImageLabel")
	i.Size = UDim2.fromScale(1, 1)
	i.BackgroundTransparency = 1
	i.Image = FxKit.IMAGES[image] or image
	i.ImageColor3 = color or Color3.new(1, 1, 1)
	i.Parent = g
	g.Parent = part
	return g, i
end

-- A ring picture drawn on the screen (a ScreenGui: over walls and fog) as a flat ring on the floor
-- would look from the camera: squashed into an ellipse. Place it each frame with screenPlace.
function FxKit.screenRing(parent, image, color)
	local i = Instance.new("ImageLabel")
	i.AnchorPoint = Vector2.new(0.5, 0.5)
	i.BackgroundTransparency = 1
	i.Image = FxKit.IMAGES[image] or image
	i.ImageColor3 = color or Color3.new(1, 1, 1)
	i.Parent = parent
	return i
end

-- (the ScreenGui should ignore the GUI inset, so its pixels are the viewport's)
function FxKit.screenPlace(label, camera, center, radius)
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = look.Magnitude > 1e-3 and look.Unit or Vector3.zAxis
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local function at(p)
		local v = camera:WorldToViewportPoint(p)
		return Vector2.new(v.X, v.Y)
	end
	local r = radius / FxKit.EDGE
	local w = (at(center + right * r) - at(center - right * r)).Magnitude
	local h = (at(center + forward * r) - at(center - forward * r)).Magnitude
	local mid = at(center)
	label.Position = UDim2.fromOffset(mid.X, mid.Y)
	label.Size = UDim2.fromOffset(w, h)
end

return FxKit
