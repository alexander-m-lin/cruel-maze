-- WARDS on this computer (the Maze Master's floating eyes; see WardEyes on the server):
--   - each eye's lid stays still, facing the camera, and blinks now and then, sometimes twice
--     (swapping the lid's picture Open -> Half -> Shut and back); the fiery ball inside turns
--   - searching: the ball frantically scans the floor on the camera's side, jerking to a new spot
--     every half second or so with its slit pupil darting about on top (quick snaps, a constant
--     tremor), the slit wide open
--   - tracking: when a survivor you can see (not hidden by the fog) is within TRACK_RANGE, on the
--     camera's side of it (below it on screen) and in its line of sight, the slit narrows and the
--     ball follows them, and it stops blinking
--   - a disabled ward (Kai's EMP) stares dead ahead, burnt down to embers, lid half shut
--   - for the monster side: while a survivor is destroying one, a purple ring pulses out from it
--     every half second, drawn over the fog and walls (like MonsterPing), so you know where
-- Whether you can see a ward at all is FogOfWar's job.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local FxKit = require(script.Parent:WaitForChild("FxKit"))
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local match = ReplicatedStorage:WaitForChild("Match")

local BOB_HEIGHT = 0.3       -- studs up and down
local BOB_TIME = 1.6         -- seconds per bob
local LOOK_EVERY = 0.55      -- seconds (roughly) between the ball jerking to a new spot on the floor
local LOOK_SPEED = 16        -- how quickly it turns to look (higher = snappier)
local LOOK_RANGE = 30        -- degrees: the furthest it looks away from facing the camera, sideways
local LOOK_DOWN_MIN = 0      -- degrees it looks down at the floor: the least
local LOOK_DOWN_MAX = 12     -- and the most (with GLANCE_DOWN: keep the slit inside the lid's opening)
local GLANCE_EVERY = 0.16    -- seconds (roughly) between the slit darting to a new spot on the ball
local GLANCE_SPEED = 40      -- how quickly it snaps there
local GLANCE_YAW = 16        -- degrees: how far round the ball it darts, sideways
local GLANCE_UP = 5          -- and up
local GLANCE_DOWN = 8        -- and down
local TREMOR = 2.5           -- degrees of shaking, all the time
local BLINK_EVERY = 3        -- seconds (roughly) between blinks
local BLINK_TIME = 0.16      -- seconds a blink takes, shut and open again
local TRACK_RANGE = 24       -- studs (across the floor): how near a survivor must be to be followed
local TRACK_KEEP = 4         -- studs further it keeps following one it already has
local TRACK_EVERY = 0.1      -- seconds between looking for a survivor to follow
local TRACK_SPEED = 20       -- how quickly the ball turns to follow
local TRACK_YAW = 60         -- degrees: the furthest it turns sideways (from facing the camera) to follow
local TRACK_DOWN = 30        -- and down (the lid's opening is only so tall)

-- the camera's way (it's fixed): turning the eye by CAM_YAW faces it at the camera
local CAM_YAW = math.atan2(-Config.CAMERA_DIRECTION.X, -Config.CAMERA_DIRECTION.Z)
local TOWARD_CAMERA = Vector3.new(Config.CAMERA_DIRECTION.X, 0, Config.CAMERA_DIRECTION.Z).Unit   -- across the floor
local PING_EVERY = 0.5       -- seconds between pulses while a ward is being destroyed
local PING_LIFETIME = 1.2
local PING_RADIUS = 14       -- studs the pulse spreads to
local PURPLE = Color3.fromRGB(190, 90, 255)

---------------------------------------------------------------- the eyes
local eyes = {}   -- [model] = { base, ball, lid, yaw/pitch (the ball's look), target, ... }
local FLIP = CFrame.Angles(0, math.pi, 0)   -- the ball and lid meshes face their pictures' front at +Z (see WardEyes)

local function wrap(a)   -- an angle to -pi..pi
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- each part's pictures are attributes on it (set by WardEyes)
local function preload(part, names)
	local ids = {}
	for _, k in names do table.insert(ids, part:GetAttribute(k)) end
	task.spawn(ContentProvider.PreloadAsync, ContentProvider, ids)   -- so swapping pictures doesn't flicker
end

local function setPicture(part, name)
	if part and part:GetAttribute("Showing") ~= name then
		part:SetAttribute("Showing", name)
		part.TextureID = part:GetAttribute(name)
	end
end

-- survivors this computer can see: player characters and bots, not hidden by the fog
local function visibleSurvivors()
	local list = {}
	for _, other in Players:GetPlayers() do
		local c = other.Character
		if c and other:GetAttribute("Role") == Config.Roles.Survivor then table.insert(list, c) end
	end
	for _, bot in CollectionService:GetTagged("SurvivorBot") do table.insert(list, bot) end
	local out = {}
	for _, model in list do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and model:GetAttribute("FogState") ~= "hidden" then table.insert(out, { model = model, root = root }) end
	end
	return out
end

-- the nearest survivor this ward should follow (or nil): near, on the camera's side, in sight
local function findTarget(model, e, eyePos, survivors)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local best, bestDist
	for _, s in survivors do
		local offset = s.root.Position - e.base
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local range = TRACK_RANGE + (s.model == e.target and TRACK_KEEP or 0)
		if flat.Magnitude > range or flat:Dot(TOWARD_CAMERA) <= 0 then continue end
		if bestDist and flat.Magnitude >= bestDist then continue end
		local exclude = { model, s.model }
		for _, o in survivors do table.insert(exclude, o.model) end
		rayParams.FilterDescendantsInstances = exclude
		if workspace:Raycast(eyePos, s.root.Position - eyePos, rayParams) then continue end   -- a wall (or door) between
		best, bestDist = s.model, flat.Magnitude
	end
	return best
end

local nextTrack = 0
RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	local survivors
	local tracking = t >= nextTrack
	if tracking then
		nextTrack = t + TRACK_EVERY
		survivors = visibleSurvivors()
	end
	for _, model in CollectionService:GetTagged("WardEye") do
		local eye = model:FindFirstChild("Eye")
		if not eye then continue end
		local e = eyes[model]
		if not e then
			e = { base = eye.Position, yaw = CAM_YAW, pitch = 0, wantYaw = CAM_YAW, wantPitch = 0, nextLook = t,
				phase = math.random() * 10, gx = 0, gy = 0, wantGx = 0, wantGy = 0, nextGlance = t,
				blinkAt = t + math.random() * BLINK_EVERY, blinkTwice = false }
			e.ball = model:FindFirstChild("Ball")
			e.lid = model:FindFirstChild("Lid")
			if e.ball then preload(e.ball, { "Narrow", "Wide", "Dead" }) end
			if e.lid then preload(e.lid, { "Open", "Half", "Shut" }) end
			e.halo = model:FindFirstChild("Halo")
			e.haloTurn = e.halo and e.halo.CFrame.Rotation
			e.haloRing = e.halo and e.halo:FindFirstChildOfClass("Decal")
			e.haloSeen = e.haloRing and e.haloRing.Transparency
			eyes[model] = e
			model.Destroying:Once(function() eyes[model] = nil end)
		end
		local lift = math.sin((t / BOB_TIME) * 2 * math.pi + e.phase) * BOB_HEIGHT
		local center = e.base + Vector3.new(0, lift, 0)
		local dead = (model:GetAttribute("DisabledUntil") or 0) > workspace:GetServerTimeNow()

		-- who to follow (checked a few times a second)
		if tracking then e.target = not dead and findTarget(model, e, center, survivors) or nil end
		local root = e.target and e.target.Parent and e.target:FindFirstChild("HumanoidRootPart")
		if not root then e.target = nil end

		-- where the ball looks
		local speed = LOOK_SPEED
		if dead then
			e.wantYaw, e.wantPitch = CAM_YAW, 0
		elseif root then
			local to = root.Position - center
			local yaw = math.atan2(-to.X, -to.Z)
			local off = math.clamp(wrap(yaw - CAM_YAW), -math.rad(TRACK_YAW), math.rad(TRACK_YAW))
			e.wantYaw = CAM_YAW + off
			e.wantPitch = math.clamp(math.atan2(to.Y, Vector3.new(to.X, 0, to.Z).Magnitude), -math.rad(TRACK_DOWN), math.rad(5))
			speed = TRACK_SPEED
		elseif t >= e.nextLook then
			-- searching: a new spot on the floor, well away from the last, never far from the camera
			local off = wrap(e.yaw - CAM_YAW)
			local want
			repeat
				want = (math.random() * 2 - 1) * math.rad(LOOK_RANGE)
			until math.abs(want - off) > math.rad(LOOK_RANGE) * 0.5
			e.wantYaw = CAM_YAW + want
			e.wantPitch = -math.rad(LOOK_DOWN_MIN + (LOOK_DOWN_MAX - LOOK_DOWN_MIN) * math.random())
			e.nextLook = t + LOOK_EVERY * (0.4 + 1.2 * math.random())
		end
		-- the slit darting about on top (only while searching)
		if t >= e.nextGlance then
			if dead or root then
				e.wantGx, e.wantGy = 0, 0
			else
				e.wantGx = (math.random() * 2 - 1) * math.rad(GLANCE_YAW)
				e.wantGy = math.rad(-GLANCE_DOWN + (GLANCE_DOWN + GLANCE_UP) * math.random())
			end
			e.nextGlance = t + GLANCE_EVERY * (0.3 + 1.4 * math.random())
		end
		local turn = math.min(1, dt * speed)
		e.yaw += wrap(e.wantYaw - e.yaw) * turn
		e.pitch += (e.wantPitch - e.pitch) * turn
		local snap = math.min(1, dt * GLANCE_SPEED)
		e.gx += (e.wantGx - e.gx) * snap
		e.gy += (e.wantGy - e.gy) * snap
		local shake = dead and 0 or math.rad(TREMOR) * (root and 0.5 or 1)
		local look = CFrame.new(center) * CFrame.Angles(0, e.yaw + e.gx + (math.random() - 0.5) * shake, 0)
			* CFrame.Angles(e.pitch + e.gy + (math.random() - 0.5) * shake, 0, 0)
		if e.ball then e.ball.CFrame = look * FLIP end
		if e.lid then e.lid.CFrame = CFrame.new(center) * CFrame.Angles(0, CAM_YAW, 0) * FLIP end   -- the lid: still
		eye.CFrame = CFrame.new(center)
		if e.halo then
			e.halo.CFrame = CFrame.new(center) * e.haloTurn
			e.haloRing.Transparency = dead and 0.8 or e.haloSeen   -- dimmed while disabled
		end

		-- the slit: narrow while following someone, wide otherwise (burnt down while disabled)
		setPicture(e.ball, dead and "Dead" or root and "Narrow" or "Wide")

		-- blinking (not while following someone): shut = 0 (open) .. 1 (shut); quick down, quick up
		if root then
			e.blinkAt = math.max(e.blinkAt, t + 0.5)    -- (and not straight after, either)
		elseif t >= e.blinkAt + BLINK_TIME then
			if e.blinkTwice then
				e.blinkAt, e.blinkTwice = t + 0.08, false
			else
				e.blinkAt = t + BLINK_EVERY * (0.4 + 1.2 * math.random())
				e.blinkTwice = math.random() < 0.3
			end
		end
		local shut = 0
		if not root and t >= e.blinkAt then shut = math.sin((t - e.blinkAt) / BLINK_TIME * math.pi) end
		local state = shut > 0.7 and "Shut" or shut > 0.25 and "Half" or "Open"
		if dead then state = "Half" end   -- a dead (EMP'd) ward's lid droops
		setPicture(e.lid, state)
	end
end)

---------------------------------------------------------------- the alarm (monster side)
local screen = Instance.new("ScreenGui")
screen.Name = "WardAlarms"
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.Parent = player:WaitForChild("PlayerGui")

local function pulse(center)
	local ring = FxKit.screenRing(screen, "pulse_ring", PURPLE)
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - start) / PING_LIFETIME
		if k >= 1 then
			conn:Disconnect()
			ring:Destroy()
			return
		end
		local eased = 1 - (1 - k) ^ 2
		FxKit.screenPlace(ring, camera, center, 1 + (PING_RADIUS - 1) * eased)
		ring.ImageTransparency = 0.1 + 0.9 * eased
	end)
end

local function onMonsterSide()
	local role = player:GetAttribute("Role")
	return role == Config.Roles.Monster or role == Config.Roles.MazeMaster
end

while true do
	task.wait(PING_EVERY)
	local folder = match:FindFirstChild("WardEyes")
	if folder and onMonsterSide() then
		for _, info in folder:GetChildren() do
			if info:GetAttribute("CollectSince") then
				local c = info:GetAttribute("Center")
				pulse(c + Vector3.new(0, 0.1, 0))
			end
		end
	end
end
