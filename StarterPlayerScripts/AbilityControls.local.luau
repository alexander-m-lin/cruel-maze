-- Your HERO'S ABILITIES: the controls and the ability bar (survivors and monsters with a hero,
-- during a match).
--   Primary: right mouse button for survivors (left click collects relics), LEFT for monsters
--   Q - Secondary     E - Ultimate
-- (on a touch screen or gamepad: the buttons on the bar, or the gamepad's shoulder buttons)
-- Each ability aims the way you face; a `targeted` one (the Minotaur's Crush) also sends the point on
-- the floor under the mouse (without a mouse: straight ahead at its full range). The server checks and carries it out (Abilities); the bar
-- shows each one's key, name and cooldown (the "AbilityReady<Slot>" attributes it publishes).
--
-- HOLD TO AIM: if the hero's HeroVisuals module has an `aim[slot]` (e.g. the Minotaur's Crush), the
-- key shows a preview while held (aim.update(player, def, point), every frame) and the ability goes
-- off when it's let go (aim.hide() then). Others go off as the key goes down.
--
-- ON A TOUCH SCREEN the buttons sit in an arc round the look stick (TouchLook) at the bottom right:
-- Primary to its left, Secondary up-left, Ultimate above. A tap uses the ability, aimed the way you
-- face (the stick turns you). A targeted ability with an aim preview (Flash Grenade, Crush) is ARMED
-- by a tap instead: its preview shows, the look stick places the target (its direction, and how far
-- it's pushed for the distance), and letting go of the stick casts it there. Letting go in the
-- stick's middle calls it off; tapping the armed button again casts it at the current aim.
-- A monster's Primary (an auto-targeted catch) goes off by itself on a touch screen (FearMarks).
--
-- AUTO-CATCH TOGGLE (mouse and keyboard, gamepad): a small "AUTO" switch just off the bottom-left
-- corner of a monster's Primary (shown when it's auto-targeted). On, the catch goes off by itself as
-- on a touch screen. It's kept for the session as the "AutoCatch" attribute on you, on this
-- computer only (FearMarks reads it).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local TouchLook = require(script.Parent:WaitForChild("TouchLook"))

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local useEvent = Net.event("UseAbility")
local resultEvent = Net.event("AbilityResult")

local INPUTS = {
	Primary = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonR1 },
	Secondary = { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 },
	Ultimate = { Enum.KeyCode.E, Enum.KeyCode.ButtonY },
}
local UIKit = require(ReplicatedStorage:WaitForChild("UIKit"))
local GOLD = UIKit.COLOR.gold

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
	return key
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

local function use(slot, fromButton, aimedPoint, aimedDirection)
	local hero = myHero()
	if not (hero and hero.abilities[slot]) or hero.abilities[slot].soon then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local def = hero.abilities[slot]
	if aimedPoint then         -- (aimed with the look stick)
		useEvent:FireServer(slot, aimedDirection or root.CFrame.LookVector, aimedPoint)
		return
	end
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
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets   -- (the same as TouchLook's, so the arc lines up with its stick)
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

-- On a touch screen the buttons move into an arc round the look stick (same screen space: neither
-- gui ignores the top bar's inset)
local arc = Instance.new("Frame")
arc.Name = "TouchArc"
arc.Size = UDim2.fromScale(1, 1)
arc.BackgroundTransparency = 1
arc.Parent = gui
-- degrees round the stick, from its right, anticlockwise: a fan up and to its left, leaning away from
-- the minimap in the top-right corner
local ARC_ANGLES = { Primary = 195, Secondary = 150, Ultimate = 105 }

local message = Instance.new("TextLabel")
message.AnchorPoint = Vector2.new(0.5, 1)
message.Position = UDim2.new(0.5, 0, 0, -6)
message.Size = UDim2.new(1, 0, 0, 36)
message.TextWrapped = true
message.TextYAlignment = Enum.TextYAlignment.Bottom
message.BackgroundTransparency = 1
message.FontFace = UIKit.FONT.bold
message.TextSize = 15
message.TextColor3 = UIKit.COLOR.text
message.TextStrokeTransparency = 0.3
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
nightmare.BackgroundColor3 = UIKit.COLOR.stoneDeep
nightmare.ClipsDescendants = true
nightmare.Visible = false
nightmare.Parent = gui
Instance.new("UICorner", nightmare).CornerRadius = UDim.new(0, 6)
local nightmareRim = Instance.new("UIStroke")
nightmareRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
nightmareRim.Color = UIKit.COLOR.monster
nightmareRim.Transparency = 0.3
nightmareRim.Parent = nightmare

local nightmareFill = Instance.new("Frame")
nightmareFill.Name = "Fill"
nightmareFill.Size = UDim2.fromScale(1, 1)
nightmareFill.BackgroundColor3 = Color3.fromRGB(116, 57, 174)
local fillShade = Instance.new("UIGradient")
fillShade.Rotation = 90
fillShade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150))
fillShade.Parent = nightmareFill
nightmareFill.BorderSizePixel = 0
nightmareFill.Parent = nightmare

