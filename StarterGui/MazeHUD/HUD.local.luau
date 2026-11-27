-- The on-screen HUD:
--   top:     one compact row: the countdown / time left, then relics collected and team captures
--            (on the results screen: Victory or Defeat for your side, with the final counts)
--   below:   a message that fits its text (match results, relic found, respawning...), coloured
--            for your side: good news, bad news or neutral
-- Shrinks on short screens (phones) so it stays clear of your character in the middle.
-- Follows the match through attributes on ReplicatedStorage.Match and on your player
-- (see ServerStorage.Match and ServerStorage.Objectives).
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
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

local UIKit = require(ReplicatedStorage:WaitForChild("UIKit"))
local TweenService = game:GetService("TweenService")
local C = UIKit.COLOR

local gui = script.Parent
local timerLabel = gui:WaitForChild("TimerLabel")
local announceLabel = gui:WaitForChild("AnnounceLabel")
local match = ReplicatedStorage:WaitForChild("Match")

-- Colours for messages, from your side's point of view
local GOOD = C.good
local BAD = C.bad
local NEUTRAL = C.text
local GOLD = C.gold
local HURRY = 30           -- seconds left from which the timer burns ember and pulses

-- The top bar: a small stone panel holding the timer, then the objectives as labelled counters
-- (the place's TimerLabel is restyled and moved into it)
local barOuter, bar = UIKit.panel(gui, {
	name = "TopBar", anchor = Vector2.new(0.5, 0), position = UDim2.new(0.5, 0, 0, 8),
	size = UDim2.fromOffset(0, 58), sliceScale = 0.38, shadow = false,
})
barOuter.AutomaticSize = Enum.AutomaticSize.X
bar.AutomaticSize = Enum.AutomaticSize.X
bar.Size = UDim2.fromScale(0, 1)
local topRow = Instance.new("Frame")
topRow.Name = "TopRow"
topRow.BackgroundTransparency = 1
topRow.Size = UDim2.fromScale(0, 1)
topRow.AutomaticSize = Enum.AutomaticSize.X
topRow.ZIndex = 2
topRow.Parent = bar
local rowPadding = Instance.new("UIPadding")
rowPadding.PaddingLeft, rowPadding.PaddingRight = UDim.new(0, 20), UDim.new(0, 20)
rowPadding.Parent = topRow
local rowLayout = Instance.new("UIListLayout")
rowLayout.FillDirection = Enum.FillDirection.Horizontal
rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowLayout.Padding = UDim.new(0, 16)
rowLayout.Parent = topRow

timerLabel.AnchorPoint = Vector2.zero
timerLabel.Position = UDim2.new()
timerLabel.Size = UDim2.fromScale(0, 1)
timerLabel.AutomaticSize = Enum.AutomaticSize.X
timerLabel.TextXAlignment = Enum.TextXAlignment.Center
timerLabel.BackgroundTransparency = 1
timerLabel.FontFace = UIKit.FONT.number
timerLabel.TextSize = 30
timerLabel.LayoutOrder = 1
timerLabel.ZIndex = 3
for _, child in timerLabel:GetChildren() do
	if child:IsA("UIStroke") or child:IsA("UICorner") then child:Destroy() end
end
local timerStroke = Instance.new("UIStroke")
timerStroke.Color = C.outline
timerStroke.Thickness = 1.5
timerStroke.Transparency = 0.2
timerStroke.Parent = timerLabel
local timerScale = Instance.new("UIScale")
timerScale.Parent = timerLabel
timerLabel.Parent = topRow

local function rule(order)
	local r = Instance.new("Frame")
	r.Name = "Rule"
	r.Size = UDim2.new(0, 1, 0, 30)
	r.BackgroundColor3 = C.bronze
	r.BackgroundTransparency = 0.35
	r.BorderSizePixel = 0
	r.LayoutOrder = order
	r.ZIndex = 3
	r.Parent = topRow
	return r
end

-- a counter: a small caption over a number
local function counter(order, caption)
	local box = Instance.new("Frame")
	box.Name = caption
	box.BackgroundTransparency = 1
	box.Size = UDim2.fromOffset(0, 46)
	box.AutomaticSize = Enum.AutomaticSize.X
	box.LayoutOrder = order
	box.ZIndex = 3
	box.Parent = topRow
	local cap = UIKit.label(box, caption:upper(), "small", {
		Name = "Caption", Size = UDim2.new(1, 0, 0, 14), AutomaticSize = Enum.AutomaticSize.X, TextSize = 11, ZIndex = 3,
		FontFace = UIKit.FONT.bold,
	})
	local value = UIKit.label(box, "", "number", {
		Name = "Value", Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0, 0, 0, 30),
		AutomaticSize = Enum.AutomaticSize.X, TextSize = 24, ZIndex = 3,
	})
	cap.Size = UDim2.new(1, 0, 0, 14)
	return box, value
