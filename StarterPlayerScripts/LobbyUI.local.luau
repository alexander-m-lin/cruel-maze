-- THE LOBBY screen, shown between matches (while the match state is Waiting; see Match):
--   - who's here, and the role each of them would like
--   - your preferred role: Any, Survivor, Monster or Maze Master (you get it if a slot is free;
--     contested slots go to one of those who asked, at random)
--   - your survivor hero, if you're a survivor: Any, or one of them (Heroes.survivorIds). Survivors'
--     heroes are all different; if two want the same one, one of them gets it, at random
--   - your monster hero, if you're a monster: Any, or one of them (Heroes.monsterIds), the same way
--   - Start: anyone can start the match. Empty slots are filled with bots.
-- Everything is a button you can click or tap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local visuals = script.Parent:WaitForChild("HeroVisuals")
local SurvivorNameplate = require(visuals:WaitForChild("SurvivorNameplate"))
local lobbyEvent = Net.event("Lobby")
local match = ReplicatedStorage:WaitForChild("Match")
local player = Players.LocalPlayer

local PURPLE = Color3.fromRGB(150, 70, 220)
local PANEL = Color3.fromRGB(24, 20, 32)
local BUTTON = Color3.fromRGB(44, 36, 58)
local TEXT = Color3.fromRGB(235, 230, 245)
local DIM = Color3.fromRGB(160, 150, 175)

local CHOICES = {   -- { attribute value (nil = any), label }
	{ nil, "Any" },
	{ Config.Roles.Survivor, "Survivor" },
	{ Config.Roles.Monster, "Monster" },
	{ Config.Roles.MazeMaster, "Maze Master" },
}
local LABEL = { [Config.Roles.Survivor] = "Survivor", [Config.Roles.Monster] = "Monster", [Config.Roles.MazeMaster] = "Maze Master" }

local gui = Instance.new("ScreenGui")
gui.Name = "Lobby"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.DisplayOrder = 8
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- The dimmer covers the viewport, while the interactive form respects the device and Core UI insets.
local dimmer = Instance.new("ScreenGui")
dimmer.Name = "LobbyBackdrop"
dimmer.ResetOnSpawn = false
dimmer.ScreenInsets = Enum.ScreenInsets.None
dimmer.DisplayOrder = gui.DisplayOrder - 1
dimmer.Enabled = false
dimmer.Parent = gui.Parent
local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 5, 10)
backdrop.BackgroundTransparency = 0.25
backdrop.BorderSizePixel = 0
backdrop.Parent = dimmer

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(1, -16, 1, -16)
panel.BackgroundColor3 = PANEL
panel.BorderSizePixel = 0
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(460, 620)
sizeLimit.Parent = panel

-- One scroll surface for the whole form. Keep Start reachable even on a short landscape phone.
local form = Instance.new("ScrollingFrame")
form.Name = "Preferences"
form.Position = UDim2.fromOffset(12, 10)
form.Size = UDim2.new(1, -24, 1, -82)
form.BackgroundTransparency = 1
form.BorderSizePixel = 0
form.ScrollingDirection = Enum.ScrollingDirection.Y
form.ScrollBarThickness = 4
form.CanvasSize = UDim2.new()
form.Parent = panel
local flow = Instance.new("UIListLayout")
flow.SortOrder = Enum.SortOrder.LayoutOrder
flow.HorizontalAlignment = Enum.HorizontalAlignment.Center
flow.Padding = UDim.new(0, 12)
flow.Parent = form

local function section(order, height)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -16, 0, height)
	frame.LayoutOrder = order
	frame.BackgroundTransparency = 1
	frame.Parent = form
	return frame
end

local function label(parent, text, size, color, y, height, font)
	local l = Instance.new("TextLabel")
	l.Position = UDim2.fromOffset(0, y)
	l.Size = UDim2.new(1, 0, 0, height)
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.GothamMedium
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

local function button(text, parent)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = BUTTON
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = TEXT
	b.Text = text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = PURPLE
	stroke.Thickness = 2
	stroke.Transparency = 1
	stroke.Parent = b
	return b, stroke
end

local header = section(1, 52)
label(header, "CRUEL MAZE", 28, TEXT, 0, 34, Enum.Font.GothamBlack).TextXAlignment = Enum.TextXAlignment.Center
label(header, "Lobby", 14, DIM, 34, 18).TextXAlignment = Enum.TextXAlignment.Center

local roster = section(2, 50)
local playersTitle = label(roster, "Players", 15, TEXT, 0, 20, Enum.Font.GothamBold)
local list = Instance.new("Frame")
list.Position = UDim2.fromOffset(0, 24)
list.Size = UDim2.new(1, 0, 1, -24)
list.BackgroundColor3 = Color3.fromRGB(16, 13, 22)
list.BorderSizePixel = 0
list.Parent = roster
Instance.new("UICorner", list).CornerRadius = UDim.new(0, 8)
local layout = Instance.new("UIListLayout")
layout.Parent = list
local listPad = Instance.new("UIPadding")
listPad.PaddingLeft, listPad.PaddingRight, listPad.PaddingTop = UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 4)
listPad.Parent = list

