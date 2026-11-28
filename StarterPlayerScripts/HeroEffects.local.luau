-- How heroes' abilities look and sound, on every player's computer (the server decides what
-- happens: Abilities). Everything made here exists only on this computer.
--
-- There are no hand-made animations: poses are built from IKControls (Roblox bends the arm or
-- turns the head toward a target part, on top of whatever animation is playing), so moving the
-- target part animates the body.
--
--   WHIP          - a quick wind-up (the hand drawn back over the shoulder, the head tipping
--                   slightly back), then the lash flies out the way she faces, rippling, with the
--                   head following its tip. It cracks where it lands (dust off a wall, sparks off
--                   a monster, a glint off a relic), then holds while she slides along it side-on,
--                   free arm out for balance, or drags the monster it caught back in. A new whip
--                   effect (another lash, or Flourish straight after) replaces the one under way.
--   FLOURISH      - the hand circles over her head and the whip swings wide from it like a
--                   lasso, out to the stun's full range, faster and faster, over a coiled gold ring showing its
--                   reach the whole time; a bright ring out to the edge as the spin ends and the stun goes out.
--   DEFLECT       - a catch on her during Flourish ("Deflect"): a burst of gold sparks and a clang.
--   TREASURE HUNT - a hand to the brow, a gold pulse sweeping out from her, and a soft shaft of light
--                   (motes drifting up it) over the relic it found (survivors only).
--   PULLED        - anyone being dragged (a whip) kicks up dust and scrapes along the floor.
--   STUNNED       - little spinning stars circling over the head of anything stunned ("StunnedUntil"):
--                   monsters, and survivors (the Minotaur's Crush).
-- Effects of someone you can't see (hidden by the fog) aren't drawn, so they give nothing away.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local visuals = script.Parent:WaitForChild("HeroVisuals")
local SurvivorNameplate = require(visuals:WaitForChild("SurvivorNameplate"))
local Victims = require(script.Parent:WaitForChild("Victims"))
local survivorPresentations = {
	Raider = require(visuals:WaitForChild("Raider")),
	Hacker = require(visuals:WaitForChild("Hacker")),
	Demolitionist = require(visuals:WaitForChild("Demolitionist")),
}

local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local Sounds = require(ReplicatedStorage:WaitForChild("Sounds"))
local Characters = require(ReplicatedStorage:WaitForChild("Characters"))
local FogState = require(script.Parent:WaitForChild("FogState"))
local FxKit = require(script.Parent:WaitForChild("FxKit"))

local fxEvent = Net.event("AbilityFx")
local RAIDER = Heroes.list.Sara.abilities

local WHIP_DARK = Color3.fromRGB(58, 34, 18)     -- the lash: a dark body...
local WHIP_LIGHT = Color3.fromRGB(140, 92, 52)   -- ...with a lighter, worn leather top
local WHIP_WIDTH = 0.85                          -- studs at the handle (it tapers to about a third)
local GOLD = Color3.fromRGB(255, 205, 100)
local STAR = Color3.fromRGB(255, 230, 90)
local LASH_HEIGHT = 3       -- studs above the floor the lash flies at
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local PILLAR_HEIGHT = 40    -- studs the Treasure Hunt pillar rises...
local PILLAR_TIME = 3       -- ...and seconds it takes to fade

local folder = Instance.new("Folder")
folder.Name = "HeroEffects"
folder.Parent = workspace

local function visible(character)
	return character and character:GetAttribute("FogState") ~= "hidden"
end

local function handOf(character)
	return character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
end

local function floorY()
	local maze = workspace:FindFirstChild("Maze")
	return maze and maze:GetAttribute("FloorY") or 0
end

-- Studio only: a "HeroFxSlow" number attribute on Workspace slows these effects down that many
-- times, for checking them frame by frame (the server's pulls don't slow down)
local function slow()
	return RunService:IsStudio() and workspace:GetAttribute("HeroFxSlow") or 1
end

local function anchoredPart(name, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.CastShadow = false
	p.Size = size or Vector3.one * 0.2
	p.Parent = folder
	return p
end

local function sound(name, at, parent)
	local def = Sounds[name]
	if not def then return nil end
	local part = parent or anchoredPart("Sound")
	if not parent then
		part.Position = at
		Debris:AddItem(part, 4)
	end
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume or 1
	s.Looped = def.looped == true
	if def.range then s.RollOffMaxDistance = def.range end
	if def.startAt then s.TimePosition = def.startAt end
	s.Parent = part
	s:Play()
	return s
end

-- A one-off burst of particles at a point: "dust", "sparks" or "glint"
local function burst(kind, at, direction)
	local part = anchoredPart("Burst")
	part.CFrame = CFrame.lookAt(at, at + (direction or Vector3.yAxis))
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.SpreadAngle = Vector2.new(60, 60)
	if kind == "dust" then
		e.Texture = SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(150, 140, 120))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.4, 0.8)
		e.Speed = NumberRange.new(4, 9)
		e.Drag = 4
	elseif kind == "sparks" then
		e.Texture = SPARKLE
		e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120))
		e.LightEmission = 1
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(0.2, 0.4)
		e.Speed = NumberRange.new(12, 22)
		e.SpreadAngle = Vector2.new(80, 80)
	else -- glint
		e.Texture = SPARKLE
		e.Color = ColorSequence.new(GOLD)
		e.LightEmission = 1
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(0.3, 0.5)
		e.Speed = NumberRange.new(3, 6)
	end
	e.Parent = attachment
	e:Emit(kind == "dust" and 14 or 18)
	Debris:AddItem(part, 1.2)
