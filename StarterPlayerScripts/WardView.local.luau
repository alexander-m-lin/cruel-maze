-- WARDS on this computer (the Maze Master's floating eyes; see WardEyes on the server):
--   - each eye frantically scans the floor: it jerks round to look down at a new spot every half
--     second or so (always on the camera's side, within LOOK_RANGE of facing it, so its pupil stays
--     in view), while the fiery ball darts its slit pupil about on top of that (quick snaps, mostly
--     downward, a constant tremor), the slit snaps wider and narrower (swapping the ball's picture
--     between its Narrow/Mid/Wide ones), and its lid blinks now and then, sometimes twice (swapping
--     the lid's picture Open -> Half -> Shut and back)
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
local LOOK_EVERY = 0.55      -- seconds (roughly) between the whole eye jerking to a new direction
local LOOK_SPEED = 16        -- how quickly it turns to look (higher = snappier)
local LOOK_RANGE = 25        -- degrees: the furthest it turns away from facing the camera, sideways
local LOOK_DOWN_MIN = -14    -- degrees it looks down at the floor: the least (below 0: up, toward the camera)
local LOOK_DOWN_MAX = 4      -- and the most (much more and the camera, above, sees the pupil slide off the front)
local GLANCE_EVERY = 0.16    -- seconds (roughly) between the iris darting to a new spot on the ball
local GLANCE_SPEED = 40      -- how quickly the iris snaps there
local GLANCE_YAW = 16        -- degrees: how far round the ball the iris darts, sideways
local GLANCE_UP = 5          -- and up
local GLANCE_DOWN = 10       -- and down
local TREMOR = 2.5           -- degrees of shaking, all the time
local DILATE_EVERY = 0.35   -- seconds (roughly) between the slit snapping wider or narrower
local BLINK_EVERY = 3        -- seconds (roughly) between blinks
local BLINK_TIME = 0.16      -- seconds a blink takes, shut and open again

-- the camera's way (it's fixed): turning the eye by CAM_YAW faces it at the camera
local CAM_YAW = math.atan2(-Config.CAMERA_DIRECTION.X, -Config.CAMERA_DIRECTION.Z)
local PING_EVERY = 0.5       -- seconds between pulses while a ward is being destroyed
local PING_LIFETIME = 1.2
local PING_RADIUS = 14       -- studs the pulse spreads to
local PURPLE = Color3.fromRGB(190, 90, 255)

---------------------------------------------------------------- the eyes
local eyes = {}   -- [model] = { base, parts = { {part, offset, gazes} }, yaw, wantYaw, nextLook, phase, gaze..., pupil }

local GAZING = { Ball = true }   -- the gaze: the fiery ball turns on top of the eye's look (its pupil is painted on)
local WIDTHS = { "Narrow", "Mid", "Wide" }
local LID_STATES = { "Open", "Half", "Shut" }

local function wrap(a)   -- an angle to -pi..pi
	return (a + math.pi) % (2 * math.pi) - math.pi
end

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	for _, model in CollectionService:GetTagged("WardEye") do
		local eye = model:FindFirstChild("Eye")
		if not eye then continue end
		local e = eyes[model]
		if not e then
			e = { base = eye.Position, parts = {}, yaw = CAM_YAW, pitch = 0, wantPitch = 0, nextLook = t, phase = math.random() * 10,
				gx = 0, gy = 0, wantGx = 0, wantGy = 0, nextGlance = t,
				blinkAt = t + math.random() * BLINK_EVERY, blinkTwice = false }
			e.wantYaw = e.yaw
			for _, part in model:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(e.parts, { part, eye.CFrame:Inverse() * part.CFrame, GAZING[part.Name] })
				end
			end
			local ball = model:FindFirstChild("Ball")
			local mesh = ball and ball:FindFirstChildOfClass("SpecialMesh")
			if mesh and mesh:GetAttribute("Mid") then
				e.slit, e.width, e.nextDilate = mesh, "Mid", t
				local ids = {}
				for _, w in WIDTHS do table.insert(ids, mesh:GetAttribute(w)) end
				task.spawn(ContentProvider.PreloadAsync, ContentProvider, ids)   -- so swapping doesn't flicker
			end
			local lid = model:FindFirstChild("Lid")
			local lidMesh = lid and lid:FindFirstChildOfClass("SpecialMesh")
			if lidMesh and lidMesh:GetAttribute("Open") then
				e.lid, e.lidState = lidMesh, "Open"
				local ids = {}
				for _, k in LID_STATES do table.insert(ids, lidMesh:GetAttribute(k)) end
				task.spawn(ContentProvider.PreloadAsync, ContentProvider, ids)
			end
			eyes[model] = e
			model.Destroying:Once(function() eyes[model] = nil end)
		end
		-- a disabled ward (Kai's EMP) stares dead ahead, still
		local dead = (model:GetAttribute("DisabledUntil") or 0) > workspace:GetServerTimeNow()
		if t >= e.nextLook and not dead then
			-- a new direction, well away from the last, but never far from the camera
			local off = wrap(e.yaw - CAM_YAW)
			local want
			repeat
				want = (math.random() * 2 - 1) * math.rad(LOOK_RANGE)
			until math.abs(want - off) > math.rad(LOOK_RANGE) * 0.5
			e.wantYaw = CAM_YAW + want
			e.wantPitch = -math.rad(LOOK_DOWN_MIN + (LOOK_DOWN_MAX - LOOK_DOWN_MIN) * math.random())
			e.nextLook = t + LOOK_EVERY * (0.4 + 1.2 * math.random())
		end
		if t >= e.nextGlance then
			if dead then
				e.wantGx, e.wantGy = 0, 0
			else
				e.wantGx = (math.random() * 2 - 1) * math.rad(GLANCE_YAW)
				e.wantGy = math.rad(-GLANCE_DOWN + (GLANCE_DOWN + GLANCE_UP) * math.random())
			end
			e.nextGlance = t + GLANCE_EVERY * (0.3 + 1.4 * math.random())
		end
		local turn = math.min(1, dt * LOOK_SPEED)
		e.yaw += wrap(e.wantYaw - e.yaw) * turn
		e.pitch += (e.wantPitch - e.pitch) * turn
		local snap = math.min(1, dt * GLANCE_SPEED)
		e.gx += (e.wantGx - e.gx) * snap
		e.gy += (e.wantGy - e.gy) * snap
		local shake = dead and 0 or math.rad(TREMOR)
		local gaze = CFrame.Angles(e.gy + (math.random() - 0.5) * shake, e.gx + (math.random() - 0.5) * shake, 0)
		local lift = math.sin((t / BOB_TIME) * 2 * math.pi + e.phase) * BOB_HEIGHT
		local tilt = e.pitch + math.sin(t * 1.3 + e.phase) * math.rad(3)   -- down at the floor, wavering a little
		local cf = CFrame.new(e.base + Vector3.new(0, lift, 0)) * CFrame.Angles(0, e.yaw, 0) * CFrame.Angles(tilt, 0, 0)
		-- blinking: shut = 0 (open) .. 1 (shut); quick down, quick up
		if t >= e.blinkAt + BLINK_TIME then
			if e.blinkTwice then
				e.blinkAt, e.blinkTwice = t + 0.08, false
			else
				e.blinkAt = t + BLINK_EVERY * (0.4 + 1.2 * math.random())
				e.blinkTwice = math.random() < 0.3
			end
		end
		local shut = 0
		if t >= e.blinkAt then shut = math.sin((t - e.blinkAt) / BLINK_TIME * math.pi) end
		local state = shut > 0.7 and "Shut" or shut > 0.25 and "Half" or "Open"
		if dead and state == "Open" then state = "Half" end   -- a dead (EMP'd) ward's lid droops
		if e.lid and state ~= e.lidState then
			e.lidState = state
			e.lid.TextureId = e.lid:GetAttribute(state)
		end
		for _, p in e.parts do
			local part, offset = p[1], p[2]
			part.CFrame = p[3] and cf * gaze * offset or cf * offset
		end
		if e.slit and (t >= e.nextDilate or dead) then
			local want = "Wide"
			if not dead then
				repeat want = WIDTHS[math.random(#WIDTHS)] until want ~= e.width
			end
			if want ~= e.width then
				e.width = want
				e.slit.TextureId = e.slit:GetAttribute(want)
			end
			e.nextDilate = t + DILATE_EVERY * (0.4 + 1.2 * math.random())
		end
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
