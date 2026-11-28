-- SURVIVOR BOTS' ABILITIES: when a bot uses its hero's abilities. Only the choosing is here; using one
-- goes through Abilities.use, the very path a player's key press takes (the same checks, cooldowns
-- and handlers in HeroAbilities), so a bot's abilities are exactly a player's.
--
--   BotAbilities.has(heroId)               -- is there a brain for this hero?
--   BotAbilities.think(bot, heroId, sense) -- every frame (SurvivorBot:Step), for a bot that casts
--                                             (Match: Config.AI_SURVIVORS_CASTING of them). Escapes are
--                                             checked every frame; the rest THINK_EVERY seconds.
--     sense = { root, eye (its eye point), monsters, wards (WardEyes or nil), now, target, collecting }
--
-- KAI:
--   ENCRYPT - it's about to be caught, and isn't in a sanctuary: a Devour is winding up at it (the
--             warning a player gets on screen, "DevourTargetAt"), or a monster with no wall between
--             is within ENCRYPT_DANGER studs (FEARED_DANGER while it's feared: Devour reaches feared
--             survivors from much further)
--   EMP     - it sees a working ward close enough for the pulse to catch (within the EMP's radius,
--             less EMP_MARGIN, with no wall between)
--   SCANNER - whenever it's ready: aimed at the nearby cells it hasn't seen yet (the way that covers
--             the most of them, nearer ones counting more); if it's seen all round, at the cells it
--             can't see right now. "Seen" is the bot's own record: every cell centre within
--             Config.VIEW_RANGE it has had a clear line to.
-- Never while encrypted (any other ability would end it).
--
-- RAIDER: Flourish as soon as a monster it can see is in range, Treasure Hunt while not headed for
-- a visible relic, and Whip when there's a wall grapple along the current route.
--
-- DEMOLITIONIST:
--   FLASH GRENADE - whenever it's ready: thrown at the cell within its range whose surroundings
--             (the reveal's radius) hold the most cells it hasn't seen yet, nearer the landing
--             counting more; if it's seen all round, the most cells it can't see right now
--   BREACH    - heading for a relic (collect mode): a breachable wall of the cell it stands in
--             whose opening would shorten the route there by BREACH_SAVING cells or more. It waits
--             by the wall for the fuse, then re-plans through the gap
--   THE BIG ONE - set down behind it at the relic it's collecting (in the first BIG_ONE_LATE seconds, so not
--             at a false relic, which springs at the first touch), when a working ward sees it there
--   DETONATE  - its bomb is armed and a monster it can see stands in the blast (no wall between
--             it and the bomb, BLAST_MARGIN inside the edge), or the relic it guarded is collected

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Config)
local Heroes = require(ReplicatedStorage.Heroes)
local Movement = require(ReplicatedStorage.Movement)
local Protection = require(ReplicatedStorage.Protection)
local Abilities = require(ServerStorage.Abilities)
local WhipHit = require(ServerStorage.WhipHit)
local MazeLayout = require(ServerStorage.MazeLayout)

local ENCRYPT_DANGER = 15   -- studs: a monster this close (and in sight) is about to catch it
local FEARED_DANGER = 40    -- studs: ...or this close while it's feared
local THINK_EVERY = 0.2     -- seconds between choices of the other abilities
local EMP_MARGIN = 5        -- studs: a ward must be this far inside the EMP's radius
local LOOK_EVERY = 0.5      -- seconds between updates of which cells it sees
local SCAN_HEADINGS = 16    -- directions it weighs a scan in
local BREACH_SAVING = 4     -- cells: a breach must cut the walk to a relic by at least this much
local BLAST_MARGIN = 3      -- studs: a monster this far inside the Big One's reach sets it off
local BIG_ONE_LATE = 1      -- seconds into collecting a relic after which it's too late to set the Big One down

local BotAbilities = {}

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- a clear line between two points at eye height (walls only)
local function clear(bot, from, to)
	local a = Vector3.new(from.X, bot.maze.floorY + 3, from.Z)
	local b = Vector3.new(to.X, bot.maze.floorY + 3, to.Z)
	return workspace:Raycast(a, b - a, bot.rays) == nil
end

-- Which cells it sees now (bot.inView), and every one it has ever seen (bot.seenCells)
local function look(bot, sense)
	if sense.now < (bot.lookAt or 0) then return end
	bot.lookAt = sense.now + LOOK_EVERY
	bot.seenCells = bot.seenCells or {}
	bot.inView = {}
	local maze = bot.maze
	for x = 1, maze.n do
		for z = 1, maze.n do
			local c = bot:centerOf(x, z)
			if flat(c - sense.eye).Magnitude <= Config.VIEW_RANGE and clear(bot, sense.eye, c) then
				bot.inView[x * 1000 + z] = true
				bot.seenCells[x * 1000 + z] = true
			end
		end
	end