local nightmareLabel = Instance.new("TextLabel")
nightmareLabel.Name = "Time"
nightmareLabel.Size = UDim2.fromScale(1, 1)
nightmareLabel.BackgroundTransparency = 1
nightmareLabel.FontFace = UIKit.FONT.heading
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

local tapped
-- TOUCH: an ability armed for aiming with the look stick (see the top): { slot, def, aimer, point, direction }
local armed = nil
local function disarm()
	if armed then armed.aimer.hide() end
	armed = nil
	player:SetAttribute("CameraAimOffset", nil)
end

-- Where the look stick aims an armed ability: the way it's pushed, as far as it's pushed (or the
-- last place it aimed, or straight ahead at full range)
local function armedPoint(root)
	local direction, strength = TouchLook.push()
	if direction then
		local range = armed.def.range or 0
		armed.direction = direction
		armed.point = root.Position + direction * range * math.max(0.12, strength)
	end
	if not armed.point then
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		armed.direction = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
		armed.point = root.Position + armed.direction * (armed.def.range or 0)
	end
	return armed.point
end

local function castArmed()
	local a = armed
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local point = a and root and armedPoint(root)
	disarm()
	if a and point then use(a.slot, true, point, a.direction) end
end

-- A button tapped (or clicked)
tapped = function(slot)
	local hero = myHero()
	local def = hero and hero.abilities[slot]
	local aimer = def and def.targeted and TouchLook.active() and aimerFor(hero, slot)
	if not aimer then
		disarm()
		use(slot, true)
	elseif armed and armed.slot == slot then
		castArmed()
	else
		disarm()
		armed = { slot = slot, def = def, aimer = aimer }
	end
end

TouchLook.Released:Connect(function(direction)
	if not armed then return end
	if direction then castArmed() else disarm() end
end)