end

---------------------------------------------------------------- the whip
-- A whip from her hand: a lash (two beams, dark body under a lighter top, tapering) to a small
-- tip part the caller moves, which leaves a short streak behind it. Her right arm reaches for
-- `armTarget` (by default the tip) and her head turns to the tip.
-- Returns whip = { tip, armTarget, setCurve(sag, ripple), cleanup() }.
local currentWhip = {}   -- [character] = the whip being drawn (a new one replaces it)
local function makeWhip(character)
	local previous = currentWhip[character]
	if previous then previous.cleanup() end
	local hand = handOf(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (hand and humanoid) then return nil end
	local tip = anchoredPart("WhipTip")
	tip.Position = hand.Position
	local armTarget = anchoredPart("WhipArmTarget")
	armTarget.Position = hand.Position
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, -hand.Size.Y / 2, 0)
	a0.Parent = hand
	local a1 = Instance.new("Attachment")
	a1.Parent = tip
	local beams = {}
	for i, look in { { WHIP_DARK, 1, 0 }, { WHIP_LIGHT, 0.45, 0.15 } } do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Color = ColorSequence.new(look[1])
		beam.LightInfluence = 1
		beam.LightEmission = look[3]
		beam.Width0, beam.Width1 = WHIP_WIDTH * look[2], WHIP_WIDTH * look[2] * 0.35
		beam.FaceCamera = true
		beam.Segments = 24
		beam.ZOffset = i * 0.01                 -- the light top drawn over the dark body
		beam.Parent = tip
		beams[i] = beam
	end
	-- a short streak behind the tip as it flies
	local t0 = Instance.new("Attachment")
	t0.Position = Vector3.new(0, 0.25, 0)
	t0.Parent = tip
	local t1 = Instance.new("Attachment")
	t1.Position = Vector3.new(0, -0.25, 0)
	t1.Parent = tip
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = t0, t1
	trail.Color = ColorSequence.new(WHIP_LIGHT)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Lifetime = 0.12
	trail.FaceCamera = true
	trail.Parent = tip
	-- the pose
	local controls = {}
	local upperArm = character:FindFirstChild("RightUpperArm")
	if upperArm then
		local ik = Instance.new("IKControl")
		ik.Type = Enum.IKControlType.Position
		ik.ChainRoot = upperArm
		ik.EndEffector = hand
		ik.Target = armTarget
		ik.SmoothTime = 0.04
		ik.Parent = humanoid
		table.insert(controls, ik)
	end
	-- the head (and a little of the upper body) turns toward `headTarget`: the tip, unless the
	-- caller says otherwise (whip.lookAtTip)
	local headTarget = anchoredPart("WhipHeadTarget")
	headTarget.Position = hand.Position
	local head, torso = character:FindFirstChild("Head"), character:FindFirstChild("UpperTorso")
	if head and torso then
		local look = Instance.new("IKControl")
		look.Type = Enum.IKControlType.LookAt
		look.ChainRoot = torso
		look.EndEffector = head
		look.Target = headTarget
		look.Weight = 0.7
		look.SmoothTime = 0.08
		look.Parent = humanoid
		table.insert(controls, look)
	end
	-- the free (left) arm, held out for balance while whip.balanceAt is set (a point it reaches for)
	local balanceTarget, balanceIK = nil, nil
	local leftUpper, leftHand = character:FindFirstChild("LeftUpperArm"), character:FindFirstChild("LeftHand")
	local whip = { tip = tip, armTarget = armTarget, headTarget = headTarget, hand = hand, head = head,
		followTip = true, lookAtTip = true, balanceAt = nil, sag = 0, ripple = 0 }
	-- The lash's shape. A Beam bends toward the way each end's attachment points, and the hand
	-- end turns with the hand, so left alone the lash would leave the hand sideways or even
	-- backwards. Instead, every frame both ends are pointed along the line from hand to tip, then
	-- bent on purpose: `sag` studs downward (gravity) and `ripple` studs sideways (a wave).
	function whip.setCurve(sag, ripple)
		whip.sag, whip.ripple = sag, ripple
	end
	local shaping = RunService.RenderStepped:Connect(function()
		if whip.lookAtTip then headTarget.Position = tip.Position end
		if whip.balanceAt and leftUpper and leftHand then
			if not balanceIK then
				balanceTarget = anchoredPart("WhipBalanceTarget")
				balanceIK = Instance.new("IKControl")
				balanceIK.Type = Enum.IKControlType.Position
				balanceIK.ChainRoot = leftUpper
				balanceIK.EndEffector = leftHand
				balanceIK.Target = balanceTarget
				balanceIK.SmoothTime = 0.08
				balanceIK.Parent = humanoid
			end
			balanceTarget.Position = whip.balanceAt
		elseif balanceIK then
			balanceIK:Destroy()
			balanceTarget:Destroy()
			balanceIK, balanceTarget = nil, nil
		end
		local from, to = a0.WorldPosition, a1.WorldPosition
		local span = to - from
		local length = span.Magnitude
		if length < 0.2 then return end
		local forward = span / length
		local down = -Vector3.yAxis
		down = down - forward * down:Dot(forward)
		down = down.Magnitude > 0.01 and down.Unit or Vector3.zero
		local side = forward:Cross(Vector3.yAxis)
		side = side.Magnitude > 0.01 and side.Unit or Vector3.zero
		local out = forward * length / 3                    -- the handles a third of the way along...
		local bend = down * whip.sag + side * whip.ripple   -- ...pushed down and sideways
		local handle0, handle1 = out + bend, out - bend * 0.5
		a0.WorldAxis = handle0.Unit
		a1.WorldAxis = handle1.Unit
		for _, beam in beams do beam.CurveSize0, beam.CurveSize1 = handle0.Magnitude, handle1.Magnitude end
	end)
	local cleaned = false
	function whip.cleanup()
		if cleaned then return end
		cleaned = true
		if currentWhip[character] == whip then currentWhip[character] = nil end
		shaping:Disconnect()
		tip:Destroy()
		armTarget:Destroy()
		headTarget:Destroy()
		if balanceIK then balanceIK:Destroy() balanceTarget:Destroy() end
		a0:Destroy()
		for _, c in controls do c:Destroy() end
	end
	currentWhip[character] = whip
	return whip
