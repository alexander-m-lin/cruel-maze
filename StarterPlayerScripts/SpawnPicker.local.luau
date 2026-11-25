-- During the respawn countdown, shows a map of the maze with a button on each
-- sanctuary your team has captured. Click one to select where to respawn.
-- If you don't choose in time, the server brings you back in your last sanctuary.
--
-- The map is turned 45° to match the isometric camera, so "up" on the map is "up" on screen.
-- The camera looks from the -X/-Z corner, so on screen:
--   right = world (-1, 0, +1) direction,   up = world (+1, 0, +1) direction

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Net"))
local States = require(ReplicatedStorage:WaitForChild("Config")).States
local chooseSpawn = Net.event("ChooseSpawn")
local match = ReplicatedStorage:WaitForChild("Match")

local player = Players.LocalPlayer

local MAP_SIZE = 320          -- pixels, corner to corner of the diamond
local BUTTON_SIZE = 40
local CAPTURED_COLOR = Color3.fromRGB(70, 150, 160)
local SELECTED_COLOR = Color3.fromRGB(255, 220, 120)

local screen = Instance.new("ScreenGui")
screen.Name = "SpawnPicker"
screen.ResetOnSpawn = false
screen.DisplayOrder = 10
screen.Enabled = false
screen.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.55)
panel.Size = UDim2.new(1, -16, 0.9, -16)
panel.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
panel.BackgroundTransparency = 0.25
panel.Parent = screen
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(MAP_SIZE + 60, MAP_SIZE + 90)
limit.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, 0, 0, 40)
title.Position = UDim2.fromOffset(0, 8)
title.Font = Enum.Font.GothamBold
title.TextSize = 20
title.TextColor3 = Color3.new(1, 1, 1)
title.Text = "Choose where to respawn"
title.Parent = panel

local map = Instance.new("Frame")             -- the area the diamond sits in
map.BackgroundTransparency = 1
map.AnchorPoint = Vector2.new(0.5, 0)
map.Position = UDim2.new(0.5, 0, 0, 56)
map.Parent = panel
local function fitMap()
	local side = math.max(1, math.min(panel.AbsoluteSize.X - 60, panel.AbsoluteSize.Y - 90))
	map.Size = UDim2.fromOffset(side, side)
end
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitMap)
fitMap()

local outline = Instance.new("Frame")         -- the maze's outline: a square turned 45°
outline.AnchorPoint = Vector2.new(0.5, 0.5)
outline.Position = UDim2.fromScale(0.5, 0.5)
outline.Size = UDim2.fromScale(1 / math.sqrt(2), 1 / math.sqrt(2))
outline.Rotation = 45
outline.BackgroundColor3 = Color3.fromRGB(60, 62, 70)
outline.BackgroundTransparency = 0.3
outline.Parent = map
local stroke = Instance.new("UIStroke", outline)
stroke.Color = Color3.fromRGB(140, 150, 130)
stroke.Thickness = 2

-- Relative to the map so sanctuary buttons follow it through a resize.
local function toMap(worldPos)
	local maze = workspace:FindFirstChild("Maze")
	local half = maze and maze:GetAttribute("Cells") * maze:GetAttribute("CellSize") / 2 or 150
	local u = (-worldPos.X + worldPos.Z) / (2 * half)    -- -1..1, left to right
	local v = (worldPos.X + worldPos.Z) / (2 * half)     -- -1..1, bottom to top
	return UDim2.fromScale((1 + u) / 2, (1 - v) / 2)
end

local buttons = {}
local function choose(sanctuaryId)
	if not player:GetAttribute("Respawning") then return end
	chooseSpawn:FireServer(sanctuaryId)
	panel.Visible = false
end

local function rebuild()
	for _, b in buttons do b:Destroy() end
	table.clear(buttons)
	local sanctuaries = match:FindFirstChild("Sanctuaries")
	if not sanctuaries then return end
	local list = sanctuaries:GetChildren()
	table.sort(list, function(a, b) return a:GetAttribute("Id") < b:GetAttribute("Id") end)
	for _, info in list do
		if not info:GetAttribute("Captured") then continue end   -- only sanctuaries your team has found
		local id = info:GetAttribute("Id")
		local b = Instance.new("TextButton")
		b.Text = ""                                -- no label: sanctuaries are picked by where they are
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = toMap(info:GetAttribute("Center"))
		b.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
		b.BackgroundColor3 = CAPTURED_COLOR
		b.ZIndex = 3
		b.Parent = map
		Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
		local ring = Instance.new("UIStroke", b)
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Thickness = 3
		ring.Color = SELECTED_COLOR
		ring.Enabled = player:GetAttribute("Sanctuary") == id   -- your last sanctuary: the default
		b.Activated:Connect(function() choose(id) end)
		buttons[id] = b
	end
end

local function update()
	local show = match:GetAttribute("State") == States.Playing and player:GetAttribute("Respawning") == true
		and player:GetAttribute("RespawnBy") ~= nil
	if show and not screen.Enabled then
		panel.Visible = true
		rebuild()
	end
	screen.Enabled = show
end
player:GetAttributeChangedSignal("Respawning"):Connect(update)
player:GetAttributeChangedSignal("RespawnBy"):Connect(update)
match:GetAttributeChangedSignal("State"):Connect(update)
update()