local buttons = {}
for index, slot in Heroes.SLOTS do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1 / 3, -16 / 3, 1, 0)
	b.LayoutOrder = index
	b.BackgroundColor3 = UIKit.COLOR.stone
	b.BackgroundTransparency = 0
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Text = ""
	b.Parent = slots
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	-- stone, lit from above
	local light = Instance.new("UIGradient")
	light.Rotation = 90
	light.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 140, 150))
	light.Parent = b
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
	caption.FontFace = UIKit.FONT.heading
	caption.TextSize = 14
	caption.TextColor3 = UIKit.COLOR.text
	caption.TextWrapped = true
	caption.RichText = true
	caption.ZIndex = 3
	caption.Parent = b
	local captionStroke = Instance.new("UIStroke")
	captionStroke.Color = UIKit.COLOR.outline
	captionStroke.Thickness = 1
	captionStroke.Transparency = 0.3
	captionStroke.Parent = caption
	-- its key, on a small gold-rimmed badge on the top-left corner
	local badge = Instance.new("TextLabel")
	badge.Name = "Key"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromOffset(6, 6)
	badge.Size = UDim2.fromOffset(0, 20)
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.BackgroundColor3 = UIKit.COLOR.stoneDeep
	badge.FontFace = UIKit.FONT.number
	badge.TextSize = 12
	badge.TextColor3 = GOLD
	badge.ZIndex = 5
	badge.Parent = b
	Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)
	local badgePad = Instance.new("UIPadding")
	badgePad.PaddingLeft, badgePad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	badgePad.Parent = badge
	local badgeRim = Instance.new("UIStroke")
	badgeRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeRim.Color = GOLD
	badgeRim.Transparency = 0.3
	badgeRim.Parent = badge
	b.Activated:Connect(function() tapped(slot) end)
	local corner = b:FindFirstChildOfClass("UICorner")
	local shadeCorner = shade:FindFirstChildOfClass("UICorner")
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 28     -- (room for the big cooldown number; names are set at 14)
	textLimit.MinTextSize = 7
	textLimit.Parent = caption
	buttons[slot] = { button = b, caption = caption, shade = shade, stroke = stroke, shortcut = shortcut(slot), badge = badge, textLimit = textLimit,
		thickness = stroke.Thickness, readyAt = nil, corner = corner, shadeCorner = shadeCorner }
end

local function refreshShortcuts()
	for slot, b in buttons do b.shortcut = shortcut(slot) end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshShortcuts)
player:GetAttributeChangedSignal("Role"):Connect(refreshShortcuts)

-- The auto-catch switch, hung off the Primary button's bottom-left corner
local autoCatch = Instance.new("TextButton")
autoCatch.Name = "AutoCatch"
autoCatch.AnchorPoint = Vector2.new(1, 1)
autoCatch.Position = UDim2.new(0, -6, 1, 0)
autoCatch.Size = UDim2.fromOffset(46, 20)
autoCatch.BorderSizePixel = 0
autoCatch.AutoButtonColor = true
autoCatch.FontFace = UIKit.FONT.number
autoCatch.TextSize = 11
autoCatch.Text = "AUTO"
autoCatch.ZIndex = 4
autoCatch.Visible = false
autoCatch.Parent = buttons.Primary.button
Instance.new("UICorner", autoCatch).CornerRadius = UDim.new(0, 6)
local autoStroke = Instance.new("UIStroke")
autoStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
autoStroke.Color = GOLD
autoStroke.Parent = autoCatch
local function showAutoCatch()
	local on = player:GetAttribute("AutoCatch") == true
	autoCatch.BackgroundColor3 = on and GOLD or UIKit.COLOR.stoneDeep
	autoCatch.BackgroundTransparency = on and 0 or 0.1
	autoCatch.TextColor3 = on and Color3.fromRGB(30, 22, 12) or Color3.fromRGB(200, 190, 170)
	autoStroke.Transparency = on and 0 or 0.55
end
autoCatch.Activated:Connect(function()
	player:SetAttribute("AutoCatch", not player:GetAttribute("AutoCatch") or nil)
end)
player:GetAttributeChangedSignal("AutoCatch"):Connect(showAutoCatch)
showAutoCatch()

-- The bar along the bottom (mouse, gamepad) or the arc round the look stick (touch)
local touchLayout = nil
local function layOut(touch)
	if touch == touchLayout then return end
	touchLayout = touch
	local L = TouchLook.LAYOUT
	for slot, b in buttons do
		local button = b.button
		if touch then
			local a = math.rad(ARC_ANGLES[slot])
			button.AnchorPoint = Vector2.new(0.5, 0.5)
			button.Position = UDim2.new(1, -(L.center.X - math.cos(a) * L.buttonRing), 1, -(L.center.Y + math.sin(a) * L.buttonRing))
			button.Size = UDim2.fromOffset(L.buttonSize, L.buttonSize)
			b.corner.CornerRadius, b.shadeCorner.CornerRadius = UDim.new(0.5, 0), UDim.new(0.5, 0)
			b.caption.TextScaled = true
			b.textLimit.MaxTextSize = 16
			b.caption.Size = UDim2.new(1, -6, 1, -14)
			b.caption.Position = UDim2.fromOffset(3, 7)
			button.Parent = arc
		else
			button.AnchorPoint = Vector2.zero
			button.Position = UDim2.new()
			button.Size = UDim2.new(1 / 3, -16 / 3, 1, 0)
			b.corner.CornerRadius, b.shadeCorner.CornerRadius = UDim.new(0, 8), UDim.new(0, 8)
			b.caption.TextScaled = false
			b.textLimit.MaxTextSize = 28
			b.caption.Size = UDim2.new(1, -4, 1, 0)
			b.caption.Position = UDim2.fromOffset(2, 0)
			button.Parent = slots
		end
	end
