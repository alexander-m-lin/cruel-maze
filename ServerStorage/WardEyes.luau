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
-- Config.WARD_DESTROY_TIME destroys it. Moving away or being stunned ("StunnedUntil") resets it.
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
local IRIS = Color3.fromRGB(255, 90, 25)   -- fiery: the eye's light and its destroy bar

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

-- The eye's shape and pictures: the ward's own UV sphere (Model 134105579835549, made by
-- tools/textures/ward_sphere_glb.py; its MeshPart is kept as ServerStorage.WardSphereMesh, 2 studs
-- across at Size 2), and pictures painted for it by tools/textures/ward_eye_mesh.py
-- (assets/textures/WardEye). The importer turned the mesh half round, so the parts are turned half
-- round again (FLIP) to face their pictures' front at -Z.
local SPHERE = game:GetService("ServerStorage"):WaitForChild("WardSphereMesh")
local FLIP = CFrame.Angles(0, math.pi, 0)
-- the eyeball: an iris of flame all over, white-hot at the front, with a tall diamond slit painted
-- down it, one picture per width (WardView swaps them), and a burnt-down one for a disabled ward
local EYE_TEX = {
	Narrow = "rbxassetid://112941612239851",   -- eye_narrow.png
	Mid = "rbxassetid://114022553874481",      -- eye_mid.png
	Wide = "rbxassetid://135356892756217",     -- eye_wide.png
	Dead = "rbxassetid://121195213975248",     -- eye_dead.png
}
-- the lids: one ball round the eye, black leathery skin, see-through where they part (an almond
-- across the front); WardView swaps these to blink
local LID_TEX = {
	Open = "rbxassetid://71114138828030",      -- lid_open.png
	Half = "rbxassetid://77357283551128",      -- lid_half.png
	Shut = "rbxassetid://94444152428881",      -- lid_shut.png (the whole ball)
}
local EYE_SIZE = 2.2
local LID_SIZE = 2.32
-- the outline: a soft fiery ring just round the lid's edge (the black lid melts into the dark floor
-- otherwise), a flat picture facing the camera through the eye's middle, so the lid hides its
-- inner half (rim.png from tools/textures/ward_rim.py: a thin line at 0.9 of its half-width)
local HALO_TEX = "rbxassetid://80930412006020"
local HALO_RADIUS = 1.175                          -- studs: the line, hugging the lid (1.16)
local HALO_COLOR = Color3.new(0.95, 0.25, 0.04)   -- ember red, dim
local HALO_TRANSPARENCY = 0.0

-- The eye: a ball of fire with a big diamond slit of a pupil, in a black lid with an almond
-- opening, which (on players' computers, WardView) bobs, blinks, searches and follows survivors.
-- Parts: Eye (an invisible ball where the eye is: the model's PrimaryPart, carrying its light), Ball
-- (the fiery eyeball: WardView turns it about inside the lid to look, and swaps its picture to widen
-- and narrow the slit), Lid (one ball just round it: still; WardView swaps its picture to blink),
-- Halo (the fiery outline; WardView keeps it with the eye and dims it while disabled).
-- Each one's pictures are attributes on it (Narrow/Mid/Wide/Dead, Open/Half/Shut). Nothing about
-- it is solid or blocks sight.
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
	local function sphere(name, size, pictures, first, material)
		local p = SPHERE:Clone()
		p.Name = name
		p.Size = Vector3.one * size
		p.Material = material
		p.TextureID = pictures[first]
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = false
		for k, texture in pictures do p:SetAttribute(k, texture) end
		p.CFrame = CFrame.new(at) * FLIP
		p.Parent = model
		return p
	end

	local eye = part("Eye", Enum.PartType.Ball, Vector3.one * EYE_SIZE, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	eye.Transparency = 1
	eye.CFrame = CFrame.new(at)
	sphere("Ball", EYE_SIZE, EYE_TEX, "Wide", Enum.Material.Neon)   -- (lit from within, no shine)
	local lid = sphere("Lid", LID_SIZE, LID_TEX, "Open", Enum.Material.Fabric)   -- (matte)
	lid.Transparency = 0.02   -- (a touch: so the picture's see-through opening shows through)

	local halo = part("Halo", Enum.PartType.Block, Vector3.new(2 * HALO_RADIUS / 0.9, 0.05, 2 * HALO_RADIUS / 0.9), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	halo.Transparency = 1
	local toCamera = Config.CAMERA_DIRECTION.Unit
	local across = Vector3.new(-toCamera.Z, 0, toCamera.X).Unit
	halo.CFrame = CFrame.fromMatrix(at, across, toCamera)   -- its top (the picture) faces the camera
	local ring = Instance.new("Decal")
	ring.Face = Enum.NormalId.Top
	ring.Texture = HALO_TEX
	ring.Color3 = HALO_COLOR
	ring.Transparency = HALO_TRANSPARENCY
	ring.Parent = halo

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

local function stunned(who)
	return (who:GetAttribute("StunnedUntil") or 0) > workspace:GetServerTimeNow()
end

function WardEyes:StartDestroying(player, id)
	local ward = typeof(id) == "number" and self:byId(id)
	local root = rootOf(player)
	if not (ward and root) or ward.collector or stunned(player) or not self:inReach(root, ward) then return end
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
		if root and not stunned(player) and self:inReach(root, ward) then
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
