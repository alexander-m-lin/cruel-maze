-- The on-screen HUD:
--   top:     one compact row: the countdown / time left, then relics collected and team captures
--            (on the results screen: Victory or Defeat for your side, with the final counts)
--   below:   a message that fits its text (match results, relic found, respawning...), coloured
--            for your side: good news, bad news or neutral
-- Shrinks on short screens (phones) so it stays clear of your character in the middle.
-- Follows the match through attributes on ReplicatedStorage.Match and on your player
-- (see ServerStorage.Match and ServerStorage.Objectives).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local States = Config.States

-- Things with a progress bar (see MazeBuilder.buildProgressBar): their info folder in
-- ReplicatedStorage.Match, their model's name in the maze, and how long they take
local BAR_KINDS = {
	{ folder = "Relics", prefix = "Relic", time = Config.RELIC_COLLECT_TIME },
	{ folder = "WardEyes", prefix = "Ward", time = Config.WARD_DESTROY_TIME },
}

local gui = script.Parent
local timerLabel = gui:WaitForChild("TimerLabel")
local announceLabel = gui:WaitForChild("AnnounceLabel")
local match = ReplicatedStorage:WaitForChild("Match")

-- Colours for messages, from your side's point of view
local GOOD = Color3.fromRGB(120, 255, 150)
local BAD = Color3.fromRGB(255, 110, 95)
local NEUTRAL = Color3.fromRGB(235, 232, 225)
local GOLD = Color3.fromRGB(255, 214, 110)

-- The top row: one pill holding the timer, a divider and the objectives (the place's TimerLabel
-- keeps its look; the row takes over its background)
local topRow = Instance.new("Frame")
topRow.Name = "TopRow"
topRow.AnchorPoint = Vector2.new(0.5, 0)
topRow.Position = UDim2.new(0.5, 0, 0, 10)
topRow.Size = UDim2.fromOffset(0, 42)
topRow.AutomaticSize = Enum.AutomaticSize.X
topRow.BackgroundColor3 = timerLabel.BackgroundColor3
topRow.BackgroundTransparency = timerLabel.BackgroundTransparency
topRow.Parent = gui
Instance.new("UICorner", topRow).CornerRadius = UDim.new(0, 10)
local rowPadding = Instance.new("UIPadding")
rowPadding.PaddingLeft, rowPadding.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
rowPadding.Parent = topRow
local rowLayout = Instance.new("UIListLayout")
rowLayout.FillDirection = Enum.FillDirection.Horizontal
rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowLayout.Padding = UDim.new(0, 12)
rowLayout.Parent = topRow

timerLabel.AnchorPoint = Vector2.zero
timerLabel.Position = UDim2.new()
timerLabel.Size = UDim2.fromScale(0, 1)
timerLabel.AutomaticSize = Enum.AutomaticSize.X
timerLabel.BackgroundTransparency = 1
timerLabel.TextSize = 26
timerLabel.LayoutOrder = 1
timerLabel.Parent = topRow

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Size = UDim2.new(0, 2, 0.55, 0)
divider.BackgroundColor3 = Color3.new(1, 1, 1)
divider.BackgroundTransparency = 0.75
divider.BorderSizePixel = 0
divider.LayoutOrder = 2
divider.Parent = topRow

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusLabel"
statusLabel.Size = UDim2.fromScale(0, 1)
statusLabel.AutomaticSize = Enum.AutomaticSize.X
statusLabel.BackgroundTransparency = 1
statusLabel.Font = timerLabel.Font
statusLabel.TextSize = 18
statusLabel.TextColor3 = Color3.fromRGB(215, 215, 225)
statusLabel.LayoutOrder = 3
statusLabel.Parent = topRow

-- The message under it: a one-line pill sized to its text (messages are short; AutomaticSize with
-- wrapping on picks a narrow width and wraps short lines)
announceLabel.Position = UDim2.new(0.5, 0, 0, 60)
announceLabel.Size = UDim2.fromOffset(0, 0)
announceLabel.AutomaticSize = Enum.AutomaticSize.XY
announceLabel.TextWrapped = false
announceLabel.TextSize = 22
local announcePadding = Instance.new("UIPadding")
announcePadding.PaddingLeft, announcePadding.PaddingRight = UDim.new(0, 18), UDim.new(0, 18)
announcePadding.PaddingTop, announcePadding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
announcePadding.Parent = announceLabel
local announceLimit = Instance.new("UISizeConstraint")
announceLimit.MaxSize = Vector2.new(560, math.huge)
announceLimit.Parent = announceLabel

-- Smaller on short screens: a phone in landscape is ~340 points tall, and the character stands in
-- the middle of it
local scale = Instance.new("UIScale")
scale.Parent = gui
local function fit()
	local size = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(size.Y / 640, 0.72, 1)
	announceLimit.MaxSize = Vector2.new(math.min(560, (size.X - 32) / scale.Scale), math.huge)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