end

-- The way to aim a scan: covers the most cells `wanted(x, z)`, nearer ones counting more; nil if none
local function bestHeading(bot, sense, def, wanted)
	local maze = bot.maze
	local cos = math.cos(math.rad(def.cone / 2))
	local best, bestScore = nil, 0
	for i = 1, SCAN_HEADINGS do
		local a = (i - 1) / SCAN_HEADINGS * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local score = 0
		for x = 1, maze.n do
			for z = 1, maze.n do
				if not wanted(x, z) or bot.objectives:IsBlocked(x, z) then continue end
				local offset = flat(bot:centerOf(x, z) - sense.root.Position)
				local d = offset.Magnitude
				if d <= def.range and d > 1 and offset.Unit:Dot(dir) >= cos then
					score += 1 - d / (def.range * 1.5)     -- (nearer counts more)
				end
			end
		end
		if score > bestScore then best, bestScore = dir, score end
	end
	return best
end

local brains = {}

function brains.Kai(bot, sense)
	local hero = Heroes.get("Kai")
	local root, now = sense.root, sense.now
	if Protection.encrypted(bot) then return end
	local safe = bot.objectives:IsSafe(root.Position)

	-- ENCRYPT: about to be caught (every frame)
	if not safe and Abilities.ready(bot, "Ultimate") then
		local serverNow = workspace:GetServerTimeNow()
		local targeted = serverNow - (bot:GetAttribute("DevourTargetAt") or -math.huge) <= (bot:GetAttribute("DevourWindup") or 0)
		local feared = (bot:GetAttribute("FearedUntil") or 0) > serverNow
		local danger = feared and FEARED_DANGER or ENCRYPT_DANGER
		local close = false
		for _, monster in sense.monsters do
			if monster.pos and flat(monster.pos - root.Position).Magnitude <= danger and clear(bot, sense.eye, monster.pos) then
				close = true
				break
			end
		end
		if (targeted or close) and Abilities.use(bot, "Ultimate", flat(root.CFrame.LookVector)) then return end
	end

	if now < (bot.abilityThinkAt or 0) then return end
	bot.abilityThinkAt = now + THINK_EVERY
	look(bot, sense)

	-- EMP: a working ward in sight, within the pulse
	local emp = hero.abilities.Secondary
	if sense.wards and Abilities.ready(bot, "Secondary") then
		for _, ward in sense.wards.list do
			local d = flat(ward.center - root.Position).Magnitude
			if sense.wards:Working(ward) and d <= emp.radius - EMP_MARGIN and d <= Config.VIEW_RANGE
				and clear(bot, sense.eye, ward.center) then
				if Abilities.use(bot, "Secondary", flat(root.CFrame.LookVector)) then return end
			end
		end
	end

	-- SCANNER: on cooldown, at cells it hasn't seen, or else at ones it can't see now
	local scan = hero.abilities.Primary
	if Abilities.ready(bot, "Primary") then
		local seen, inView = bot.seenCells or {}, bot.inView or {}
		local dir = bestHeading(bot, sense, scan, function(x, z) return not seen[x * 1000 + z] end)
			or bestHeading(bot, sense, scan, function(x, z) return not inView[x * 1000 + z] end)
		if dir then Abilities.use(bot, "Primary", dir) end
	end
end

local MIN_GRAPPLE_PROGRESS = 4
local GRAPPLE_TURN_MARGIN = 8
local GRAPPLE_ANGLES = { 0, -18, 18, -35, 35, -55, 55 }