end

-- Move the tip from where it is to `to` over `seconds`. The lash sags in the middle and ripples
-- (`sag`, studs), and the arm follows the tip while whip.followTip is on.
local function fly(whip, to, seconds, sag, ripples)
	local from = whip.tip.Position
	local t0 = os.clock()
	seconds *= slow()
	while whip.tip.Parent do
		local k = math.min(1, (os.clock() - t0) / math.max(seconds, 0.01))
		local eased = 1 - (1 - k) ^ 2                 -- fast out, slowing as it arrives
		whip.tip.Position = from:Lerp(to, eased)
		local wave = math.sin(k * math.pi)
		whip.setCurve(sag * wave, math.sin(k * math.pi * (ripples or 3)) * 0.8 * wave)
		if whip.followTip then whip.armTarget.Position = whip.tip.Position end
		if k >= 1 then break end
		RunService.RenderStepped:Wait()
	end
end

local function hold(seconds)
	seconds *= slow()
	local t0 = os.clock()
	while os.clock() - t0 < seconds do RunService.RenderStepped:Wait() end
end

---------------------------------------------------------------- Raider
local function whip(character, tipFloor, kind)
	if not visible(character) then return end
	local root = character:FindFirstChild("HumanoidRootPart")
	local w = makeWhip(character)
	if not (w and root) then return end
	local def = RAIDER.Primary
	local target = tipFloor + Vector3.new(0, LASH_HEIGHT, 0)
	local aim = ((target - root.Position) * Vector3.new(1, 0, 1))
	aim = aim.Magnitude > 0.01 and aim.Unit or root.CFrame.LookVector
	-- the wind-up: the hand drawn back over the shoulder, the head (and upper body) tipping very
	-- slightly back and up; both swing forward onto the lash as it flies
	w.followTip = false
	w.lookAtTip = false
	w.armTarget.Position = root.Position - aim * 1.5 + Vector3.new(0, 3, 0) + root.CFrame.RightVector * 0.8
	local headAt = w.head and w.head.Position or root.Position + Vector3.new(0, 1.5, 0)
	w.headTarget.Position = headAt + Vector3.new(0, 5, 0) - aim * 1.2
	hold(0.1)
	w.followTip = true
	w.lookAtTip = true
	-- the lash
	local outTime = (target - w.tip.Position).Magnitude / def.speed
	fly(w, target, outTime, 1.5, 3)
	if kind ~= "miss" then sound("WhipCrack", target) end
	if kind == "wall" then
		burst("dust", target - aim * 0.5, -aim)
	elseif kind == "monster" then
		burst("sparks", target, -aim)
	elseif kind == "relic" then
		burst("glint", target, Vector3.yAxis)
	end
	if kind == "wall" or kind == "relic" then
		-- holds there, taut, while she slides along it side-on (her body is turned and leaned by
		-- whoever moves her: Controls, for a player), the free arm out behind for balance
		local pull = ((target - root.Position) * Vector3.new(1, 0, 1)).Magnitude / def.pullSpeed
		w.setCurve(0, 0)
		local t0 = os.clock()
		local seconds = (pull + 0.05) * slow()
		while os.clock() - t0 < seconds and root.Parent do
			w.balanceAt = root.Position - aim * 3 + Vector3.new(0, 0.6, 0)
			RunService.RenderStepped:Wait()
		end
		w.balanceAt = nil
		local hand = handOf(character)
		fly(w, hand and hand.Position or root.Position, 0.12, 0.6, 1)
	elseif kind == "monster" then
		-- drags the monster it caught back in, the arm hauling back
		local back = ((target - root.Position) * Vector3.new(1, 0, 1)).Magnitude / def.pullSpeed
		w.followTip = false
		w.armTarget.Position = root.Position - aim * 1 + Vector3.new(0, 1.5, 0)
		fly(w, root.Position + aim * 2 + Vector3.new(0, 1, 0), back, 0.4, 2)
	else
		-- a miss: it cracks at full stretch and snaps back
		sound("WhipCrack", target)
		fly(w, root.Position + Vector3.new(0, 1, 0), outTime * 0.6, -1, 2)
	end
	w.cleanup()
