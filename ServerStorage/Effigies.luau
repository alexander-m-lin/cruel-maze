-- STONECARVER'S WEEPING EFFIGIES on the server (his Carve: HeroAbilities.Stonecarver; numbers in
-- HeroData.Stonecarver's Secondary). One Effigies per match:
--
--   local effigies = Effigies.new(maze, objectives, { survivors = fn })
--   effigies:Add(owner, at, facing, def, scale)   -- a new one (owner: whoever carved it; at most
--                                                  -- def.maxActive each, the oldest goes)
--   effigies:Step(dt)                              -- every frame while playing
--   effigies:Sees(position)                        -- does an (unwatched) effigy see this spot?
--   effigies:MazeChanged()                         -- a door moved or a wall came down: re-plan
--   effigies:Clear() / :Destroy()
--   effigies.list                                  -- the effigies (each has pos, facing, active,
--                                                  -- :Stun(s), :Pull(to, speed): survivors'
--                                                  -- abilities treat them as they treat monsters;
--                                                  -- :Petrify(def, t) / :PetrifyCancel(): Petrify)
--
-- AN EFFIGY:
--   WATCHED: whenever a survivor (bots too; encrypted ones too) has it inside their sight CONE
--     (Config.VIEW_CONE, VIEW_RANGE; not the ring round them) in a clear line, it's frozen: it
--     doesn't move and gives no sight. Its body's "Watched" attribute says so (EffigyAnimate
--     freezes the pose; the monster side is told).
--   UNWATCHED: it sees as a survivor does (cone and ring, in a clear line) and goes after the
--     nearest survivor it sees, or one who's revealed or whom the monster side can see right now
--     (options.sideSees: other monsters, wards, crushing walls, other effigies), within
--     Config.REVEALED_CHASE_RANGE; otherwise it searches where it last saw them. ONE AT A TIME: a
--     survivor is pursued (chased or searched for) by one effigy at most. The others leave them be,
--     except that one which sees them can take them over from one only searching for them (that
--     one goes back to roaming). Roaming, it hunts:
--     it goes to search where the monster side last saw a survivor, if that was in the last
--     HUNT_MEMORY seconds (the nearest such sighting it hasn't searched yet), then roams: to a cell
--     away from the other effigies and the monsters (it weighs up ROAM_CHOICES random cells and
--     takes the one furthest from all of them and from where the other effigies are heading), so
--     they spread out and cover the maze. Routes are planned over the maze's
--     cells like an AI monster's (MonsterAI's findPath / canPass, round closed doors, never into
--     a sanctuary). It moves in stop-and-go fits (EffigyGait), its "Style" attribute naming the
--     gait of each go.
--   TOUCHING a survivor (frozen or not; not encrypted, not in a sanctuary): "EffigySlowUntil" and
--     "EffigySlow" (Movement slows them) and "RevealedUntil", at most once per def.contactCooldown
--     per survivor (across all effigies).
-- Survivors pass through them (the body doesn't collide). The body is ServerStorage.EffigyRig,
-- moved and posed on each player's computer (EffigyAnimate) from its "Pivot" attribute.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local Protection = require(ReplicatedStorage.Protection)
local MonsterAI = require(ServerStorage.MonsterAI)
local EffigyGait = require(ServerStorage.EffigyGait)

local EYE_HEIGHT = 3        -- sight lines at this height above the floor (as the fog's)
local LOSE_AFTER = 3        -- seconds without seeing its quarry before it searches instead
local SENSE_EVERY = 0.2     -- seconds between looks round
local REPLAN_EVERY = 2      -- seconds: a roaming route is planned afresh this often anyway
local TURN_SPEED = 10       -- how quickly it turns to face where it's going
local SIDE_EVERY = 0.25     -- seconds between checks of what the monster side sees
local HUNT_MEMORY = 15      -- seconds a sighting by the monster side is worth hunting down
local ROAM_CHOICES = 12     -- random cells weighed up when choosing where to roam

local Effigies = {}
Effigies.__index = Effigies

-- An effigy borrows an AI monster's grid helpers, route planning, stun and pull
local Effigy = setmetatable({}, { __index = MonsterAI })
Effigy.__index = Effigy

local function flat(v) return v * Vector3.new(1, 0, 1) end

local function rootOf(who)
	local character = who.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then return character:FindFirstChild("HumanoidRootPart") end
	return nil
end

function Effigies.new(maze, objectives, options)
	local self = setmetatable({}, Effigies)
	self.maze = maze
	self.objectives = objectives
	self.survivors = options.survivors
	self.sideSees = options.sideSees       -- (position, survivor) -> can the monster side see it?
	self.monsters = options.monsters or {} -- (the match's monsters: roaming effigies spread out from them)
	self.spotted = {}        -- [survivor] = true while the monster side sees them
	self.sightings = {}      -- [survivor] = { at = floor position, time = os.clock() }: last seen by the side
	self.sideTimer = 0
	self.list = {}
	self.touchedAt = {}      -- [survivor] = os.clock() of their last touch (any effigy)
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Include
	self.rayParams.FilterDescendantsInstances = { maze.model }
	return self
end

---------------------------------------------------------------- the body
local function buildBody(scale)
	local template = ServerStorage:FindFirstChild("EffigyRig")
	if not template then
		warn("Effigies: ServerStorage.EffigyRig is missing")
		return nil, 0
	end
	local model = template:Clone()
	model:ScaleTo(model:GetScale() * scale)
	local root = model:FindFirstChild("HumanoidRootPart")
	model.PrimaryPart = root
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
			d.CastShadow = false   -- (a shadow would give it away through the fog)
			d.Massless = true
		elseif d:IsA("Humanoid") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local cf, size = model:GetBoundingBox()
	local groundOffset = model:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
	model.Name = "WeepingEffigy"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	CollectionService:AddTag(model, "Effigy")         -- EffigyAnimate moves and poses it
	CollectionService:AddTag(model, "HiddenByFog")    -- survivors see it only in their sight
	return model, groundOffset
end

---------------------------------------------------------------- adding and removing
function Effigies:Add(owner, at, facing, def, scale)
	local model, groundOffset = buildBody(scale or 1)
	if not model then return nil end
	local maze = self.maze
	local e = setmetatable({}, Effigy)
	e.manager = self
	e.maze = maze
	e.owner = owner
	e.def = def
	e.isBlocked = function(x, z) return self.objectives:IsBlocked(x, z) end
	e.rayParams = self.rayParams
	e.model = model
	e.groundOffset = groundOffset
	e.pos = Vector3.new(at.X, maze.floorY, at.Z)
	e.facing = flat(facing).Magnitude > 0.01 and flat(facing).Unit or Vector3.new(0, 0, -1)
	e.gait = EffigyGait.new(math.random(1, 1e6))
	e.path = {}
	e.mode = "roam"
	e.pursuing = nil            -- the survivor it's chasing or searching for (one effigy each)
	e.senseTimer = 0
	e.replanAt = 0
	e.lastSeenAt = 0
	e.graceUntil = {}           -- (MonsterAI's helpers expect it)
	e.watched = false
	e.active = true
	e.bornAt = os.clock()
	e:publish()
	model:SetAttribute("Watched", false)
	if typeof(owner) == "Instance" and owner:IsA("Player") then model:SetAttribute("OwnerUserId", owner.UserId) end
	model.Parent = workspace
	table.insert(self.list, e)

	-- at most def.maxActive of this owner's: the oldest goes
	local mine = {}
	for _, other in self.list do
		if other.owner == owner and other.active then table.insert(mine, other) end
	end
	table.sort(mine, function(a, b) return a.bornAt < b.bornAt end)
	for i = 1, #mine - (def.maxActive or 3) do mine[i]:Destroy() end
	return e
end

-- PETRIFY (HeroAbilities.Stonecarver): locked for its master - it stops where it is and cracks
-- ("PetrifyAt", "PetrifyWarning"; "ThreatRange": survivors this close see it through the fog)
function Effigy:Petrify(def, serverNow)
	self.petrifying = true
	self.path = {}
	if self.model then
		self.model:SetAttribute("PetrifyWarning", def.warning)
		self.model:SetAttribute("ThreatRange", def.threatRange)
		self.model:SetAttribute("PetrifyAt", serverNow)
	end
end

function Effigy:PetrifyCancel()
	self.petrifying = false
	if self.model then
		self.model:SetAttribute("PetrifyAt", nil)
		self.model:SetAttribute("ThreatRange", nil)
	end
end

function Effigy:Destroy()
	self.active = false
	if self.model then self.model:Destroy() end
	self.model = nil
end

function Effigies:Clear()
	for _, e in self.list do e:Destroy() end
	table.clear(self.list)
end
Effigies.Destroy = Effigies.Clear

function Effigies:MazeChanged()
	for _, e in self.list do e.path = {} end
end

---------------------------------------------------------------- sight
-- A clear line between two floor points (at eye height)? Doors that are open don't block.
function Effigies:clearLine(a, b)
	local y = self.maze.floorY + EYE_HEIGHT
	local from, to = Vector3.new(a.X, y, a.Z), Vector3.new(b.X, y, b.Z)
	local offset = to - from
	if offset.Magnitude < 0.6 then return true end
	local hit = workspace:Raycast(from, offset - offset.Unit * 0.5, self.rayParams)
	return hit == nil or not hit.Instance.CanCollide
end

-- Inside the sight cone from `at` facing `look` (the ring counts only if `ring`), in range, in a clear line?
function Effigies:inSight(at, look, target, ring)
	local offset = flat(target - at)
	local dist = offset.Magnitude
	if dist > Config.VIEW_RANGE then return false end
	local near = ring and dist <= Config.VIEW_NEAR
	if not near then
		local facing = flat(look)
		if facing.Magnitude < 0.01 or dist < 0.01 then return false end
		if math.deg(math.acos(math.clamp(offset.Unit:Dot(facing.Unit), -1, 1))) > Config.VIEW_CONE / 2 then return false end
	end
	return self:clearLine(at, target)
end

-- Does any unwatched effigy see this spot (for the monster side's sight)?
function Effigies:Sees(position)
	for _, e in self.list do
		if e.active and not e.watched and self:inSight(e.pos, e.facing, position, true) then return true end
	end
	return false
end

-- Survivors who count (alive, in the maze, not being killed)
local function present(survivor)
	return not survivor:GetAttribute("Seized") and not survivor:GetAttribute("Respawning")
end

-- (and, second, how far off is the nearest watcher Petrify could stun: not encrypted, not in a
-- sanctuary; nil if none)
function Effigy:isWatched(survivors)
	local m = self.manager
	local watched, nearest = false, nil
	for _, survivor in survivors do
		local root = present(survivor) and rootOf(survivor)
		if root and m:inSight(root.Position, root.CFrame.LookVector, self.pos, false) then
			watched = true
			if not Protection.encrypted(survivor) and not m.objectives:IsSafe(root.Position) then
				local d = flat(root.Position - self.pos).Magnitude
				if not nearest or d < nearest then nearest = d end
			end
		end
	end
	return watched, nearest
end

-- who it can see now (its own eyes, or revealed): the nearest
function Effigy:look(survivors)
	local m = self.manager
	local now = workspace:GetServerTimeNow()
	local best, bestDist
	for _, survivor in survivors do
		local root = present(survivor) and rootOf(survivor)
		if not root or Protection.encrypted(survivor) or m.objectives:IsSafe(root.Position) then continue end
		local other = m:pursuer(survivor)
		if other and other ~= self and other.mode == "chase" then continue end   -- (one effigy at a time)
		local dist = flat(root.Position - self.pos).Magnitude
		local revealed = ((survivor:GetAttribute("RevealedUntil") or 0) > now or m.spotted[survivor])
			and dist <= Config.REVEALED_CHASE_RANGE
		if (revealed or m:inSight(self.pos, self.facing, root.Position, true)) and (not bestDist or dist < bestDist) then
			best, bestDist = survivor, dist
		end
	end
	return best
end

-- The effigy pursuing this survivor (chasing them or searching for them), if any
function Effigies:pursuer(survivor)
	for _, e in self.list do
		if e.active and e.pursuing == survivor then return e end
	end
	return nil
end

-- Go back to roaming (letting go of whoever it was pursuing)
function Effigy:roam()
	self.mode, self.quarry, self.pursuing = "roam", nil, nil
end

---------------------------------------------------------------- touching
function Effigy:touch(survivors)
	local m, def = self.manager, self.def
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	for _, survivor in survivors do
		local root = present(survivor) and rootOf(survivor)
		if not root or flat(root.Position - self.pos).Magnitude > def.contactRadius then continue end
		if (m.touchedAt[survivor] or -math.huge) + def.contactCooldown > now then continue end
		if Protection.encrypted(survivor) or m.objectives:IsSafe(root.Position) then continue end
		m.touchedAt[survivor] = now
		survivor:SetAttribute("EffigySlowUntil", serverNow + def.contactTime)
		survivor:SetAttribute("EffigySlow", def.slow)
		survivor:SetAttribute("RevealedUntil", math.max(survivor:GetAttribute("RevealedUntil") or 0, serverNow + def.contactTime))
		if self.model then self.model:SetAttribute("TouchedAt", serverNow) end
	end
end

---------------------------------------------------------------- roaming
-- Where to roam: of ROAM_CHOICES random cells it may enter, the one furthest (in cells) from the
-- other effigies (where they are and where they're heading) and the monsters
function Effigy:pickRoamCell(cx, cz)
	local maze, m = self.maze, self.manager
	local others = {}
	for _, e in m.list do
		if e ~= self and e.active then
			table.insert(others, { self:cellOf(e.pos) })
			if e.roamGoal then table.insert(others, e.roamGoal) end
		end
	end
	for _, monster in m.monsters do
		if monster.pos then table.insert(others, { self:cellOf(monster.pos) }) end
	end
	local bestX, bestZ, bestScore
	for _ = 1, ROAM_CHOICES do
		local tx, tz
		for _ = 1, 20 do
			tx, tz = math.random(maze.n), math.random(maze.n)
			if not self.isBlocked(tx, tz) and (tx ~= cx or tz ~= cz) then break end
		end
		local nearest = math.huge
		for _, c in others do
			nearest = math.min(nearest, math.abs(c[1] - tx) + math.abs(c[2] - tz))
		end
		-- (alone in the maze, any of them will do: a little randomness breaks ties)
		local score = math.min(nearest, maze.n * 2) + math.random() * 0.5
		if not bestScore or score > bestScore then bestX, bestZ, bestScore = tx, tz, score end
	end
	return bestX, bestZ
end

---------------------------------------------------------------- every frame
function Effigy:publish()
	local model = self.model
	if not model then return end
	local at = self.pos + Vector3.new(0, self.groundOffset, 0)
	local pivot = CFrame.lookAt(at, at + self.facing)
	if model:GetAttribute("Pivot") ~= pivot then model:SetAttribute("Pivot", pivot) end
end

function Effigy:Step(dt, survivors)
	if not (self.active and self.model) then return end
	local now = os.clock()

	local watched, watcherDistance = self:isWatched(survivors)
	self.watcherDistance = watcherDistance      -- (the AI Stonecarver's Petrify)
	if watched ~= self.watched then
		self.watched = watched
		self.watchedSince = watched and now or nil   -- (os.clock: the AI Stonecarver's Petrify)
		self.model:SetAttribute("Watched", watched)
	end
	self:touch(survivors)

	-- pulled (a whip, a blast): dragged along, nothing else
	if self.pull then
		local k = math.clamp((now - self.pull.startedAt) / self.pull.time, 0, 1)
		self.pos = self.pull.from:Lerp(self.pull.to, k)
		if k >= 1 then
			self.pull = nil
			self.path = {}
		end
		self:publish()
		return
	end
	if watched or self.petrifying or now < (self.stunUntil or 0) then
		self:publish()
		return
	end

	-- SENSES
	self.senseTimer -= dt
	if self.senseTimer <= 0 then
		self.senseTimer = SENSE_EVERY
		local seen = self:look(survivors)
		if seen then
			local root = rootOf(seen)
			local tx, tz = self:cellOf(root.Position)
			if self.mode ~= "chase" or not self.targetCell or self.targetCell[1] ~= tx or self.targetCell[2] ~= tz then
				self.path = {}
			end
			-- (taking them over from one only searching for them)
			local other = self.manager:pursuer(seen)
			if other and other ~= self then
				other:roam()
				other.path = {}
			end
			self.mode, self.quarry, self.pursuing, self.lastSeenAt, self.targetCell = "chase", seen, seen, now, { tx, tz }
		elseif self.mode == "chase" and now - self.lastSeenAt > LOSE_AFTER then
			self.mode, self.quarry = "search", nil
			self.path = {}
		end
		-- roaming: hunt down the nearest recent sighting by the monster side not searched yet
		if self.mode == "roam" then
			local m = self.manager
			self.searched = self.searched or {}
			local best, bestD
			for survivor, sighting in m.sightings do
				if now - sighting.time > HUNT_MEMORY or (self.searched[survivor] or -1) >= sighting.time then continue end
				if m:pursuer(survivor) then continue end   -- (another effigy is on to them)
				local d = flat(sighting.at - self.pos).Magnitude
				if not bestD or d < bestD then best, bestD = survivor, d end
			end
			if best then
				local sighting = m.sightings[best]
				self.searched[best] = sighting.time
				self.mode, self.pursuing, self.targetCell = "search", best, { self:cellOf(sighting.at) }
				self.path = {}
			end
		end
	end

	-- DECIDE where to go
	local maze = self.maze
	local cx, cz = self:cellOf(self.pos)
	local goal
	local quarryRoot = self.mode == "chase" and self.quarry and rootOf(self.quarry)
	local quarryAt = quarryRoot and Vector3.new(quarryRoot.Position.X, maze.floorY, quarryRoot.Position.Z)
	if quarryAt and now - self.lastSeenAt < 0.5 and self:canPass(self.pos, quarryAt) then
		goal = quarryAt
		self.path = {}
	else
		if self.mode == "roam" and now >= self.replanAt then self.path = {} end
		if #self.path == 0 then
			if (self.mode == "chase" or self.mode == "search") and self.targetCell then
				self.path = self:findPath(cx, cz, self.targetCell[1], self.targetCell[2])
				if #self.path == 0 and self.mode == "search" then self:roam() end
			end
			if self.mode == "roam" and #self.path == 0 then
				local tx, tz = self:pickRoamCell(cx, cz)
				self.roamGoal = { tx, tz }
				self.path = self:findPath(cx, cz, tx, tz)
				self.replanAt = now + REPLAN_EVERY
			end
			if #self.path > 0 and (self.pos - self:centerOf(cx, cz)).Magnitude > 0.5 then
				table.insert(self.path, 1, { cx, cz })
			end
		end
		local path = self.path
		while #path >= 2 and self:canPass(self.pos, self:centerOf(path[2][1], path[2][2])) do
			table.remove(path, 1)
		end
		goal = path[1] and self:centerOf(path[1][1], path[1][2])
	end

	-- MOVE, in stop-and-go fits
	local multiplier, style = self.gait:Step(dt)
	if self.model:GetAttribute("Style") ~= style then self.model:SetAttribute("Style", style) end
	if goal then
		local toGoal = flat(goal - self.pos)
		local step = self.def.speed * multiplier * dt
		if toGoal.Magnitude <= step then
			self.pos = Vector3.new(goal.X, self.pos.Y, goal.Z)
			if self.path[1] then table.remove(self.path, 1) end
		elseif step > 0 then
			self.pos += toGoal.Unit * step
		end
		if toGoal.Magnitude > 0.05 and multiplier > 0.05 then
			local facing = self.facing:Lerp(toGoal.Unit, math.min(1, dt * TURN_SPEED))
			self.facing = facing.Magnitude > 0.01 and facing.Unit or toGoal.Unit
		end
	end
	self:publish()
end

function Effigies:Step(dt)
	if #self.list == 0 then return end
	local survivors = self.survivors()
	-- what the monster side sees (shared by every effigy)
	self.sideTimer -= dt
	if self.sideTimer <= 0 and self.sideSees then
		self.sideTimer = SIDE_EVERY
		local now = os.clock()
		table.clear(self.spotted)
		for _, survivor in survivors do
			local root = present(survivor) and rootOf(survivor)
			if root and self.sideSees(root.Position, survivor) then
				self.spotted[survivor] = true
				self.sightings[survivor] = { at = Vector3.new(root.Position.X, self.maze.floorY, root.Position.Z), time = now }
			end
		end
	end
	for i = #self.list, 1, -1 do
		local e = self.list[i]
		if not e.active or not e.model or not e.model.Parent then
			if e.active then e:Destroy() end
			table.remove(self.list, i)
		else
			e:Step(dt, survivors)
		end
	end
end

return Effigies