-- Check the walls ahead and to either side of this leg of the route.
-- Favor forward progress and leave clearance at the wall and the next turn.
local function grappleHeading(bot, sense, def)
	if not sense.target then return nil end
	local offset = flat(sense.target - sense.root.Position)
	if offset.Magnitude < MIN_GRAPPLE_PROGRESS then return nil end
	local forward, routeLength = offset.Unit, offset.Magnitude
	for i = 2, #bot.path do
		local cell = bot.path[i]
		local to = flat(bot:centerOf(cell[1], cell[2]) - sense.root.Position)
		local ahead = to:Dot(forward)
		if (to - forward * ahead).Magnitude > 2.5 or ahead <= routeLength then break end
		routeLength = ahead
	end
	local margin = bot.mode == "collect" and #bot.path == 0 and 0 or GRAPPLE_TURN_MARGIN
	local side = forward:Cross(Vector3.yAxis)
	local bestAim, bestScore = nil, MIN_GRAPPLE_PROGRESS
	for _, degrees in GRAPPLE_ANGLES do
		local angle = math.rad(degrees)
		local aim = forward * math.cos(angle) + side * math.sin(angle)
		local hit = WhipHit.trace(bot.maze, bot.objectives, sense.monsters, sense.root.Position, aim, def, bot.rays)
		if hit.kind ~= "wall" or -aim:Dot(hit.normal) < 0.5 then continue end
		local pull = aim * (hit.t - WhipHit.WALL_STOP_SHORT)
		local ahead = pull:Dot(forward)
		local lateral = (pull - forward * ahead).Magnitude
		if ahead <= 0 or ahead > routeLength + margin or lateral > bot.maze.S * 0.45 then continue end
		local score = routeLength - (forward * routeLength - pull).Magnitude
		if score > bestScore then bestAim, bestScore = aim, score end
	end
	return bestAim
end

function brains.Sara(bot, sense)
	if Movement.held(bot) then return end
	local kit = Heroes.get("Sara").abilities
	local root = sense.root
	if Abilities.ready(bot, "Ultimate") then
		for _, monster in sense.monsters do
			-- (only a monster it can see: in a clear line from its eyes)
			if monster.active and monster.pos and flat(monster.pos - root.Position).Magnitude <= kit.Ultimate.range
				and clear(bot, sense.eye, monster.pos) then
				if Abilities.use(bot, "Ultimate", root.CFrame.LookVector) then return end
			end
		end
	end

	if sense.collecting or sense.now < (bot.abilityThinkAt or 0) then return end
	bot.abilityThinkAt = sense.now + THINK_EVERY

	local relic = bot.mode == "collect" and bot.relic
	if Abilities.ready(bot, "Secondary") and not (relic and not relic.collected
		and relic.model.Parent and bot.objectives:CanSee(root.Position, root.CFrame.LookVector, relic)) then
		Abilities.use(bot, "Secondary", root.CFrame.LookVector)
	end
	if Abilities.ready(bot, "Primary") then
		local aim = grappleHeading(bot, sense, kit.Primary)
		if aim then Abilities.use(bot, "Primary", aim) end
	end
end

-- The breachable wall panels, by the cell either side and the side of it: [x * 1000 + z .. side] = part
local function breachPanels(bot)
	local maze = bot.maze
	if bot.breachPanelsOf ~= maze then
		bot.breachPanelsOf, bot.breachPanels = maze, {}
		for part, panel in maze.wallPanels do
			if part:GetAttribute("Breachable") then
				local d = panel.dir
				bot.breachPanels[(panel.x * 1000 + panel.z) .. d[3]] = part
				bot.breachPanels[((panel.x + d[1]) * 1000 + panel.z + d[2]) .. d[4]] = part
			end
		end
	end
	return bot.breachPanels
end

-- A wall of its cell to breach on the way to `relic`: -> the point to aim at, or nil
local function breachPoint(bot, root, relic)
	local cx, cz = bot:cellOf(root.Position)
	if cx == relic.x and cz == relic.z then return nil end
	local function goal(x, z) return x == relic.x and z == relic.z end
	local route = bot:search(cx, cz, goal)
	if not route or #route <= BREACH_SAVING then return nil end
	local panels, walls = breachPanels(bot), bot.maze.walls
	local best, bestSaving = nil, BREACH_SAVING - 1
	for _, d in MazeLayout.DIRS do
		local part = walls[cx][cz][d[3]] and panels[(cx * 1000 + cz) .. d[3]]
		if not part or not part.Parent or not bot.maze.wallPanels[part] then continue end
		local via = bot:search(cx + d[1], cz + d[2], goal)
		local saving = via and #route - (#via + 1)
		if saving and saving > bestSaving then
			best, bestSaving = bot:centerOf(cx, cz) + Vector3.new(d[1], 0, d[2]) * (bot.maze.S / 2), saving
		end
	end
	return best
end