end

local FLOURISH_SPIN = 0.5      -- radians a second the coiled edge turns (the way the whip swings)

local flourishBroken = setmetatable({}, { __mode = "k" })    -- [character] = true: a stun or knockback broke her spin ("FlourishBroken")

local function flourish(character)
	flourishBroken[character] = nil
	if not visible(character) then return end
	local who = Players:GetPlayerFromCharacter(character) or character   -- (a bot keeps its attributes on its body)
	local root = character:FindFirstChild("HumanoidRootPart")
	local w = makeWhip(character)
	if not (w and root) then return end
	local def = RAIDER.Ultimate
	sound("WhipSpin", root.Position)
	-- the hand circles over her head and the whip swings wide from it, a little behind (like a
	-- lasso), faster and faster; a faint hatched disc with a coiled gold edge (a whip's braid),
	-- turning, shows the reach until the stun goes out, as the spin ends
	w.followTip = false
	local warning = FxKit.flat("FlourishFill", "warn_fill", folder)
	local edge = FxKit.flat("FlourishEdge", "coil_ring", folder)
	local t0 = os.clock()
	local angle = 0
	while root.Parent and w.tip.Parent do
		local dt = RunService.RenderStepped:Wait()
		local elapsed = (os.clock() - t0) / slow()
		if elapsed >= def.castTime then
			-- the spin ends: the stun goes out to the edge
			FxKit.pulse(folder, Vector3.new(root.Position.X, floorY() + 0.2, root.Position.Z), 2, def.range,
				0.35 * slow(), GOLD, 2.2)
			sound("WhipCrack", w.tip.Position)
			burst("sparks", w.tip.Position, Vector3.yAxis)
			break
		end
		if who:GetAttribute("Seized") or character:GetAttribute("FogState") == "hidden" or flourishBroken[character] then break end
		local k = math.min(1, elapsed / def.castTime)
		angle += dt * (7 + 15 * k)
		local overhead = root.Position + Vector3.new(0, 3.2, 0)
		w.armTarget.Position = overhead + Vector3.new(math.cos(angle) * 1.1, 0.4, math.sin(angle) * 1.1)
		local lag = angle - 0.7
		-- it pays out to the ability's full range as the spin starts, so the tip traces the edge of
		-- the stun
		local reach = 4 + (def.range - 4) * math.min(1, elapsed / 0.3)
		w.tip.Position = overhead + Vector3.new(math.cos(lag) * reach, 1.2 + math.sin(angle * 2) * 0.3, math.sin(lag) * reach)
		w.setCurve(2.5, math.sin(angle * 3) * 0.8)        -- drooping, with a little wave
		-- the edge sharpens and the disc brightens a little as the stun nears
		local pulse = math.abs(math.sin(os.clock() * (10 + 10 * k)))
		local center = Vector3.new(root.Position.X, floorY() + 0.15, root.Position.Z)
		FxKit.place(warning, center, def.range)
		FxKit.tint(warning, GOLD, 1, 0.75 - 0.15 * k - 0.05 * pulse)
		FxKit.place(edge, center + Vector3.new(0, 0.03, 0), def.range, nil, -elapsed * FLOURISH_SPIN)
		FxKit.tint(edge, GOLD, 1.5 + 0.8 * k + 0.2 * pulse, 0.3 - 0.25 * k)
	end
	flourishBroken[character] = nil
	warning:Destroy()
	edge:Destroy()
	w.cleanup()
end

-- Treasure hunt, as seen by her team: a hand to the brow and a gold pulse sweeping out from her,
-- and a pillar of light over the relic it found
local function treasureHunt(character, center)
	if character and visible(character) then
		task.spawn(function()
			local hand = handOf(character)
			local head = character:FindFirstChild("Head")
			local upperArm = character:FindFirstChild("RightUpperArm")
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if not (hand and head and upperArm and humanoid and root) then return end
			FxKit.pulse(folder, Vector3.new(root.Position.X, floorY() + 0.15, root.Position.Z), 1, 30, 0.9, GOLD, 2, nil, 0.1)
			local target = anchoredPart("BrowTarget")
			local ik = Instance.new("IKControl")
			ik.Type = Enum.IKControlType.Position
			ik.ChainRoot = upperArm
			ik.EndEffector = hand
			ik.Target = target
			ik.SmoothTime = 0.1
			ik.Parent = humanoid
			local t0 = os.clock()
			while os.clock() - t0 < 1 and head.Parent do
				-- shading the eyes, peering left then right
				local sweep = math.sin((os.clock() - t0) * math.pi * 2) * 0.35
				target.CFrame = head.CFrame * CFrame.new(0.15 + sweep, 0.55, -0.75)
				RunService.RenderStepped:Wait()
			end
			ik:Destroy()
			target:Destroy()
		end)
	end
	-- the pillar: a soft-edged shaft of light (a Beam facing the camera) with motes drifting up it,
	-- fading out over PILLAR_TIME
	local pillar = anchoredPart("Pillar")
	pillar.Position = center
	local bottom, top = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position = Vector3.new(0, PILLAR_HEIGHT, 0)
	bottom.Parent, top.Parent = pillar, pillar
	local shaft = Instance.new("Beam")
	shaft.Attachment0, shaft.Attachment1 = bottom, top
	shaft.Texture = FxKit.IMAGES.light_shaft
	shaft.TextureMode = Enum.TextureMode.Static
	shaft.TextureLength = 14
	shaft.TextureSpeed = 0.35
	shaft.Width0, shaft.Width1 = 4.5, 3
	shaft.FaceCamera = true
	shaft.LightEmission, shaft.LightInfluence = 1, 0
	shaft.Color = ColorSequence.new(GOLD)
	shaft.Parent = pillar
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 16
	light.Brightness = 3
	light.Parent = pillar
	task.spawn(function()
		local t0 = os.clock()
		while pillar.Parent do
			local k = math.min(1, (os.clock() - t0) / PILLAR_TIME) ^ 2
			-- (solid low down, fading toward the top; all of it fading out)
			shaft.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15 + 0.85 * k), NumberSequenceKeypoint.new(0.6, 0.45 + 0.55 * k),
				NumberSequenceKeypoint.new(1, 1) })
			light.Brightness = 3 * (1 - k)
			if k >= 1 then break end
			RunService.RenderStepped:Wait()
		end
		pillar:Destroy()
	end)
	burst("glint", center + Vector3.new(0, 3.5, 0), Vector3.yAxis)
	sound("TreasureHunt", workspace.CurrentCamera.Focus.Position)
