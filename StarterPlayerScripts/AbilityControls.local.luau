-- Your HERO'S ABILITIES: the controls and the ability bar (survivors and monsters with a hero,
-- during a match).
--   Primary: right mouse button for survivors (left click collects relics), LEFT for monsters
--   Q - Secondary     E - Ultimate
-- (on a touch screen or gamepad: the buttons on the bar, or the gamepad's shoulder buttons)
-- Each ability aims the way you face; a `targeted` one (the Minotaur's Crush) also sends the point on
-- the floor under the mouse (without a mouse: straight ahead at its full range). The server checks and carries it out (Abilities); the bar
-- shows each one's key, name and cooldown (the "AbilityReady<Slot>" attributes it publishes).
--
-- HOLD TO AIM: if the hero's HeroVisuals module has an `aim[slot]` (e.g. Fear Eater's Devour), the
-- key shows a preview while held (aim.update(player, def), every frame) and the ability goes off
-- when it's let go (aim.hide() then). Others go off as the key goes down. (The on-screen buttons
-- always go off at once.)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local useEvent = Net.event("UseAbility")
local resultEvent = Net.event("AbilityResult")

local INPUTS = {
	Primary = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonR1 },
	Secondary = { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 },
	Ultimate = { Enum.KeyCode.E, Enum.KeyCode.ButtonY },
}
local GOLD = Color3.fromRGB(235, 190, 90)

-- Monsters use their Primary (e.g. Fear Eater's Devour) with the left mouse button
local function isMonster() return player:GetAttribute("Role") == Config.Roles.Monster end
local function inputsFor(slot)
	if slot == "Primary" and isMonster() then return { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR1 } end
	return INPUTS[slot]
end
local function shortcut(slot)
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then return "" end
	local key = Heroes.KEYS[slot]
	if input == Enum.PreferredInput.Gamepad then
		key = UserInputService:GetStringForKeyCode(INPUTS[slot][2]):gsub("^Button", "")
	elseif slot == "Primary" and isMonster() then
		key = "LMB"
	end
	return ("[%s]\n"):format(key)
end

local function myHero()
	local role = player:GetAttribute("Role")
	if role ~= Config.Roles.Survivor and role ~= Config.Roles.Monster then return nil end
	if match:GetAttribute("State") ~= Config.States.Playing then return nil end
	-- (caught: from the capture until you're back, there's nothing to cast, so the bar steps aside)
	if player:GetAttribute("Seized") or player:GetAttribute("Respawning") then return nil end
	return Heroes.get(player:GetAttribute("Hero"))
end

local heroVisuals = script.Parent:WaitForChild("HeroVisuals")
local targetRays = RaycastParams.new()
targetRays.FilterType = Enum.RaycastFilterType.Include

-- The hero's hold-to-aim preview for this slot, if it has one
local function aimerFor(hero, slot)
	local module = hero and heroVisuals:FindFirstChild(hero.id)
	local visuals = module and require(module)
	return visuals and visuals.aim and visuals.aim[slot] or nil
end

-- The point on the maze's floor under the mouse (nil without a mouse)
local function mouseOnFloor(surface)
	if not UserInputService.MouseEnabled then return nil end
	local maze = workspace:FindFirstChild("Maze")
	local y = maze and maze:GetAttribute("FloorY") or 0
	local m = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
	if surface and maze then
		targetRays.FilterDescendantsInstances = { maze }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1024, targetRays)
		if hit then return hit.Position end
	end
	if math.abs(ray.Direction.Y) < 1e-4 then return nil end
	local t = (y - ray.Origin.Y) / ray.Direction.Y
	return t > 0 and ray.Origin + ray.Direction * t or nil
end

local function use(slot, fromButton)
	local hero = myHero()
	if not (hero and hero.abilities[slot]) or hero.abilities[slot].soon then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local def = hero.abilities[slot]
	local point = nil
	if def.targeted then
		if def.surfaceTarget then
			if not fromButton then point = mouseOnFloor(true) end
		elseif not (fromButton and def.facingOnButton) then
			point = mouseOnFloor() or root.Position + root.CFrame.LookVector * (def.range or 0)
		end
	end
	useEvent:FireServer(slot, root.CFrame.LookVector, point)
end

