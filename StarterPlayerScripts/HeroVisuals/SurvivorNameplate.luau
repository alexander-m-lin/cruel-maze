-- One nameplate layout for players and bots. Its caller supplies the role icon and fog state.
local Nameplate = {}

-- one rounded shape of an icon (a hero's drawIcon calls it); returns the frame
local function iconLayer(parent, x, y, width, height, color, radius, rotation)
	local layer = Instance.new("Frame")
	layer.Position = UDim2.fromOffset(x, y)
	layer.Size = UDim2.fromOffset(width, height)
	layer.BackgroundColor3 = color
	layer.BorderSizePixel = 0
	layer.Rotation = rotation or 0
	layer.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = layer
	return layer
end

function Nameplate.icon(parent, presentation)
	local icon = Instance.new("Frame")
	icon.Size = UDim2.fromOffset(24, 21)
	icon.BackgroundTransparency = 1
	icon.Parent = parent
	presentation.drawIcon(icon, iconLayer)
	return icon
end

function Nameplate.new(character, head, humanoid, displayName, presentation)
	local plate = Instance.new("BillboardGui")
	plate.Name = presentation.nameplateName
	plate.Adornee = head
	plate.Size = UDim2.fromOffset(190, 25)
	plate.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y * presentation.nameplateHeight + 0.45, 0)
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

	local icon = Nameplate.icon(row, presentation)
	icon.LayoutOrder = 1

	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromOffset(0, 25)
	name.AutomaticSize = Enum.AutomaticSize.X
	name.BackgroundTransparency = 1
	name.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)   -- (UIKit's body face)
	name.TextSize = 15
	name.Text = displayName
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.25
	name.LayoutOrder = 2
	name.Parent = row
	local originalDisplay = humanoid.DisplayDistanceType
	character:SetAttribute("CustomSurvivorNameplate", true)
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	plate.Parent = head

	return {
		update = function(show) plate.Enabled = show end,
		destroy = function()
			plate:Destroy()
			character:SetAttribute("CustomSurvivorNameplate", nil)
			local state = character:GetAttribute("FogState")
			if state == "hidden" then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			elseif state then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			else
				humanoid.DisplayDistanceType = originalDisplay
			end
		end,
	}
end

return Nameplate
