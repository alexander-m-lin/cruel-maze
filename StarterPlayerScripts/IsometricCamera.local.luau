-- Fixed isometric camera that follows the player.
-- Runs on each player's own computer (LocalScript), because the camera is client-side.
--
-- AIMING ON TOUCH: while the look stick aims a far ability (the "CameraAimOffset" attribute), the
-- view leans toward the spot (edgePan below).
-- EDGE PANNING (aiming the Minotaur's Crush): while the player's "CameraPanRange" attribute is set
-- (on this computer, by the aim preview: HeroVisuals.Minotaur), moving the mouse to an edge of the
-- screen pans the view that way, up to that many studs from their character, so they can look
-- over all of its range. Cleared, the view eases back onto them. (Sounds are still heard from the
-- character, and walls between it and the camera still fade.)
-- SCREEN SHAKE: "CameraShakeAt" (os.clock()) and "CameraShakeStrength" (studs) on the player, set on
-- this computer (e.g. Crush landing nearby): a short shake that dies away over SHAKE_TIME.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))
local FogState = require(script.Parent:WaitForChild("FogState"))   -- for the doors' ghosts (DoorView)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Direction from the player to the camera (set in Config, shared with the fog).
-- Try (-1, 2, -1) there for a steeper, more top-down view.
local DIRECTION = Config.CAMERA_DIRECTION
local DISTANCE = 210   -- far away...
local FOV = 22         -- ...with a narrow lens: looks flatter, like classic isometric games
local FADE = 0.75      -- how see-through walls become when they block the view

local faded = {}       -- walls we've made transparent this frame

local function fadeBlockingWalls(fromPos, toPos, character)
	-- Un-fade last frame's walls
	for part in faded do
		part.LocalTransparencyModifier = 0
	end
	table.clear(faded)

	-- Raycast from player toward the camera. A ray stops at the first thing it hits,
	-- so after each hit we ignore that part and cast again to find the next one.
	local ignore = { character }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ignore
		local result = workspace:Raycast(fromPos, toPos - fromPos, params)
		if not result then break end
		local part = result.Instance
		if part.Name == "Wall" then
			part.LocalTransparencyModifier = FADE
			faded[part] = true
		elseif part.Name == "Door" then
			-- the real door is never drawn here; fade the copy that is
			local ghost = FogState.doorGhosts[part]
			if ghost then
				ghost.LocalTransparencyModifier = FADE
				faded[ghost] = true
			end
		end
		table.insert(ignore, part)
	end
end

