--[[ The Stonecarver's tools: a plain iron hammer on a wooden handle (right fist) and a straight iron
stake with a bevelled edge, his chisel (left fist), built from plain parts and welded into his fists
(rig units: the rig is scaled up 1.25 in play). Run in Studio (the MCP's execute_luau, Edit mode),
after the fists (stonecarver_fists.luau) are on the hands:

  local tools = <this file's text>
  tools.build(game.ServerStorage.StonecarverRig)       -- replaces its Hammer and Chisel
  tools.build(game.ServerStorage.ModelConcepts.StonecarverAvatarB)

The chisel is held overhand (as a dagger), the hammer as a hammer.

Hand space: Y up, Z along the knuckle line (-Z the index side); HOLLOW is the middle of each fist's
curl, worked out from the finger joints bent as stonecarver_fists.luau bends them. HeroVisuals.
Stonecarver finds the chisel's working end by its "Tip" attachment.
]]

local WOOD = Color3.fromRGB(110, 76, 46)
local IRON = Color3.fromRGB(70, 72, 78)
local HOLLOW = { Right = Vector3.new(-0.01, -0.2, 0.07), Left = Vector3.new(-0.02, -0.21, 0.02) }

local function part(class, name, size, color, material, parent)
	local p = Instance.new(class)
	p.Name, p.Size, p.Color, p.Material = name, size, color, material
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = a, b
	w.Parent = b
end

local function build(rig, opts)
	opts = opts or {}
	for _, n in { "Hammer", "Chisel" } do
		local old = rig:FindFirstChild(n)
		if old then old:Destroy() end
	end
	local rh, lh = rig:FindFirstChild("RightHand", true), rig:FindFirstChild("LeftHand", true)
	local anchored = rh.Anchored

	-- THE HAMMER: a wooden handle through the right fist along the knuckle line (gripped near its
	-- end, which shows past the little finger), an iron head across its far end, faces up and down
	local hammer = Instance.new("Model")
	hammer.Name = "Hammer"
	local len, thick = opts.handleLength or 1.5, opts.handleThick or 0.16
	local headSize = opts.headSize or Vector3.new(0.27, 0.52, 0.27)
	local butt = opts.butt or 0.12                  -- how far the handle shows past the fist's back
	local fistBack = 0.42                            -- (hand Z of the fist's little-finger side)
	local endZ = fistBack + butt
	local frame = rh.CFrame * CFrame.new(HOLLOW.Right.X, HOLLOW.Right.Y, endZ - len / 2)
	local handle = part("Part", "Handle", Vector3.new(len, thick, thick), WOOD, Enum.Material.Wood, hammer)
	handle.Shape = Enum.PartType.Cylinder
	handle.CFrame = frame * CFrame.Angles(0, math.rad(90), 0)     -- (a cylinder runs along its X)
	local head = part("Part", "Head", headSize, IRON, Enum.Material.Metal, hammer)
	head.CFrame = frame * CFrame.new(0, 0, -len / 2 + headSize.Z / 2 - 0.04)   -- (the handle's end inside)
	weld(handle, head)
	weld(rh, handle)
	hammer.PrimaryPart = handle
	hammer.Parent = rig

	-- THE CHISEL: a straight iron stake through the left fist, held overhand (as a dagger): the end
	-- it's struck on shows past the thumb and index finger, the bevelled edge comes out under the
	-- little finger
	local chisel = Instance.new("Model")
	chisel.Name = "Chisel"
	local sLen, sThick = opts.stakeLength or 1.3, opts.stakeThick or 0.13
	local bevel = opts.bevel or 0.22
	local struck = opts.struck or 0.28              -- how far it shows past the fist's index side
	local fistFront = -0.2                           -- (hand Z of the fist's index side)
	local top = fistFront - struck
	-- (sFrame's -Z, where the edge goes, is the hand's +Z: the little finger's side)
	local sFrame = lh.CFrame * CFrame.new(HOLLOW.Left.X, HOLLOW.Left.Y, top + sLen / 2) * CFrame.Angles(0, math.pi, 0)
	-- the shaft's long axis is its Y: +Y the struck end, -Y toward the edge
	local shaftLen = sLen - bevel
	local shaft = part("Part", "Shaft", Vector3.new(sThick, shaftLen, sThick), IRON, Enum.Material.Metal, chisel)
	shaft.CFrame = sFrame * CFrame.new(0, 0, bevel / 2) * CFrame.Angles(math.rad(90), 0, 0)
	-- the bevel: a wedge, its sloped face toward the palm, its edge at the end
	local edge = part("WedgePart", "Edge", Vector3.new(sThick, sThick, bevel), IRON, Enum.Material.Metal, chisel)
	edge.CFrame = sFrame * CFrame.new(0, 0, -sLen / 2 + bevel / 2) * CFrame.Angles(0, 0, math.rad(90))
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, 0, -bevel / 2)
	tip.Parent = edge
	weld(shaft, edge)
	weld(lh, shaft)
	chisel.PrimaryPart = shaft
	chisel.Parent = rig
	for _, p in { handle, head, shaft, edge } do p.Anchored = anchored end
	return hammer, chisel
end

return { build = build, HOLLOW = HOLLOW }
