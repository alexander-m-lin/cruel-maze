-- WARDS: floating eyes the Maze Master places in open cells (see MazeMaster).
-- (Called "ward eyes" in the code: the sanctuaries' monster barriers are already called wards.)
--
--   local wards = WardEyes.new(maze, objectives, { onDestroying = fn(ward), onDestroyed = fn(ward) })
--   wards:CanPlace(x, z)         -- an open cell: not a sanctuary, not a relic's cell, no ward yet
--   wards:Add(x, z)              -- -> ward (the oldest fades if there are Config.WARDS_MAX already)
--   wards:Scatter(quotas)        -- THE WARD FIELD (Config.WARD_FIELD): wards over the maze at the start,
--                                   quotas[quadrant] of them, thickest at the top; no limit on how many stand
--   wards:Update(survivors)      -- a few times a second: spotting, and destroying
--   wards:StartDestroying(player, id)   -- a survivor clicked to destroy one (checked here)
--   wards:Sees(position)         -- does any ward see this spot? (the monster side's sight checks, relics spotted)
--   wards:Disable(ward, seconds) -- Kai's EMP: it sees nothing for that long ("DisabledUntil", server
--                                   time, on its Configuration and its model)
--   wards.destroyedAt[MazeLayout.key(x, z)] -- os.clock() a survivor last destroyed a ward in that cell
--   wards:Destroy()
--
-- The monster side sees all around a ward (FogOfWar, Config.WARD_VISION_RADIUS, walls block it).
-- Survivors see one like any object: once one of them has spotted it, it's "Discovered" and stays
-- shown to them. Standing within Config.WARD_REACH of one shows a prompt; clicking starts
-- destroying it (the same reaching beam as collecting a relic), and staying close for
-- Config.WARD_DESTROY_TIME destroys it.
--
-- Players' computers follow along through ReplicatedStorage.Match.WardEyes: one Configuration per
-- ward, attributes Id, Center (floor), Eye (where the eye floats), Discovered, CollectSince and
-- Collector (as on relics, so RelicEffects and Controls treat both alike). The eye itself is the
-- model "Ward<id>" in the maze, tagged "WardEye", with its "Eye" part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Config)
local MazeLayout = require(game:GetService("ServerStorage").MazeLayout)
local MazeBuilder = require(game:GetService("ServerStorage").MazeBuilder)

local WardEyes = {}
WardEyes.__index = WardEyes

local EYE_HEIGHT = 3     -- sight lines run at this height (as in FogOfWar and Objectives)
local IRIS = Color3.fromRGB(170, 60, 235)

function WardEyes.new(maze, objectives, callbacks)
	local self = setmetatable({}, WardEyes)
	self.maze = maze
	self.objectives = objectives
	self.callbacks = callbacks or {}
	self.list = {}           -- wards standing, oldest first
	self.destroyedAt = {}    -- [cell key] = when a survivor destroyed a ward there
	self.count = 0
	self.lastUpdate = os.clock()
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Include
	self.rayParams.FilterDescendantsInstances = { maze.model }

	local status = ReplicatedStorage:WaitForChild("Match")
	local old = status:FindFirstChild("WardEyes")
	if old then old:Destroy() end
	self.folder = Instance.new("Folder")
	self.folder.Name = "WardEyes"
	self.folder.Parent = status
	return self
end

function WardEyes:Destroy()
	for _, ward in self.list do ward.model:Destroy() end
	table.clear(self.list)
	if self.folder then self.folder:Destroy() end
end

local function cellCenter(maze, x, z)
	return Vector3.new((x - 0.5) * maze.S - maze.half, maze.floorY, (z - 0.5) * maze.S - maze.half)
end

function WardEyes:CanPlace(x, z)
	local maze = self.maze
	if not x or x < 1 or z < 1 or x > maze.n or z > maze.n then return false end
	if self.objectives:IsBlocked(x, z) then return false end        -- a sanctuary
	local relic = self.objectives.relicAt[MazeLayout.key(x, z)]
	if relic and not relic.collected then return false end         -- a relic or false relic
	for _, ward in self.list do
		if ward.x == x and ward.z == z then return false end
	end
	return true