fit()

-- Which side you're on: the Maze Master plays with the monsters
local function onMonsterSide()
	local role = player:GetAttribute("Role")
	return role == Config.Roles.Monster or role == Config.Roles.MazeMaster
end

-- Short messages from the server, newest wins (e.g. "Ana collected a relic!"). They're all progress
-- for the survivors (relics, sanctuaries): good news for them, bad news for the monster side.
local flashText, flashUntil = nil, 0
local function flash(text, seconds)
	flashText, flashUntil = text, os.clock() + (seconds or 3)
end

Net.event("Notice").OnClientEvent:Connect(function(text)
	flash(text, 3)
end)

local function formatTime(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

RunService.RenderStepped:Connect(function()
	local state = match:GetAttribute("State")
	gui.Enabled = state ~= States.Waiting
	if not gui.Enabled then return end
	local endsAt = match:GetAttribute("EndsAt")
	local now = workspace:GetServerTimeNow()

	-- Top: what's happening right now
	if state == States.Countdown and endsAt then
		timerLabel.Text = ("Starting in %d"):format(math.max(1, math.ceil(endsAt - now)))
	elseif state == States.Playing and endsAt then
		timerLabel.Text = formatTime(endsAt - now)
	elseif state == States.Playing then
		timerLabel.Text = match:GetAttribute("Sandbox") and "Sandbox" or ""   -- (no timer)
	elseif state == States.Results then
		local winner = match:GetAttribute("Winner")
		if winner and player:GetAttribute("Role") then
			local won = (winner == Config.Roles.Monster) == onMonsterSide()
			timerLabel.Text = won and "Victory" or "Defeat"
		else
			timerLabel.Text = "Match over"
		end
	end
	timerLabel.TextColor3 = state == States.Results and timerLabel.Text == "Victory" and GOLD
		or state == States.Results and timerLabel.Text == "Defeat" and BAD
		or Color3.new(1, 1, 1)

	-- Second line: team objectives, including their final counts on the results screen
	local inMatch = state == States.Countdown or state == States.Playing or state == States.Results
	statusLabel.Visible = inMatch
	divider.Visible = inMatch
	if inMatch then
		local sandbox = match:GetAttribute("Sandbox")
		local relics = ("Relics %d/%d"):format(
			match:GetAttribute("RelicsCollected") or 0,
			sandbox and match:GetAttribute("RelicsTotal") or match:GetAttribute("RelicsNeeded") or Config.RELICS_NEEDED)
		local captures = match:GetAttribute("TeamCaptures") or 0
		local limit = match:GetAttribute("CaptureLimit") or Config.CAPTURE_LIMIT
		local captureText = sandbox and ("Captures %d"):format(captures) or ("Captures %d/%d"):format(captures, limit)
		statusLabel.Text = ("%s  ·  %s"):format(relics, captureText)
	end

	-- Messages: a recent local flash, else your own situation, else the server's message
	local text = match:GetAttribute("Message") or ""
	local color = NEUTRAL
	if state == States.Results then
		local winner = match:GetAttribute("Winner")
		color = winner and ((winner == Config.Roles.Monster) == onMonsterSide() and GOOD or BAD) or NEUTRAL
	elseif state == States.Playing then
		local by = player:GetAttribute("RespawnBy")
		if by and player:GetAttribute("Respawning") then
			text = by > now and ("Respawning in %ds"):format(math.ceil(by - now)) or "Respawning…"
		elseif os.clock() < flashUntil then
			text = flashText
			color = onMonsterSide() and BAD or GOOD
		end
	end
	announceLabel.Text = text
	announceLabel.TextColor3 = color
	announceLabel.Visible = text ~= ""

	-- Progress bars, for collecting a relic or destroying a ward: the server says when it started
	-- (CollectSince); the bar is filled here every frame so it moves smoothly
	local maze = workspace:FindFirstChild("Maze")
	for _, kind in BAR_KINDS do
		local folder = match:FindFirstChild(kind.folder)
		if not (folder and maze) then continue end
		for _, info in folder:GetChildren() do
			local model = maze:FindFirstChild(kind.prefix .. tostring(info:GetAttribute("Id")))
			local bar = model and model:FindFirstChild("Progress")
			local fill = bar and bar:FindFirstChild("Fill", true)
			if not fill then continue end
			local since = info:GetAttribute("CollectSince")
			bar.Enabled = since ~= nil and not info:GetAttribute("Collected")
			if bar.Enabled then
				fill.Size = UDim2.fromScale(math.clamp((now - since) / kind.time, 0, 1), 1)
			end
		end
	end
end)
