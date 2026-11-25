-- The Hacker wears a wraparound visor over their own avatar's face.
local Hacker = {}

local FRAME = Color3.fromRGB(15, 32, 51)
local BLUE = Color3.fromRGB(0, 158, 255)
local HIGHLIGHT = Color3.fromRGB(85, 222, 255)

Hacker.nameplateName = "HackerNameplate"
Hacker.nameplateHeight = 0.80

function Hacker.drawIcon(icon, layer)
	icon.Name = "HackerVisorIcon"
	layer(icon, 0, 8, 24, 6, FRAME, 2)
	layer(icon, 2, 5, 20, 12, FRAME, 4)
	layer(icon, 4, 7, 16, 7, BLUE, 2)
	layer(icon, 5, 7, 14, 2, HIGHLIGHT, 1)
end

local function panel(model, name, size, pose, color, material)
	local part = Instance.new("Part")
	part.Name = name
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

function Hacker.new(head)
	local visor = Instance.new("Model")
	visor.Name = "HackerVisor"
	panel(visor, "Frame", Vector3.new(1.46, 0.34, 0.12), CFrame.new(0, 0.11, -0.56), FRAME, Enum.Material.Metal)
	panel(visor, "Lens", Vector3.new(1.36, 0.23, 0.055), CFrame.new(0, 0.11, -0.63), BLUE, Enum.Material.Neon)
	panel(visor, "LensHighlight", Vector3.new(1.24, 0.04, 0.02), CFrame.new(0, 0.18, -0.663), HIGHLIGHT, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		local hinge = CFrame.new(side * 0.68, 0.11, -0.28) * CFrame.Angles(0, side * math.rad(10), 0)
		panel(visor, "Temple", Vector3.new(0.12, 0.22, 0.56), hinge, FRAME, Enum.Material.Metal)
		panel(visor, "TempleLight", Vector3.new(0.035, 0.08, 0.29), hinge * CFrame.new(side * 0.06, 0, -0.08), BLUE, Enum.Material.Neon)
	end
	visor.WorldPivot = CFrame.identity
	local scale = 1

	return {
		attachments = { { model = visor, anchor = head } },
		update = function(parent, show)
			show = show and head.LocalTransparencyModifier < 1
			if show then
				local headScale = math.max(head.Size.Y, head.Size.X / 2, head.Size.Z)
				if headScale ~= scale then
					visor:ScaleTo(headScale)
					scale = headScale
				end
				visor:PivotTo(head.CFrame)
			end
			visor.Parent = show and parent or nil
		end,
		destroy = function() visor:Destroy() end,
	}
end

return Hacker
