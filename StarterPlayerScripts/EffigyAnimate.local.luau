-- Moves and animates every Weeping Effigy's body on this computer (models tagged "Effigy").
--
-- 1. MOVEMENT. The server publishes where an effigy is in its "Pivot" attribute (it moves in fits and
--    starts: ServerStorage.EffigyGait); the body is shown INTERP_DELAY in the past, slid between
--    updates, as MonsterAnimate does for monsters. Its speed is measured from that, for the gait.
-- 2. THE GAIT (procedural: every joint's angle worked out each frame). A stone zombie that moves on
--    arms and legs, in stop-and-go fits (the server's ServerStorage.EffigyGait). Each go has its own
--    speed and gait (the "Style" attribute): a hunched STAGGER (long arms dangling and swinging), a
--    lower HUNCH, a CRAWL (bent low, the club hands planting on the floor and pulling it along in a
--    diagonal walk) or a BOUND (both hands plant, the legs hop through). In a stop it halts with its
--    limbs left mid-stride, and only the twitches move. Each step's reach and lift is a little
--    different, the right leg (the shorter one) drags its toes, and it lurches deeper as a go starts.
--    Feet and planted hands are placed by inverse kinematics, so they stay put on the floor as the
--    stride advances with distance travelled.
-- 3. TWITCHES. Every second or so a joint snaps (in a frame or two) to an odd angle and holds
--    it a moment before snapping back: the head most often, then shoulders, elbows, wrists, the
--    waist, now and then the whole body. Now and then a tremor shakes it all for a moment.
-- 4. WATCHED (its "Watched" attribute, set by the server): it stops dead, mid-stride, mid-twitch, on
--    that frame, and nothing moves until it's unwatched. If it was watched only a moment ago (you
--    glanced away and back), it may instead be found in one of the POSES: it moved while you
--    weren't looking.
-- 5. THE MONSTER SIDE'S MARK: over each of Stonecarver's effigies (not the sandbox's concepts), for
--    monsters and the Maze Master, a small stone diamond drawn on top of everything (fog, walls),
--    with an open eye above it while a survivor is watching it.
-- 6. PETRIFY ("PetrifyAt", "PetrifyWarning" from the server): it shudders harder and harder in the
--    pose it was in, its cracks glowing red (an outline), a single red eye opening from the crack in
--    its face (its "CrackEye" attachment), cracks spreading over the floor, and a loud crack heard
--    far off. When the server removes it (he's burst out of it) it breaks apart into its pieces,
--    flying outward, gone after a moment. Called off ("PetrifyAt" cleared), it all stops.
--
-- Angles: limbs measured from hanging straight down, positive = swung forward (so pi/2 = straight
-- ahead, pi = straight up). Rotating a joint about X by a adds a to that angle for everything below
-- it, so an upright torso tips *back* for a positive angle: the hunch is a negative waist angle.
-- The side view used below is (forward, up) in the body's own frame (forward = its LookVector).

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Sounds"))
local FxKit = require(script.Parent:WaitForChild("FxKit"))
local player = Players.LocalPlayer

---------------------------------------------------------------- tuning
local HUNCH_STAGGER = 0.4     -- waist forward lean (radians) when staggering...
local HUNCH_CRAWL = 1.1       -- ...and crawling
local CROUCH = 0.3            -- how low the crawl crouches (of the leg's length)
local REACH = 0.5             -- how far the legs swing (radians), at its set speed: long, slow strides
local LIFT = 0.13             -- how high a stepping foot lifts (of the leg's length)
local ARM_LIFT = 0.12         -- ...and a crawling hand (of the arm's length)
local ARM_AHEAD = 0.12        -- crawling hands plant this far ahead of the shoulders (of the arm's length)
local LIMP = 0.5              -- the right foot lifts this much less, and scuffs its toes
local STEP_VARY = 0.3         -- each step's reach varies by up to this much (0.3 = 30%)
-- each gait (the server picks one for each go): how crawled (0 = upright stagger, 1 = on its hands)
-- and whether it bounds (hands together, then feet together)
local STYLES = {
	stagger = { crawl = 0.05, bound = 0 },
	hunch = { crawl = 0.55, bound = 0 },
	crawl = { crawl = 1, bound = 0 },
	bound = { crawl = 1, bound = 1 },
}
local STYLE_EASE = 5          -- how fast it changes into a go's gait
local TWITCH_EVERY = { 0.5, 2.2 }   -- seconds between twitches: rare enough that each one startles
local TWITCH_HOLD = { 0.25, 1.6 }   -- how long a twitch holds
local TWITCH_SNAP = 40        -- how fast a twitch snaps to its angle and back (higher = jerkier)
local TREMOR_EVERY = { 5, 12 } -- seconds between tremors
local TREMOR = 0.06           -- how hard a tremor shakes the joints (radians)
local SNAP_GLANCE = 1.5       -- watched again within this many seconds of being watched...
local SNAP_CHANCE = 0.6       -- ...and it may be found in a new pose, this often
local INTERP_DELAY = 0.08

-- What snaps where, how often (weight) and how far at most (pitch, yaw, roll)
local TWITCHES = {
	{ "Neck", 4, Vector3.new(0.7, 1.2, 0.8) },
	{ "Waist", 1.3, Vector3.new(0.3, 0.45, 0.3) },
	{ "LeftShoulder", 1.4, Vector3.new(0.8, 0.4, 0.5) },
	{ "RightShoulder", 1.4, Vector3.new(0.8, 0.4, 0.5) },
	{ "LeftElbow", 1, Vector3.new(0.9, 0.2, 0.2) },
	{ "RightElbow", 1, Vector3.new(0.9, 0.2, 0.2) },
	{ "LeftWrist", 1, Vector3.new(1.0, 0.5, 0.5) },
	{ "RightWrist", 1, Vector3.new(1.0, 0.5, 0.5) },
	{ "Root", 0.6, Vector3.new(0.12, 0.3, 0.15) },
	{ "LeftHip", 0.4, Vector3.new(0.35, 0.2, 0.15) },
	{ "RightHip", 0.4, Vector3.new(0.35, 0.2, 0.15) },
}
local TWITCH_TOTAL = 0
for _, t in TWITCHES do TWITCH_TOTAL += t[2] end

-- THE POSES it can be caught in. hunch/crouch as the gait's (crouch: of the leg's length); feet:
-- (forward of the hip, lift) in leg lengths; arms: { upper arm, forearm, out to the side } as limb
-- angles; neck and waist: (pitch: + = back, yaw, roll)
local POSES = {
	{ -- reaching for you, head cocked
		hunch = 0.6, crouch = 0.12, footL = Vector2.new(0.22, 0), footR = Vector2.new(-0.2, 0),
		armL = { -0.3, 0.3, 0.25 }, armR = { 2.3, 2.5, 0.2 },
		neck = Vector3.new(0.9, -0.7, 0.7), waist = Vector2.new(0.5, 0.15),
	},
	{ -- clawing at its own head, crouched
		hunch = 1.0, crouch = 0.3, footL = Vector2.new(0.15, 0), footR = Vector2.new(-0.12, 0),
		armL = { 2.9, 3.4, 0.35 }, armR = { 2.5, 2.0, 0.45 },
		neck = Vector3.new(-0.3, 0.3, -0.9), waist = Vector2.new(-0.3, -0.2),
	},
	{ -- lunging along the floor, looking up at you sideways
		hunch = 1.4, crouch = 0.42, footL = Vector2.new(-0.3, 0), footR = Vector2.new(0.25, 0),
		armL = { 1.3, 1.1, 0.1 }, armR = { -0.2, 0.3, 0.3 },
		neck = Vector3.new(1.4, 1.2, 0.4), waist = Vector2.new(0.4, 0.3),
	},
	{ -- twisted and splayed, one foot raised
		hunch = 0.3, crouch = 0.15, footL = Vector2.new(0.05, 0), footR = Vector2.new(0.12, 0.18),
		armL = { 0.4, 1.3, 1.3 }, armR = { 0.2, -0.4, 1.0 },
		neck = Vector3.new(0.2, -1.3, -0.8), waist = Vector2.new(0.8, -0.3),
	},
	{ -- head thrown back, arms held out ahead
		hunch = 0.2, crouch = 0.08, footL = Vector2.new(0.1, 0), footR = Vector2.new(-0.08, 0),
		armL = { 1.3, 1.5, 0.05 }, armR = { 1.0, 1.7, 0.1 },
		neck = Vector3.new(1.5, 0.2, 0.8), waist = Vector2.new(0, 0.25),
	},
}

---------------------------------------------------------------- helpers
local function lerp(a, b, t) return a + (b - a) * t end
local function rand(range) return lerp(range[1], range[2], math.random()) end
local function ang(v: Vector2) return math.atan2(v.X, -v.Y) end           -- limb angle of a direction
local function dir(a) return Vector2.new(math.sin(a), -math.cos(a)) end    -- direction of a limb angle
local function rot(v: Vector2, a)                                          -- turn by a joint angle
	return Vector2.new(v.X * math.cos(a) - v.Y * math.sin(a), v.Y * math.cos(a) + v.X * math.sin(a))
end

-- Two-bone reach from origin toward target (lengths a then b): the angles of the two bones.
-- bend +1 = the middle joint forward (a knee), -1 = backward (an elbow)
local function ik(origin: Vector2, target: Vector2, a, b, bend)
	local d = target - origin
	local dist = math.clamp(d.Magnitude, math.abs(a - b) + 1e-3, a + b - 1e-3)
	local first = ang(d) + bend * math.acos(math.clamp((a * a + dist * dist - b * b) / (2 * a * dist), -1, 1))
	local mid = origin + dir(first) * a
	return first, ang(target - mid)
end

-- foot (or crawling hand) relative to its hip: planted for the first half of the cycle, sliding back
-- from +reach to -reach as the body goes forward, then arcing forward through the air
local function stepAt(phase, reach)
	if phase < 0.5 then return reach * (1 - 4 * phase), 0 end
	local q = (phase - 0.5) / 0.5
	return -reach * math.cos(math.pi * q), math.sin(math.pi * q)
end

---------------------------------------------------------------- per-effigy state
local effigies = {}

local function track(model)
	if effigies[model] then return end
	local j = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then j[d.Name] = d end
	end
	for _, name in { "Root", "Waist", "Neck", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow",
		"LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle" } do
		if not j[name] then
			-- (its parts may still be arriving: try again shortly)
			if model.Parent then task.delay(0.5, track, model) end
			return
		end
	end
	for _, name in { "LeftFoot", "RightFoot", "LeftHand", "RightHand" } do
		if not model:FindFirstChild(name, true) then
			if model.Parent then task.delay(0.5, track, model) end
			return
		end
	end
	for _, m in j do m.Transform = CFrame.identity end

	-- the rest pose, side view, in the body's own frame
	local pivot = model:GetPivot()
	local function side(p: Vector3)
		local o = pivot:PointToObjectSpace(p)
		return Vector2.new(-o.Z, o.Y)
	end
	local function at(name) local m = j[name] return side((m.Part0.CFrame * m.C0).Position) end
	local function bottom(part) return side(part.Position - Vector3.new(0, part.Size.Y / 2, 0)) end
	local floor = math.min(bottom(model:FindFirstChild("LeftFoot", true)).Y, bottom(model:FindFirstChild("RightFoot", true)).Y)
	local R = { floor = floor, waist = at("Waist"), root = at("Root") }
	for _, sd in { "Left", "Right" } do
		local s, e = at(sd .. "Shoulder"), at(sd .. "Elbow")
		local tip = bottom(model:FindFirstChild(sd .. "Hand", true))
		local h, k, a = at(sd .. "Hip"), at(sd .. "Knee"), at(sd .. "Ankle")
		R[sd] = {
			shoulder = s, upper = (e - s).Magnitude, fore = (tip - e).Magnitude,
			upperRest = ang(e - s), foreRest = ang(tip - e),
			hip = h, thigh = (k - h).Magnitude, shin = (a - k).Magnitude,
			thighRest = ang(k - h), shinRest = ang(a - k), ankleUp = a.Y - floor,
		}
	end

	effigies[model] = {
		model = model, j = j, rest = R, samples = {},
		legLength = R.Left.thigh + R.Left.shin,
		armLength = R.Left.upper + R.Left.fore,
		t = math.random() * 10, phase = math.random(), speed = 0, lastSpeed = 0, lurch = 0,
		crawl = 0, bound = 0, pace = 1,
		offsets = { legL = 0, legR = 0.5, armL = 0.5, armR = 0 },
		steps = {}, lastPhase = {},
		twitch = {}, twitchAt = 0, tremorAt = rand(TREMOR_EVERY), tremorUntil = 0,
		tilt = (math.random() < 0.5 and -1 or 1) * rand({ 0.2, 0.45 }),
		frozen = false, unwatchedAt = -100,
	}
	local s = effigies[model]
	local function record()
		local cf = model:GetAttribute("Pivot")
		if typeof(cf) ~= "CFrame" then return end
		table.insert(s.samples, { t = os.clock(), cf = cf })
		if #s.samples > 20 then table.remove(s.samples, 1) end
	end
	record()
	model:GetAttributeChangedSignal("Pivot"):Connect(record)
end

local function smoothPivot(s)
	local samples = s.samples
	local n = #samples
	if n == 0 then return nil end
	local at = os.clock() - INTERP_DELAY
	if at >= samples[n].t then return samples[n].cf end
	for i = n - 1, 1, -1 do
		local a, b = samples[i], samples[i + 1]
		if at >= a.t then
			if (b.cf.Position - a.cf.Position).Magnitude > 20 then return b.cf end
			return a.cf:Lerp(b.cf, (at - a.t) / (b.t - a.t))
		end
	end
	return samples[1].cf
end

---------------------------------------------------------------- posing
-- Sets every joint from a pose description P (see POSES; the gait makes one each frame too, with
-- arm angles worked out already) plus the twitches and tremor.
local function apply(s, P)
	s.lastP = P
	local j, R = s.j, s.rest
	local L = s.legLength
	local drop = P.crouch * L
	local tw = s.twitch
	local function off(name)
		local t = tw[name]
		local v = t and t.now or Vector3.zero
		if s.tremor > 0 then
			v += Vector3.new(math.noise(s.t * 31, #name), math.noise(s.t * 29, #name + 7), math.noise(s.t * 33, #name + 13)) * s.tremor
		end
		return v
	end
	local function set(name, pitch, yaw, roll)
		local o = off(name)
		j[name].Transform = CFrame.Angles(pitch + o.X, yaw + o.Y, roll + o.Z)
	end

	-- body: the root drops (bending the legs), the waist hunches forward
	local o = off("Root")
	j.Root.Transform = CFrame.new(0, -drop, 0) * CFrame.Angles(o.X, o.Y, (P.rootRoll or 0) + o.Z)
	set("Waist", -P.hunch, P.waist.X, P.waist.Y)
	set("Neck", P.neck.X, P.neck.Y, P.neck.Z)

	-- legs: each foot where P says, by IK from its hip (knee forward); the ankle keeps the foot flat
	for _, sd in { "Left", "Right" } do
		local r = R[sd]
		local foot = P["foot" .. sd:sub(1, 1)]
		local hip = r.hip + Vector2.new(0, -drop)
		local target = Vector2.new(hip.X + foot.X * L, R.floor + r.ankleUp + foot.Y * L)
		local thigh, shin = ik(hip, target, r.thigh, r.shin, 1)
		local hipA = thigh - r.thighRest
		local kneeA = shin - thigh + r.thighRest - r.shinRest
		local spread = (sd == "Left" and -1 or 1) * (P.spread or 0.05)
		set(sd .. "Hip", hipA, 0, spread)
		set(sd .. "Knee", kneeA, 0, 0)
		set(sd .. "Ankle", -(hipA + kneeA) - (sd == "Right" and (P.scuff or 0) or 0), 0, -spread)
	end

	-- arms: world limb angles -> joint angles (the shoulder hangs from the hunched torso)
	for _, sd in { "Left", "Right" } do
		local r = R[sd]
		local arm = P["arm" .. sd:sub(1, 1)]
		local upper, fore, out = arm[1], arm[2], arm[3]
		local shoulderA = upper + P.hunch - r.upperRest
		local elbowA = fore - upper + r.upperRest - r.foreRest
		local side = sd == "Left" and -1 or 1
		set(sd .. "Shoulder", shoulderA, 0, side * out)
		set(sd .. "Elbow", math.max(elbowA, -0.15), 0, 0)
		if j[sd .. "Wrist"] then set(sd .. "Wrist", arm[4] or 0, 0, 0) end
	end
end

local function shoulderAt(s, sd, hunch, crouch)
	local R = s.rest
	local waist = R.waist + Vector2.new(0, -crouch * s.legLength)
	return waist + rot(R[sd].shoulder - R.waist, -hunch)
end

---------------------------------------------------------------- the gait
local function gait(s, dt)
	local speed = s.speed
	local L, A = s.legLength, s.armLength
	-- always in mid-stride: stopped, the limbs stay where they were (the stride just doesn't advance)
	local move = 1

	-- the gait of this go
	local style = STYLES[s.model:GetAttribute("Style")] or STYLES.stagger
	s.crawl += (style.crawl - s.crawl) * math.min(1, dt * STYLE_EASE)
	s.bound += (style.bound - s.bound) * math.min(1, dt * STYLE_EASE)
	local crawl = s.crawl

	-- a surge forward lurches it deeper, a stall rocks it back
	local accel = (speed - s.lastSpeed) / math.max(dt, 1e-3)
	s.lastSpeed = speed
	s.lurch += (math.clamp(accel * 0.012, -0.2, 0.4) - s.lurch) * math.min(1, dt * 8)

	-- the stride advances with distance travelled
	-- (a go's speed sets the stride; stopping keeps the last one)
	if speed > 4 then s.pace += (math.clamp(speed / 20, 0.5, 2) - s.pace) * math.min(1, dt * 4) end
	local reach = L * math.sin(REACH * lerp(0.8, 1.3, (s.pace - 0.5) / 1.5))
	local stride = math.max(1.5, 4 * reach)
	s.phase = (s.phase + dt * speed / stride) % 1

	-- each limb's place in the cycle: a diagonal walk (left arm with the right leg), or bounding
	-- (both hands together, then both feet); changes of gait shuffle the limbs into place
	local targets = {
		legL = lerp(0, 0.5, s.bound), legR = 0.5,
		armL = lerp(0.5, 0, s.bound), armR = 0,
	}
	local phases = {}
	for limb, target in targets do
		s.offsets[limb] += (target - s.offsets[limb]) * math.min(1, dt * 6)
		local p = (s.phase + s.offsets[limb]) % 1
		-- a new step: its own reach and lift
		if not s.steps[limb] or (s.lastPhase[limb] < 0.5 and p >= 0.5) then
			s.steps[limb] = { reach = 1 + (math.random() * 2 - 1) * STEP_VARY, lift = rand({ 0.5, 1.4 }) }
		end
		s.lastPhase[limb] = p
		phases[limb] = p
	end

	-- feet
	local function foot(limb, limp)
		local step = s.steps[limb]
		local x, up = stepAt(phases[limb], reach * step.reach)
		return Vector2.new(x / L, up * LIFT * step.lift * move * (1 - limp))
	end
	local footL, footR = foot("legL", 0), foot("legR", LIMP)
	-- the body sinks so a planted, straight leg still reaches the floor, and crouches to crawl
	local planted = math.max(phases.legL < 0.5 and math.abs(footL.X) or 0, phases.legR < 0.5 and math.abs(footR.X) or 0)
	local crouch = math.max(crawl * CROUCH, 1 - math.sqrt(math.max(0, 1 - planted * planted))) + 0.02 * crawl
	local hunch = lerp(HUNCH_STAGGER, HUNCH_CRAWL, crawl) + s.lurch

	-- arms: crawling, each hand plants on the floor ahead of its shoulder and pulls back (IK, elbow
	-- back); staggering, they dangle and swing, lagging behind the body
	local function arm(limb, sd)
		local r = s.rest[sd]
		local step = s.steps[limb]
		local p = phases[limb]
		local sh = shoulderAt(s, sd, hunch, crouch)
		local x, up = stepAt(p, reach * step.reach)
		local target = Vector2.new(sh.X + ARM_AHEAD * A + x, s.rest.floor + 0.25 + up * ARM_LIFT * A * step.lift * move)
		local upperIK, foreIK = ik(sh, target, r.upper, r.fore, -1)
		local swing = math.sin(p * math.pi * 2 + math.pi / 2) * 0.28 * move
		local upperD = swing + 0.05
		local foreD = upperD + 0.18 + math.sin(p * math.pi * 2 - 0.6) * 0.2 * move
		local out = lerp(0.06, 0.16, crawl)
		local wrist = lerp(math.sin(p * math.pi * 2 - 1.2) * 0.3 * move, -0.25, crawl)
		return { lerp(upperD, upperIK, crawl), lerp(foreD, foreIK, crawl), out, wrist }
	end

	local p = s.phase * math.pi * 2
	return {
		hunch = hunch, crouch = crouch, footL = footL, footR = footR,
		armL = arm("armL", "Left"), armR = arm("armR", "Right"),
		spread = lerp(0.04, 0.1, crawl),
		scuff = LIMP * 0.5 * footR.Y / math.max(LIFT * 0.5, 1e-3),
		rootRoll = math.sin(p) * 0.07 * move,
		waist = Vector2.new(-math.sin(p) * 0.18 * move, -math.sin(p) * 0.05 * move),
		-- the head looks ahead from the hunch (tipped back), cocked to one side, wandering
		neck = Vector3.new(hunch * 0.75 + math.noise(s.t * 0.4, 1) * 0.3, math.noise(s.t * 0.3, 2) * 0.5, s.tilt + math.noise(s.t * 0.5, 3) * 0.2),
	}
end

local function twitches(s, dt)
	local busy = s.speed < 8 and 0.6 or 1     -- stalled, it twitches more
	if s.t >= s.twitchAt then
		s.twitchAt = s.t + rand(TWITCH_EVERY) * busy
		local r = math.random() * TWITCH_TOTAL
		for _, t in TWITCHES do
			r -= t[2]
			if r <= 0 then
				local m = t[3]
				local hold = TWITCH_HOLD[1] + (TWITCH_HOLD[2] - TWITCH_HOLD[1]) * math.random() ^ 2
				s.twitch[t[1]] = {
					now = s.twitch[t[1]] and s.twitch[t[1]].now or Vector3.zero,
					to = Vector3.new((math.random() * 2 - 1) * m.X, (math.random() * 2 - 1) * m.Y, (math.random() * 2 - 1) * m.Z),
					untilT = s.t + hold,
				}
				break
			end
		end
	end
	for name, t in s.twitch do
		local goal = s.t < t.untilT and t.to or Vector3.zero
		t.now = t.now:Lerp(goal, math.min(1, dt * TWITCH_SNAP))
		if s.t >= t.untilT and t.now.Magnitude < 0.01 then s.twitch[name] = nil end
	end
	if s.t >= s.tremorAt then
		s.tremorAt = s.t + rand(TREMOR_EVERY)
		s.tremorUntil = s.t + rand({ 0.2, 0.5 })
	end
	s.tremor = s.t < s.tremorUntil and TREMOR or 0
end

---------------------------------------------------------------- the monster side's mark
local RED = Color3.fromRGB(255, 40, 30)
local marks = Instance.new("Folder")      -- (in the workspace: PlayerGui is emptied on respawn)
marks.Name = "EffigyMarks"
marks.Parent = workspace

local function onMonsterSide()
	local role = player:GetAttribute("Role")
	return role == Config.Roles.Monster or role == Config.Roles.MazeMaster
end

local function updateMark(model, s)
	local want = model.Name == "WeepingEffigy" and onMonsterSide() and model.PrimaryPart ~= nil
	if not want then
		if s.mark then s.mark:Destroy() s.mark = nil end
		return
	end
	if not s.mark then
		local gui = Instance.new("BillboardGui")
		gui.Name = "EffigyMark"
		gui.Size = UDim2.fromOffset(30, 34)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Adornee = model.PrimaryPart
		gui.StudsOffsetWorldSpace = Vector3.new(0, 8.5, 0)
		local stone = Instance.new("Frame")
		stone.Name = "Stone"
		stone.AnchorPoint = Vector2.new(0.5, 1)
		stone.Position = UDim2.new(0.5, 0, 1, -4)
		stone.Size = UDim2.fromOffset(10, 10)
		stone.Rotation = 45
		stone.BackgroundColor3 = Color3.fromRGB(165, 160, 150)
		stone.BorderSizePixel = 0
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(40, 36, 34)
		stroke.Thickness = 2
		stroke.Parent = stone
		stone.Parent = gui
		local eye = Instance.new("Frame")
		eye.Name = "Eye"
		eye.AnchorPoint = Vector2.new(0.5, 0)
		eye.Position = UDim2.new(0.5, 0, 0, 0)
		eye.Size = UDim2.fromOffset(26, 13)
		eye.BackgroundColor3 = Color3.fromRGB(245, 245, 250)
		eye.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = eye
		local eyeStroke = Instance.new("UIStroke")
		eyeStroke.Color = Color3.fromRGB(30, 26, 26)
		eyeStroke.Thickness = 2
		eyeStroke.Parent = eye
		local pupil = Instance.new("Frame")
		pupil.AnchorPoint = Vector2.new(0.5, 0.5)
		pupil.Position = UDim2.fromScale(0.5, 0.5)
		pupil.Size = UDim2.fromOffset(8, 8)
		pupil.BackgroundColor3 = Color3.fromRGB(20, 16, 16)
		pupil.BorderSizePixel = 0
		local pupilRound = Instance.new("UICorner")
		pupilRound.CornerRadius = UDim.new(1, 0)
		pupilRound.Parent = pupil
		pupil.Parent = eye
		eye.Parent = gui
		gui.Parent = marks
		s.mark = gui
	end
	s.mark.Eye.Visible = model:GetAttribute("Watched") == true
end

---------------------------------------------------------------- Petrify: the crack, and bursting apart
local crackFolder = Instance.new("Folder")
crackFolder.Name = "EffigyCracks"
crackFolder.Parent = workspace

local function playAt(name, at)
	local def = Sounds[name]
	if not def then return end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = at
	holder.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. def.id
	sound.Volume = def.volume or 1
	sound.PlaybackSpeed = def.speed or 1
	if def.range then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = def.range
	end
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 6)
end

local function petrifyingSince(model)
	local at = model:GetAttribute("PetrifyAt")
	if not at then return nil end
	local k = workspace:GetServerTimeNow() - at
	if k > (model:GetAttribute("PetrifyWarning") or 0.8) + 1 then return nil end
	return k
end

local function endCrack(s)
	local c = s.crack
	if not c then return end
	for _, thing in { c.eye, c.outline, c.floor } do if thing then thing:Destroy() end end
	if c.copy then c.copy:Destroy() end
	s.crack = nil
end

local function crack(model, s, dt, k)
	local warning = model:GetAttribute("PetrifyWarning") or 0.8
	if not s.crack then
		local c = { cfs = {} }
		model.Archivable = true
		c.copy = model:Clone()
		local attachment = model:FindFirstChild("CrackEye", true)
		c.attachment = attachment
		c.scale = model:GetScale()
		local eye = Instance.new("Part")
		eye.Name = "CrackEye"
		eye.Shape = Enum.PartType.Ball
		eye.Material = Enum.Material.Neon
		eye.Color = RED
		eye.Anchored, eye.CanCollide, eye.CanQuery, eye.CanTouch, eye.CastShadow = true, false, false, false, false
		eye.Size = Vector3.one * 0.05
		local light = Instance.new("PointLight")
		light.Color = RED
		light.Range = 14
		light.Brightness = 3
		light.Parent = eye
		eye.Parent = crackFolder
		c.eye = eye
		local outline = Instance.new("Highlight")
		outline.Adornee = model
		outline.FillTransparency = 1
		outline.OutlineColor = RED
		outline.OutlineTransparency = 1
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Parent = crackFolder
		c.outline = outline
		local floor = FxKit.flat("EffigyFloorCracks", "floor_cracks", crackFolder)
		FxKit.tint(floor, Color3.fromRGB(30, 20, 18), 1, 1)
		c.floor = floor
		s.crack = c
		if k < 0.5 then playAt("EffigyCrack", model:GetPivot().Position) end   -- (heard through the fog)
	end
	local c = s.crack
	local p = math.clamp(k / warning, 0, 1)
	local hidden = model:GetAttribute("FogState") == "hidden"
	c.hidden = hidden
	-- shuddering in the pose it was caught in
	s.t += dt
	s.tremor = 0.04 + 0.14 * p
	apply(s, s.lastP or POSES[1])
	-- the eye opening in the crack in its face
	local at = c.attachment and c.attachment.WorldPosition or (model:GetPivot().Position + Vector3.new(0, 5, 0))
	c.eye.Size = Vector3.one * (0.08 + 0.42 * math.sqrt(p)) * c.scale
	c.eye.CFrame = CFrame.new(at)
	c.eye.Transparency = hidden and 1 or 0
	c.eye.PointLight.Enabled = not hidden
	c.outline.OutlineTransparency = hidden and 1 or (1 - 0.85 * p)
	local pivot = model:GetPivot().Position
	local m = workspace:FindFirstChild("Maze")
	local y = (m and m:GetAttribute("FloorY") or 0) + 0.06
	FxKit.place(c.floor, Vector3.new(pivot.X, y, pivot.Z), 2 + 6 * p)
	FxKit.tint(c.floor, Color3.fromRGB(30, 20, 18), 1, hidden and 1 or (0.9 - 0.6 * p))
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then c.cfs[part.Name] = part.CFrame end
	end
end

-- He's burst out of it: the copy taken when it started cracking, put where its pieces last were,
-- flies apart. The pieces are moved here, not by physics (anchored, colliding with nothing: big
-- stone pieces loose in the physics shoved characters about): thrown out and up, falling, bouncing
-- once or twice on the floor, tumbling to a stop, fading at the end.
local RUBBLE_TIME = 2.5       -- seconds the pieces last
local RUBBLE_FADE = 0.6       -- ...fading out over the last of them
local GRAVITY = 70
local function burst(s)
	local c = s.crack
	if not c or not c.copy or c.hidden then return end
	local copy = c.copy
	c.copy = nil
	local center = Vector3.zero
	local n = 0
	for _, cf in c.cfs do center += cf.Position n += 1 end
	center = n > 0 and center / n or Vector3.zero
	for _, d in copy:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Attachment") then d:Destroy() end
	end
	local m = workspace:FindFirstChild("Maze")
	local floorY = m and m:GetAttribute("FloorY") or 0
	local pieces = {}
	for _, part in copy:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		part.CFrame = c.cfs[part.Name] or part.CFrame
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		if part.Name == "HumanoidRootPart" then continue end
		local out = (part.Position - center) * Vector3.new(1, 0, 1)
		out = out.Magnitude > 0.1 and out.Unit or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
		table.insert(pieces, {
			part = part,
			v = out * (12 + math.random() * 12) + Vector3.new(0, 10 + math.random() * 12, 0),
			spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 8,
			rest = math.min(part.Size.X, part.Size.Y, part.Size.Z) / 2,   -- (lies on its thinnest side)
		})
	end
	CollectionService:RemoveTag(copy, "Effigy")
	CollectionService:RemoveTag(copy, "HiddenByFog")
	copy.Name = "EffigyRubble"
	copy.Parent = crackFolder
	local born = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		local age = os.clock() - born
		if age > RUBBLE_TIME or not copy.Parent then
			connection:Disconnect()
			copy:Destroy()
			return
		end
		local fade = math.clamp((age - (RUBBLE_TIME - RUBBLE_FADE)) / RUBBLE_FADE, 0, 1)
		for _, p in pieces do
			p.v -= Vector3.new(0, GRAVITY * dt, 0)
			local cf = p.part.CFrame
			local at = cf.Position + p.v * dt
			local ground = floorY + p.rest
			if at.Y < ground then                       -- on the floor: bounce low, slide, slow
				at = Vector3.new(at.X, ground, at.Z)
				p.v = Vector3.new(p.v.X * 0.55, math.max(0, -p.v.Y * 0.3), p.v.Z * 0.55)
				p.spin *= 0.6
			end
			local turn = p.spin * dt
			p.part.CFrame = CFrame.new(at) * CFrame.Angles(turn.X, turn.Y, turn.Z) * cf.Rotation
			p.part.LocalTransparencyModifier = fade
		end
	end)
end

---------------------------------------------------------------- the loop


RunService.PreSimulation:Connect(function(dt)
	for model, s in effigies do
		if not model.Parent then
			if s.crack then burst(s) end          -- (burst apart for Petrify)
			endCrack(s)
			if s.mark then s.mark:Destroy() end
			effigies[model] = nil
			continue
		end
		updateMark(model, s)
		local petrify = petrifyingSince(model)
		if petrify then
			crack(model, s, dt, petrify)
			continue
		elseif s.crack then
			endCrack(s)                           -- (called off)
		end
		-- watched: stop dead, on this frame (or, just glanced at again, be found in a new pose)
		if model:GetAttribute("Watched") then
			if not s.frozen then
				s.frozen = true
				if os.clock() - s.unwatchedAt < SNAP_GLANCE and math.random() < SNAP_CHANCE then
					s.twitch = {}
					s.tremor = 0
					apply(s, POSES[math.random(#POSES)])
				end
			end
			continue
		end
		if s.frozen then
			s.frozen = false
			s.unwatchedAt = os.clock()
		end

		local cf = smoothPivot(s)
		if cf then
			if s.shown and dt > 0 then
				local moved = (cf.Position - s.shown.Position) * Vector3.new(1, 0, 1)
				local measured = math.min(moved.Magnitude / dt, 60)
				s.speed += (measured - s.speed) * math.min(1, dt * 10)
			end
			s.shown = cf
			model:PivotTo(cf)
		end
		s.t += dt
		twitches(s, dt)
		apply(s, gait(s, dt))
	end
end)

CollectionService:GetInstanceAddedSignal("Effigy"):Connect(function(m) task.defer(track, m) end)
CollectionService:GetInstanceRemovedSignal("Effigy"):Connect(function(m)
	local s = effigies[m]
	if not s then return end
	effigies[m] = nil
	if s.crack then burst(s) end              -- (burst apart for Petrify)
	endCrack(s)
	if s.mark then s.mark:Destroy() end
end)
for _, m in CollectionService:GetTagged("Effigy") do task.defer(track, m) end