end

local divider = rule(2)
local relicBox, relicValue = counter(3, "Relics")
local captureRule = rule(4)
local captureBox, captureValue = counter(5, "Captures")
relicValue.TextColor3 = GOLD
captureValue.TextColor3 = C.bad

-- The message under it: a dark banner sized to its text, framed in a bronze hairline
announceLabel.Position = UDim2.new(0.5, 0, 0, 76)
announceLabel.Size = UDim2.fromOffset(0, 0)
announceLabel.AutomaticSize = Enum.AutomaticSize.XY
announceLabel.TextWrapped = false
announceLabel.FontFace = UIKit.FONT.heading
announceLabel.TextSize = 19
announceLabel.BackgroundColor3 = C.stoneDeep
announceLabel.BackgroundTransparency = 0.12
for _, child in announceLabel:GetChildren() do
	if child:IsA("UIStroke") or child:IsA("UIGradient") then child:Destroy() end
end
if not announceLabel:FindFirstChildOfClass("UICorner") then
	Instance.new("UICorner", announceLabel).CornerRadius = UDim.new(0, 8)
end
local announceBorder = Instance.new("UIStroke")
announceBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
announceBorder.Color = C.bronze
announceBorder.Transparency = 0.35
announceBorder.Thickness = 1
announceBorder.Parent = announceLabel
local announceText = Instance.new("UIStroke")
announceText.Color = C.outline
announceText.Thickness = 1
announceText.Transparency = 0.3
announceText.Parent = announceLabel
local announcePadding = Instance.new("UIPadding")
announcePadding.PaddingLeft, announcePadding.PaddingRight = UDim.new(0, 20), UDim.new(0, 20)
announcePadding.PaddingTop, announcePadding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
announcePadding.Parent = announceLabel
local announceLimit = Instance.new("UISizeConstraint")
announceLimit.MaxSize = Vector2.new(560, math.huge)
announceLimit.Parent = announceLabel

-- The results: a big Victory / Defeat in the middle of the screen, a rule, and what happened
local results = Instance.new("Frame")
results.Name = "Results"
results.AnchorPoint = Vector2.new(0.5, 0.5)
results.Position = UDim2.fromScale(0.5, 0.42)
results.Size = UDim2.fromOffset(560, 150)
results.BackgroundTransparency = 1
results.Visible = false
results.Parent = gui
local pool = Instance.new("ImageLabel")        -- a soft dark pool behind it, so it reads over the maze
pool.Name = "Pool"
pool.BackgroundTransparency = 1
pool.Image = UIKit.IMAGE.shadow
pool.ImageColor3 = Color3.new(0, 0, 0)
pool.ImageTransparency = 0.25
pool.ScaleType = Enum.ScaleType.Slice
pool.SliceCenter = Rect.new(32, 32, 96, 96)
pool.SliceScale = 1.6
pool.AnchorPoint = Vector2.new(0.5, 0.5)
pool.Position = UDim2.new(0.5, 0, 0, 92)
pool.Size = UDim2.new(1, 140, 0, 260)
pool.ZIndex = 0
pool.Parent = results
local resultsTitle = UIKit.label(results, "Victory", "display", { Size = UDim2.new(1, 0, 0, 90), TextSize = 88 })
UIKit.divider(results, { Size = UDim2.new(0.6, 0, 0, 16), Position = UDim2.new(0.2, 0, 0, 92), ImageTransparency = 0 })
local resultsScale = Instance.new("UIScale")
resultsScale.Parent = results
local resultsShown = false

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

