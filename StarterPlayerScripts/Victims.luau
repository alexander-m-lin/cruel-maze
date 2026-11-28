-- Helpers for drawing a monster's victim on players' computers (MonsterAnimate, HeroVisuals):
-- hiding their body, finding its joints, making it struggle, and turning a copy of it into a limp
-- body that drops to the floor. Everything here exists only on this computer.
--
--   Victims.hide(character, hidden)          -- hide (or show again) a body
--   Victims.joints(character)                -- its limb joints by name (for flail / limp)
--   Victims.flail(joints, k, power)          -- thrash (k: seconds, for the rhythm; power 0..1)
--   Victims.limp(joints, amount, faceUp)     -- hang limp (amount 0..1); faceUp: held lying on
--                                             -- their back, so arms, legs and head droop that way
--   Victims.corpse(character, copy, lifetime) -- `copy` (a clone made earlier) takes the body's
--                                             -- place, posed the same, and falls loose; it fades
--                                             -- after `lifetime` seconds
--   Victims.tear(character, copy, side, speed, lifetime) -- `copy` takes the body's place, torn at
--                                             -- the waist: the top half thrown along `side`, the
--                                             -- legs the other way, every limb coming loose
--   Victims.shatter(character, copy, back, speed, lifetime) -- `copy` takes the body's place, broken
--                                             -- into pieces: every one flies off on its own, mostly
--                                             -- along `back` and out to the sides

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

local Victims = {}
local gearByCharacter = {}

-- Presentations register each prop with the body part and local offset it follows.
function Victims.setGear(character, attachments)
	gearByCharacter[character] = attachments
end

function Victims.hide(character, hidden)
	if hidden == nil then hidden = true end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = hidden and 1 or 0 end
	end
end

-- The victim's limb joints (classic Motor6Ds or newer AnimationConstraints), by name
local FLAIL_JOINTS = { "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "LeftHip", "RightHip",
	"LeftKnee", "RightKnee", "Neck" }
function Victims.joints(character)
	local found = {}
	for _, d in character:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and table.find(FLAIL_JOINTS, d.Name) then
			found[d.Name] = d
		end
	end
	return found
end

-- Struggling: arms and legs thrash, each on its own rhythm, and the head shakes side to side
function Victims.flail(j, k, power)
	local function set(name, cf) if j[name] then j[name].Transform = cf end end
	local function wave(speed, phase) return math.sin(k * speed + phase) end
	-- arms: windmilling forward and back, flung out to the sides, elbows bending
	set("LeftShoulder", CFrame.Angles(wave(13, 0) * 1.3 * power, 0, -(0.5 + wave(9, 1) * 0.5) * power))
	set("RightShoulder", CFrame.Angles(wave(14, 2.1) * 1.3 * power, 0, (0.5 + wave(10, 0.4) * 0.5) * power))
	set("LeftElbow", CFrame.Angles((0.7 + wave(17, 0.5) * 0.6) * power, 0, 0))
	set("RightElbow", CFrame.Angles((0.7 + wave(16, 2.7) * 0.6) * power, 0, 0))
	-- legs: kicking, out of step with each other
	set("LeftHip", CFrame.Angles(wave(15, 0) * 1.0 * power, 0, -0.2 * power))
	set("RightHip", CFrame.Angles(wave(15, math.pi) * 1.0 * power, 0, 0.2 * power))
	set("LeftKnee", CFrame.Angles(-(0.6 + wave(15, 0.8) * 0.6) * power, 0, 0))
	set("RightKnee", CFrame.Angles(-(0.6 + wave(15, math.pi + 0.8) * 0.6) * power, 0, 0))
	-- head: shaking side to side
	set("Neck", CFrame.Angles(0, wave(22, 0) * 0.7 * power, 0))
end

-- Hanging limp. Upright: arms dangle a little out, knees slightly bent, head lolling forward.
-- Lying on their back (faceUp): everything droops toward the floor behind them - arms swung back
-- and out, thighs sagging, knees bent, head hanging back.
-- (Joint angles: about X swings a limb forward (+) or back (-); a knee bends with -.)
function Victims.limp(j, amount, faceUp)
	local function set(name, cf) if j[name] then j[name].Transform = j[name].Transform:Lerp(cf, amount) end end
	if faceUp then
		set("LeftShoulder", CFrame.Angles(-1.1, 0, -0.45))
		set("RightShoulder", CFrame.Angles(-1.0, 0, 0.5))
		set("LeftElbow", CFrame.Angles(0.35, 0, 0))
		set("RightElbow", CFrame.Angles(0.25, 0, 0))
		set("LeftHip", CFrame.Angles(-0.5, 0, -0.1))
		set("RightHip", CFrame.Angles(-0.35, 0, 0.12))
		set("LeftKnee", CFrame.Angles(-1.0, 0, 0))
		set("RightKnee", CFrame.Angles(-0.8, 0, 0))
		set("Neck", CFrame.Angles(-0.9, 0.25, 0.1))
		return
	end
	set("LeftShoulder", CFrame.Angles(0.15, 0, -0.12))
	set("RightShoulder", CFrame.Angles(0.1, 0, 0.12))
	set("LeftElbow", CFrame.Angles(0.25, 0, 0))
	set("RightElbow", CFrame.Angles(0.3, 0, 0))
	set("LeftHip", CFrame.Angles(0.1, 0, 0))
	set("RightHip", CFrame.Angles(0.05, 0, 0))
	set("LeftKnee", CFrame.Angles(-0.3, 0, 0))
	set("RightKnee", CFrame.Angles(-0.25, 0, 0))
	set("Neck", CFrame.Angles(-0.6, 0.2, 0.15))