---------------------------------------------------------------- the bar
local gui = Instance.new("ScreenGui")
gui.Name = "AbilityBar"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -16)
bar.Size = UDim2.new(1, -24, 0, 72)
bar.BackgroundTransparency = 1
bar.Parent = gui
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(328, 72)
limit.Parent = bar
local slots = Instance.new("Frame")
slots.Size = UDim2.fromScale(1, 1)
slots.BackgroundTransparency = 1
slots.Parent = bar
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 8)
layout.Parent = slots

local message = Instance.new("TextLabel")
message.AnchorPoint = Vector2.new(0.5, 1)
message.Position = UDim2.new(0.5, 0, 0, -6)
message.Size = UDim2.new(1, 0, 0, 36)
message.TextWrapped = true
message.TextYAlignment = Enum.TextYAlignment.Bottom
message.BackgroundTransparency = 1
message.Font = Enum.Font.GothamMedium
message.TextSize = 14
message.TextColor3 = Color3.fromRGB(240, 230, 210)
message.TextStrokeTransparency = 0.4
message.Text = ""
message.Parent = bar
local messageUntil = 0
resultEvent.OnClientEvent:Connect(function(_, text)
	message.Text = text
	messageUntil = os.clock() + 2
end)

local nightmare = Instance.new("Frame")
nightmare.Name = "NightmareDuration"
nightmare.AnchorPoint = Vector2.new(0.5, 1)
nightmare.Position = UDim2.new(0.5, 0, 1, -136)
nightmare.Size = UDim2.fromOffset(280, 24)
nightmare.BackgroundColor3 = Color3.fromRGB(35, 25, 45)
nightmare.ClipsDescendants = true
nightmare.Visible = false
nightmare.Parent = gui
Instance.new("UICorner", nightmare).CornerRadius = UDim.new(0, 6)

local nightmareFill = Instance.new("Frame")
nightmareFill.Name = "Fill"
nightmareFill.Size = UDim2.fromScale(1, 1)
nightmareFill.BackgroundColor3 = Color3.fromRGB(116, 57, 174)
nightmareFill.BorderSizePixel = 0
nightmareFill.Parent = nightmare

local nightmareLabel = Instance.new("TextLabel")
nightmareLabel.Name = "Time"
nightmareLabel.Size = UDim2.fromScale(1, 1)
nightmareLabel.BackgroundTransparency = 1
nightmareLabel.Font = Enum.Font.GothamBold
nightmareLabel.TextSize = 14
nightmareLabel.TextColor3 = Color3.new(1, 1, 1)
nightmareLabel.ZIndex = 2
nightmareLabel.Parent = nightmare

local aiming = {}   -- [slot] = the aimer while its key or button is held
local function clearAim(slot)
	local held = aiming[slot]
	if held then held.aimer.hide() end
	aiming[slot] = nil
	return held
end

local buttons = {}
for index, slot in Heroes.SLOTS do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1 / 3, -16 / 3, 1, 0)
	b.LayoutOrder = index
	b.BackgroundColor3 = Color3.fromRGB(36, 30, 24)
	b.BackgroundTransparency = 0.1
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextWrapped = true
	b.Text = ""
	b.Parent = slots
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = GOLD
	stroke.Thickness = slot == "Ultimate" and 2 or 1
	stroke.Parent = b
	local shade = Instance.new("Frame")            -- drains as it recharges
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Size = UDim2.fromScale(1, 0)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.BorderSizePixel = 0
	shade.ZIndex = 2
	shade.Parent = b
	Instance.new("UICorner", shade).CornerRadius = UDim.new(0, 8)
	local caption = Instance.new("TextLabel")
	caption.Size = UDim2.new(1, -4, 1, 0)
	caption.Position = UDim2.fromOffset(2, 0)
	caption.BackgroundTransparency = 1
	caption.Font = b.Font
	caption.TextSize = b.TextSize
	caption.TextColor3 = b.TextColor3
	caption.TextWrapped = true
	caption.ZIndex = 3
	caption.Parent = b
	b.Activated:Connect(function() use(slot, true) end)
	b.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then return end
		local hero = myHero()
		local def = hero and hero.abilities[slot]
		local aimer = def and def.facingOnButton and aimerFor(hero, slot)
		if aimer then
			clearAim(slot)
			aiming[slot] = { aimer = aimer, def = def, touch = input }
		end
	end)
	b.InputEnded:Connect(function(input)
		local held = aiming[slot]
		if held and held.touch == input then clearAim(slot) end
	end)
	buttons[slot] = { button = b, caption = caption, shade = shade, stroke = stroke, shortcut = shortcut(slot),
		thickness = stroke.Thickness, readyAt = nil }