end

local function demolitionVisible(at)
	local x = math.floor((at.X + FogState.half) / FogState.tileSize) + 1
	local z = math.floor((at.Z + FogState.half) / FogState.tileSize) + 1
	local row = FogState.tiles and FogState.tiles[x]
	return row and FogState.visible[row[z]]
end

local function blastVisible(userId, at, radius)
	local viewer = Players.LocalPlayer
	if userId == viewer.UserId or demolitionVisible(at) then return true end
	local root = viewer.Character and viewer.Character:FindFirstChild("HumanoidRootPart")
	return viewer:GetAttribute("Role") == Config.Roles.Monster and root ~= nil
		and ((root.Position - at) * Vector3.new(1, 0, 1)).Magnitude <= radius
end

local function demolitionPose(character, at, duration, throwing)
	if not visible(character) then return end
	local hand = handOf(character)
	local arm = character:FindFirstChild("RightUpperArm")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (hand and arm and humanoid and root) then return end
	local target = anchoredPart("DemolitionHandTarget")
	local ik = Instance.new("IKControl")
	ik.Type, ik.ChainRoot, ik.EndEffector = Enum.IKControlType.Position, arm, hand
	ik.Target, ik.SmoothTime = target, 0.04
	ik.Parent = humanoid
	local started = os.clock()
	while os.clock() - started < duration and root.Parent and humanoid.Parent do
		local t = (os.clock() - started) / duration
		local direction = (at - root.Position) * Vector3.new(1, 0, 1)
		direction = direction.Magnitude > 0.1 and direction.Unit or root.CFrame.LookVector
		if throwing then
			local swing = math.sin(t * math.pi)
			target.Position = arm.Position + (root.CFrame.RightVector + Vector3.yAxis) * swing + direction * (4 * t - 1.5)
		else
			local height = math.clamp(at.Y - arm.Position.Y, -1.8, 0.1)
			target.Position = arm.Position + direction * (1.15 + 0.4 * math.sin(t * math.pi * 5)) + Vector3.yAxis * height
		end
		RunService.RenderStepped:Wait()
	end
	ik:Destroy()
	target:Destroy()