end

-- Match parts within their own parent, so accessories with identically named Handles
-- each keep their own pose and the joints that Roblox cloned with them.
local function poseCopy(character, copy)
	local counterparts = {}
	local function matchChildren(original, clone)
		local originals = {}
		for _, child in original:GetChildren() do
			if not child.Archivable then continue end
			local key = child.ClassName .. ":" .. child.Name
			local group = originals[key] or {}
			table.insert(group, child)
			originals[key] = group
		end
		local matched = {}
		for _, child in clone:GetChildren() do
			local key = child.ClassName .. ":" .. child.Name
			local index = (matched[key] or 0) + 1
			matched[key] = index
			local source = originals[key] and originals[key][index]
			if not source then continue end
			if child:IsA("BasePart") then
				child.CFrame = source.CFrame
				child.LocalTransparencyModifier = 0
				counterparts[source] = child
			elseif child:IsA("Decal") then
				child.LocalTransparencyModifier = 0
			end
			matchChildren(source, child)
		end
	end
	matchChildren(character, copy)

	for _, attachment in gearByCharacter[character] or {} do
		local anchor = counterparts[attachment.anchor]
		if not anchor then continue end
		local prop = attachment.model:Clone()
		prop:PivotTo(anchor.CFrame * (attachment.offset and attachment.offset() or CFrame.identity))
		local accessory = Instance.new("Accessory")
		accessory.Name = prop.Name
		prop.Parent = accessory
		for _, part in prop:GetDescendants() do
			if not part:IsA("BasePart") then continue end
			part.Massless = true
			part.Anchored = false
			part.CanCollide = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = anchor, part
			weld.Parent = part
		end
		accessory.Parent = copy
	end
end

-- THE BODY: the copy is posed exactly like the victim, its joints swapped for loose ball-and-socket
-- joints (so it stays in one piece but flops), and dropped. The Humanoid stays (it's what shows
-- their clothes), but it stops arms and legs colliding, so each piece gets an invisible solid box
-- of its own, welded on. The boxes only collide with the world, not each other (they'd shove each
-- other apart and the body would jitter and hold its shape).
function Victims.corpse(character, copy, lifetime)
	poseCopy(character, copy)
	for _, d in copy:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("IKControl") or d:IsA("Sound")
			or d:IsA("BallSocketConstraint") or d:IsA("HingeConstraint") then
			d:Destroy()
		end
	end
	local copyRoot = copy:FindFirstChild("HumanoidRootPart")
	local sockets = {}
	for _, d in copy:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
			local p0 = d:IsA("Motor6D") and d.Part0 or (d.Attachment0 and d.Attachment0.Parent)
			local p1 = d:IsA("Motor6D") and d.Part1 or (d.Attachment1 and d.Attachment1.Parent)
			if p0 and p1 and p0 ~= copyRoot and p1 ~= copyRoot then
				local a0, a1
				if d:IsA("AnimationConstraint") then
					a0, a1 = d.Attachment0, d.Attachment1
				else
					a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
					a0.CFrame, a1.CFrame = d.C0, d.C1
					a0.Parent, a1.Parent = p0, p1
				end
				local socket = Instance.new("BallSocketConstraint")
				socket.Attachment0, socket.Attachment1 = a0, a1
				socket.LimitsEnabled = true
				socket.UpperAngle = 75
				socket.TwistLimitsEnabled = true
				socket.TwistLowerAngle, socket.TwistUpperAngle = -45, 45
				socket.Parent = p0
				table.insert(sockets, { p0, p1 })
			end
			d:Destroy()
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.EvaluateStateMachine = false
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.PlatformStand = true
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	if copyRoot then copyRoot:Destroy() end

	local boxes, parts = {}, {}
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanQuery, part.CanTouch = false, false
			part.CanCollide = false
			table.insert(parts, part)
			if part:FindFirstAncestorOfClass("Accessory") then continue end   -- hats stay welded to the head
			local box = Instance.new("Part")
			box.Name = "Collider"
			box.Size, box.CFrame = part.Size * 0.85, part.CFrame
			box.Transparency = 1
			box.CanQuery, box.CanTouch = false, false
			box.CastShadow = false
			box.Massless = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = part, box
			weld.Parent = box
			box.Parent = part
			boxes[part] = box
		end
	end
	local boxList = {}
	for _, box in boxes do table.insert(boxList, box) end
	for i = 1, #boxList do
		for k = i + 1, #boxList do
			local nc = Instance.new("NoCollisionConstraint")
			nc.Part0, nc.Part1 = boxList[i], boxList[k]
			nc.Parent = boxList[i]
		end
	end
	copy.Name = "Corpse"
	copy.Parent = workspace
	Victims.hide(character)
	-- dropped: each piece starts a little differently, so it flops rather than landing as one
	for _, part in parts do
		if part:FindFirstAncestorOfClass("Accessory") then continue end
		part.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 2, -2 - math.random() * 2, (math.random() - 0.5) * 2)
		part.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 4
	end

	-- after `lifetime`: fade out over a second, then gone
	task.delay(lifetime, function()
		if not copy.Parent then return end
		local started = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - started) / 1, 0, 1)
			for _, part in parts do
				if part.Parent then part.LocalTransparencyModifier = t end
			end
			for _, d in copy:GetDescendants() do
				if d:IsA("Decal") then d.LocalTransparencyModifier = t end
			end
			if t >= 1 then
				connection:Disconnect()
				copy:Destroy()
			end
		end)
	end)
	Debris:AddItem(copy, lifetime + 3)
	return copy