-- The timer and counters keep one width while their digits change (the font's digits differ in
-- width, which made the whole bar twitch every second): a text is measured with every digit as the
-- widest one (all of them in the same font, at their own sizes)
local widestDigit = nil
local fixedWidths = {}     -- [size .. text with its digits as 0] = width, or false while measuring
task.spawn(function()
	local best = 0
	for d = 0, 9 do
		local params = Instance.new("GetTextBoundsParams")
		params.Text, params.Font, params.Size, params.Width = tostring(d), timerLabel.FontFace, timerLabel.TextSize, 1000
		local ok, size = pcall(TextService.GetTextBoundsAsync, TextService, params)
		if ok and size.X > best then best, widestDigit = size.X, tostring(d) end
	end
end)
local function steadyWidth(label)
	if not widestDigit then return nil end
	local pattern = label.Text:gsub("%d", "0")
	local key = label.TextSize .. " " .. pattern
	local width = fixedWidths[key]
	if width == nil then
		fixedWidths[key] = false
		local font, textSize = label.FontFace, label.TextSize
		task.spawn(function()
			local params = Instance.new("GetTextBoundsParams")
			params.Text, params.Font, params.Size, params.Width = (pattern:gsub("0", widestDigit)), font, textSize, 1000
			local ok, size = pcall(TextService.GetTextBoundsAsync, TextService, params)
			fixedWidths[key] = ok and math.ceil(size.X) + 4 or nil
		end)
	end
	return width or nil
end
local function holdWidth(label)
	local width = steadyWidth(label)
	if width then
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.new(0, width, label.Size.Y.Scale, label.Size.Y.Offset)
	else
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.new(0, 0, label.Size.Y.Scale, label.Size.Y.Offset)
	end
end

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
	holdWidth(timerLabel)
	holdWidth(relicValue)
	holdWidth(captureValue)

	local left = endsAt and endsAt - now
	local hurry = state == States.Playing and left and left <= HURRY
	timerLabel.TextColor3 = state == States.Results and timerLabel.Text == "Victory" and GOLD
		or state == States.Results and timerLabel.Text == "Defeat" and BAD
		or hurry and C.ember
		or C.text
	timerScale.Scale = hurry and 1 + 0.06 * math.max(0, math.sin((left % 1) * math.pi)) or 1

	-- The results, big in the middle
	local showResults = state == States.Results and (timerLabel.Text == "Victory" or timerLabel.Text == "Defeat")
	if showResults and not resultsShown then
		resultsTitle.Text = timerLabel.Text
		local gradient = resultsTitle:FindFirstChildOfClass("UIGradient")
		if gradient then gradient.Enabled = timerLabel.Text == "Victory" end
		resultsTitle.TextColor3 = timerLabel.Text == "Victory" and GOLD or BAD
		resultsScale.Scale = 0.6
		TweenService:Create(resultsScale, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	resultsShown = showResults
	results.Visible = showResults

	-- Second line: team objectives, including their final counts on the results screen
	local inMatch = state == States.Countdown or state == States.Playing or state == States.Results
	for _, thing in { divider, relicBox, captureRule, captureBox } do thing.Visible = inMatch end
	if inMatch then
		local sandbox = match:GetAttribute("Sandbox")
		local relics = ("%d/%d"):format(
			match:GetAttribute("RelicsCollected") or 0,
			sandbox and match:GetAttribute("RelicsTotal") or match:GetAttribute("RelicsNeeded") or Config.RELICS_NEEDED)
		local captures = match:GetAttribute("TeamCaptures") or 0
		local limit = match:GetAttribute("CaptureLimit") or Config.CAPTURE_LIMIT
		local captureText = sandbox and tostring(captures) or ("%d/%d"):format(captures, limit)
		if relicValue.Text ~= relics then
			if relicValue.Text ~= "" then UIKit.pop(relicValue, 0.3) end
			relicValue.Text = relics
		end
		if captureValue.Text ~= captureText then
			if captureValue.Text ~= "" then UIKit.pop(captureValue, 0.3) end
			captureValue.Text = captureText
		end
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
	announceLabel.Position = showResults and UDim2.new(0.5, 0, 0.42, 92) or UDim2.new(0.5, 0, 0, 76)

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