end

-- The detonation's warning, for as long as it lasts: a hazard ring (chevrons pointing out) turning
-- slowly over a faint fill, brightening and turning faster as the blast comes
local function detonationWarning(at, radius, color, duration)
	local center = Vector3.new(at.X, floorY() + 0.18, at.Z)
	local fill = FxKit.flat("DetonationFill", "warn_fill", folder)
	local edge = FxKit.flat("DetonationWarning", "chevron_ring", folder)
	FxKit.place(fill, center, radius)
	task.spawn(function()
		local t0 = os.clock()
		local turn = 0
		while edge.Parent do
			local dt = RunService.RenderStepped:Wait()
			local k = math.min(1, (os.clock() - t0) / math.max(duration, 0.05))
			if k >= 1 then break end
			turn += dt * (0.4 + 1.6 * k)
			local pulse = 0.5 + 0.5 * math.sin(os.clock() * (6 + 14 * k))
			FxKit.place(edge, center + Vector3.new(0, 0.03, 0), radius, nil, turn)
			FxKit.tint(edge, color, 1.5 + 0.8 * k + 0.3 * pulse, 0.1)
			FxKit.tint(fill, color, 1, 0.7 - 0.2 * k)
		end
		fill:Destroy()
		edge:Destroy()
	end)
end

