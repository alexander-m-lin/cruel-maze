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
local UIKit = require(ReplicatedStorage:WaitForChild("UIKit"))
local visuals = script.Parent:WaitForChild("HeroVisuals")
local SurvivorNameplate = require(visuals:WaitForChild("SurvivorNameplate"))
local lobbyEvent = Net.event("Lobby")
local match = ReplicatedStorage:WaitForChild("Match")
local player = Players.LocalPlayer
local C = UIKit.COLOR

local CHOICES = {   -- { attribute value (nil = any), label, colour }
	{ nil, "Any", C.dim },
	{ Config.Roles.Survivor, "Survivor", C.survivor },
	{ Config.Roles.Monster, "Monster", C.monster },
	{ Config.Roles.MazeMaster, "Maze Master", C.master },
}
local LABEL = { [Config.Roles.Survivor] = "Survivor", [Config.Roles.Monster] = "Monster", [Config.Roles.MazeMaster] = "Maze Master" }
local ROLE_COLOR = { [Config.Roles.Survivor] = C.survivor, [Config.Roles.Monster] = C.monster, [Config.Roles.MazeMaster] = C.master }

local gui = Instance.new("ScreenGui")
gui.Name = "Lobby"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.DisplayOrder = 8
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- The dimmer covers the viewport (dark, with a vignette), while the interactive form respects the
-- device and Core UI insets.
local dimmer = Instance.new("ScreenGui")
dimmer.Name = "LobbyBackdrop"
dimmer.ResetOnSpawn = false
dimmer.ScreenInsets = Enum.ScreenInsets.None
dimmer.DisplayOrder = gui.DisplayOrder - 1
dimmer.Enabled = false
dimmer.Parent = gui.Parent
local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(8, 6, 10)
backdrop.BackgroundTransparency = 0.35
backdrop.BorderSizePixel = 0
backdrop.Parent = dimmer
local vignette = Instance.new("ImageLabel")
vignette.Size = UDim2.fromScale(1, 1)
vignette.BackgroundTransparency = 1
vignette.Image = UIKit.IMAGE.vignette
vignette.ImageTransparency = 0.1
vignette.Parent = backdrop

local panelOuter, panel = UIKit.panel(gui, {
	name = "LobbyPanel", anchor = Vector2.new(0.5, 0.5), position = UDim2.fromScale(0.5, 0.5),
	size = UDim2.new(1, -16, 1, -16),
})
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(540, 660)
sizeLimit.Parent = panelOuter

-- One scroll surface for the whole form. Keep Start reachable even on a short landscape phone.
local form = Instance.new("ScrollingFrame")
form.Name = "Preferences"
form.Position = UDim2.fromOffset(14, 12)
form.Size = UDim2.new(1, -28, 1, -92)
form.BackgroundTransparency = 1
form.BorderSizePixel = 0
form.ScrollingDirection = Enum.ScrollingDirection.Y
form.ScrollBarThickness = 4
form.ScrollBarImageColor3 = C.bronze
form.CanvasSize = UDim2.new()
form.ZIndex = 2
form.Parent = panel
local flow = Instance.new("UIListLayout")
flow.SortOrder = Enum.SortOrder.LayoutOrder
flow.HorizontalAlignment = Enum.HorizontalAlignment.Center
flow.Padding = UDim.new(0, 10)
flow.Parent = form

local function section(order, height)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -16, 0, height)
	frame.LayoutOrder = order
	frame.BackgroundTransparency = 1
	frame.Parent = form
	return frame
end

local function heading(parent, text)
	return UIKit.label(parent, text, "heading", { Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Left })
end

local header = section(1, 96)
UIKit.label(header, "Cruel Maze", "display", { Size = UDim2.new(1, 0, 0, 60) })
UIKit.divider(header, { Size = UDim2.new(0.7, 0, 0, 14), Position = UDim2.new(0.15, 0, 0, 60) })
UIKit.label(header, "Choose your part, then start the hunt", "small", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 76) })

local roster = section(2, 54)
local playersTitle = heading(roster, "Players")
local list = UIKit.well(roster, { position = UDim2.fromOffset(0, 26), size = UDim2.new(1, 0, 1, -26) })
local layout = Instance.new("UIListLayout")
layout.Parent = list
local listPad = Instance.new("UIPadding")
listPad.PaddingLeft, listPad.PaddingRight, listPad.PaddingTop = UDim.new(0, 12), UDim.new(0, 12), UDim.new(0, 5)
listPad.Parent = list

