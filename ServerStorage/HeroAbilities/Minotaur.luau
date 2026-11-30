-- THE MINOTAUR's abilities on the server (his numbers: ReplicatedStorage.HeroData.Minotaur).
-- Each handler gets (ctx, cast): see Abilities for both.
--
-- TEAR ASUNDER: auto-targeted, the same catch as Fear Eater's Devour (AutoCatch), without the fear.
--
-- DEVASTATING CHARGE: the direction is locked when he uses it. The path is planned here: a ray along
-- it at waist height against everything that stops a monster player (walls, shut doors, the
-- sanctuaries' barriers; not crushing walls), stopping def.bodyRadius short, and never into a
-- sanctuary. His body (a sphere of def.bodyRadius) is swept along it too, so he stops where it
-- first touches; a wall (not a door) it touches within def.ricochetAngle degrees of the surface
-- there (a face, or a wall's rounded end) is glanced off: the next leg runs the reflected way, up to def.ricochets times (ReplicatedStorage.ChargePath: the path is a list of
-- points, "ChargePath" on his body). After the windup he's carried along it at def.speed (the
-- player's computer moves their character, MonsterControls; SpeedCheck lets it). Every frame the
-- path so far is checked (the server's own idea of where he is, not the client's): every survivor
-- within def.halfWidth of any leg run so far, not behind its start and not past its end, in a
-- clear line from it, outside sanctuaries, is
-- TRAMPLED - caught ("Trampled" to everyone's computer: a thump), and he runs on CARRYING them on
-- his horns ("ChargeCarry" on his body: their UserIds, in the order caught) to where the charge ends,
-- where they're broken into pieces (each computer's own). Their body is kept until then (the catch's
-- RELEASE: a little past the planned end) and removed just after he stops. A stun calls the
-- charge off where he is (they break there). Then he reels for def.recovery, and the cooldown starts. (Monster players
-- only for now: AI monsters don't charge yet.)
--
-- DOORS during a charge: the path is planned again every frame, so it follows them both ways.
--   - A door counts as shut from the moment it starts to close (its slab starting to rise: the
--     moment Doors makes it block routes and nudges anyone in it), not from when the slab is high
--     enough for the ray to hit: its closed shape is checked instead (closingDoorAhead).
--   - So which side of it his middle is on when it starts to close decides: still short of it, he
--     stops def.bodyRadius before it (at once, if he's already that close: the door's nudge then
--     puts his character on his side); already past its middle, he carries on.
--   - Nobody beyond where he stops is caught: the catch has a flat front at the end of his path,
--     so it can't reach round a door (or wall) he stopped at.
--   - A door (shut or closing) is never glanced off: he stops at it.
--   - The rest of the path (ricochets included) is what's planned again from where he is.
--   - A shut door that finishes opening before he gets to it lets him through: the path grows again.
--     (One still opening is in the way: it's solid until it's fully down.)
--
-- THUNDERING STEPS (passive; Abilities.update calls it ten times a second for each Minotaur, player
-- or AI): his speed is worked out from how far monster.pos moved since the last call; at or above
-- def.minSpeed (and not killing), every survivor within def.radius, in a clear line, outside
-- sanctuaries, not encrypted or held, gets "StompSlowUntil" (server time, def.linger from now) and
-- "StompSlow" (def.slow), which Movement applies.
--
-- CRUSH: the landing point is the aimed point (cast.point; or straight ahead at full range),
-- brought within def.range; where he can't stand (a wall or too close to one, a sanctuary), the
-- nearest spot he can (ReplicatedStorage.CrushLanding: his aiming preview shows the same spot). He leaps (monster:LeapStart:
-- the player's computer carries their character over the walls); at def.windup every survivor
-- within def.radius of the landing, in a clear line from it, outside sanctuaries and not
-- encrypted, is STUNNED for def.stun ("StunnedUntil": Movement holds them, Abilities refuses their
-- abilities). Everyone's computer is told ("CrushImpact").

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AutoCatch = require(ServerStorage.AutoCatch)
local Protection = require(ReplicatedStorage.Protection)
local ChargePath = require(ReplicatedStorage.ChargePath)
local CrushLanding = require(ReplicatedStorage.CrushLanding)

local handlers = {}

local function flat(v) return v * Vector3.new(1, 0, 1) end

---------------------------------------------------------------- Tear Asunder
function handlers.TearAsunder(ctx, cast)
	return AutoCatch.run(ctx, cast)
end

---------------------------------------------------------------- Devastating Charge
local chargeRays = RaycastParams.new()
chargeRays.FilterType = Enum.RaycastFilterType.Include
chargeRays.RespectCanCollide = true
chargeRays.CollisionGroup = "MonsterPlayers"     -- (what stops a monster player stops the charge)

-- How far along `dir` from `from` the nearest CLOSING door is (one whose slab has started to rise:
-- shut as far as routes go, though the slab may still be below the ray), within `limit`; or nil.
-- Its closed shape, flat: a ray against a box (the slab where it will stand).
local function closingDoorAhead(ctx, from, dir, limit)
	local nearest = nil
	for _, door in ctx.match.maze.doors or {} do
		if door.state ~= "moving" or door.open or not door.closedCF then continue end
		local half = door.part.Size / 2
		local o = door.closedCF:PointToObjectSpace(Vector3.new(from.X, door.closedCF.Y, from.Z))
		local d = door.closedCF:VectorToObjectSpace(dir)
		local t0, t1 = 0, limit
		local inside = true
		for _, axis in { "X", "Z" } do
			local oa, da, h = o[axis], d[axis], half[axis]
			if math.abs(da) < 1e-6 then
				if math.abs(oa) > h then inside = false break end
			else
				local a, b = (-h - oa) / da, (h - oa) / da
				if a > b then a, b = b, a end
				t0, t1 = math.max(t0, a), math.min(t1, b)
				if t0 > t1 then inside = false break end
			end
		end
		if inside then
			-- (starting inside the slab's footprint: he's mid-doorway. Already past its middle - the
			-- line down its thin side, the way through the doorway - it's behind him)
			local thin = half.X < half.Z and "X" or "Z"
			local ahead = math.abs(d[thin]) < 1e-6 or -o[thin] / d[thin] >= 0
			if t0 > 0 or ahead then
				local at = math.max(t0, 0)
				if not nearest or at < nearest then nearest = at end
			end
		end
	end
	return nearest
end

-- a wall he can glance off: not a door, nor a sanctuary's barrier ("Wards")
local function glanceable(ctx, part)
	if part.CollisionGroup == "Wards" then return false end
	for _, door in ctx.match.maze.doors or {} do
		if door.part == part then return false end
	end
	return true
end

-- One leg of a charge from `from` along `dir`, at most `budget` studs: where it ends, and the way
-- the next leg goes if it glances off a wall here (`canGlance`), or nil if he stops here. His body
-- (a sphere of def.bodyRadius at waist height) is swept along it: he stops where it first touches
-- a wall, shut or closing door, and never inside a sanctuary. A wall he touches within
-- def.ricochetAngle of running along it (judged by the face of the wall where he touches it) he
-- glances off. (floor-level points)
local function chargeLeg(ctx, from, dir, def, budget, canGlance)
	local maze = ctx.match.maze
	chargeRays.FilterDescendantsInstances = { maze.model }
	local r = def.bodyRadius
	-- (the sphere's bottom clear of the floor. Swept from BACK studs behind him: a sweep ignores
	-- whatever it starts touching, and the path is planned again from wherever he is - right up
	-- against what stops him, at the end. What it starts touching from back there is behind him,
	-- like the wall he's just glanced off.)
	local BACK = 1
	local start = Vector3.new(from.X, maze.floorY + r + 2, from.Z) - dir * BACK
	local body = workspace:Spherecast(start, r, dir * (budget + BACK), chargeRays)
	local stop = body and math.max(0, body.Distance - BACK) or budget
	local glance = body
	-- (a backstop: a wall his body already overlaps, which the sweep can't see - the line down his
	-- middle stops def.bodyRadius short of it, as charges used to)
	local ray = workspace:Raycast(Vector3.new(from.X, maze.floorY + 3, from.Z), dir * budget, chargeRays)
	if ray and ray.Distance - r < stop - 0.05 then
		stop, glance = math.max(0, ray.Distance - r), nil
	end
	local door = closingDoorAhead(ctx, from, dir, stop + r)
	if door and door - r < stop then
		stop, glance = math.max(0, door - r), nil
	end
	if glance and canGlance and glanceable(ctx, glance.Instance) then
		-- (the maze's walls all run along X or Z: the surface touched is taken as the face it's on,
		-- so the rounded corner of a post standing half a stud proud of the wall doesn't turn a
		-- slide along the wall into a stop, and a wall's end met head-on still stops him)
		local n = flat(glance.Normal)
		local normal = math.abs(n.X) >= math.abs(n.Z) and Vector3.new(math.sign(n.X), 0, 0) or Vector3.new(0, 0, math.sign(n.Z))
		local into = -dir:Dot(normal)   -- sine of the angle to the wall
		if into > 0.01 and into <= math.sin(math.rad(def.ricochetAngle)) then
			-- where he's def.bodyRadius off the face's plane (touching a post's rounded corner he's a
			-- little nearer: back along the way he came until he isn't). Kept on the line he came along
			-- (the path is planned again from the leg's own direction every frame: anything off it would
			-- creep); the next leg's sweep starts touching the wall, so it doesn't see it.
			local onFace = (from + dir * stop - glance.Position):Dot(normal)
			-- (it may be a little behind where he is now, when the path is planned again from right
			-- by it: it's still on the leg he's on, so the path stays as it was)
			local back = math.min(stop + BACK, math.max(0, (r - onFace) / into))
			local at = from + dir * (stop - back)
			local stopped = ctx.stopOutsideSanctuaries(from, at)
			if flat(stopped - at).Magnitude < 0.1 then
				return at, (dir - normal * 2 * dir:Dot(normal)).Unit
			end
			return stopped, nil
		end
	end
	return ctx.stopOutsideSanctuaries(from, from + dir * stop), nil
end

-- The whole path of a charge from `from` along `dir`, with up to `glances` ricochets and `budget`
-- studs: { from, ..., where it ends } (ChargePath)
local function chargePath(ctx, from, dir, def, glances, budget)
	local points = { from }
	local at = from
	budget = budget or def.maxDistance
	glances = glances or def.ricochets
	while true do
		local to, nextDir = chargeLeg(ctx, at, dir, def, budget, glances > 0)
		table.insert(points, to)
		budget -= flat(to - at).Magnitude
		if not nextDir or budget <= 1 then break end
		at, dir, glances = to, nextDir, glances - 1
	end
	return points
end

-- the survivors a charge from `a` to `b` (floor points) touches now. `stop`: how far along it the
-- charge can go at most (its planned end, plus his reach): nobody further on is touched, so the catch
-- never reaches past the wall or door he stops at.
local function touched(ctx, a, b, def, caught, stop)
	local objectives = ctx.match.objectives
	local length = flat(b - a).Magnitude
	local dir = length > 0.01 and flat(b - a).Unit or Vector3.zero
	local list = {}
	for _, survivor in ctx.match.survivors() do
		if caught[survivor] or survivor:GetAttribute("Seized") or Protection.encrypted(survivor) then continue end
		local root = ctx.rootOf(survivor)
		if not root or objectives:IsSafe(root.Position) then continue end
		local offset = flat(root.Position - a)
		local along = offset:Dot(dir)
		if along < -1 or along > stop then continue end         -- behind where he set off, or past the end
		local closest = a + dir * math.clamp(along, 0, length)
		if flat(root.Position - closest).Magnitude <= def.halfWidth and not ctx.wallBetween(closest, root.Position) then
			table.insert(list, survivor)
		end
	end
	return list
end

function handlers.Charge(ctx, cast)
	local monster, def, hero = cast.monster, cast.def, cast.hero
	if not (monster and monster.ChargeWindup and monster.pos) or not monster.active then return false end
	local who = cast.user or monster
	local dir = cast.aim
	local match = ctx.match
	local token = {}
	monster.chargeToken = token
	if monster.model then monster.model:SetAttribute("ChargeCarry", nil) end   -- (before "ChargeAt": nobody from the last one)
	monster:ChargeWindup(dir, def, chargePath(ctx, monster.pos, dir, def))

	task.delay(def.windup, function()
		if ctx.match ~= match then return end
		if monster.chargeToken ~= token then             -- stunned in the windup: called off
			if monster.ChargeEnd then monster:ChargeEnd(monster.pos, 0) end
			ctx.setCooldown(who, "Secondary", def.cooldown)
			return
		end
		local path = chargePath(ctx, monster.pos, dir, def)
		local total = ChargePath.length(path)
		monster:ChargeGo(path, math.max(0.05, total / def.speed))
		local started = os.clock()
		local caught = {}
		local carried, carryIds = {}, {}       -- (their bodies, removed when he stops; their UserIds)
		local at, stunned = path[1], false
		while true do
			task.wait()
			if ctx.match ~= match then return end
			if monster.chargeToken ~= token then
				stunned = true
				break
			end
			local s = math.min(total, (os.clock() - started) * def.speed)
			local legDir, leg
			at, legDir, leg = ChargePath.at(path, s)
			-- the rest of the path again from here: shorter if a door started closing ahead, longer if
			-- one ahead finished opening (their computer is told: it steers for the new path)
			local ahead = chargePath(ctx, at, legDir, def, def.ricochets - (leg - 1), def.maxDistance - s)
			local changed = #ahead ~= #path - leg + 1
			if not changed then
				for i = 2, #ahead do
					if flat(ahead[i] - path[leg + i - 1]).Magnitude > 0.5 then changed = true break end
				end
			end
			if changed then
				-- (the leg he's on goes on from its start: `at` is on it, so drop `at` itself)
				local rebuilt = table.move(path, 1, leg, 1, {})
				if #ahead >= 2 then
					table.move(ahead, 2, #ahead, #rebuilt + 1, rebuilt)
				else
					table.insert(rebuilt, at)
				end
				path, total = rebuilt, ChargePath.length(rebuilt)
				s = math.min(s, total)
				at, legDir, leg = ChargePath.at(path, s)
				monster:ChargeGo(path, math.max(0.05, total / def.speed))
			end
			-- everyone touched by the legs run so far (the one he's on only up to just ahead of him)
			for i = 1, leg do
				local a = path[i]
				local legLength = flat(path[i + 1] - a).Magnitude
				local b = i < leg and path[i + 1] or at + legDir * def.reach
				for _, survivor in touched(ctx, a, b, def, caught, legLength + def.reach) do
					caught[survivor] = true
					local root = ctx.rootOf(survivor)
					-- (carried to the end: the body is kept a little past where the charge is planned to
					-- end - it's removed below when he really stops - and they choose where to respawn
					-- trample.DONE after that. A door opening ahead can make it run longer: then the body
					-- may go first, and they just vanish from his horns.)
					local left = (total - s) / def.speed
					local kill = { RELEASE = left + 0.5, DONE = left + hero.trample.DONE }
					if monster:Trample(survivor, kill) then
						if root then table.insert(carried, root.Parent) end
						table.insert(carryIds, tostring(survivor.UserId))
						if monster.model then monster.model:SetAttribute("ChargeCarry", table.concat(carryIds, ",")) end
						ctx.fx:FireAllClients("Trampled", survivor.UserId, legDir)
					end
				end
			end
			if s >= total then break end
		end
		if monster.chargeToken == token then monster.chargeToken = nil end
		monster:ChargeEnd(at, stunned and 0 or def.recovery)
		ctx.setCooldown(who, "Secondary", def.cooldown)
		-- (everyone's computer breaks the carried apart now; their bodies go just after, as a kill's do)
		task.delay(0.3, function()
			for _, character in carried do
				if character and character.Parent then character:Destroy() end
			end
		end)
	end)
	-- (a placeholder: the real cooldown is set when the charge ends)
	return true, nil, def.windup + def.maxDistance / def.speed + def.recovery + def.cooldown
end

---------------------------------------------------------------- Thundering Steps
function handlers.ThunderingSteps(ctx, monster, def, now)
	local pos = monster.pos
	if not pos then return end
	local last = monster.stepsLast
	monster.stepsLast = { pos = pos, at = now }
	if not last or now <= last.at then return end
	local speed = flat(pos - last.pos).Magnitude / (now - last.at)
	if speed < def.minSpeed or speed > 200 or not monster.active then return end   -- (200: a teleport, not a step)
	if monster.killUntil or (monster.Killing and monster:Killing()) then return end
	local objectives = ctx.match.objectives
	local until_ = workspace:GetServerTimeNow() + def.linger
	for _, survivor in ctx.match.survivors() do
		local root = ctx.rootOf(survivor)
		if not root or survivor:GetAttribute("Seized") or Protection.encrypted(survivor) then continue end
		if flat(root.Position - pos).Magnitude > def.radius or objectives:IsSafe(root.Position) then continue end
		if ctx.wallBetween(pos, root.Position) then continue end
		survivor:SetAttribute("StompSlowUntil", until_)
		survivor:SetAttribute("StompSlow", def.slow)
	end
end

---------------------------------------------------------------- Crush
function handlers.Crush(ctx, cast)
	local monster, def = cast.monster, cast.def
	if not (monster and monster.LeapStart and monster.pos) or not monster.active then return false end
	local from = monster.pos
	local want = cast.point or (from + cast.aim * def.range)
	local to = CrushLanding.find(from, Vector3.new(want.X, from.Y, want.Z), def, ctx.match.maze.model)
	monster:LeapStart(from, to, def)
	local match = ctx.match
	task.delay(def.windup, function()
		if ctx.match ~= match then return end
		local objectives = match.objectives
		local now = workspace:GetServerTimeNow()
		for _, survivor in match.survivors() do
			local root = ctx.rootOf(survivor)
			if not root or survivor:GetAttribute("Seized") or Protection.encrypted(survivor) then continue end
			if objectives:IsSafe(root.Position) or flat(root.Position - to).Magnitude > def.radius then continue end
			if ctx.wallBetween(to, root.Position) then continue end
			survivor:SetAttribute("StunnedUntil", math.max(survivor:GetAttribute("StunnedUntil") or 0, now + def.stun))
		end
		ctx.fx:FireAllClients("CrushImpact", cast.user and cast.user.UserId or 0, to, def.radius)
	end)
	return true
end

return handlers