end

RunService.RenderStepped:Connect(function()
	local hero = myHero()
	gui.Enabled = hero ~= nil
	if not hero then
		disarm()
		return
	end
	layOut(TouchLook.active())
	if armed and not TouchLook.active() then disarm() end
	-- (on a touch screen the catch is always automatic: no switch)
	autoCatch.Visible = not TouchLook.active() and isMonster() and hero.abilities.Primary ~= nil
		and hero.abilities.Primary.autoTarget == true
	if autoCatch.Visible then
		-- outside the button's corner if the screen has room there, else just inside it
		local outside = buttons.Primary.button.AbsolutePosition.X >= autoCatch.AbsoluteSize.X + 10
		autoCatch.AnchorPoint = outside and Vector2.new(1, 1) or Vector2.new(0, 1)
		autoCatch.Position = outside and UDim2.new(0, -6, 1, 0) or UDim2.new(0, 4, 1, -4)
	end
	if os.clock() > messageUntil then message.Text = "" end
	local now = workspace:GetServerTimeNow()
	-- (after a catch it runs past the duration while the kill plays out: held full until then)
	local nightmareLeft = math.min((player:GetAttribute("NightmareUntil") or 0) - now, hero.abilities.Ultimate and hero.abilities.Ultimate.duration or math.huge)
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
			b.caption.Text = ("%s\n<font size=\"11\">(soon)</font>"):format(def.name)
			b.shade.Size = UDim2.fromScale(1, 1)
			continue
		end
		local left = math.max(0, (player:GetAttribute("AbilityReady" .. slot) or 0) - now)
		local state = def.id == "Detonation" and player:GetAttribute("DetonationState")
		local label = state == "Armed" and "Detonate" or def.name
		-- recharging: the seconds left, big, over its name
		if state and state ~= "Armed" then
			b.caption.Text = ("%s\n<font size=\"11\">%s</font>"):format(label, state)
		elseif left > 0 then
			b.caption.Text = ("<font face=\"BuilderSans\" weight=\"heavy\" size=\"24\">%d</font>\n<font size=\"11\">%s</font>"):format(math.ceil(left), label)
		else
			b.caption.Text = label
		end
		b.badge.Text = b.shortcut
		b.badge.Visible = b.shortcut ~= ""
		b.shade.Size = UDim2.fromScale(1, math.clamp(left / def.cooldown, 0, 1))
		-- the gold edge is dim while it recharges, and swells once as it comes back
		if armed and armed.slot == slot and (left > 0 or armed.def ~= def) then disarm() end
		if armed and armed.slot == slot then           -- armed: a bright white edge
			b.stroke.Transparency, b.stroke.Thickness = 0, b.thickness + 2
			b.stroke.Color = Color3.new(1, 1, 1)
			b.caption.TextTransparency = 0
			continue
		end
		b.stroke.Color = GOLD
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
	if armed then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local point = armedPoint(root)
			armed.aimer.update(player, armed.def, point)
			-- the camera leans toward a far aim (IsometricCamera), so the spot stays on screen
			player:SetAttribute("CameraAimOffset", (point - root.Position) * Vector3.new(1, 0, 1))
		end
	end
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
