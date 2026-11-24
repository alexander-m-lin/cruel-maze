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

local function iconLayer(parent, x, y, width, height, color, radius)
	local layer = Instance.new("Frame")
	layer.Position = UDim2.fromOffset(x, y)
	layer.Size = UDim2.fromOffset(width, height)
	layer.BackgroundColor3 = color
	layer.BorderSizePixel = 0
	layer.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = layer
end

local function makeNameplate(head, displayName)
	local plate = Instance.new("BillboardGui")
	plate.Name = "RaiderNameplate"
	plate.Adornee = head
	plate.Size = UDim2.fromOffset(190, 25)
	plate.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y * 1.25 + 0.45, 0)
	plate.MaxDistance = 275 -- the isometric camera sits 210 studs from its focus
	plate.AlwaysOnTop = true
	plate.Enabled = false

	local row = Instance.new("Frame")
	row.Size = UDim2.fromScale(1, 1)
	row.BackgroundTransparency = 1
	row.Parent = plate
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.Parent = row

	local icon = Instance.new("Frame")
	icon.Name = "RaiderHatIcon"
	icon.Size = UDim2.fromOffset(24, 21)
	icon.BackgroundTransparency = 1
	icon.LayoutOrder = 1
	icon.Parent = row
	local gold = Color3.fromRGB(247, 195, 118)
	iconLayer(icon, 5, 3, 14, 13, gold, 4)
	iconLayer(icon, 5, 11, 14, 3, BAND, 1)
	iconLayer(icon, 1, 14, 22, 4, gold, 2)

	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromOffset(0, 25)
	name.AutomaticSize = Enum.AutomaticSize.X
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 15
	name.Text = displayName
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.25
	name.LayoutOrder = 2
	name.Parent = row
	return plate
end

function Raider.new(character, head, hand, humanoid, displayName)
	local hat = makeHat()
	local grip, coil = makeWhip()
	local nameplate = displayName and makeNameplate(head, displayName)
	local originalDisplay = humanoid.DisplayDistanceType
	local hatScale = 1
	if nameplate then
		character:SetAttribute("CustomSurvivorNameplate", true)
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		nameplate.Parent = head
	end

	return {
		head = head,
		hand = hand,
		update = function(parent, show, casting)
			if show then
				local headScale = math.max(head.Size.Y, head.Size.X / 2, head.Size.Z)
				if headScale ~= hatScale then
					hat:ScaleTo(headScale)
					hatScale = headScale
				end
				hat:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y * 0.47, 0))
				local attachment = hand:FindFirstChild("RightGripAttachment")
				local gripPosition = attachment and attachment.Position or Vector3.new(0, -hand.Size.Y * 0.35, 0)
				local pose = hand.CFrame * CFrame.new(gripPosition)
				grip:PivotTo(pose)
				if not casting then coil:PivotTo(pose) end
			end
			hat.Parent = show and parent or nil
			grip.Parent = show and parent or nil
			coil.Parent = show and not casting and parent or nil
			if nameplate then nameplate.Enabled = show end
		end,
		destroy = function()
			hat:Destroy()
			grip:Destroy()
			coil:Destroy()
			if nameplate then
				nameplate:Destroy()
				character:SetAttribute("CustomSurvivorNameplate", nil)
				local state = character:GetAttribute("FogState")
				if state == "hidden" then
					humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				elseif state then
					humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
				else
					humanoid.DisplayDistanceType = originalDisplay
				end
			end
		end,
	}
end

return Raider