-- Breach's charge on the wall for its fuse: a dark pad with a red dot that pulses once, then twice
-- (at the ability's pulses), each with a beep; the wall blowing is BreachBurst
local BREACH = Heroes.list.Demolitionist.abilities.Secondary
local BREACH_RED = Color3.fromRGB(255, 40, 30)
local function breachFuse(at, normal, duration)
	local pad = anchoredPart("BreachPad", Vector3.new(0.12, 1.1, 1.1))
	pad.Shape = Enum.PartType.Cylinder
	pad.CFrame = CFrame.lookAt(at, at + normal) * CFrame.Angles(0, math.rad(90), 0)   -- (its axis along the normal)
	pad.Color = Color3.fromRGB(40, 36, 38)
	pad.Material = Enum.Material.Metal
	pad.Transparency = 0
	local dot = anchoredPart("BreachDot", Vector3.one * 0.42)
	dot.Shape = Enum.PartType.Ball
	dot.Position = at + normal * 0.12
	dot.Color = BREACH_RED
	dot.Material = Enum.Material.Neon
	dot.Transparency = 0
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = BREACH_RED, 9, 0.6
	light.Parent = dot
	task.spawn(function()
		local rate = slow()
		local t0 = os.clock()
		local beeped = {}
		while dot.Parent do
			local t = (os.clock() - t0) / rate
			if t >= duration then break end
			local glow = 0
			for i, at in BREACH.pulses do
				if t >= at and not beeped[i] then
					beeped[i] = true
					sound("CountdownTick", dot.Position)
				end
				local k = (t - at) / 0.16
				if k >= 0 and k <= 1 then glow = math.max(glow, math.sin(k * math.pi)) end
			end
			dot.Size = Vector3.one * (0.42 + 0.5 * glow)
			light.Brightness = 0.6 + 5 * glow
			light.Range = 9 + 6 * glow
			RunService.RenderStepped:Wait()
		end
		dot:Destroy()
		pad:Destroy()
	end)
end

-- A blast's reach as it goes off: a ring running out to the radius
local function blastRing(at, radius, color, duration)
	FxKit.pulse(folder, Vector3.new(at.X, floorY() + 0.18, at.Z), radius * 0.3, radius, duration, color, 2)
end

local function demolitionDebris(at, size)
	burst("dust", at, Vector3.xAxis)
	burst("dust", at, -Vector3.xAxis)
	for _ = 1, 12 do
		local offset = (Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * size) * 0.8
		local rock = anchoredPart("WallDebris", Vector3.one * (0.3 + math.random() * 0.55))
		rock.Position = at + offset
		rock.Color = Color3.fromRGB(118, 107, 88)
		rock.Material = Enum.Material.Slate
		rock.Transparency = 0
		TweenService:Create(rock, TweenInfo.new(0.55, Enum.EasingStyle.Quad), {
			CFrame = CFrame.new(rock.Position + Vector3.new(math.random(-4, 4), -offset.Y - 2, math.random(-4, 4)))
				* CFrame.Angles(math.random(), math.random(), math.random()),
			Transparency = 1,
		}):Play()
		Debris:AddItem(rock, 0.6)
	end
end

fxEvent.OnClientEvent:Connect(function(kind, userId, a, b, c)
	local character = Characters.of(userId)
	if kind == "Whip" and character then
		task.spawn(whip, character, a, b)
	elseif kind == "Flourish" and character then
		task.spawn(flourish, character)
	elseif kind == "FlourishBroken" and character then
		flourishBroken[character] = true
	elseif kind == "TreasureHunt" then
		treasureHunt(character, a)
	elseif kind == "DemolitionPlant" and character and visible(character) then
		sound("EMPCharge", character:GetPivot().Position)
		task.spawn(demolitionPose, character, a, b, false)
	elseif kind == "BreachFuse" then
		if character and visible(character) then task.spawn(demolitionPose, character, a, 0.3, false) end
		if userId == Players.LocalPlayer.UserId or demolitionVisible(a) then breachFuse(a, b, c) end
	elseif kind == "DemolitionThrow" and character and visible(character) then
		task.spawn(demolitionPose, character, a, 0.25, true)
	elseif kind == "DetonationArmed" and (userId == Players.LocalPlayer.UserId or demolitionVisible(a)) then
		sound("Deflect", a)
	elseif kind == "DetonationWarning" and blastVisible(userId, a, b) then
		sound("EMPCharge", a)
		detonationWarning(a, b, Color3.fromRGB(255, 67, 47), c)
	elseif kind == "FlashBurst" and (Players.LocalPlayer:GetAttribute("Role") == Config.Roles.Survivor or demolitionVisible(a)) then
		sound("Deflect", a)
		burst("sparks", a, Vector3.xAxis)
		blastRing(a, b, Color3.fromRGB(208, 247, 255), 0.5)
	elseif (kind == "DetonationBurst" and blastVisible(userId, a, b))
		or (kind == "BreachBurst" and (userId == Players.LocalPlayer.UserId or demolitionVisible(a))) then
		sound("CrushSlam", a)
		if kind == "BreachBurst" then
			demolitionDebris(a, b)
		else
			burst("sparks", a, Vector3.xAxis)
			burst("dust", a, -Vector3.xAxis)
			blastRing(a, b, Color3.fromRGB(255, 153, 62), 0.55)
		end
	elseif kind == "Deflect" and character and visible(character) then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			burst("sparks", root.Position + Vector3.new(0, 1.5, 0), Vector3.yAxis)
			burst("glint", root.Position + Vector3.new(0, 2.5, 0), Vector3.yAxis)
			sound("Deflect", root.Position)
		end
	end
end)

---------------------------------------------------------------- survivor gear
local localPlayer = Players.LocalPlayer
local survivorGear = {}

local function removeGear(character, gear)
	Victims.setGear(character, nil)
	gear.props.destroy()
	if gear.nameplate then gear.nameplate.destroy() end
end

local function updateSurvivor(wanted, holder, character, displayName)
	local hero = Heroes.get(holder:GetAttribute("Hero"))
	local presentation = hero and survivorPresentations[hero.presentation]
	if not (character and character:IsDescendantOf(workspace) and presentation) then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	local hand = hero.presentation == "Raider" and handOf(character) or nil
	if hero.presentation == "Demolitionist" and not (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) then return end
	if not (humanoid and humanoid.Health > 0 and head) or (hero.presentation == "Raider" and not hand) then return end

	wanted[character] = true
	local gear = survivorGear[character]
	if gear and (gear.presentation ~= presentation or gear.head ~= head or gear.hand ~= hand) then
		removeGear(character, gear)
		gear = nil
	end
	if not gear then
		gear = {
			presentation = presentation,
			head = head,
			hand = hand,
			props = presentation.new(head, hand, character),
			nameplate = displayName and SurvivorNameplate.new(character, head, humanoid, displayName, presentation),
		}
		survivorGear[character] = gear
		Victims.setGear(character, gear.props.attachments)
	end
	local fog = character:GetAttribute("FogState")
	local ally = localPlayer:GetAttribute("Role") == Config.Roles.Survivor
	local show = (ally and fog ~= "hidden") or fog == "seen" or fog == "sensed"
	if not ally and (holder:GetAttribute("EncryptedUntil") or 0) > workspace:GetServerTimeNow() then
		show = false
	end
	gear.props.update(folder, show, currentWhip[character] ~= nil)
	if gear.nameplate then gear.nameplate.update(show) end
end

local function updateSurvivorGear()
	local wanted = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Role") == Config.Roles.Survivor then
			local displayName = nil
			if player ~= localPlayer then displayName = player.DisplayName end
			updateSurvivor(wanted, player, player.Character, displayName)
		end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do
		updateSurvivor(wanted, bot, bot, bot.Name .. " (bot)")
	end
	for character, gear in survivorGear do
		if not wanted[character] then
			removeGear(character, gear)
			survivorGear[character] = nil
		end
	end
end

---------------------------------------------------------------- pulled along the floor
-- Anyone being pulled ("PullAt" + "PullTime": on a player, a survivor bot's body, or a monster's
-- body) scrapes along with dust kicking up at their feet.
local dragging = {}   -- [thing] = { part, emitter, sound }
local heard = {}      -- [holder] = { at = its PullAt, clock = os.clock() when we first saw it }

local function pulledThings()
	local list = {}
	local clock = os.clock()
	-- timed from when we hear of a pull (they're short: by the server's clock a late one is over)
	local function check(holder, body)
		local at = holder:GetAttribute("PullAt")
		if not at then return end
		local h = heard[holder]
		if not h or h.at ~= at then
			h = { at = at, clock = clock }
			heard[holder] = h
		end
		if clock - h.clock < (holder:GetAttribute("PullTime") or 0) + 0.05 and body and visible(body) then
			list[holder] = body
		end
	end
	for holder in heard do
		if typeof(holder) == "Instance" and not holder.Parent then heard[holder] = nil end
	end
	-- monster bodies: an AI's carries its own pull; a monster player's pull is on the player, and
	-- their body (not their invisible character) is what you see
	local bodyOf = {}
	for _, model in CollectionService:GetTagged("Monster") do
		local owner = model:GetAttribute("OwnerUserId")
		if owner then bodyOf[owner] = model end
		if model:GetAttribute("VisibleToMe") ~= false then check(model, model) end
	end
	for _, player in Players:GetPlayers() do
		local body = bodyOf[player.UserId]
		if body then
			if body:GetAttribute("VisibleToMe") ~= false then check(player, body) end
		else
			check(player, player.Character)
		end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do check(bot, bot) end
	return list
end

RunService.RenderStepped:Connect(function()
	updateSurvivorGear()
	local want = pulledThings()
	for thing, d in dragging do
		if not want[thing] then
			d.emitter.Enabled = false
			if d.sound then d.sound:Stop() end
			Debris:AddItem(d.part, 1)
			dragging[thing] = nil
		end
	end
	for thing, body in want do
		local d = dragging[thing]
		if not d then
			local part = anchoredPart("Drag")
			local attachment = Instance.new("Attachment")
			attachment.Parent = part
			local e = Instance.new("ParticleEmitter")
			e.Texture = SMOKE
			e.Color = ColorSequence.new(Color3.fromRGB(150, 140, 120))
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 2) })
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
			e.Lifetime = NumberRange.new(0.4, 0.7)
			e.Speed = NumberRange.new(1, 3)
			e.SpreadAngle = Vector2.new(70, 70)
			e.Rate = 60
			e.Drag = 3
			e.Parent = attachment
			d = { part = part, emitter = e, sound = sound("DragScrape", nil, part) }
			dragging[thing] = d
		end
		local p = body:GetPivot().Position
		d.part.CFrame = CFrame.new(p.X, floorY() + 0.3, p.Z)
	end
