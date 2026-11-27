-- WARDS on this computer (the Maze Master's floating eyes; see WardEyes on the server):
--   - each eye bobs and turns restlessly, jerking round to a new direction every half second or so,
--     while its iris and pupil dart frantically about the ball on their own (quick snaps, a constant
--     tremor) and the pupil keeps dilating and shrinking
--   - for the monster side: while a survivor is destroying one, a purple ring pulses out from it
--     every half second, drawn over the fog and walls (like MonsterPing), so you know where
-- Whether you can see a ward at all is FogOfWar's job.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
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
local GLANCE_EVERY = 0.16    -- seconds (roughly) between the iris darting to a new spot on the ball
local GLANCE_SPEED = 40      -- how quickly the iris snaps there
local GLANCE_YAW = 32        -- degrees: how far round the ball the iris darts, sideways
local GLANCE_PITCH = 22      -- and up and down
local TREMOR = 2.5           -- degrees of shaking, all the time
local DILATE = 0.3           -- the pupil swells and shrinks by this much (x its size)
local PING_EVERY = 0.5       -- seconds between pulses while a ward is being destroyed
local PING_LIFETIME = 1.2
local PING_RADIUS = 14       -- studs the pulse spreads to
local PURPLE = Color3.fromRGB(190, 90, 255)

---------------------------------------------------------------- the eyes
local eyes = {}   -- [model] = { base, parts = { {part, offset, gazes} }, yaw, wantYaw, nextLook, phase, gaze..., pupil }

local GAZING = { Iris = true, Pupil = true }   -- turn over the ball on their own

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	for _, model in CollectionService:GetTagged("WardEye") do
		local eye = model:FindFirstChild("Eye")
		if not eye then continue end
		local e = eyes[model]
		if not e then
			e = { base = eye.Position, parts = {}, yaw = math.random() * 2 * math.pi, nextLook = t, phase = math.random() * 10,
				gx = 0, gy = 0, wantGx = 0, wantGy = 0, nextGlance = t }
			e.wantYaw = e.yaw
			for _, part in model:GetChildren() do
				if part:IsA("BasePart") then table.insert(e.parts, { part, eye.CFrame:Inverse() * part.CFrame, GAZING[part.Name] }) end
			end
			local pupil = model:FindFirstChild("Pupil")
			if pupil then e.pupil, e.pupilSize = pupil, pupil.Size end
			eyes[model] = e
			model.Destroying:Once(function() eyes[model] = nil end)
		end
		-- a disabled ward (Kai's EMP) stares dead ahead, still
		local dead = (model:GetAttribute("DisabledUntil") or 0) > workspace:GetServerTimeNow()
		if t >= e.nextLook and not dead then
			e.wantYaw = e.yaw + (math.random() - 0.5) * math.rad(260)
			e.nextLook = t + LOOK_EVERY * (0.4 + 1.2 * math.random())
		end
		if t >= e.nextGlance then
			if dead then
				e.wantGx, e.wantGy = 0, 0
			else
				e.wantGx = (math.random() * 2 - 1) * math.rad(GLANCE_YAW)
				e.wantGy = (math.random() * 2 - 1) * math.rad(GLANCE_PITCH)
			end
			e.nextGlance = t + GLANCE_EVERY * (0.3 + 1.4 * math.random())
		end
		e.yaw += (e.wantYaw - e.yaw) * math.min(1, dt * LOOK_SPEED)
		local snap = math.min(1, dt * GLANCE_SPEED)
		e.gx += (e.wantGx - e.gx) * snap
		e.gy += (e.wantGy - e.gy) * snap
		local shake = dead and 0 or math.rad(TREMOR)
		local gaze = CFrame.Angles(e.gy + (math.random() - 0.5) * shake, e.gx + (math.random() - 0.5) * shake, 0)
		local lift = math.sin((t / BOB_TIME) * 2 * math.pi + e.phase) * BOB_HEIGHT
		local tilt = math.sin(t * 1.3 + e.phase) * math.rad(14)      -- looking a little up and down
		local cf = CFrame.new(e.base + Vector3.new(0, lift, 0)) * CFrame.Angles(0, e.yaw, 0) * CFrame.Angles(tilt, 0, 0)
		for _, p in e.parts do
			p[1].CFrame = p[3] and cf * gaze * p[2] or cf * p[2]
		end
		if e.pupil then
			local swell = dead and 1.25 or 1 + DILATE * (math.sin(t * 7.3 + e.phase) * 0.6 + math.sin(t * 17.9 + e.phase * 3) * 0.4)
			e.pupil.Size = Vector3.new(e.pupilSize.X, e.pupilSize.Y * swell, e.pupilSize.Z * swell)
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
