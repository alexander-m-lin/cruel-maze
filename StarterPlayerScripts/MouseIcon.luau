-- A mouse with its left button lit, shared by relic and monster catch prompts.
local MouseIcon = {}

local ICON_W, ICON_H = 30, 44           -- the mouse's size on screen (pixels)
local BODY_COLOR = Color3.fromRGB(28, 28, 38)
local EDGE_COLOR = Color3.fromRGB(230, 230, 225)

MouseIcon.size = Vector2.new(ICON_W + 8, ICON_H + 8)
MouseIcon.bodyColor = BODY_COLOR

local function shape(parent, pos, size, color, corner)
	local f = Instance.new("Frame")
	f.Position, f.Size = pos, size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	if corner then Instance.new("UICorner", f).CornerRadius = UDim.new(0, corner) end
	f.Parent = parent
	return f
end

function MouseIcon.draw(button, color)
	-- the mouse: a rounded body (its outline is added last, on top of everything)
	local mouse = shape(button, UDim2.fromOffset(4, 4), UDim2.fromOffset(ICON_W, ICON_H), BODY_COLOR, 13)
	-- the left button, lit up: a gold copy of the whole body's rounded shape, cut down to its top-left
	-- quarter (a clipping box shows only that part), so its curve matches the body's exactly
	local BUTTON_H = math.floor(ICON_H * 0.42)
	local quarter = Instance.new("Frame")
	quarter.Size = UDim2.fromOffset(ICON_W / 2, BUTTON_H)
	quarter.BackgroundTransparency = 1
	quarter.ClipsDescendants = true
	quarter.Parent = mouse
	local lit = shape(quarter, UDim2.fromOffset(0, 0), UDim2.fromOffset(ICON_W, ICON_H), color, 13)
	-- the seams: down the middle between the buttons, and across under them
	shape(mouse, UDim2.fromOffset(ICON_W / 2 - 1, 0), UDim2.fromOffset(2, BUTTON_H), EDGE_COLOR)
	shape(mouse, UDim2.fromOffset(0, BUTTON_H - 1), UDim2.fromOffset(ICON_W, 2), EDGE_COLOR)
	-- the outline: a see-through copy of the body's shape drawn above the lit button, so the button
	-- never covers the edge
	local outline = shape(mouse, UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), BODY_COLOR, 13)
	outline.BackgroundTransparency = 1
	outline.ZIndex = 2
	local edge = Instance.new("UIStroke")
	edge.Color = EDGE_COLOR
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = outline
	return mouse, lit
end

return MouseIcon