local function aliveRoot(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then return character:FindFirstChild("HumanoidRootPart") end
	return nil
end

-- Who to watch when you have no character during the respawn countdown:
-- a teammate who's still alive (a player, or a survivor bot), sticking with the same one while
-- they are. People first, then bots.
local watching = nil   -- the character being watched
local function teammateRoot()
	local myRole = player:GetAttribute("Role")
	if watching and watching.Parent and not watching:GetAttribute("Respawning") and aliveRoot(watching) then
		return aliveRoot(watching), watching
	end
	watching = nil
	if not myRole then return nil end
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Role") == myRole and not other:GetAttribute("Respawning") and aliveRoot(other.Character) then
			watching = other.Character
			return aliveRoot(watching), watching
		end
	end
	if myRole == Config.Roles.Survivor then
		for _, bot in CollectionService:GetTagged("SurvivorBot") do
			if bot:IsDescendantOf(workspace) and not bot:GetAttribute("Respawning") and aliveRoot(bot) then
				watching = bot
				return aliveRoot(bot), bot
			end
		end
	end
	return nil
end

local lastFocus = nil

-- EDGE PANNING
local EDGE = 0.07          -- this much of the screen's size from an edge starts panning...
local EDGE_SPEED = 110     -- ...at up to this many studs a second (the deeper into the edge, the faster)
local RETURN_EASE = 6      -- how quickly the view eases back when it's let go
local panOffset = Vector3.zero

local AIM_LEAN_FREE = 30   -- (touch) an aim this close needs no lean...
local AIM_LEAN = 0.8       -- ...past that, the view leans this much of the rest of the way toward it

local function edgePan(dt)
	-- TOUCH: aiming with the look stick (AbilityControls' "CameraAimOffset", from your character):
	-- the view leans toward a far aim; no edge panning (there's no mouse, and a thumb near the
	-- edge isn't asking for it)
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local aim = player:GetAttribute("CameraAimOffset")
		local want = Vector3.zero
		if typeof(aim) == "Vector3" and aim.Magnitude > AIM_LEAN_FREE then
			want = aim.Unit * (aim.Magnitude - AIM_LEAN_FREE) * AIM_LEAN
		end
		panOffset = panOffset:Lerp(want, math.min(1, dt * RETURN_EASE))
		if want == Vector3.zero and panOffset.Magnitude < 0.05 then panOffset = Vector3.zero end
		return panOffset
	end
	local range = player:GetAttribute("CameraPanRange")
	if typeof(range) ~= "number" then
		panOffset = panOffset:Lerp(Vector3.zero, math.min(1, dt * RETURN_EASE))
		if panOffset.Magnitude < 0.05 then panOffset = Vector3.zero end
		return panOffset
	end
	local size = camera.ViewportSize
	local m = UserInputService:GetMouseLocation()
	local function push(at, length)          -- -1..1: how deep into the low or high edge
		local e = length * EDGE
		if at < e then return -(1 - at / e) end
		if at > length - e then return 1 - (length - at) / e end
		return 0
	end
	local px, py = push(m.X, size.X), push(m.Y, size.Y)
	if px ~= 0 or py ~= 0 then
		local right = (camera.CFrame.RightVector * Vector3.new(1, 0, 1)).Unit
		local up = (camera.CFrame.UpVector * Vector3.new(1, 0, 1)).Unit
		panOffset += (right * px - up * py) * EDGE_SPEED * dt
		if panOffset.Magnitude > range then panOffset = panOffset.Unit * range end
	end
	return panOffset
end

-- SCREEN SHAKE
local SHAKE_TIME = 0.45
local function shake()
	local at, strength = player:GetAttribute("CameraShakeAt"), player:GetAttribute("CameraShakeStrength")
	if typeof(at) ~= "number" or typeof(strength) ~= "number" then return Vector3.zero end
	local k = (os.clock() - at) / SHAKE_TIME
	if k < 0 or k >= 1 then return Vector3.zero end
	local fade = (1 - k) ^ 2
	local t = os.clock() * 40
	local right = camera.CFrame.RightVector
	local up = camera.CFrame.UpVector
	return (right * math.noise(t, 1.3) + up * math.noise(t, 7.1)) * 2 * strength * fade
end

-- THE MAZE MASTER has no character: their camera pans freely over the maze. WASD or the arrow
-- keys move it across the screen (up on the screen is +X+Z in the world, since the camera looks
-- from the -X-Z corner). It starts over the middle and can't leave the maze.
local PAN_SPEED = 90   -- studs per second (scaled with zoom)
local ZOOM_MIN, ZOOM_MAX = 0.65, 1.6 -- the Maze Master zooms (mouse wheel, or pinch) between these times DISTANCE
-- Why only 1.6: lower graphics settings stop drawing parts a few hundred studs from the camera
-- (about 480 in one Studio test window), and scripts can't change that. The top of the screen is
-- about 1.4x the camera's distance away, so past ~1.6x the far walls vanish. (Widening the lens
-- instead would avoid that, but it bends the isometric look too much.)
local ZOOM_STEP = 1.15               -- per wheel notch
local zoom = 1
local atmosphere = game:GetService("Lighting"):FindFirstChildOfClass("Atmosphere")
local baseDensity = atmosphere and atmosphere.Density or 0
local panFocus = nil
local panMaze = nil
local PAN_KEYS = {
	[Enum.KeyCode.W] = Vector2.new(0, 1), [Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1), [Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0), [Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0), [Enum.KeyCode.Right] = Vector2.new(1, 0),
}
local function isMazeMaster() return player:GetAttribute("Role") == Config.Roles.MazeMaster end
UserInputService.InputChanged:Connect(function(input, processed)
	if processed or not isMazeMaster() then return end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		zoom = math.clamp(zoom * (input.Position.Z > 0 and 1 / ZOOM_STEP or ZOOM_STEP), ZOOM_MIN, ZOOM_MAX)
	end
end)
UserInputService.TouchPinch:Connect(function(_, scale, _, _, processed)
	if processed or not isMazeMaster() then return end
	if scale and scale > 0 then zoom = math.clamp(zoom / scale ^ 0.05, ZOOM_MIN, ZOOM_MAX) end
end)

local function mazeMasterFocus(dt)
	local maze = workspace:FindFirstChild("Maze")
	if not maze then return panFocus end
	local half = (maze:GetAttribute("Cells") or 15) * (maze:GetAttribute("CellSize") or 20) / 2
	local floorY = maze:GetAttribute("FloorY") or 0
	if panMaze ~= maze or not panFocus then
		panMaze = maze
		panFocus = Vector3.new(0, floorY, 0)
	end
	local input = Vector2.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, v in PAN_KEYS do
			if UserInputService:IsKeyDown(key) then input += v end
		end
	end
	if input.Magnitude > 0 then
		-- screen right and screen up, flattened onto the floor
		local right = camera.CFrame.RightVector * Vector3.new(1, 0, 1)
		local up = camera.CFrame.UpVector * Vector3.new(1, 0, 1)
		local move = (right.Unit * input.X + up.Unit * input.Y)
		panFocus += move.Unit * PAN_SPEED * zoom * dt
		panFocus = Vector3.new(math.clamp(panFocus.X, -half, half), floorY, math.clamp(panFocus.Z, -half, half))
	end
	return panFocus
end

-- BindToRenderStep runs right before each frame is drawn, after Roblox's default camera
RunService:BindToRenderStep("IsometricCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV

	local character = player.Character
	local root = aliveRoot(character)
	local focus
	if player:GetAttribute("Role") == Config.Roles.MazeMaster then
		character = nil
		focus = mazeMasterFocus(dt)
	else
		if not root then
			root, character = teammateRoot()  -- watch a teammate instead
		end
		focus = root and root.Position or lastFocus
	end
	if not focus then return end
	lastFocus = focus
	local hearFrom = focus                  -- (sounds stay with the character, whatever the camera does)
	if not isMazeMaster() then focus += edgePan(dt) end

	local zoomed = isMazeMaster() and zoom or 1
	local jolt = shake()
	local camPos = focus + DIRECTION * DISTANCE * zoomed + jolt
	camera.CFrame = CFrame.lookAt(camPos, focus + jolt)
	-- The atmosphere's haze builds up with distance from the camera, so zooming out would wash the
	-- maze out. Thin it (on this computer only) by as much as the camera moved away.
	if atmosphere then atmosphere.Density = baseDensity / zoomed end
	camera.Focus = CFrame.new(hearFrom)     -- what we're following (sounds are heard from here: SoundEffects)

	if character then fadeBlockingWalls(focus, camPos, character) end
end)
