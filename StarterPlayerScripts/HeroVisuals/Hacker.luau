-- The Hacker wears a wraparound visor over their own avatar's face.
local Hacker = {}

local FRAME = Color3.fromRGB(15, 32, 51)
local BLUE = Color3.fromRGB(0, 158, 255)
local HIGHLIGHT = Color3.fromRGB(85, 222, 255)

Hacker.nameplateName = "HackerNameplate"
Hacker.nameplateHeight = 0.80

-- a hood with a glowing visor across the dark where the face should be
function Hacker.drawIcon(icon, layer)
	icon.Name = "HackerVisorIcon"
	local function outline(frame)
		local stroke = Instance.new("UIStroke")
		stroke.Color, stroke.Thickness, stroke.Transparency = Color3.fromRGB(10, 8, 10), 1, 0.15
		stroke.Parent = frame
	end
	outline(layer(icon, 3, 0, 18, 21, Color3.fromRGB(48, 54, 64), 8))   -- hood
	layer(icon, 4, 1, 5, 12, Color3.fromRGB(70, 78, 90), 3)              -- its lit edge
	layer(icon, 6, 5, 12, 14, Color3.fromRGB(10, 12, 16), 5)             -- face in shadow
	outline(layer(icon, 4, 9, 16, 5, BLUE, 2))                           -- visor
	layer(icon, 6, 10, 9, 1, HIGHLIGHT, 0)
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
