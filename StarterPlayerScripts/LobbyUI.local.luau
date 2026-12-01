-- THE LOBBY screen, shown between matches (while the match state is Waiting; see Match). Three
-- columns:
--   LEFT    the teams as they stand: Survivors (3 places), Monsters (2) and the Maze Master (1),
--           who's in each and the character they picked; empty places are filled with bots at
--           the start. Character picks are blind across teams: you see only your own team's.
--           Players who haven't picked a team are listed under Undecided (put anywhere at random).
--   MIDDLE  1. your team (Survivors or Monsters), 2. your character on it (or Random: one nobody
--           else picked). The Monsters' characters include the Maze Master. A full team or a
--           character someone else has picked is greyed out (the server refuses them too: Match's
--           joinTeam / pickCharacter). Then Start: anyone can start the match.
--   RIGHT   what the character under the mouse does (or, with nothing under it, your own pick):
--           who they are, then each ability with its key and cooldown (HeroData's blurbs).
-- Everything is a button you can click or tap (on a touch screen, tapping a character shows it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local UIKit = require(ReplicatedStorage:WaitForChild("UIKit"))
local HeroIcons = require(script.Parent:WaitForChild("HeroIcons"))
local lobbyEvent = Net.event("Lobby")
local match = ReplicatedStorage:WaitForChild("Match")
local player = Players.LocalPlayer
local C = UIKit.COLOR
local Roles = Config.Roles

local TEAMS = {
	Survivors = { name = "Survivors", color = C.survivor, roles = { Roles.Survivor } },
	Monsters = { name = "Monsters", color = C.monster, roles = { Roles.Monster, Roles.MazeMaster } },
}
local function teamOf(role)
	if role == Roles.Survivor then return "Survivors" end
	if role == Roles.Monster or role == Roles.MazeMaster then return "Monsters" end
	return nil
end

-- The Maze Master as a character (the Monsters' fourth pick)
local MAZE_MASTER = {
	id = "MazeMaster", name = "Maze Master", title = "Overseer",
	blurb = "The architect of the hunt. The Maze Master watches from above and rewrites the maze in real time: sealing escapes, springing traps and steering the monsters toward prey only their spies can see.",
	tools = {
		{ key = "Click", name = "Doors", blurb = "Slam a door shut or throw it open. Each door needs time to settle before you can change it again." },
		{ key = "Click", name = "Crushing walls", blurb = "Trigger a crushing wall, flattening anyone caught inside." },
		{ key = "1", name = "Ward", blurb = "Place a floating eye that watches the surrounding corridors. Survivors can destroy it up close." },
		{ key = "2", name = "False relic", blurb = ("Plant a decoy relic. Any survivor who reaches for it is revealed. %d per match."):format(Config.FALSE_RELICS_PER_MATCH) },
	},
}
local function character(id)
	if id == "MazeMaster" then return MAZE_MASTER end
	return Heroes.get(id)
end
local function roleOfCharacter(id)
	if id == "MazeMaster" then return Roles.MazeMaster end
	local hero = Heroes.get(id)
	return hero and (hero.role == "Monster" and Roles.Monster or Roles.Survivor)
end
-- the character a player has picked: a hero id, "MazeMaster", or nil (none yet / random)
local function pickOf(other)
	local role = other:GetAttribute("PreferredRole")
	if role == Roles.MazeMaster then return "MazeMaster" end
	if role == Roles.Survivor then return other:GetAttribute("PreferredHero") end
	if role == Roles.Monster then return other:GetAttribute("PreferredMonsterHero") end
	return nil
end

---------------------------------------------------------------- the screen
local gui = Instance.new("ScreenGui")
gui.Name = "Lobby"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.DisplayOrder = 8
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling   -- (a thing's contents always draw over it)
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- The dimmer covers the viewport (dark, with a vignette), while the columns respect the device and
-- Core UI insets.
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

local root = Instance.new("Frame")
root.Name = "Columns"
root.AnchorPoint = Vector2.new(0.5, 0.5)
root.Position = UDim2.fromScale(0.5, 0.5)
root.Size = UDim2.new(1, -24, 1, -24)
root.BackgroundTransparency = 1
root.Parent = gui
local rootLimit = Instance.new("UISizeConstraint")
rootLimit.MaxSize = Vector2.new(1180, 680)
rootLimit.Parent = root

local GAP = 12
local function column(name, from, to)
	local outer, face = UIKit.panel(root, {
		name = name, position = UDim2.new(from, from > 0 and GAP / 2 or 0, 0, 0),
		size = UDim2.new(to - from, -(from > 0 and GAP / 2 or 0) - (to < 1 and GAP / 2 or 0), 1, 0),
	})
	local inner = Instance.new("Frame")
	inner.Name = "Content"
	inner.Position = UDim2.fromOffset(16, 14)
	inner.Size = UDim2.new(1, -32, 1, -28)
	inner.BackgroundTransparency = 1
	inner.ZIndex = 2
	inner.Parent = face
	return inner, outer
end
local left = column("Teams", 0, 0.27)
local middle = column("Choose", 0.27, 0.66)
local right = column("Character", 0.66, 1)

local function heading(parent, text, props)
	local l = UIKit.label(parent, text, "heading", { Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3 })
	for k, v in props or {} do l[k] = v end
	return l
end

-- a scrolling list that grows with what's in it
local function scroller(parent, position, size, padding)
	local s = Instance.new("ScrollingFrame")
	s.Position = position
	s.Size = size
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.ScrollBarThickness = 4
	s.ScrollBarImageColor3 = C.bronze
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	s.ZIndex = 3
	s.Parent = parent
	local flow = Instance.new("UIListLayout")
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.Padding = UDim.new(0, padding or 6)
	flow.Parent = s
	return s
end

-- a hero icon, scaled up
local function icon(parent, id, role, scale)
	local holder = Instance.new("Frame")
	holder.Name = "Icon"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(24 * scale, 21 * scale)
	holder.ZIndex = parent.ZIndex + 1
	holder.Parent = parent
	local inner = HeroIcons.new(holder, id, role)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	local s = Instance.new("UIScale")
	s.Scale = scale
	s.Parent = inner
	return holder
end

---------------------------------------------------------------- LEFT: the teams
heading(left, "Teams")
local teamsList = scroller(left, UDim2.fromOffset(0, 30), UDim2.new(1, 0, 1, -30), 4)

local function clear(frame)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") then child:Destroy() end
	end
end

local order = 0
local function teamHeader(text, count, color)
	order += 1
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -6, 0, 30)
	f.BackgroundTransparency = 1
	f.LayoutOrder = order
	f.ZIndex = 3
	f.Parent = teamsList
	local edge = Instance.new("Frame")
	edge.Size = UDim2.new(0, 3, 0, 16)
	edge.Position = UDim2.fromOffset(0, 10)
	edge.BackgroundColor3 = color
	edge.BorderSizePixel = 0
	edge.ZIndex = 4
	edge.Parent = f
	heading(f, text, { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -60, 0, 22), TextColor3 = color, ZIndex = 4 })
	if count then
		UIKit.label(f, count, "small", {
			Position = UDim2.new(1, -50, 0, 6), Size = UDim2.fromOffset(50, 22), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4,
		})
	end
end

-- one place on a team. who: a player or nil (a bot will take it); id: their pick; role: the place's
local function teamRow(who, id, role, hidden)
	order += 1
	local row = UIKit.well(teamsList, { size = UDim2.new(1, -6, 0, 34) })
	row.LayoutOrder = order
	row.ZIndex = 3
	local text, sub, iconId
	if not who then
		text, sub = "Bot", role == Roles.MazeMaster and "" or "picks what's left"
	else
		text = who.DisplayName .. (who == player and " (you)" or "")
		if role == nil then
			sub = "No team yet"
		elseif hidden then
			sub = "?"
		elseif role == Roles.MazeMaster then
			sub = "Maze Master"
		else
			local hero = id and Heroes.get(id)
			sub, iconId = hero and hero.name or "Random", hero and id
		end
	end
	local glyph = icon(row, (not hidden) and iconId or nil, (who or role == Roles.MazeMaster) and role or nil, 1)
	glyph.Position = UDim2.fromOffset(8, 6)
	if not who and role ~= Roles.MazeMaster then
		for _, d in glyph:GetDescendants() do
			if d:IsA("GuiObject") then d.BackgroundTransparency = math.max(d.BackgroundTransparency, 0.6) end
		end
	end
	UIKit.label(row, text, who and "body" or "small", {
		Position = UDim2.fromOffset(40, 0), Size = UDim2.new(0.6, -40, 1, 0), TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4,
		TextColor3 = who == player and C.gold or (who and C.text or C.dim),
	})
	UIKit.label(row, sub, "small", {
		Position = UDim2.new(0.6, 0, 0, 0), Size = UDim2.new(0.4, -10, 1, 0), TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4,
	})
end

local function buildTeams(players)
	clear(teamsList)
	order = 0
	local mine = teamOf(player:GetAttribute("PreferredRole"))
	local byRole = { [Roles.Survivor] = {}, [Roles.Monster] = {}, [Roles.MazeMaster] = {} }
	local undecided = {}
	for _, other in players do
		local role = other:GetAttribute("PreferredRole")
		table.insert(byRole[role] or undecided, other)
	end
	local function places(title, role, color, hiddenFor)
		local list, slots = byRole[role], Config.ROLE_SLOTS[role]
		teamHeader(title, ("%d / %d"):format(#list, slots), color)
		for i = 1, math.max(slots, #list) do
			local who = list[i]
			teamRow(who, who and pickOf(who), role, who and mine ~= hiddenFor and who ~= player)
		end
	end
	places("Survivors", Roles.Survivor, C.survivor, "Survivors")
	places("Monsters", Roles.Monster, C.monster, "Monsters")
	places("Maze Master", Roles.MazeMaster, C.master, "Monsters")
	if #undecided > 0 then
		teamHeader("Undecided", nil, C.dim)
		for _, other in undecided do teamRow(other, nil, nil, true) end
	end
end

---------------------------------------------------------------- MIDDLE: team, then character
UIKit.label(middle, "Cruel Maze", "display", { Size = UDim2.new(1, 0, 0, 50), TextSize = 46, ZIndex = 3 })
UIKit.divider(middle, { Size = UDim2.new(0.6, 0, 0, 14), Position = UDim2.new(0.2, 0, 0, 50), ZIndex = 3 })

local STEP1_Y = 74
heading(middle, "1   Choose your team", { Position = UDim2.fromOffset(0, STEP1_Y) })
local teamRowFrame = Instance.new("Frame")
teamRowFrame.Position = UDim2.fromOffset(0, STEP1_Y + 28)
teamRowFrame.Size = UDim2.new(1, 0, 0, 56)
teamRowFrame.BackgroundTransparency = 1
teamRowFrame.ZIndex = 3
teamRowFrame.Parent = middle

local teamButtons = {}
for i, key in { "Survivors", "Monsters" } do
	local team = TEAMS[key]
	local b = UIKit.button(teamRowFrame, team.name, {
		kind = "choice", size = UDim2.new(0.5, -5, 1, 0), position = UDim2.new((i - 1) * 0.5, (i - 1) * 5, 0, 0), textSize = 18,
	})
	b.ZIndex = 4
	b.Label.Size = UDim2.new(1, -12, 0, 26)
	b.Label.Position = UDim2.fromOffset(6, 7)
	local count = UIKit.label(b, "", "small", { Name = "Count", Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 31), ZIndex = 5 })
	local edge = Instance.new("Frame")
	edge.AnchorPoint = Vector2.new(0.5, 1)
	edge.Position = UDim2.new(0.5, 0, 1, -5)
	edge.Size = UDim2.new(1, -22, 0, 3)
	edge.BackgroundColor3 = team.color
	edge.BorderSizePixel = 0
	edge.ZIndex = 5
	edge.Parent = b
	Instance.new("UICorner", edge).CornerRadius = UDim.new(1, 0)
	b.Activated:Connect(function()
		if b:GetAttribute("Disabled") then return end
		UIKit.pop(b, 0.05)
		lobbyEvent:FireServer("team", key)
	end)
	teamButtons[key] = { button = b, count = count }
end

local STEP2_Y = STEP1_Y + 98
heading(middle, "2   Choose your character", { Position = UDim2.fromOffset(0, STEP2_Y) })
local pickArea = Instance.new("Frame")
pickArea.Position = UDim2.fromOffset(0, STEP2_Y + 28)
pickArea.Size = UDim2.new(1, 0, 1, -(STEP2_Y + 28) - 96)
pickArea.BackgroundTransparency = 1
pickArea.ZIndex = 3
pickArea.Parent = middle
local noTeam = UIKit.label(pickArea, "Choose a team first", "small", {
	Size = UDim2.new(1, 0, 0, 40), TextSize = 15, ZIndex = 4,
})

local hovered = nil   -- the character card under the mouse: an id, or "Random"
local refreshDetails  -- (below)

-- one grid of character cards per team: Random, then its characters
local cardsOf = {}
local function grid(team, ids)
	local holder = Instance.new("ScrollingFrame")
	holder.Name = team
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ScrollBarThickness = 4
	holder.ScrollBarImageColor3 = C.bronze
	holder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	holder.CanvasSize = UDim2.new()
	holder.Visible = false
	holder.ZIndex = 4
	holder.Parent = pickArea
	local layout = Instance.new("UIGridLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.Parent = holder
	local function fit()
		local width = holder.AbsoluteSize.X - 6
		local columns = math.max(1, math.floor((width + 8) / 118))
		layout.CellSize = UDim2.fromOffset(math.floor((width - 8 * (columns - 1)) / columns), 104)
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local cards = {}
	for i, id in ids do
		local info = id ~= "Random" and character(id)
		local b = UIKit.button(holder, info and info.name or "Random", { kind = "choice", layoutOrder = i, textSize = 15 })
		b.ZIndex = 5
		b.Label.Size = UDim2.new(1, -8, 0, 20)
		b.Label.Position = UDim2.new(0, 4, 1, -46)
		if info then
			local glyph = icon(b, id ~= "MazeMaster" and id or nil, roleOfCharacter(id), 1.8)
			glyph.AnchorPoint = Vector2.new(0.5, 0)
			glyph.Position = UDim2.new(0.5, 0, 0, 12)
		else
			UIKit.label(b, "?", "number", { Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 10), TextSize = 32, ZIndex = 6 })
		end
		local sub = UIKit.label(b, "", "small", {
			Name = "Subtitle", Size = UDim2.new(1, -8, 0, 16), Position = UDim2.new(0, 4, 1, -25), TextSize = 12, ZIndex = 6,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		b.MouseEnter:Connect(function() hovered = id; refreshDetails() end)
		b.MouseLeave:Connect(function()
			if hovered == id then hovered = nil; refreshDetails() end
		end)
		b.Activated:Connect(function()
			if b:GetAttribute("Disabled") then return end
			UIKit.pop(b, 0.06)
			lobbyEvent:FireServer("character", id ~= "Random" and id or nil)
		end)
		cards[id] = { button = b, sub = sub, info = info }
	end
	cardsOf[team] = { holder = holder, cards = cards }
end
local survivorIds = Heroes.survivorIds()
table.insert(survivorIds, 1, "Random")
grid("Survivors", survivorIds)
local monsterIds = Heroes.monsterIds()
table.insert(monsterIds, 1, "Random")
table.insert(monsterIds, "MazeMaster")
grid("Monsters", monsterIds)

local start = UIKit.button(middle, "Start match", {
	kind = "primary", name = "Start", size = UDim2.new(1, -20, 0, 54), position = UDim2.new(0, 10, 1, -78), textSize = 22,
})
start.ZIndex = 4
start.Activated:Connect(function()
	if start:GetAttribute("Disabled") then return end
	UIKit.pop(start, 0.05)
	lobbyEvent:FireServer("start")
end)
UIKit.label(middle, "Empty places are filled with bots. Anyone can start.", "small", {
	Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -18), TextSize = 12, ZIndex = 3,
})

---------------------------------------------------------------- RIGHT: the character
local detailsHeader = Instance.new("Frame")
detailsHeader.Size = UDim2.new(1, 0, 0, 64)
detailsHeader.BackgroundTransparency = 1
detailsHeader.ZIndex = 3
detailsHeader.Parent = right
local detailIcon = nil
local detailName = UIKit.label(detailsHeader, "", "title", {
	Position = UDim2.fromOffset(70, 2), Size = UDim2.new(1, -70, 0, 38), TextSize = 32,
	TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, TextTruncate = Enum.TextTruncate.AtEnd,
})
local detailTitle = UIKit.label(detailsHeader, "", "small", {
	Position = UDim2.fromOffset(70, 40), Size = UDim2.new(1, -70, 0, 18), TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
})
local detailsBody = scroller(right, UDim2.fromOffset(0, 72), UDim2.new(1, 0, 1, -72), 10)

local function para(parent, text, style, props)
	local l = UIKit.label(parent, text, style, {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 4,
	})
	for k, v in props or {} do l[k] = v end
	return l
end

-- one ability: a key badge, its name, its cooldown, and what it does
local function abilityEntry(n, key, name, cooldown, blurb)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -8, 0, 0)
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.BackgroundTransparency = 1
	f.LayoutOrder = n
	f.ZIndex = 4
	f.Parent = detailsBody
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = f
	local top = Instance.new("Frame")
	top.Size = UDim2.new(1, 0, 0, 24)
	top.BackgroundTransparency = 1
	top.ZIndex = 4
	top.Parent = f
	local badge = UIKit.well(top, { size = UDim2.fromOffset(math.max(30, 10 + 8 * #key), 22) })
	badge.ZIndex = 4
	UIKit.label(badge, key, "bold", { Size = UDim2.fromScale(1, 1), TextSize = 12, TextColor3 = C.gold, ZIndex = 5 })
	local x = badge.Size.X.Offset + 8
	heading(top, name, { Position = UDim2.fromOffset(x, 1), Size = UDim2.new(1, -x - 50, 0, 22), ZIndex = 5 })
	if cooldown then
		UIKit.label(top, cooldown, "small", {
			Position = UDim2.new(1, -50, 0, 1), Size = UDim2.fromOffset(50, 22), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5,
		})
	end
	para(f, blurb or "", "body", { LayoutOrder = 2, TextSize = 14, TextColor3 = C.text })
end

local shown = false   -- what the right column shows now (so it's only rebuilt on a change)
local function showCharacter(id)
	if id == shown then return end
	shown = id
	clear(detailsBody)
	if detailIcon then detailIcon:Destroy() detailIcon = nil end
	local info = id and id ~= "Random" and character(id)
	if not info then
		detailName.Text = id == "Random" and "Random" or ""
		detailTitle.Text = id == "Random" and "Whoever's left" or ""
		para(detailsBody, id == "Random" and "You'll play one of your team's characters that nobody else picked."
			or "Hover over a character to see what they do.", "body", { TextColor3 = C.dim, LayoutOrder = 1 })
		return
	end
	local role = roleOfCharacter(id)
	detailIcon = icon(detailsHeader, id ~= "MazeMaster" and id or nil, role, 2.5)
	detailIcon.Position = UDim2.fromOffset(0, 4)
	detailName.Text = info.name
	local team = role == Roles.Survivor and "Survivor" or (role == Roles.MazeMaster and "Monster team" or "Monster")
	detailTitle.Text = info.title and (team .. "  ·  " .. info.title) or team
	detailTitle.TextColor3 = role == Roles.Survivor and C.survivor or (role == Roles.MazeMaster and C.master or C.monster)
	para(detailsBody, info.blurb or "", "body", { LayoutOrder = 1, TextColor3 = C.dim })
	local divider = UIKit.divider(detailsBody, { Size = UDim2.new(1, -8, 0, 14), LayoutOrder = 2, ZIndex = 4 })
	divider.LayoutOrder = 2
	local n = 2
	if info.tools then
		for _, tool in info.tools do
			n += 1
			abilityEntry(n, tool.key, tool.name, nil, tool.blurb)
		end
		return
	end
	if info.passive then
		n += 1
		abilityEntry(n, "Passive", info.passive.name, nil, info.passive.blurb)
	end
	for _, slot in Heroes.SLOTS do
		local a = info.abilities and info.abilities[slot]
		if a then
			n += 1
			local key = (slot == "Primary" and role == Roles.Monster) and "LMB" or Heroes.KEYS[slot]
			abilityEntry(n, key, a.name, a.cooldown and (a.cooldown .. " s"), a.blurb)
		end
	end
end
function refreshDetails()
	local mine = pickOf(player)
	if mine == nil and teamOf(player:GetAttribute("PreferredRole")) then mine = "Random" end
	showCharacter(hovered or mine)
end

---------------------------------------------------------------- keeping it up to date
local lastTeams = nil
local function refresh()
	local inLobby = match:GetAttribute("State") == Config.States.Waiting
	gui.Enabled = inLobby
	dimmer.Enabled = inLobby
	if not inLobby then return end
	local players = Players:GetPlayers()
	local myRole = player:GetAttribute("PreferredRole")
	local myTeam = teamOf(myRole)
	local myPick = pickOf(player)

	-- the left column, rebuilt only when something in it changed
	local key = { tostring(myRole) }
	for _, other in players do
		table.insert(key, ("%d:%s:%s:%s"):format(other.UserId, tostring(other:GetAttribute("PreferredRole")), tostring(pickOf(other)), other.DisplayName))
	end
	key = table.concat(key, "|")
	if key ~= lastTeams then
		lastTeams = key
		buildTeams(players)
	end

	-- teams: how full, and whether there's room for you
	local count = { Survivors = 0, Monsters = 0 }
	local wanting = { [Roles.Survivor] = 0, [Roles.Monster] = 0, [Roles.MazeMaster] = 0 }
	local takenBy = {}
	for _, other in players do
		local role = other:GetAttribute("PreferredRole")
		local team = teamOf(role)
		if team then count[team] += 1 end
		if other ~= player and wanting[role] then
			wanting[role] += 1
			local pick = pickOf(other)
			if pick then takenBy[pick] = other end
		end
	end
	for team, t in teamButtons do
		local capacity = 0
		for _, role in TEAMS[team].roles do capacity += Config.ROLE_SLOTS[role] end
		t.count.Text = ("%d / %d"):format(count[team], capacity)
		UIKit.setSelected(t.button, myTeam == team)
		UIKit.setEnabled(t.button, myTeam == team or count[team] < capacity)
	end

	-- characters: yours, taken, or no room for that role
	noTeam.Visible = myTeam == nil
	for team, g in cardsOf do
		g.holder.Visible = myTeam == team
		for id, card in g.cards do
			local selected = (id == "Random" and myTeam == team and myPick == nil) or id == myPick
			local other = takenBy[id]
			local role = id ~= "Random" and roleOfCharacter(id)
			local full = role and wanting[role] >= Config.ROLE_SLOTS[role]
			UIKit.setSelected(card.button, selected)
			UIKit.setEnabled(card.button, selected or not (other or full))
			card.sub.Text = other and ("Taken: " .. other.DisplayName)
				or (full and "No place left")
				or (id == "Random" and "Any free one" or "")
		end
	end
	refreshDetails()

	local enough = #players >= Config.MIN_PLAYERS
	start.Label.Text = enough and "Start match" or ("Waiting for %d more..."):format(Config.MIN_PLAYERS - #players)
	UIKit.setEnabled(start, enough)
end

match:GetAttributeChangedSignal("State"):Connect(refresh)
local function watch(other)
	other.AttributeChanged:Connect(function(name)
		if name:sub(1, 9) == "Preferred" then refresh() end
	end)
end
for _, other in Players:GetPlayers() do watch(other) end
Players.PlayerAdded:Connect(watch)
task.spawn(function()
	while true do    -- (players come and go; cheap to just look again)
		refresh()
		task.wait(0.5)
	end
end)
