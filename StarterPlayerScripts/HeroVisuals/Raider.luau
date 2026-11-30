-- The Raider's gear follows the player's own avatar. These local props stay outside the
-- character so they don't affect its physics or get copied into kill animations.
local Raider = {}

local FELT = Color3.fromRGB(133, 86, 46)
local BAND = Color3.fromRGB(64, 40, 28)
local LEATHER = Color3.fromRGB(105, 63, 33)
local BRASS = Color3.fromRGB(184, 132, 66)
local CYLINDER_UP = CFrame.Angles(0, 0, math.pi / 2)

local function cylinder(model, size, pose, color, material)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = size
	part.CFrame = pose
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = model
end

local function makeHat()
	local hat = Instance.new("Model")
	hat.Name = "RaiderFedora"
	cylinder(hat, Vector3.new(0.12, 2.05, 2.35), CFrame.new(0, 0.04, 0) * CYLINDER_UP, FELT, Enum.Material.Fabric)
	cylinder(hat, Vector3.new(0.19, 1.54, 1.64), CFrame.new(0, 0.18, 0) * CYLINDER_UP, BAND, Enum.Material.Fabric)
	for i = 0, 4 do
		local width = 1.48 - i * 0.055
		local depth = 1.59 - i * 0.033
		local pose = CFrame.new(0, 0.30 + i * 0.079, 0.025 + i * 0.014)
		cylinder(hat, Vector3.new(0.10, width, depth), pose * CYLINDER_UP, FELT, Enum.Material.Fabric)
	end
	hat.WorldPivot = CFrame.identity
	return hat
end

local function makeWhip()
	local grip = Instance.new("Model")
	grip.Name = "RaidersWhipGrip"
	cylinder(grip, Vector3.new(0.94, 0.24, 0.24), CFrame.identity, BAND, Enum.Material.Fabric)
	for _, x in { -0.43, 0.43 } do
		cylinder(grip, Vector3.new(0.09, 0.30, 0.30), CFrame.new(x, 0, 0), BRASS, Enum.Material.Metal)
	end
	grip.WorldPivot = CFrame.identity

	local coil = Instance.new("Model")
	coil.Name = "RaidersWhipCoil"
	local previous = Vector3.new(0.48, 0, 0)
	for i = 1, 22 do
		local t = i / 22
		local angle = t * math.pi * 4
		local radius = 0.45 - 0.13 * t
		local point = Vector3.new(0.48 + math.sin(angle) * radius, -0.44 + math.cos(angle) * radius, 0.18 * t)
		local delta = point - previous
		local diameter = 0.14 - 0.065 * t
		local pose = CFrame.lookAt((point + previous) / 2, point) * CFrame.Angles(0, math.pi / 2, 0)
		cylinder(coil, Vector3.new(delta.Magnitude + diameter * 0.6, diameter, diameter), pose, LEATHER, Enum.Material.Fabric)
		previous = point
	end
	coil.WorldPivot = CFrame.identity
	return grip, coil
end

Raider.nameplateName = "RaiderNameplate"
Raider.nameplateHeight = 1.25

-- a fedora: a pinched crown over a wide brim, with a dark band
function Raider.drawIcon(icon, iconLayer)
	icon.Name = "RaiderHatIcon"
	local function outline(frame)
		local stroke = Instance.new("UIStroke")
		stroke.Color, stroke.Thickness, stroke.Transparency = Color3.fromRGB(10, 8, 10), 1, 0.15
		stroke.Parent = frame
	end
	local felt = Color3.fromRGB(196, 140, 78)
	local light = Color3.fromRGB(232, 184, 116)
	outline(iconLayer(icon, 0, 13, 24, 6, felt, 3))      -- brim
	outline(iconLayer(icon, 5, 3, 14, 12, felt, 5))      -- crown
	iconLayer(icon, 6, 4, 4, 8, light, 2)                -- its lit side
	iconLayer(icon, 11, 3, 2, 7, Color3.fromRGB(150, 102, 54), 1)   -- the crease in the crown
	iconLayer(icon, 5, 11, 14, 3, BAND, 1)               -- band
	iconLayer(icon, 2, 14, 8, 1, light, 0)               -- brim highlight
end

function Raider.new(head, hand)
	local hat = makeHat()
	local grip, coil = makeWhip()
	local hatScale = 1
	local function hatOffset()
		return CFrame.new(0, head.Size.Y * 0.47, 0)
	end
	local function gripOffset()
		local attachment = hand:FindFirstChild("RightGripAttachment")
		return CFrame.new(attachment and attachment.Position or Vector3.new(0, -hand.Size.Y * 0.35, 0))
	end

	return {
		head = head,
		hand = hand,
		attachments = {
			{ model = hat, anchor = head, offset = hatOffset },
			{ model = grip, anchor = hand, offset = gripOffset },
			{ model = coil, anchor = hand, offset = gripOffset },
		},
		update = function(parent, show, casting)
			-- Devour hides the head inside the hood, then hides the original body on release.
			local showHat = show and head.LocalTransparencyModifier < 1
			local showWhip = show and hand.LocalTransparencyModifier < 1
			if showHat then
				local headScale = math.max(head.Size.Y, head.Size.X / 2, head.Size.Z)
				if headScale ~= hatScale then
					hat:ScaleTo(headScale)
					hatScale = headScale
				end
				hat:PivotTo(head.CFrame * hatOffset())
			end
			if showWhip then
				local pose = hand.CFrame * gripOffset()
				grip:PivotTo(pose)
				if not casting then coil:PivotTo(pose) end
			end
			hat.Parent = showHat and parent or nil
			grip.Parent = showWhip and parent or nil
			coil.Parent = showWhip and not casting and parent or nil
		end,
		destroy = function()
			hat:Destroy()
			grip:Destroy()
			coil:Destroy()
		end,
	}
end

return Raider