end

-- The eye's pictures (assets/textures/WardEye, made by tools/textures/ward_eye.py)
local SPHERE_MESH = "rbxassetid://1185246"       -- Roblox's classic sphere: the picture's middle faces -Z
local SPHERE_NATIVE = 0.69                         -- its diameter at Scale 1, studs
local SCLERA_TEX = "rbxassetid://89500774510725"   -- veined white, red veins from the back
local IRIS_TEX = "rbxassetid://126304403347285"    -- radial fibres, grey on transparency (tinted)
local PUPIL_TEX = "rbxassetid://117849194939445"   -- a soft-edged black disc
local EYE_SIZE = 2.2
local LID = Color3.fromRGB(105, 50, 60)

-- The eye: a bloodshot ball with a glowing purple iris and a black pupil, wrapped in fleshy lids
-- that leave an almond slit at the front, with a few tendrils dangling below, which (on players'
-- computers, WardView) bobs, blinks and darts its gaze around frantically. Parts: Eye (the ball,
-- the model's PrimaryPart), Iris and Pupil (the gaze: WardView turns them over the ball on their
-- own), Fibres (the iris pattern, on the Iris), Socket (the flesh round the back), LidUpper and
-- LidLower (WardView swings them about the ball's centre to blink), Tendril*. Nothing about it is
-- solid or blocks sight.
local function buildEye(parent, id, at)
	local model = Instance.new("Model")
	model.Name = "Ward" .. id
	local function part(name, shape, size, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = false
		p.Parent = model
		return p
	end
	local function decal(p, texture, color, transparency)
		local d = Instance.new("Decal")
		d.Texture = texture
		d.Face = Enum.NormalId.Right       -- a cylinder's end; the parts below turn it to face out
		d.Color3 = color
		d.Transparency = transparency or 0
		d.Parent = p
		return d
	end
	local FACE_OUT = CFrame.Angles(0, math.rad(90), 0)   -- a cylinder's axis (X) pointing -Z, its Right end out front

	local eye = part("Eye", Enum.PartType.Ball, Vector3.one * EYE_SIZE, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	eye.CFrame = CFrame.new(at)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = SPHERE_MESH
	mesh.TextureId = SCLERA_TEX
	mesh.Scale = Vector3.one * (EYE_SIZE / SPHERE_NATIVE)
	mesh.Parent = eye
	local iris = part("Iris", Enum.PartType.Cylinder, Vector3.new(0.2, 1.05, 1.05), IRIS, Enum.Material.Neon)
	iris.CFrame = eye.CFrame * CFrame.new(0, 0, -1.0) * FACE_OUT
	decal(iris, IRIS_TEX, Color3.fromRGB(60, 10, 90), 0.15).Name = "Fibres"
	local pupil = part("Pupil", Enum.PartType.Cylinder, Vector3.new(0.22, 0.5, 0.5), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic)
	pupil.Transparency = 1
	pupil.CFrame = eye.CFrame * CFrame.new(0, 0, -1.02) * FACE_OUT
	decal(pupil, PUPIL_TEX, Color3.new(0, 0, 0))

	-- the lids: three squashed balls round the eye (one behind, one hooding the top, one cupping
	-- the bottom), overlapping everywhere but an almond slit across the front
	local function flesh(name, size, offset)
		local p = part(name, Enum.PartType.Ball, size, LID, Enum.Material.SmoothPlastic)
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.FileMesh
		m.MeshId = SPHERE_MESH
		m.Scale = size / SPHERE_NATIVE
		m.Parent = p
		p.CFrame = eye.CFrame * offset
		return p
	end
	flesh("Socket", Vector3.new(2.5, 2.5, 2.5), CFrame.new(0, 0, 0.5))
	flesh("LidUpper", Vector3.new(2.45, 1.85, 2.4), CFrame.new(0, 0.6, 0.22))
	flesh("LidLower", Vector3.new(2.45, 1.7, 2.4), CFrame.new(0, -0.64, 0.26))

	-- tendrils dangling from under the lids
	local function strand(name, from, to, width, color)
		local p = part(name, Enum.PartType.Cylinder, Vector3.new((to - from).Magnitude, width, width), color, Enum.Material.SmoothPlastic)
		p.CFrame = CFrame.lookAt((from + to) / 2, to) * FACE_OUT
		return p
	end
	local back = eye.CFrame
	local tendrils = {
		{ Vector3.new(0.45, -0.75, 0.55), Vector3.new(0.6, -1.5, 0.75), Vector3.new(0.5, -2.1, 0.7) },
		{ Vector3.new(-0.5, -0.7, 0.6), Vector3.new(-0.7, -1.35, 0.9), Vector3.new(-0.6, -1.9, 1.1) },
		{ Vector3.new(0.05, -0.95, 0.4), Vector3.new(0.0, -1.6, 0.35), Vector3.new(0.15, -2.4, 0.5) },
	}
	for t, path in tendrils do
		for i = 1, #path - 1 do
			strand("Tendril" .. t .. "_" .. i, back * path[i], back * path[i + 1], 0.14 - i * 0.03, Color3.fromRGB(170, 85, 95))
		end
	end
	local light = Instance.new("PointLight")
	light.Color = IRIS
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = eye
	model.PrimaryPart = eye
	MazeBuilder.buildProgressBar(model, eye, IRIS, 2.5)   -- (filled by players' computers while it's being destroyed)
	model.Parent = parent
	CollectionService:AddTag(model, "WardEye")
	return model, eye
end

function WardEyes:Add(x, z, uncapped)
	if not self:CanPlace(x, z) then return nil end
	if not uncapped and #self.list >= Config.WARDS_MAX then self:remove(self.list[1]) end   -- the oldest fades
	self.count += 1
	local id = 200 + self.count
	local center = cellCenter(self.maze, x, z)
	local eyeAt = center + Vector3.new(0, Config.WARD_HEIGHT, 0)
	local model, eye = buildEye(self.maze.model, id, eyeAt)
	model:SetAttribute("Id", id)
	model:SetAttribute("Center", center)
	local info = Instance.new("Configuration")
	info.Name = "Ward" .. id
	info:SetAttribute("Id", id)
	info:SetAttribute("Center", center)
	info:SetAttribute("Eye", eyeAt)
	info:SetAttribute("Discovered", false)
	info.Parent = self.folder
	local ward = { id = id, x = x, z = z, center = center, model = model, eye = eye, info = info, progress = 0 }
	table.insert(self.list, ward)
	return ward
end

-- THE WARD FIELD: quotas[q] wards in quadrant q (MazeLayout.quadrant: 1 is the start's, 4 the top),
-- the top quadrant first. Within a quadrant each goes in a random open cell, weighted by how far up
-- the maze it is (the start sanctuary is in (1, 1), the top is (n, n)): Config.WARD_FIELD_BOTTOM at
-- the start corner, rising evenly to 1 at the top. None next to a sanctuary (so leaving one isn't
-- seen straight away), nor within Config.WARD_FIELD_SPACING - 1 cells of another ward.
function WardEyes:Scatter(quotas)
	local maze, objectives = self.maze, self.objectives
	local n = maze.n
	local bottom = Config.WARD_FIELD_BOTTOM
	local function nearSanctuary(x, z)
		for dx = -1, 1 do
			for dz = -1, 1 do
				if objectives:IsBlocked(x + dx, z + dz) then return true end
			end
		end
		return false
	end
	local function spaced(x, z)
		for _, ward in self.list do
			if math.max(math.abs(ward.x - x), math.abs(ward.z - z)) < Config.WARD_FIELD_SPACING then return false end
		end
		return true
	end
	local placed = 0
	for q = 4, 1, -1 do
		local cells = {}
		for x = 1, n do
			for z = 1, n do
				if MazeLayout.quadrant(x, z, n) == q and self:CanPlace(x, z) and not nearSanctuary(x, z) then
					local up = (x + z - 2) / (2 * n - 2)
					table.insert(cells, { x = x, z = z, weight = bottom + (1 - bottom) * up })
				end
			end
		end
		local left = quotas[q] or 0
		while left > 0 and #cells > 0 do
			local total = 0
			for _, cell in cells do total += cell.weight end
			local pick = math.random() * total
			local chosen = #cells
			for i, cell in cells do
				pick -= cell.weight
				if pick <= 0 then chosen = i break end
			end
			local cell = table.remove(cells, chosen)
			if spaced(cell.x, cell.z) and self:Add(cell.x, cell.z, true) then
				left -= 1
				placed += 1
			end
		end
	end
	return placed
end

function WardEyes:remove(ward)
	local i = table.find(self.list, ward)
	if i then table.remove(self.list, i) end
	ward.model:Destroy()
	ward.info:Destroy()
end

-- A clear line at eye height from `from` to `to` (flat), within `range`
function WardEyes:clearLine(from, to, range)
	local eye = Vector3.new(from.X, self.maze.floorY + EYE_HEIGHT, from.Z)
	local offset = Vector3.new(to.X, eye.Y, to.Z) - eye
	if offset.Magnitude > range then return false end
	return offset.Magnitude < 0.6 or workspace:Raycast(eye, offset - offset.Unit * 0.5, self.rayParams) == nil
end

function WardEyes:Disable(ward, seconds)
	ward.disabledUntil = math.max(ward.disabledUntil or 0, os.clock() + seconds)
	local untilServer = workspace:GetServerTimeNow() + (ward.disabledUntil - os.clock())
	ward.info:SetAttribute("DisabledUntil", untilServer)
	ward.model:SetAttribute("DisabledUntil", untilServer)
end

function WardEyes:Working(ward)
	return (ward.disabledUntil or 0) <= os.clock()
end

function WardEyes:Sees(position)
	for _, ward in self.list do
		if self:Working(ward) and self:clearLine(ward.center, position, Config.WARD_VISION_RADIUS + 2) then return true end
	end
	return false
end

function WardEyes:byId(id)
	for _, ward in self.list do
		if ward.id == id then return ward end
	end
	return nil
end

local function rootOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and humanoid and humanoid.Health > 0 then return root end
	return nil
end

function WardEyes:inReach(root, ward)
	local flat = (root.Position - ward.center) * Vector3.new(1, 0, 1)
	return flat.Magnitude <= Config.WARD_REACH and self:clearLine(root.Position, ward.center, Config.WARD_REACH + 1)
end

function WardEyes:StartDestroying(player, id)
	local ward = typeof(id) == "number" and self:byId(id)
	local root = rootOf(player)
	if not (ward and root) or ward.collector or not self:inReach(root, ward) then return end
	ward.collector = player
	ward.progress = 0
	ward.info:SetAttribute("Discovered", true)
	ward.info:SetAttribute("CollectSince", workspace:GetServerTimeNow())
	ward.info:SetAttribute("Collector", player.UserId)
	if self.callbacks.onDestroying then self.callbacks.onDestroying(ward) end
end

-- survivors: alive, in the match, not held by a monster
function WardEyes:Update(survivors)
	local now = os.clock()
	local dt = math.min(now - self.lastUpdate, 0.5)
	self.lastUpdate = now
	local roots = {}
	for _, player in survivors do
		local root = rootOf(player)
		if root then
			roots[player] = root
			for _, ward in self.list do
				if not ward.info:GetAttribute("Discovered") and self.objectives:CanSee(root.Position, root.CFrame.LookVector, ward) then
					ward.info:SetAttribute("Discovered", true)
				end
			end
		end
	end
	for _, ward in table.clone(self.list) do
		local player = ward.collector
		if not player then continue end
		local root = roots[player]
		if root and self:inReach(root, ward) then
			ward.progress += dt
			if ward.progress >= Config.WARD_DESTROY_TIME then
				self.destroyedAt[MazeLayout.key(ward.x, ward.z)] = os.clock()
				self:remove(ward)
				if self.callbacks.onDestroyed then self.callbacks.onDestroyed(ward, player) end
			end
		else
			ward.collector = nil
			ward.progress = 0
			ward.info:SetAttribute("CollectSince", nil)
			ward.info:SetAttribute("Collector", nil)
		end
	end
end

return WardEyes