end

-- Swap the body for a copy posed exactly the same, every joint undone (only the welds that hold
-- accessories on stay), and let each piece fly: `velocityOf(part)` -> its velocity. Gone after `lifetime`.
local function breakApart(character, copy, lifetime, velocityOf, spin)
	poseCopy(character, copy)
	for _, d in copy:GetDescendants() do
		-- Body joints come in two kinds: classic Motor6Ds, or (newer avatars) AnimationConstraints
		-- with BallSocketConstraints for ragdolling. Undo them all; only the welds that hold
		-- accessories on (hats, hair) stay.
		local joint = d:IsA("Motor6D") or d:IsA("AnimationConstraint") or d:IsA("BallSocketConstraint")
			or d:IsA("HingeConstraint")
		if joint or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("IKControl") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")   -- kept: it's what shows their clothes
	if humanoid then
		humanoid.EvaluateStateMachine = false
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local copyRoot = copy:FindFirstChild("HumanoidRootPart")
	if copyRoot then copyRoot:Destroy() end

	local parts = {}
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery, part.CanTouch = false, false
			part.CanCollide = part:FindFirstAncestorOfClass("Accessory") == nil
			table.insert(parts, part)
		end
	end
	copy.Name = "Remains"
	copy.Parent = workspace
	Victims.hide(character)
	for _, part in parts do
		part.Anchored = false
		if part:FindFirstAncestorOfClass("Accessory") then continue end   -- hats stay welded to the head
		-- The Humanoid keeps arms and legs from colliding (even in a copy), so they'd fall through
		-- the floor: give each piece an invisible solid box of its own size, welded on
		local box = Instance.new("Part")
		box.Name = "Collider"
		box.Size, box.CFrame = part.Size, part.CFrame
		box.Transparency = 1
		box.CanQuery, box.CanTouch = false, false
		box.CastShadow = false
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = part, box
		weld.Parent = box
		box.Parent = part
		part.AssemblyLinearVelocity = velocityOf(part)
		part.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * spin
	end
	Debris:AddItem(copy, lifetime)
	return copy
end

-- TORN IN TWO: split at the waist, the halves thrown apart (top half along `side`, legs the other
-- way) at about `speed` studs a second, the limbs drifting apart from each other as they fly.
local UPPER_BODY = { Head = true, UpperTorso = true, LeftUpperArm = true, LeftLowerArm = true,
	LeftHand = true, RightUpperArm = true, RightLowerArm = true, RightHand = true,
	Torso = true, ["Left Arm"] = true, ["Right Arm"] = true }   -- (R6 names too)
function Victims.tear(character, copy, side, speed, lifetime)
	return breakApart(character, copy, lifetime, function(part)
		local away = UPPER_BODY[part.Name] and side or -side
		local scatter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14
		return away * speed * (0.8 + math.random() * 0.5) + scatter + Vector3.new(0, 8 + math.random() * 10, 0)
	end, 25)
end

-- BROKEN INTO PIECES (smashed into a wall): every piece flies off on its own way, mostly along
-- `back` (flat: away from the wall) and fanned out to either side, up and tumbling, at about `speed`.
function Victims.shatter(character, copy, back, speed, lifetime)
	back = (back * Vector3.new(1, 0, 1)).Magnitude > 0.01 and (back * Vector3.new(1, 0, 1)).Unit or Vector3.xAxis
	local aside = Vector3.new(-back.Z, 0, back.X)
	return breakApart(character, copy, lifetime, function()
		local fan = (math.random() * 2 - 1) * 1.4                 -- (up to about 55 degrees either side)
		local way = (back + aside * fan).Unit
		return way * speed * (0.5 + math.random() * 0.7) + Vector3.new(0, 10 + math.random() * 16, 0)
	end, 35)
end

return Victims