-- a row of choice cards. choices: { value, label, colour (an edge in its colour), icon presenter, subtitle }
local function preference(order, title, choices, command)
	local group = section(order, 80)
	heading(group, title)
	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(0, 28)
	row.Size = UDim2.new(1, 0, 1, -28)
	row.BackgroundTransparency = 1
	row.Parent = group
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.Parent = row

	local cellHeight = 52
	for _, choice in choices do if choice[4] or choice[5] then cellHeight = 58 end end
	local function fit()
		local columns = math.clamp(math.floor((row.AbsoluteSize.X + 8) / 104), 1, #choices)
		if #choices == 4 and columns == 3 then columns = 2 end
		local rows = math.ceil(#choices / columns)
		local width = math.max(1, math.floor((row.AbsoluteSize.X - 8 * (columns - 1)) / columns))
		grid.CellSize = UDim2.fromOffset(width, cellHeight)
		group.Size = UDim2.new(1, -16, 0, 28 + cellHeight * rows + 8 * (rows - 1))
	end
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local buttons = {}
	for i, choice in choices do
		local b = UIKit.button(row, choice[2], { kind = "choice", layoutOrder = i, textSize = 15 })
		local label = b.Label
		if choice[3] then            -- the role's colour along its bottom edge
			local edge = Instance.new("Frame")
			edge.Name = "Edge"
			edge.AnchorPoint = Vector2.new(0.5, 1)
			edge.Position = UDim2.new(0.5, 0, 1, -5)
			edge.Size = UDim2.new(1, -22, 0, 3)
			edge.BackgroundColor3 = choice[3]
			edge.BorderSizePixel = 0
			edge.ZIndex = 3
			edge.Parent = b
			Instance.new("UICorner", edge).CornerRadius = UDim.new(1, 0)
		end
		if choice[4] then            -- a hero's icon over its name
			local icon = SurvivorNameplate.icon(b, choice[4])
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, 6)
			icon.ZIndex = 3
			label.Size = UDim2.new(1, -8, 0, 20)
			label.Position = UDim2.new(0, 4, 1, -26)
		elseif choice[5] then        -- a subtitle under its name
			label.Size = UDim2.new(1, -8, 0, 22)
			label.Position = UDim2.new(0, 4, 0, 8)
			UIKit.label(b, choice[5], "small", {
				Name = "Subtitle", Size = UDim2.new(1, -8, 0, 16), Position = UDim2.new(0, 4, 0, 31), ZIndex = 3, TextSize = 12,
			})
		end
		b.Activated:Connect(function()
			UIKit.pop(b, 0.06)
			lobbyEvent:FireServer(command, choice[1])
		end)
		buttons[i] = { button = b, value = choice[1] }
	end
	return buttons
end

local choiceButtons = preference(3, "Your preferred role", CHOICES, "prefer")
local hint = section(4, 18)
UIKit.label(hint, "You get your role if a slot is free. Empty slots are filled with bots.", "small", {
	Size = UDim2.fromScale(1, 1), TextWrapped = true, TextSize = 12,
})

local survivorChoices = { { nil, "Any" } }
for _, id in Heroes.survivorIds() do
	local hero = Heroes.get(id)
	local module = hero.presentation and visuals:FindFirstChild(hero.presentation)
	local presentation = module and require(module)
	table.insert(survivorChoices, { id, hero.name, nil, presentation and presentation.drawIcon and presentation })
end
local heroButtons = preference(5, "Your survivor", survivorChoices, "preferHero")

local monsterChoices = { { nil, "Any" } }
for _, id in Heroes.monsterIds() do
	local hero = Heroes.get(id)
	table.insert(monsterChoices, { id, hero.name, nil, nil, hero.title })
end
local monsterButtons = preference(6, "Your monster", monsterChoices, "preferMonsterHero")

local function fitPanel()
	local contentHeight = flow.AbsoluteContentSize.Y + 4
	form.CanvasSize = UDim2.fromOffset(0, contentHeight)
	sizeLimit.MaxSize = Vector2.new(540, contentHeight + 92)
end
flow:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitPanel)
fitPanel()

local start = UIKit.button(panel, "Start match", {
	kind = "primary", name = "Start", size = UDim2.new(1, -40, 0, 54), position = UDim2.new(0, 20, 1, -70), textSize = 22,
})
start.ZIndex = 2
start.Activated:Connect(function()
	if start:GetAttribute("Disabled") then return end
	UIKit.pop(start, 0.05)
	lobbyEvent:FireServer("start")
end)

---------------------------------------------------------------- keeping it up to date
local rows = {}
local function refresh()
	local inLobby = match:GetAttribute("State") == Config.States.Waiting
	gui.Enabled = inLobby
	dimmer.Enabled = inLobby
	if not inLobby then return end
	local players = Players:GetPlayers()
	roster.Size = UDim2.new(1, -16, 0, 38 + #players * 24)
	playersTitle.Text = ("Players  %d / %d"):format(#players, Config.ROLE_SLOTS.Survivor + Config.ROLE_SLOTS.Monster + Config.ROLE_SLOTS.MazeMaster)
	for i, other in players do
		local row = rows[i]
		if not row then
			row = UIKit.label(list, "", "body", {
				Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, RichText = true, ZIndex = 2,
			})
			rows[i] = row
		end
		local role = other:GetAttribute("PreferredRole")
		local color = (ROLE_COLOR[role] or C.dim):ToHex()
		row.Text = ('<font color="#%s">◆</font>  %s%s   <font color="#%s">%s</font>'):format(
			color, other.DisplayName, other == player and " (you)" or "", C.dim:ToHex(), LABEL[role] or "Any role")
		row.Visible = true
	end
	for i = #players + 1, #rows do rows[i].Visible = false end
	local mine = player:GetAttribute("PreferredRole")
	for _, c in choiceButtons do UIKit.setSelected(c.button, c.value == mine) end
	local myHero = player:GetAttribute("PreferredHero")
	for _, c in heroButtons do UIKit.setSelected(c.button, c.value == myHero) end
	local myMonster = player:GetAttribute("PreferredMonsterHero")
	for _, c in monsterButtons do UIKit.setSelected(c.button, c.value == myMonster) end
	local enough = #players >= Config.MIN_PLAYERS
	start.Label.Text = enough and "Start match" or ("Waiting for %d more..."):format(Config.MIN_PLAYERS - #players)
	UIKit.setEnabled(start, enough)
end

match:GetAttributeChangedSignal("State"):Connect(refresh)
task.spawn(function()
	while true do    -- (names and preferences change now and then; cheap to just look again)
		refresh()
		task.wait(0.5)
	end
end)
