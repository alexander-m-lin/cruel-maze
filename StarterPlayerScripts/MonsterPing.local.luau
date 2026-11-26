-- Sonar-style "ping" showing where a nearby monster is when you can't see it.
-- Every few seconds, for each monster within range that the fog is hiding, a red ring spreads
-- out across the floor at its position. The closer it is, the bigger and stronger the pulse.
--
-- How the ring is drawn: a ring picture in a ScreenGui (so it shows on top of walls and fog),
-- squashed into the ellipse a flat ring on the floor looks like from the camera (FxKit.screenPlace).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local FxKit = require(script.Parent:WaitForChild("FxKit"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local PING_EVERY    = 3      -- seconds between pings
local PING_RANGE    = 70     -- only ping monsters within this many studs (through walls)
local PING_LIFETIME = 1.6    -- seconds each ping lasts
local COLOR = Color3.fromRGB(255, 60, 60)

local screen = Instance.new("ScreenGui")
screen.Name = "MonsterPings"
screen.IgnoreGuiInset = true      -- so screen coordinates match the camera's viewport
screen.ResetOnSpawn = false
screen.Parent = player:WaitForChild("PlayerGui")

local function ping(groundPos, closeness)
	-- a ring with a bright leading edge and fading wake running out, over a small glow in the middle
	local ring = FxKit.screenRing(screen, "pulse_ring", COLOR)
	local dot = FxKit.screenRing(screen, "star", COLOR)
	local endRadius = 4 + 7 * closeness          -- how far the ring spreads (studs)
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) / PING_LIFETIME
		if t >= 1 then
			conn:Disconnect()
			ring:Destroy()
			dot:Destroy()
			return
		end
		local eased = 1 - (1 - t) ^ 2                -- fast at first, then slows (ease-out)
		FxKit.screenPlace(ring, camera, groundPos, 1 + (endRadius - 1) * eased)
		ring.ImageTransparency = (0.1 + 0.9 * eased) * (1.2 - 0.4 * closeness)   -- (closer: stronger)
		FxKit.screenPlace(dot, camera, groundPos, 0.9)
		dot.ImageTransparency = 0.1 + 0.9 * t
	end)
end

while true do
	task.wait(PING_EVERY)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local maze = workspace:FindFirstChild("Maze")
	if root and maze then
		local floorY = maze:GetAttribute("FloorY") or (root.Position.Y - 3)
		for _, monster in CollectionService:GetTagged("Monster") do
			if monster:GetAttribute("VisibleToMe") ~= true then   -- set by FogOfWar
				local p = monster:GetPivot().Position
				local flat = Vector3.new(p.X - root.Position.X, 0, p.Z - root.Position.Z).Magnitude
				if flat <= PING_RANGE then
					ping(Vector3.new(p.X, floorY + 0.1, p.Z), 1 - flat / PING_RANGE)
				end
			end
		end
	end
end