end)

---------------------------------------------------------------- stunned
local stars = {}   -- [model] = { parts }

local function stunnedThings()
	local list = {}
	local now = workspace:GetServerTimeNow()
	for _, model in CollectionService:GetTagged("Monster") do
		if (model:GetAttribute("StunnedUntil") or 0) > now and model:GetAttribute("VisibleToMe") ~= false then
			list[model] = true
		end
	end
	-- survivors (the Minotaur's Crush): a player's is on the player, a bot's on its body
	local function survivor(holder, body)
		if body and body.Parent and (holder:GetAttribute("StunnedUntil") or 0) > now and body:GetAttribute("FogState") ~= "hidden" then
			list[body] = true
		end
	end
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("Role") == "Survivor" then survivor(other, other.Character) end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do survivor(bot, bot) end
	return list
end

RunService.RenderStepped:Connect(function()
	local want = stunnedThings()
	for model, parts in stars do
		if not want[model] or not model.Parent then
			for _, p in parts do p:Destroy() end
			stars[model] = nil
		end
	end
	local t = os.clock()
	for model in want do
		local parts = stars[model]
		if not parts then
			parts = {}
			for i = 1, 3 do
				local p = anchoredPart("Star", Vector3.one * 0.2)
				local _, image = FxKit.sprite(p, "star", 1.5, Color3.new(STAR.R * 1.3, STAR.G * 1.3, STAR.B * 1.3))
				parts[i] = p
				parts[i .. "image"] = image
			end
			stars[model] = parts
		end
		local cf, size = model:GetBoundingBox()
		local top = cf.Position + Vector3.new(0, size.Y / 2 + 0.8, 0)
		for i = 1, 3 do
			local a = t * 5 + i * (2 * math.pi / 3)
			parts[i].Position = top + Vector3.new(math.cos(a) * 1.6, math.sin(t * 7 + i) * 0.2, math.sin(a) * 1.6)
			parts[i .. "image"].Rotation = (t * 240 + i * 40) % 360      -- (each spinning as it goes round)
		end
	end
end)
