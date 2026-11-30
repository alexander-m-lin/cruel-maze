-- Fear Eater's fear, made easy to read (on each player's computer):
--   FEARED MARK  - every feared survivor ("FearedUntil", players and bots) gets a red glow round
--                  their head and red wisps rising off it, for anyone who can see them (the fog
--                  decides: a survivor hidden from you shows no mark). Survivors see it on
--                  themselves and their teammates too.
--   NIGHTMARE POINTERS - for a Fear Eater player: while Living Nightmare is ready, nearly ready
--                  (ARROW_LEAD seconds or less), or running, a red claw arrow round him points
--                  straight at each feared survivor, wherever they are (off screen too). They
--                  float just above the walls, so walls and fog never hide them.
--   DREAD RING  - every survivor under dread ("DreadUntil", players and bots) has a ring of thorns at
--                  their feet that starts full and wears away clockwise round the circle, from its
--                  bottom point on the screen, as the dread runs out (Instill Fear's dreadTime). Gone the moment they're
--                  feared or safe (the server clears "DreadUntil"). Shown like the feared mark.
--   CATCH TARGET - a turning target on the floor and LMB icon on a visible survivor in reach of the monster's
--                  primary attack. Red, with claw marks, marks a feared survivor targeted by Devour.
--   AUTO-CATCH   - on a touch screen (or with the ability bar's AUTO switch on: the "AutoCatch"
--                  attribute), a monster's auto-targeted Primary (Devour, Tear Asunder) goes
--                  off by itself as soon as it has a catch target (the same one the ring marks), so
--                  the right thumb is free for the look stick and Q/E. The server still checks it
--                  all (AutoCatch), and the target still gets the windup's warning.
--   DEVOUR WARNING - the survivor Devour is coming for ("DevourTargetAt" on you, server time):
--                  a red flash round the screen edges and a snarl for the windup, time to run.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Movement = require(ReplicatedStorage:WaitForChild("Movement"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local DevourAim = require(ReplicatedStorage:WaitForChild("DevourAim"))
local Protection = require(ReplicatedStorage:WaitForChild("Protection"))
local MouseIcon = require(script.Parent:WaitForChild("MouseIcon"))
local FxKit = require(script.Parent:WaitForChild("FxKit"))
local Sounds = require(ReplicatedStorage:WaitForChild("Sounds"))
local CollectionService = game:GetService("CollectionService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local useAbility = Net.event("UseAbility")
local AUTO_CATCH_EVERY = 0.5   -- seconds at least between auto-catch tries (while the server answers)
local autoCatchAt = 0

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")

local RED = Color3.fromRGB(230, 30, 40)
local DARK_RED = Color3.fromRGB(120, 0, 10)

---------------------------------------------------------------- feared mark
local marks = {}   -- [character] = { highlight, emitter, light, attachment }

local function makeMark(head)
	local highlight = Instance.new("Highlight")
	highlight.Name = "FearMark"
	highlight.Adornee = head
	highlight.FillColor = RED
	highlight.FillTransparency = 0.25
	highlight.OutlineColor = Color3.fromRGB(255, 90, 90)
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = head

	local attachment = Instance.new("Attachment")
	attachment.Name = "FearMark"
	attachment.Position = Vector3.new(0, 0.6, 0)
	attachment.Parent = head
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(RED, DARK_RED)
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 4) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.25, 0.35),
		NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.7, 1.1)
	emitter.Rate = 22
	emitter.Speed = NumberRange.new(2.5, 4)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Parent = attachment
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 9
	light.Brightness = 2.5
	light.Parent = attachment
	return { highlight = highlight, emitter = emitter, light = light, attachment = attachment }
end

local function dropMark(character)
	local mark = marks[character]
	if not mark then return end
	mark.highlight:Destroy()
	mark.attachment:Destroy()
	marks[character] = nil
end

local function updateMarks(feared)
	local now = os.clock()
	local wanted = {}
	for _, root in feared do
		local character = root.Parent
		local head = character and character:FindFirstChild("Head")
		if not head then continue end
		wanted[character] = true
		local mark = marks[character]
		if mark and mark.highlight.Adornee ~= head then dropMark(character) mark = nil end
		if not mark then
			mark = makeMark(head)
			marks[character] = mark
		end
		-- shown only while the fog shows the survivor to you (always for yourself)
		local shown = character == player.Character or character:GetAttribute("FogState") ~= "hidden"
		local pulse = 0.5 + 0.5 * math.sin(now * 6)
		mark.highlight.Enabled = shown
		mark.highlight.FillTransparency = 0.15 + 0.3 * pulse
		mark.emitter.Enabled = shown
		mark.light.Enabled = shown
		mark.light.Brightness = 1.5 + 2 * (1 - pulse)
	end
	for character in marks do
		if not wanted[character] or not character.Parent then dropMark(character) end
	end
end

---------------------------------------------------------------- dread ring
local DREAD_RADIUS = 3            -- studs (to the ring's band; its thorns reach a stud further)
local DREAD_COLOR = Color3.fromRGB(230, 30, 40)    -- (the same red as the feared mark)
local DREAD_TIME = Heroes.list.FearEater.abilities.Secondary.dreadTime
local DREAD_BAND = 0.74           -- (the thorn ring picture's band sits at this fraction of its half-width)

local dreadRings = {}   -- [character] = { model, part, left, right }

-- A ring of thorns on the floor that wears away round the circle: the picture on a SurfaceGui, in two
-- halves, each clipped to its side and masked by a hard-edged gradient turned to show the part of
-- that half still left. Turning the gradient sweeps the edge round. (The sweep starts from the
-- GUI's top; turning the part puts that where it's wanted.)
local function makeDreadRing()
	local model = Instance.new("Model")
	model.Name = "DreadRing"
	local part = FxKit.flat("DreadRing", "thorn_ring", model)
	part:FindFirstChildOfClass("Decal"):Destroy()
	local size = 2 * DREAD_RADIUS / DREAD_BAND
	part.Size = Vector3.new(size, 0.05, size)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.Parent = part
	local masks = {}
	for i, side in { "left", "right" } do
		local clip = Instance.new("Frame")
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Position = UDim2.fromScale((i - 1) * 0.5, 0)
		clip.Parent = gui
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = FxKit.IMAGES.thorn_ring
		image.ImageColor3 = DREAD_COLOR
		image.Size = UDim2.fromScale(2, 1)
		image.Position = UDim2.fromScale(-(i - 1), 0)
		image.Parent = clip
		local mask = Instance.new("UIGradient")
		mask.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1), NumberSequenceKeypoint.new(1, 1) })
		mask.Parent = image
		masks[side] = mask
	end
	return { model = model, part = part, left = masks.left, right = masks.right }
