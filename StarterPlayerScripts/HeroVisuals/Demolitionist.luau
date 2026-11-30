local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local FlashTrajectory = require(ReplicatedStorage:WaitForChild("FlashTrajectory"))
local FxKit = require(script.Parent.Parent:WaitForChild("FxKit"))

local Demolitionist = {}

local RED = Color3.fromRGB(222, 53, 41)
local DARK_RED = Color3.fromRGB(139, 41, 32)
local BAND = Color3.fromRGB(48, 37, 38)
local LEATHER = Color3.fromRGB(105, 77, 51)
local SPARK = Color3.fromRGB(255, 196, 86)

Demolitionist.nameplateName = "DemolitionistNameplate"
Demolitionist.nameplateHeight = 1.05

-- three sticks of dynamite tied together, the fuse lit
function Demolitionist.drawIcon(icon, layer)
	icon.Name = "DynamiteBundleIcon"
	local function outline(frame)
		local stroke = Instance.new("UIStroke")
		stroke.Color, stroke.Thickness, stroke.Transparency = Color3.fromRGB(10, 8, 10), 1, 0.15
		stroke.Parent = frame
	end
	for _, x in { 3, 9, 15 } do
		outline(layer(icon, x, x == 9 and 5 or 7, 6, x == 9 and 16 or 14, RED, 2))   -- sticks
		layer(icon, x + 1, x == 9 and 6 or 8, 2, 11, Color3.fromRGB(240, 110, 96), 1)   -- their shine
	end
	outline(layer(icon, 2, 12, 20, 3, BAND, 1))                    -- the tie
	layer(icon, 11, 1, 2, 5, Color3.fromRGB(200, 180, 140), 1, 20)   -- fuse
	layer(icon, 12, 0, 4, 4, Color3.fromRGB(255, 150, 40), 2)      -- spark
	layer(icon, 13, 1, 2, 2, SPARK, 1)
end

local function piece(model, name, size, offset, color, shape, angle)
	local part = Instance.new("Part")
	part.Name, part.Size, part.Color = name, size, color
	part.Shape = shape or Enum.PartType.Block
	part.CFrame = CFrame.new(offset) * CFrame.Angles(0, 0, angle or 0)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CastShadow = false
	part.Parent = model
end

function Demolitionist.new(_, _, character)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local pack = Instance.new("Model")
	pack.Name = "DemolitionistBackpack"
	piece(pack, "Pack", Vector3.new(1.58, 1.45, 0.78), Vector3.new(0, -0.26, 0.82), LEATHER)
	piece(pack, "Pocket", Vector3.new(1.24, 0.62, 0.2), Vector3.new(0, -0.56, 1.28), Color3.fromRGB(129, 93, 62))
	for _, x in { -0.55, 0.55 } do
		piece(pack, "Strap", Vector3.new(0.17, 1.48, 0.12), Vector3.new(x, -0.13, -0.52), BAND)
	end
	for _, offset in { Vector3.new(0, 0.56, 0.67), Vector3.new(0, 0.56, 1.19), Vector3.new(0, 0.94, 0.93) } do
		piece(pack, "Dynamite", Vector3.new(2.28, 0.52, 0.52), offset, RED, Enum.PartType.Cylinder)
		piece(pack, "DynamiteBand", Vector3.new(0.39, 0.544, 0.544), offset, BAND, Enum.PartType.Cylinder)
	end
	piece(pack, "Fuse", Vector3.new(0.37, 0.085, 0.085), Vector3.new(1.24, 1.06, 0.93), BAND, nil, 0.65)
	piece(pack, "FuseTip", Vector3.one * 0.11, Vector3.new(1.39, 1.16, 0.93), SPARK, Enum.PartType.Ball)
	pack.WorldPivot = CFrame.identity
	local scale = 1
	return {
		attachments = { { model = pack, anchor = torso } },
		update = function(parent, show)
			show = show and torso.LocalTransparencyModifier < 1
			if show then
				local nextScale = torso.Size.X / 2
				if scale ~= nextScale then
					scale = nextScale
					pack:ScaleTo(scale)
				end
				pack:PivotTo(torso.CFrame)
			end
			pack.Parent = show and parent or nil
		end,
		destroy = function() pack:Destroy() end,
	}
end

local preview = Instance.new("Model")
preview.Name = "FlashGrenadeAim"
-- the throw's range: a dashed ring; where it lands: a small target, turning
local AIM_COLOR = Color3.fromRGB(173, 237, 255)
local SPOT_SIZE = 4.5          -- studs across
local SPOT_TURN = 1            -- radians a second
local rangeRing = FxKit.flat("FlashRange", "ring_dashed", preview)
local spot = FxKit.flat("FlashSpot", "reticle", preview)
FxKit.tint(rangeRing, AIM_COLOR, 1.3, 0.2)
FxKit.tint(spot, AIM_COLOR, 1.6, 0)

Demolitionist.aim = {
	Primary = {
		update = function(player, def, point)
			local maze = workspace:FindFirstChild("Maze")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not (maze and root) then preview.Parent = nil return end
			local floor = maze:GetAttribute("FloorY")
			local half = maze:GetAttribute("Cells") * maze:GetAttribute("CellSize") / 2
			local target = FlashTrajectory.target(root.Position, point, root.CFrame.LookVector, floor, half, def)
			-- Lift the marker over the fog along the camera's viewing axis, preserving screen position.
			local rise = maze:GetAttribute("WallHeight") + 1.3
			local projected = Config.CAMERA_DIRECTION * (rise / Config.CAMERA_DIRECTION.Y)
			local center = Vector3.new(root.Position.X, floor, root.Position.Z) + projected
			FxKit.place(rangeRing, center, def.range)
			local landing = Vector3.new(target.X, floor + 0.05, target.Z) + projected
			FxKit.place(spot, landing, nil, Vector2.one * SPOT_SIZE, os.clock() * SPOT_TURN)
			preview.Parent = workspace.CurrentCamera
		end,
		hide = function() preview.Parent = nil end,
	},
}

return Demolitionist