end

local function refreshShortcuts()
	for slot, b in buttons do b.shortcut = shortcut(slot) end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshShortcuts)
player:GetAttributeChangedSignal("Role"):Connect(refreshShortcuts)

RunService.RenderStepped:Connect(function()
	local hero = myHero()
	gui.Enabled = hero ~= nil
	if not hero then return end
	if os.clock() > messageUntil then message.Text = "" end
	local now = workspace:GetServerTimeNow()
	local nightmareLeft = (player:GetAttribute("NightmareUntil") or 0) - now
	nightmare.Visible = hero.id == "FearEater" and isMonster() and nightmareLeft > 0
	if nightmare.Visible then
		nightmareFill.Size = UDim2.fromScale(math.clamp(nightmareLeft / hero.abilities.Ultimate.duration, 0, 1), 1)
		nightmareLabel.Text = ("Living Nightmare  %.1fs"):format(nightmareLeft)
	end
	for slot, b in buttons do
		local def = hero.abilities[slot]
		b.button.Visible = def ~= nil
		if not def then continue end
		if def.soon then                           -- not built yet
			b.caption.Text = ("%s%s\n(soon)"):format(b.shortcut, def.name)
			b.shade.Size = UDim2.fromScale(1, 1)
			continue
		end
		local left = math.max(0, (player:GetAttribute("AbilityReady" .. slot) or 0) - now)
		local state = def.id == "Detonation" and player:GetAttribute("DetonationState")
		local label = state == "Armed" and "Detonate" or def.name
		local detail = state and state ~= "Armed" and ("\n%s"):format(state)
			or left > 0 and ("\n%ds"):format(math.ceil(left)) or ""
		b.caption.Text = ("%s%s%s"):format(b.shortcut, label, detail)
		b.shade.Size = UDim2.fromScale(1, math.clamp(left / def.cooldown, 0, 1))
		-- the gold edge is dim while it recharges, and swells once as it comes back
		if left > 0 then
			b.readyAt = nil
			b.stroke.Transparency, b.stroke.Thickness = 0.65, b.thickness
			b.caption.TextTransparency = 0.25
		else
			b.readyAt = b.readyAt or os.clock()
			local pop = math.max(0, 1 - (os.clock() - b.readyAt) / 0.4)
			b.stroke.Transparency, b.stroke.Thickness = 0, b.thickness + 2 * pop
			b.caption.TextTransparency = 0
		end
	end
end)

---------------------------------------------------------------- the keys
local function bindSlot(slot)
	ContextActionService:UnbindAction("Ability" .. slot)
	ContextActionService:BindAction("Ability" .. slot, function(_, state)
		if state == Enum.UserInputState.Begin then
			local hero = myHero()
			if not hero then return Enum.ContextActionResult.Pass end
			local def = hero.abilities[slot]
			local aimer = def and aimerFor(hero, slot)
			if aimer then
				clearAim(slot)
				aiming[slot] = { aimer = aimer, def = def }
			else
				use(slot)
			end
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			local held = aiming[slot]
			if not held or held.touch then return Enum.ContextActionResult.Pass end
			clearAim(slot)
			local hero = myHero()
			if state == Enum.UserInputState.End and hero and hero.abilities[slot] == held.def then use(slot) end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(inputsFor(slot)))
end
for slot in INPUTS do bindSlot(slot) end
player:GetAttributeChangedSignal("Role"):Connect(function()     -- (Primary's button depends on the role)
	clearAim("Primary")
	bindSlot("Primary")
end)

-- previews follow you while their keys are held (and go away if the match ends meanwhile)
RunService.RenderStepped:Connect(function()
	local hero = myHero()
	for slot, held in aiming do
		if hero and hero.abilities[slot] == held.def then
			local point
			if not held.touch and held.def.facingOnButton then point = mouseOnFloor() end
			held.aimer.update(player, held.def, point)
		else
			clearAim(slot)
		end
	end
end)