end

-- survivors under dread right now: [character] = seconds left
local function dreaded()
	local now = workspace:GetServerTimeNow()
	local list = {}
	local function consider(holder, character)
		local left = (holder:GetAttribute("DreadUntil") or 0) - now
		if character and left > 0 then list[character] = left end
	end
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("Role") == Config.Roles.Survivor then consider(other, other.Character) end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do consider(bot, bot) end   -- (a bot's attributes are on its body)
	return list
end

local function updateDreadRings()
	local maze = workspace:FindFirstChild("Maze")
	local floorY = maze and maze:GetAttribute("FloorY") or 0
	local list = maze and dreaded() or {}
	-- the screen's "down" and "right" across the floor
	local camera = workspace.CurrentCamera
	local down = -(camera.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local right = (camera.CFrame.RightVector * Vector3.new(1, 0, 1)).Unit
	for character, left in list do
		local root = character:FindFirstChild("HumanoidRootPart")
		local shown = root ~= nil and (character == player.Character or character:GetAttribute("FogState") ~= "hidden")
		local ring = dreadRings[character]
		if not shown then
			if ring then ring.model.Parent = nil end
			continue
		end
		if not ring then
			ring = makeDreadRing()
			dreadRings[character] = ring
		end
		-- what's left runs clockwise (on the screen) from (1 - remaining) of the way round from the
		-- circle's bottom point back to it: the start of that sweep wears away first. The sweep
		-- starts at the GUI's top, which on a top face is the part's -X: the part is turned so that
		-- points where it starts.
		local remaining = math.clamp(left / DREAD_TIME, 0, 1)
		local center = Vector3.new(root.Position.X, floorY + 0.12, root.Position.Z)
		local angle = (1 - remaining) * 2 * math.pi
		local start = down * math.cos(angle) - right * math.sin(angle)
		ring.part.CFrame = CFrame.lookAt(center, center + start) * CFrame.Angles(0, -math.pi / 2, 0)
		local sweep = remaining * 360
		ring.right.Rotation = math.clamp(sweep, 0, 180)
		ring.left.Rotation = math.clamp(sweep, 180, 360)
		ring.model.Parent = workspace.CurrentCamera
	end
	for character, ring in dreadRings do
		if not list[character] or not character.Parent then
			ring.model:Destroy()
			dreadRings[character] = nil
		end
	end
end

---------------------------------------------------------------- nightmare pointers
-- One flat red triangle per feared survivor, round him, pointing the way they are. They float
-- just above the walls (and the fog, which reaches a stud above them), so nothing hides them.
local ARROW_LEAD = 2          -- seconds before Living Nightmare is ready that the pointers appear
local POINTER_START = 7       -- studs from his middle to a pointer's base (clear of his body)
local POINTER_LENGTH = 10     -- base to tip
local POINTER_WIDTH = 11      -- across the base
local POINTER_ABOVE = 1.3     -- studs above the top of the walls

-- each pointer: three claw slashes sweeping to a point over a faint arrowhead (Fear Eater's mark)
local arrows = Instance.new("Model")
arrows.Name = "NightmarePointers"
local pointers = {}   -- reused
local function pointerPart()
	local p = FxKit.flat("NightmarePointer", "claw_arrow", arrows)
	FxKit.tint(p, RED, 2, 0)
	return p
end

local function nightmareSoon()
	if player:GetAttribute("Role") ~= Config.Roles.Monster or player:GetAttribute("Hero") ~= "FearEater" then return false end
	local now = workspace:GetServerTimeNow()
	local character = player.Character
	if (character and (character:GetAttribute("NightmareUntil") or 0) > now)
		or (player:GetAttribute("NightmareUntil") or 0) > now then
		return true
	end
	return (player:GetAttribute("AbilityReadyUltimate") or 0) - now <= ARROW_LEAD
end

local function updateArrow(feared)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local maze = workspace:FindFirstChild("Maze")
	local used = 0
	if root and maze and #feared > 0 and not player:GetAttribute("Seized") and nightmareSoon() then
		local y = (maze:GetAttribute("FloorY") or 0) + (maze:GetAttribute("WallHeight") or 7) + POINTER_ABOVE
		local base = Vector3.new(root.Position.X, y, root.Position.Z)
		local bob = 0.8 * math.sin(os.clock() * 5)      -- a gentle push outward, so they read as pointing
		for _, r in feared do
			local to = (r.Position - root.Position) * Vector3.new(1, 0, 1)
			if to.Magnitude < 1 then continue end
			used += 1
			local pointer = pointers[used]
			if not pointer then
				pointer = pointerPart()
				pointers[used] = pointer
			end
			local f = to.Unit
			-- (the picture's tip is at its right: the part's +X, turned to point along f)
			FxKit.place(pointer, base + f * (POINTER_START + bob + POINTER_LENGTH / 2), nil,
				Vector2.new(POINTER_LENGTH, POINTER_WIDTH), math.atan2(-f.Z, f.X))
			pointer.Parent = arrows
		end
	end
	for n = used + 1, #pointers do                  -- spare ones put away
		pointers[n].Parent = nil
	end
	arrows.Parent = used > 0 and workspace.CurrentCamera or nil
end

---------------------------------------------------------------- Devour target
local TARGET_BLUE = Color3.fromRGB(70, 170, 255)
-- a target turning slowly under them; for a feared survivor Devour has locked on to, red, with claw
-- marks across it
local TARGET_SIZE = 7.5       -- studs across
local TARGET_TURN = 0.8       -- radians a second
local ring = FxKit.flat("DevourTarget", "reticle", nil)
local claws = FxKit.flat("DevourClaws", "claws", nil)

local wallRays = RaycastParams.new()
wallRays.FilterType = Enum.RaycastFilterType.Include

local prompt = Instance.new("BillboardGui")
prompt.Name = "CatchPrompt"
prompt.Size = UDim2.fromOffset(MouseIcon.size.X, MouseIcon.size.Y)
prompt.StudsOffsetWorldSpace = Vector3.new(0, 1.5, 0)
prompt.AlwaysOnTop = true
prompt.ResetOnSpawn = false
prompt.Enabled = false
prompt.Parent = player:WaitForChild("PlayerGui")
local _, lit = MouseIcon.draw(prompt, TARGET_BLUE)

local function inSanctuary(position)
	local sanctuaries = match:FindFirstChild("Sanctuaries")
	for _, info in sanctuaries and sanctuaries:GetChildren() or {} do
		local lo, hi = info:GetAttribute("Min"), info:GetAttribute("Max")
		if lo and hi and position.X >= lo.X and position.X < hi.X
			and position.Z >= lo.Z and position.Z < hi.Z then return true end
	end
	return false
end

local function pickLungeTarget(from, look, candidates, blocked, reach)
	local best, nearest
	for _, candidate in candidates do
		if Protection.deflecting(candidate.holder) then continue end
		local target = candidate.root
		local offset = (target.Position - from) * Vector3.new(1, 0, 1)
		local along = math.clamp(offset:Dot(look), 0, reach)
		local distance = (offset - look * along).Magnitude
		if distance < Config.LUNGE_REACH and (not nearest or offset.Magnitude < nearest)
			and not blocked(from + look * along, target.Position) then
			best, nearest = target, offset.Magnitude
		end
	end
	return best
end

local function findTarget()
	local hero = Heroes.get(player:GetAttribute("Hero"))
	local def = hero and hero.abilities.Primary
	local autoTarget = def and def.autoTarget
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local maze = workspace:FindFirstChild("Maze")
	local now = workspace:GetServerTimeNow()
	local readyAt = autoTarget and player:GetAttribute("AbilityReadyPrimary") or player:GetAttribute("LungeReadyAt")
	if match:GetAttribute("State") ~= Config.States.Playing or player:GetAttribute("Role") ~= Config.Roles.Monster
		or (not autoTarget and hero and hero.lunge == false) or not root or not humanoid or humanoid.Health <= 0 or not maze
		or (readyAt or 0) > now or Movement.held(player) or player:GetAttribute("Killing") or player:GetAttribute("Lunging") then return end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then return end
	look = look.Unit
	wallRays.FilterDescendantsInstances = { maze }
	local y = (maze:GetAttribute("FloorY") or 0) + 3
	local function blocked(a, b)
		local from, to = Vector3.new(a.X, y, a.Z), Vector3.new(b.X, y, b.Z)
		local hit = workspace:Raycast(from, to - from, wallRays)
		return hit ~= nil and hit.Instance.CanCollide
	end

	local candidates, holders = {}, {}
	local function consider(body, holder)
		local r = body and body:FindFirstChild("HumanoidRootPart")
		local h = body and body:FindFirstChildOfClass("Humanoid")
		if not r or not h or h.Health <= 0 or holder:GetAttribute("Seized") or holder:GetAttribute("Respawning")
			or Protection.encrypted(holder) or body:GetAttribute("FogState") == "hidden" or inSanctuary(r.Position) then return end
		local feared = def and def.fearedRange ~= nil and (holder:GetAttribute("FearedUntil") or 0) > now
		table.insert(candidates, { root = r, feared = feared, visible = true, holder = holder })
		holders[r] = holder
	end
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("Role") == Config.Roles.Survivor then consider(other.Character, other) end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do consider(bot, bot) end

	local target, lockedOn
	if autoTarget then
		target, lockedOn = DevourAim.pick(root.Position, look, def, candidates, blocked)
	else
		local from = Vector3.new(root.Position.X, y, root.Position.Z)
		local wall = workspace:Raycast(from, look * Config.LUNGE_DISTANCE, wallRays)
		local reach = wall and math.max(0, wall.Distance - 2) or Config.LUNGE_DISTANCE
		target = pickLungeTarget(root.Position, look, candidates, blocked, reach)
	end
	return target, lockedOn, target and holders[target]
end

local function updateTarget()
	local target, lockedOn, holder = findTarget()
	if not target then
		ring.Parent, claws.Parent = nil, nil
		prompt.Enabled = false
		return
	end
	local down = workspace:Raycast(target.Position, Vector3.new(0, -20, 0), wallRays)
	local floor = (down and down.Position.Y or target.Position.Y - 3) + 0.08
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 8)
	local color = lockedOn and RED or TARGET_BLUE
	local at = Vector3.new(target.Position.X, floor, target.Position.Z)
	FxKit.place(ring, at, nil, Vector2.one * (TARGET_SIZE + 0.5 * pulse), os.clock() * TARGET_TURN)
	FxKit.tint(ring, color, 1.8 + 0.4 * pulse, 0.05)
	ring.Parent = workspace.CurrentCamera
	if lockedOn then
		FxKit.place(claws, at + Vector3.new(0, 0.02, 0), nil, Vector2.one * TARGET_SIZE * 0.6, math.pi / 5)
		FxKit.tint(claws, RED, 1.6, 0.2 - 0.2 * pulse)
		claws.Parent = workspace.CurrentCamera
	else
		claws.Parent = nil
	end
	prompt.Enabled = not Protection.deflecting(holder)
	if prompt.Enabled then
		lit.BackgroundColor3 = color
		prompt.Adornee = target.Parent:FindFirstChild("Head") or target
	end
	-- AUTO-CATCH (touch, or the AUTO switch): go for them now, the way he faces (as a tap would)
	local hero = Heroes.get(player:GetAttribute("Hero"))
	local def = hero and hero.abilities.Primary
	local auto = UserInputService.PreferredInput == Enum.PreferredInput.Touch or player:GetAttribute("AutoCatch") == true
	if prompt.Enabled and def and def.autoTarget and auto and os.clock() >= autoCatchAt then
		autoCatchAt = os.clock() + AUTO_CATCH_EVERY
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then useAbility:FireServer("Primary", root.CFrame.LookVector) end
	end
end

---------------------------------------------------------------- Devour warning (you're its target)
local warnGui = Instance.new("ScreenGui")
warnGui.Name = "DevourWarning"
warnGui.ResetOnSpawn = false
warnGui.IgnoreGuiInset = true
warnGui.DisplayOrder = 6
warnGui.Parent = player:WaitForChild("PlayerGui")
local warnEdges = {}
local function warnEdge(anchor, position, size, rotation)
	local f = Instance.new("Frame")
	f.AnchorPoint, f.Position, f.Size = anchor, position, size
	f.BackgroundColor3 = Color3.fromRGB(220, 20, 30)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	f.Parent = warnGui
	table.insert(warnEdges, f)
end
warnEdge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, 120), 90)
warnEdge(Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, 120), -90)
warnEdge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(0, 120, 1, 0), 0)
warnEdge(Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.new(0, 120, 1, 0), 180)
local snarl = Instance.new("Sound")
snarl.SoundId = "rbxassetid://" .. Sounds.DevourWarning.id
snarl.Volume = Sounds.DevourWarning.volume
snarl.PlaybackSpeed = Sounds.DevourWarning.speed or 1
snarl.Parent = SoundService

player:GetAttributeChangedSignal("DevourTargetAt"):Connect(function()
	if player:GetAttribute("DevourTargetAt") then snarl:Play() end
end)

local function updateWarning()
	local at = player:GetAttribute("DevourTargetAt")
	local windup = player:GetAttribute("DevourWindup") or 0.3
	local t = at and workspace:GetServerTimeNow() - at or math.huge
	-- full for the windup, then fading over a moment
	local strength = t < windup and 1 or math.clamp(1 - (t - windup) / 0.4, 0, 1)
	for _, f in warnEdges do f.BackgroundTransparency = 1 - 0.75 * strength end
end

---------------------------------------------------------------- every frame
RunService.RenderStepped:Connect(function()
	local feared = Movement.fearedRoots()
	updateMarks(feared)
	updateDreadRings()
	updateArrow(feared)
	updateTarget()
	updateWarning()
end)