local function preference(order, title, choices, command)
	local group = section(order, 72)
	label(group, title, 15, TEXT, 0, 20, Enum.Font.GothamBold)
	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(2, 24)
	row.Size = UDim2.new(1, -4, 1, -24)
	row.BackgroundTransparency = 1
	row.Parent = group
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.Parent = row

	local function fit()
		local columns = math.clamp(math.floor((row.AbsoluteSize.X + 6) / 98), 1, #choices)
		if #choices == 4 and columns == 3 then columns = 2 end
		local rows = math.ceil(#choices / columns)
		local width = math.max(1, math.floor((row.AbsoluteSize.X - 6 * (columns - 1)) / columns))
		grid.CellSize = UDim2.fromOffset(width, 48)
		group.Size = UDim2.new(1, -16, 0, 24 + 48 * rows + 6 * (rows - 1))
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local buttons = {}
	for i, choice in choices do
		local b, stroke = button(choice[2], row)
		b.LayoutOrder = i
		b.TextSize = 13
		if choice[3] then
			local icon = SurvivorNameplate.icon(b, choice[3])
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, 4)
			b.Text = ""
			label(b, choice[2], 13, TEXT, 25, 20, Enum.Font.GothamBold).TextXAlignment = Enum.TextXAlignment.Center
		end
		b.Activated:Connect(function() lobbyEvent:FireServer(command, choice[1]) end)
		buttons[i] = { stroke = stroke, value = choice[1] }
	end
	return buttons
end

local choiceButtons = preference(3, "Your preferred role", CHOICES, "prefer")
local hint = section(4, 32)
label(hint, "You get your role if a slot is free. Empty slots are filled with bots.", 12, DIM, 0, 32).TextWrapped = true

local survivorChoices = { { nil, "Any" } }
for _, id in Heroes.survivorIds() do
	local hero = Heroes.get(id)
	local module = hero.presentation and visuals:FindFirstChild(hero.presentation)
	local presentation = module and require(module)
	table.insert(survivorChoices, { id, hero.name, presentation and presentation.drawIcon and presentation })
end
local heroButtons = preference(5, "Your survivor", survivorChoices, "preferHero")

local monsterChoices = { { nil, "Any" } }
for _, id in Heroes.monsterIds() do
	local hero = Heroes.get(id)
	table.insert(monsterChoices, { id, ("%s\n(%s)"):format(hero.name, hero.title) })
end
local monsterButtons = preference(6, "Your monster", monsterChoices, "preferMonsterHero")

local function fitPanel()
	local contentHeight = flow.AbsoluteContentSize.Y + 4
	form.CanvasSize = UDim2.fromOffset(0, contentHeight)
	sizeLimit.MaxSize = Vector2.new(460, contentHeight + 82)
end
flow:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitPanel)
fitPanel()

local start = button("Start match", panel)
start.Position = UDim2.new(0, 18, 1, -62)
start.Size = UDim2.new(1, -36, 0, 48)
start.BackgroundColor3 = PURPLE
start.TextSize = 20
start.Activated:Connect(function() lobbyEvent:FireServer("start") end)

---------------------------------------------------------------- keeping it up to date
local rows = {}
local function refresh()
	local inLobby = match:GetAttribute("State") == Config.States.Waiting
	gui.Enabled = inLobby
	dimmer.Enabled = inLobby
	if not inLobby then return end
	local players = Players:GetPlayers()
	roster.Size = UDim2.new(1, -16, 0, 32 + #players * 22)
	playersTitle.Text = ("Players (%d / %d)"):format(#players, Config.ROLE_SLOTS.Survivor + Config.ROLE_SLOTS.Monster + Config.ROLE_SLOTS.MazeMaster)
	for i, other in players do
		local row = rows[i]
		if not row then
			row = Instance.new("TextLabel")
			row.Size = UDim2.new(1, 0, 0, 22)
			row.BackgroundTransparency = 1
			row.Font = Enum.Font.GothamMedium
			row.TextSize = 14
			row.TextXAlignment = Enum.TextXAlignment.Left
			row.RichText = true
			row.Parent = list
			rows[i] = row
		end
		local wants = LABEL[other:GetAttribute("PreferredRole")] or "Any role"
		row.Text = ('%s%s  <font color="#a096af">%s</font>'):format(other.DisplayName, other == player and " (you)" or "", wants)
		row.TextColor3 = TEXT
		row.Visible = true
	end
	for i = #players + 1, #rows do rows[i].Visible = false end
	local mine = player:GetAttribute("PreferredRole")
	for _, c in choiceButtons do c.stroke.Transparency = c.value == mine and 0 or 1 end
	local myHero = player:GetAttribute("PreferredHero")
	for _, c in heroButtons do c.stroke.Transparency = c.value == myHero and 0 or 1 end
	local myMonster = player:GetAttribute("PreferredMonsterHero")
	for _, c in monsterButtons do c.stroke.Transparency = c.value == myMonster and 0 or 1 end
	local enough = #players >= Config.MIN_PLAYERS
	start.Text = enough and "Start match" or ("Waiting for %d more..."):format(Config.MIN_PLAYERS - #players)
	start.AutoButtonColor = enough
end

match:GetAttributeChangedSignal("State"):Connect(refresh)
task.spawn(function()
	while true do    -- (names and preferences change now and then; cheap to just look again)
		refresh()
		task.wait(0.5)
	end
end)