-- Where to throw a flash: the cell centre within range with the most `wanted` cells round it
local function flashPoint(bot, sense, def, wanted)
	local maze, from = bot.maze, sense.root.Position
	local cx, cz = bot:cellOf(from)
	local reach, around = math.ceil(def.range / maze.S), math.ceil(def.revealRadius / maze.S)
	local best, bestScore = nil, 0
	for x = math.max(1, cx - reach), math.min(maze.n, cx + reach) do
		for z = math.max(1, cz - reach), math.min(maze.n, cz + reach) do
			local landing = bot:centerOf(x, z)
			if flat(landing - from).Magnitude > def.range then continue end
			local score = 0
			for wx = math.max(1, x - around), math.min(maze.n, x + around) do
				for wz = math.max(1, z - around), math.min(maze.n, z + around) do
					if not wanted(wx, wz) or bot.objectives:IsBlocked(wx, wz) then continue end
					local d = flat(bot:centerOf(wx, wz) - landing).Magnitude
					if d <= def.revealRadius then score += 1 - d / (def.revealRadius * 1.5) end
				end
			end
			if score > bestScore then best, bestScore = landing, score end
		end
	end
	return best
end

function brains.Demolitionist(bot, sense)
	if Movement.held(bot) then return end
	local kit = Heroes.get("Demolitionist").abilities
	local root, now = sense.root, sense.now

	-- DETONATE (every frame): a monster it can see in the blast, or the guarded relic taken
	local bombAt = bot:GetAttribute("DetonationAt")
	if bombAt and bot:GetAttribute("DetonationState") == "Armed" then
		local guarded = bot.bigOneRelic
		local fire = guarded ~= nil and guarded.collected
		for _, monster in sense.monsters do
			if fire then break end
			fire = monster.active and monster.pos ~= nil
				and flat(monster.pos - bombAt).Magnitude <= kit.Ultimate.stunRadius - BLAST_MARGIN
				and clear(bot, bombAt, monster.pos)
				and flat(monster.pos - sense.eye).Magnitude <= Config.VIEW_RANGE and clear(bot, sense.eye, monster.pos)
		end
		if fire and Abilities.use(bot, "Ultimate", flat(root.CFrame.LookVector)) then
			bot.bigOneRelic = nil
			return
		end
	end

	if now < (bot.abilityThinkAt or 0) then return end
	bot.abilityThinkAt = now + THINK_EVERY
	look(bot, sense)

	-- after a breach: the route to the relic through the gap (SurvivorBot only re-plans a relic it sees)
	local waited = bot.breachWait
	if waited and now >= waited.at then
		bot.breachWait = nil
		local r = waited.relic
		if bot.mode == "collect" and bot.relic == r and not r.collected and r.model.Parent then
			local cx, cz = bot:cellOf(root.Position)
			bot.path = bot:search(cx, cz, function(x, z) return x == r.x and z == r.z end) or {}
			bot.goalPoint = r.center + Vector3.new(2.5, 0, 0)
		end
	end

	local relic = bot.mode == "collect" and bot.relic
	if relic and (relic.collected or not relic.model.Parent) then relic = nil end

	-- THE BIG ONE: by the relic it has just started collecting (so it's real), while a ward watches
	if relic and relic.collector == bot and os.clock() - (relic.collectStartedAt or 0) <= BIG_ONE_LATE
		and sense.wards and not bombAt and Abilities.ready(bot, "Ultimate") then
		if sense.wards:Sees(root.Position) then
			local away = flat(root.Position - relic.center)     -- (behind it, not on the relic)
			if Abilities.use(bot, "Ultimate", away.Magnitude > 0.1 and away.Unit or -flat(root.CFrame.LookVector)) then
				bot.bigOneRelic = relic
				return
			end
		end
	end

	-- BREACH: a wall in the way of a relic it's heading for
	if relic and not sense.collecting and Abilities.ready(bot, "Secondary") then
		local point = breachPoint(bot, root, relic)
		if point and Abilities.use(bot, "Secondary", flat(point - root.Position).Unit, point) then
			bot.path = {}                                     -- wait by it, then re-plan through the gap
			bot.goalPoint = root.Position
			bot.breachWait = { at = now + kit.Secondary.fuse + 0.15, relic = relic }
			return
		end
	end

	-- FLASH GRENADE: on cooldown, where it knows least
	local flash = kit.Primary
	if Abilities.ready(bot, "Primary") then
		local seen, inView = bot.seenCells or {}, bot.inView or {}
		local point = flashPoint(bot, sense, flash, function(x, z) return not seen[x * 1000 + z] end)
			or flashPoint(bot, sense, flash, function(x, z) return not inView[x * 1000 + z] end)
		if point then
			local offset = flat(point - root.Position)
			Abilities.use(bot, "Primary", offset.Magnitude > 0.1 and offset.Unit or flat(root.CFrame.LookVector), point)
		end
	end
end

function BotAbilities.has(heroId)
	return brains[heroId] ~= nil
end

function BotAbilities.think(bot, heroId, sense)
	local brain = brains[heroId]
	if brain then brain(bot, sense) end
end

return BotAbilities
