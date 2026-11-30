-- THE MINOTAUR on players' computers: how his body moves (MonsterAnimate slides it into place and
-- calls `animate` here every frame), and how his abilities look. Everything is procedural (no
-- animation files): each frame works out the joints' Transforms. His numbers and the kill's timing
-- are in HeroData.Minotaur.
--
--   WALKING  - a heavy, stiff-legged stomp (his legs are single pieces: they swing from the hips,
--              and the body drops as they spread so the hooves stay on the floor), arms swinging
--              against them, the weight rolling side to side; he leans in with speed, and breathes
--              when standing. Chasing ("Mode" chase), he drops his head, horns first, arms out.
--   TEAR ASUNDER - ("DevourAt"/"DevourGo", as Devour) rears back with his arms spread wide for the
--              windup, then lunges, arms closing.
--   THE KILL - ("KillStart"/"KillVictim") he grabs them and lifts them overhead, lying face up
--              in his fists: his left fist round their upper chest, his right round their shins
--              (his arms close in to fit them: gripSpread). They struggle as he pulls his fists
--              apart, and they're torn in two (Victims.tear), arms flung apart.
--   DEVASTATING CHARGE - ("ChargeAt" ...) for the windup he lowers his horns and paws the floor,
--              and a red LANE shows his path to the wall ("ChargePath": every leg, bent where he'll
--              glance off a wall), a pair of horns repeated along it pointing the way he'll go
--              (anyone who can see him sees it; his side always); then he gallops along it, kicking
--              up dust, with a crash and a puff of dust at each ricochet; at the wall ("ChargeEnd") a
--              burst of dust and he reels, shaking his head. Survivors he TRAMPLES ("Trampled", from
--              the server: a thump and dust) he carries on his horns ("ChargeCarry": lying back
--              across them, struggling, later ones further out) to where the charge ends
--              ("ChargeEnd"), where they're smashed into pieces flying back off the wall
--              (Victims.shatter).
--   CRUSH    - ("LeapAt" ...) he crouches, leaps in a high arc with his arms going up overhead, and
--              slams them down as he lands. For the last moments a red RING shows where, drawn
--              above the fog and the walls, to his side and to survivors near it; at the impact a
--              shockwave runs out over it ("CrushImpact").
--   THUNDERING STEPS - (his passive: survivors near him as he walks are slowed) each hoof landing
--              sends a ring of light brown dust out across the floor to the slow's radius, with a
--              puff where he stands (only while you can see him).
--   SOUNDS   - (ReplicatedStorage.Sounds) a thump as each hoof lands, walking or charging; the
--              Charge's snort, bellow and crash into the wall; Crush's snort and its slam; a thump
--              for each survivor trampled. Heard wherever they come from, fog or not (they fade
--              with distance): his telegraphs are meant to be heard.
--   AIMING CRUSH - (hold E) a thin circle shows his range and a ring where he'd land, both drawn
--              above the fog and the walls (so you can aim into places you can't see), and the
--              camera comes loose: the screen's edges pan it over his range (IsometricCamera's
--              "CameraPanRange"), easing back onto him when E is let go.
--   LANDING SHAKE - Crush's impact shakes the screen of the Minotaur who landed and of anyone
--              (survivor or monster player) within SHAKE_RANGE of it, harder the closer.
--
-- Joints (ServerStorage.MinotaurRig): Root (the root to the torso), Neck, Left/RightShoulder,
-- Left/RightHip, all Motor6Ds whose frames are lined up with the body (facing -Z), so Transform
-- angles are in body axes: about X tips forward (negative) or back, swings a limb forward
-- (positive) or back; about Z the left limb goes out with a negative angle, the right with positive.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))
local Heroes = require(ReplicatedStorage:WaitForChild("Heroes"))
local Characters = require(ReplicatedStorage:WaitForChild("Characters"))
local ChargePath = require(ReplicatedStorage:WaitForChild("ChargePath"))
local CrushLanding = require(ReplicatedStorage:WaitForChild("CrushLanding"))
local Sounds = require(ReplicatedStorage:WaitForChild("Sounds"))
local Victims = require(script.Parent.Parent:WaitForChild("Victims"))
local FxKit = require(script.Parent.Parent:WaitForChild("FxKit"))

local HERO = Heroes.list.Minotaur
local STEPS = HERO.passive
local K = HERO.kill
local CHARGE = HERO.abilities.Secondary
local CRUSH = HERO.abilities.Ultimate
local player = Players.LocalPlayer
local fxEvent = Net.event("AbilityFx")

---------------------------------------------------------------- tuning
local LEG_SWING   = 0.5     -- radians the legs swing walking...
local LEG_RUN     = 0.6     -- ...and at full speed (the stride follows: a planted hoof sweeps back
                            -- 2 x leg length x sin(swing) a step, so it doesn't slide)
local ARM_SWING   = 0.3     -- radians the arms swing against them
local ARMS_OUT    = 0.1     -- radians the arms hang out from his sides (they're huge)
local FULL_SPEED  = 20      -- speed that counts as "full speed" (his walk is 70% of 24, about 17, and a
                            -- chase boost goes on top)
local LEAN        = 0.14    -- radians he leans in at full speed
local ROLL        = 0.07    -- radians his weight rocks onto the planted leg each step: his legs can't
                            -- bend, so that's what lifts the other hip, and its hoof clears the floor
                            -- as it swings forward (a lumbering waddle)
local REACH_EASE  = 4       -- how quickly the chase pose comes and goes
local HEAD_DOWN   = 0.35    -- radians his head drops chasing (horns forward)
local GALLOP_RATE = 3.2     -- full leg cycles a second, charging
local THROW_SPEED = 22      -- how fast the torn halves fly apart (studs per second)
local REMAINS_TIME = 6      -- seconds the pieces lie about
local SHATTER_SPEED = 30    -- how fast the pieces of someone he carried fly back off the wall
local CARRY_OUT   = 0.9     -- studs out from his face the first one he carries lies (their back on it)...
local CARRY_EACH  = 1.4     -- ...and each one after a little further out
local CARRY_STRUGGLE = 0.55 -- how hard they thrash on his horns (Victims.flail's power)
local RED = Color3.fromRGB(255, 45, 30)
local DUST = Color3.fromRGB(150, 130, 105)
local STEP_DUST = Color3.fromRGB(200, 168, 122)   -- Thundering Steps' clouds: light brown
local STEP_PULSE_TIME = 0.75                      -- seconds a step's dust ring takes to spread
-- The charge lane's HORNS: his own head seen from above - a broad skull and stout horns hooking
-- forward - drawn flat on it again and again, horns pointing the way he'll charge, drifting that way
-- through the windup. A smooth silhouette (assets/textures/Minotaur/charge_horns.png, made by
-- tools/textures/charge_horns.py: white, so it's tinted here), one flat decal per mark.
local HORN_IMAGE   = "rbxassetid://85352954011119"
local HORN_SIZE    = Vector2.new(13.2, 6.6)   -- studs across (the lane is 14) and deep (its picture is 2:1)
local HORN_COLOR   = Color3.fromRGB(255, 45, 25)   -- (a decal doesn't glow like the neon lane: deeper and more opaque)
local HORN_EVERY   = 10        -- studs between their middles
local HORN_START   = 7         -- studs ahead of him the first one's middle can be
local HORN_SCROLL  = 12        -- studs a second they drift forward
local SHAKE_RANGE = 40      -- studs from Crush's landing within which screens shake (fading out to here)
local SHAKE_MAX   = 1.6     -- studs the camera jolts at the landing itself
local PAN_MARGIN  = 25      -- studs past his range the camera can pan while aiming (to see the ring's edge)
local ABOVE_FOG = 1.3       -- studs above the wall tops the Crush ring floats (fog and walls never hide it)
local CRACK_COLOR = Color3.fromRGB(25, 18, 14)   -- the cracks Crush leaves in the floor...
local CRACK_TIME  = 4       -- ...fading over this many seconds
-- THE GRIP: the victim is held in his fists, the middle of their body this many studs above the grip
-- point on each fist (the fist reaches about 1.1 above it): their body runs through the top half of
-- each fist, so the knuckles close round their back
local GRIP_LIFT   = 0.5
local FLAIL_POWER = 0.6     -- how wildly they struggle up there (1 = Victims.flail's full thrashing,
                            -- which swings their feet down into his arms)
local GRIP_STRAIN = 0.06    -- his fists pull this much further apart (of the grip's span) before the rip

local function lerp(a, b, t) return a + (b - a) * t end
local function smooth(x) x = math.clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- Seconds since `start` (server time). In Studio, a number in the Workspace attribute `hold` freezes
-- every Minotaur at that moment instead, for screenshots: "KillPreviewAt", "DevourPreviewAt",
-- "CastPreviewAt" (his Charge and Crush).
local IS_STUDIO = RunService:IsStudio()
local function clock(start, hold)
	local held = IS_STUDIO and workspace:GetAttribute(hold)
	if typeof(held) == "number" then return held end
	return workspace:GetServerTimeNow() - start
end

local folder = Instance.new("Folder")
folder.Name = "MinotaurEffects"
folder.Parent = workspace

local function maze() return workspace:FindFirstChild("Maze") end
local function floorY()
	local m = maze()
	return m and m:GetAttribute("FloorY") or 0
end
local function wallTop()
	local m = maze()
	return floorY() + (m and m:GetAttribute("WallHeight") or 7)
end
local function onMonsterSide()
	local role = player:GetAttribute("Role")
	return role == Config.Roles.Monster or role == Config.Roles.MazeMaster
end

local function part(name, size, color, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color or RED
	p.Transparency = transparency or 0
	p.Size = size or Vector3.one * 0.2
	p.Parent = folder
	return p
end

-- A flat bar on the floor (or any height) from a to b
local function bar(p, a, b, width)
	local length = (b - a).Magnitude
	p.Size = Vector3.new(width, 0.1, math.max(length, 0.05))
	local mid = (a + b) / 2
	p.CFrame = length > 0.01 and CFrame.lookAt(mid, mid + (b - a).Unit) or CFrame.new(mid)
end

-- A flat triangle a, b, c (floor points), drawn with two WedgeParts w1, w2 (made by `wedge`)
local function wedge(name, color, transparency)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
	w.Material = Enum.Material.Neon
	w.Color = color or RED
	w.Transparency = transparency or 0
	w.Parent = folder
	return w
end

-- A flat right triangle on the floor with its right angle at c and its legs c -> c + u and
-- c -> c + v, as one WedgePart (its right angle is at the bottom back edge; thickness along the
-- normal). Too small: hidden.
local function rightTriangle(w, c, u, v, thickness)
	if u.Magnitude < 0.02 or v.Magnitude < 0.02 then
		w.Size = Vector3.zero
		w.CFrame = CFrame.new(c)
		return
	end
	local y, z = v.Unit, -u.Unit
	w.Size = Vector3.new(thickness, v.Magnitude, u.Magnitude)
	w.CFrame = CFrame.fromMatrix(c + u / 2 + v / 2, y:Cross(z), y, z)
end

-- A puff of dust at `at`
local function dustBurst(at, count, speed, color)
	local p = part("Dust", Vector3.one * 0.2, color or DUST, 1)
	p.Position = at
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color or DUST)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 40)
	e.Drag = 4
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	Debris:AddItem(p, 2)
end

-- A sound from a point in the world (ReplicatedStorage.Sounds), cleaned up when it ends
local function playAt(name, at)
	local def = Sounds[name]
	if not def or typeof(at) ~= "Vector3" then return end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = at
	holder.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume or 1
	s.PlaybackSpeed = def.speed or 1
	if def.range then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 10
		s.RollOffMaxDistance = def.range
	end
	s.Parent = holder
	s:Play()
	Debris:AddItem(holder, def.stopAfter or 6)
end

-- Raised above the fog: drawn `raise` studs higher and shifted back toward the camera by as much,
-- so on screen it still sits where it would on the floor
local function aboveFog(y)
	local raise = wallTop() + ABOVE_FOG - y
	local d = Config.CAMERA_DIRECTION
	return Vector3.new(d.X, 0, d.Z) * (raise / d.Y) + Vector3.yAxis * raise
end

local Minotaur = {}
local animate = {}
Minotaur.animate = animate

---------------------------------------------------------------- setup
-- Measured in the rest pose: his legs' length (hip to the floor), and where each fist is on its arm
function animate.setup(model, s)
	local mt = { joints = {}, t = math.random() * 10, phase = 0, reach = 0, fists = {} }
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then mt.joints[d.Name] = d end
	end
	local scale = model:GetScale()
	local box, size = model:GetBoundingBox()
	local bottom = box.Position.Y - size.Y / 2
	local hip = mt.joints.LeftHip
	mt.legLength = hip and ((hip.Part0.CFrame * hip.C0).Position.Y - bottom) or 5 * scale
	mt.hipOut = hip and math.abs(model:GetPivot():PointToObjectSpace((hip.Part0.CFrame * hip.C0).Position).X) or 1.6 * scale
	mt.floor = bottom - model:GetPivot().Position.Y            -- (his root's height off the floor, negated)
	local pivot = model:GetPivot()
	for _, side in { "Left", "Right" } do
		local arm = model:FindFirstChild(side .. "Arm")
		local shoulder = mt.joints[side .. "Shoulder"]
		if arm and shoulder then
			local offset = Vector3.new(0, -(arm.Size.Y / 2 - 0.9 * scale), -0.3 * scale)
			local at = pivot:PointToObjectSpace((shoulder.Part0.CFrame * shoulder.C0).Position)
			-- (in his own space, the rest pose: the shoulder, and the fist from it)
			mt.fists[side] = { part = arm, offset = offset, shoulder = at,
				reach = pivot:PointToObjectSpace(arm.CFrame * offset) - at }
		end
	end
	s.mt = mt
end

-- How far out (the shoulders' sideways angle, both arms alike: the left goes out with -out) his
-- arms must be, raised to `pitch`, for his fists to be `span` studs apart. Both arms hang off his
-- torso, so the distance between the fists doesn't depend on how the rest of him is tilted.
local function gripSpread(mt, pitch, span)
	local l, r = mt.fists.Left, mt.fists.Right
	if not (l and r) then return 0.12 end
	local function apart(out)
		local a = l.shoulder + CFrame.Angles(pitch, 0, -out):VectorToWorldSpace(l.reach)
		local b = r.shoulder + CFrame.Angles(pitch, 0, out):VectorToWorldSpace(r.reach)
		return (a - b).Magnitude
	end
	local lo, hi = -0.9, 0.9                 -- (further out = further apart)
	for _ = 1, 24 do
		local mid = (lo + hi) / 2
		if apart(mid) < span then lo = mid else hi = mid end
	end
	return (lo + hi) / 2
end

local function fistAt(mt, side)
	local f = mt.fists[side]
	return f and (f.part.CFrame * f.offset) or nil
end

---------------------------------------------------------------- the pose, every frame
function animate.pose(model, s, dt)
	local mt = s.mt
	local j = mt.joints
	if not j.Root then return end
	mt.t += dt
	s.speed += ((s.targetSpeed or 0) - s.speed) * math.min(1, dt * 6)
	local speed = s.speed
	local move = math.clamp(speed / 4, 0, 1)
	local run = math.clamp(speed / FULL_SPEED, 0, 1)
	local L = mt.legLength
	local swing = lerp(LEG_SWING, LEG_RUN, run)
	local footReach = L * math.sin(swing) * move                -- how far ahead/behind the hip a hoof gets
	local stride = math.max(2, 4 * L * math.sin(swing))       -- studs per full cycle (both legs)
	-- which way he's moving, in his own space (he faces where he aims, not where he walks): the legs
	-- swing along it - forward, back, sideways - so a planted hoof stays put whichever way he goes.
	-- The cycle runs on the distance his body has actually moved since the last pose (not speed x
	-- time), so it's in step with where he's drawn.
	local pivot = model:GetPivot()
	local moved = (pivot.Position - (mt.lastPos or pivot.Position)) * Vector3.new(1, 0, 1)
	mt.lastPos = pivot.Position
	if moved.Magnitude > 20 then moved = Vector3.zero end      -- (teleported)
	local localMove = pivot:VectorToObjectSpace(moved)
	if localMove.Magnitude > 0.02 then
		mt.moveDir = (mt.moveDir or Vector3.new(0, 0, -1)):Lerp(localMove.Unit, math.min(1, localMove.Magnitude * 0.5))
	end
	-- (slower than walking pace the steps shrink with `move`, so the cycle goes round faster to match)
	local lastPhase = mt.phase
	mt.phase = (mt.phase + moved.Magnitude / (stride * math.max(move, 0.3))) % 1
	-- a hoof lands as each leg's cycle starts again (0 for the left, 0.5 for the right): a thump
	-- (not while charging, leaping or killing: those have their own)
	local stepped = mt.phase ~= lastPhase and ((mt.phase < lastPhase) or (lastPhase < 0.5 and mt.phase >= 0.5))
	if stepped and move > 0.6 and not s.killStart and not mt.busy then
		playAt("HoofStep", pivot.Position)
		-- Thundering Steps: a ring of dust out to the slow's reach (only if you can see him)
		if STEPS and model:GetAttribute("FogState") ~= "hidden" then
			local at = Vector3.new(pivot.Position.X, floorY() + 0.12, pivot.Position.Z)
			FxKit.pulse(folder, at, 2, STEPS.radius, STEP_PULSE_TIME, STEP_DUST, 1.1, "ink_ring", 0.35)
			dustBurst(at + Vector3.new(0, 0.5, 0), 5, 12, STEP_DUST)
		end
	end
	mt.reach += ((s.mode == "chase" and 1 or 0) - mt.reach) * math.min(1, dt * REACH_EASE)
	local reach = mt.reach

	-- WALKING: the pose everything else starts from
	local dir = mt.moveDir or Vector3.new(0, 0, -1)
	local ahead, aside = -dir.Z, dir.X              -- (about X swings a foot forward; about Z, out to +X)
	-- Each hoof goes round a loop: PLANTED for the first half of its cycle, sliding straight back from
	-- +reach to -reach (the cycle runs on distance travelled, so it goes back exactly as fast as he
	-- goes forward: in the world it stays put), then SWINGING forward in an arc. His legs can't bend,
	-- so a leg's angle is what puts its hoof there, the body drops to keep the planted one on the
	-- floor, and he rocks onto it, lifting the swinging leg's hip so that hoof clears the floor.
	local function footAt(phase)       -- -> how far ahead of the hip, and how far into its swing (0..1, planted: nil)
		if phase < 0.5 then return footReach * (1 - 4 * phase), nil end
		local q = (phase - 0.5) / 0.5
		return -footReach * math.cos(math.pi * q), q
	end
	local phaseL, phaseR = mt.phase, (mt.phase + 0.5) % 1
	local xL, swingL = footAt(phaseL)
	local xR, swingR = footAt(phaseR)
	local legL = math.asin(math.clamp(xL / L, -1, 1))
	local legR = math.asin(math.clamp(xR / L, -1, 1))
	local planted = swingL and legR or legL
	local hipL, hipR = legL * ahead, legR * ahead
	local sideL, sideR = legL * aside, legR * aside
	local legSwing = legL                                     -- (for the "walking" check below)
	local spreadL, spreadR = 0, 0
	local breathe = math.sin(mt.t * 1.8) * 0.06 * (1 - move)
	-- (a negative roll raises his left side: the left leg is swinging while swingL is set)
	local lift = math.sin(math.pi * (swingL or swingR or 0)) * ROLL * move
	local rock = swingL and -lift or lift
	local y = breathe - L * (1 - math.cos(planted)) + mt.hipOut * math.abs(math.sin(rock))
	-- the planted leg turns back against the rock, so it stays upright and its hoof doesn't shift
	if swingL then spreadR -= rock else spreadL -= rock end
	local pitch = -LEAN * run
	local roll = rock
	local yaw = legL * 0.12
	local neck, neckYaw = -HEAD_DOWN * reach + LEAN * run * 0.5, 0
	local armSwing = -math.cos(mt.phase * math.pi * 2) * ARM_SWING * move   -- (left arm back as the left hoof lands ahead)
	local idleSway = math.sin(mt.t * 1.1) * 0.05 * (1 - move)
	local shL = armSwing + idleSway + 0.25 * reach
	local shR = -armSwing - idleSway + 0.25 * reach
	local outL = ARMS_OUT + 0.25 * reach + breathe * 0.5
	local outR = ARMS_OUT + 0.25 * reach + breathe * 0.5

	-- TEAR ASUNDER: rear back, arms spread wide, then lunge with them closing
	local devourAt = model:GetAttribute("DevourAt")
	if devourAt and not s.killStart then
		local d = clock(devourAt, "DevourPreviewAt")
		local windup = model:GetAttribute("DevourWindup") or 0.3
		local go = model:GetAttribute("DevourGo")
		if go and go >= devourAt and go - devourAt < windup + 0.5 then windup = go - devourAt end
		local dashTime = model:GetAttribute("DevourTime") or 0.3
		local into = smooth((d - windup) / 0.08)
		local gather = smooth(d / math.max(windup, 0.01)) * (1 - into)
		local thrust = into * (1 - smooth((d - windup - dashTime - 0.2) / 0.35))
		if d < windup + dashTime + 0.6 then
			pitch = lerp(lerp(pitch, 0.18, gather), -0.32, thrust)
			neck = lerp(lerp(neck, 0.15, gather), -0.25, thrust)
			shL = lerp(lerp(shL, 1.7, gather), 1.35, thrust)
			shR = lerp(lerp(shR, 1.7, gather), 1.35, thrust)
			outL = lerp(lerp(outL, 0.75, gather), -0.12, thrust)
			outR = lerp(lerp(outR, 0.75, gather), -0.12, thrust)
			hipL = lerp(hipL, 0.4, thrust)
			hipR = lerp(hipR, -0.3, thrust)
		end
	end

	-- DEVASTATING CHARGE
	local now = workspace:GetServerTimeNow()
	local chargeAt = model:GetAttribute("ChargeAt")
	local chargeEnd = model:GetAttribute("ChargeEnd")
	if chargeAt and not s.killStart then
		local c = clock(chargeAt, "CastPreviewAt")
		local ended = chargeEnd and chargeEnd >= chargeAt
		local go = model:GetAttribute("ChargeGo")
		local running = go and go >= chargeAt and not ended
		local e = ended and (now - chargeEnd) or nil
		local recovery = model:GetAttribute("ChargeRecovery") or CHARGE.recovery
		-- head down, horns forward (windup and run, easing off once it's over)
		local lower = smooth(c / 0.25) * (ended and (1 - smooth(e / 0.25)) or 1)
		if lower > 0 then
			pitch = lerp(pitch, -0.45, lower)
			y = lerp(y, -0.5, lower)
			neck = lerp(neck, -0.55, lower)
			shL = lerp(shL, -0.75, lower)
			shR = lerp(shR, -0.75, lower)
			outL = lerp(outL, 0.45, lower)
			outR = lerp(outR, 0.45, lower)
			if running then
				-- galloping: legs thrashing far faster than his walk
				local g = math.sin((now - go) * GALLOP_RATE * math.pi * 2) * 0.75
				hipL, hipR = g, -g
				y -= L * (1 - math.cos(g)) + 0.1
				roll = g * 0.06
				pitch -= 0.08
			else
				-- the windup: one hoof planted, the other pawing the floor
				hipL = lerp(hipL, 0.25, lower)
				hipR = lerp(hipR, -0.35 + math.sin(c * math.pi * 2 * 2.2) * 0.4, lower)
				y -= L * (1 - math.cos(0.35)) * lower
			end
		end
		-- the impact: rocked back, shaking his head, arms flung out
		if ended and recovery > 0 and e < recovery + 0.4 then
			local reel = 1 - smooth((e - recovery) / 0.4)
			pitch = lerp(pitch, 0.25, reel)
			neck = lerp(neck, 0.2, reel)
			neckYaw = math.sin(e * 25) * 0.35 * reel * (1 - e / (recovery + 0.4))
			shL = lerp(shL, 0.5, reel)
			shR = lerp(shR, 0.5, reel)
			outL = lerp(outL, 0.65, reel)
			outR = lerp(outR, 0.65, reel)
		end
	end

	-- CRUSH: crouch, leap (arms going up overhead), slam them down as he lands
	local leapAt = model:GetAttribute("LeapAt")
	if leapAt and not s.killStart then
		local l = clock(leapAt, "CastPreviewAt")
		local windup = model:GetAttribute("LeapWindup") or CRUSH.windup
		local crouch = model:GetAttribute("LeapCrouch") or CRUSH.crouch
		local height = model:GetAttribute("LeapHeight") or CRUSH.height
		local recovery = model:GetAttribute("LeapRecovery") or CRUSH.recovery
		if l < windup + recovery + 0.4 then
			local air = windup - crouch
			local k = math.clamp((l - crouch) / air, 0, 1)
			local crouched = smooth(l / crouch) * (1 - smooth((l - crouch) / 0.1))
			local up = l >= crouch and l < windup
			local raise = up and smooth(k / 0.55) or 0                   -- arms going up...
			local slam = up and smooth((k - 0.75) / 0.25) or 0           -- ...and down as he lands
			local landed = l >= windup and 1 - smooth((l - windup) / (recovery + 0.4)) or 0
			-- crouched: legs spread, body down, arms back
			spreadL, spreadR = lerp(spreadL, -0.35, crouched), lerp(spreadR, 0.35, crouched)
			y = lerp(y, -L * (1 - math.cos(0.35)) - 0.2, crouched)
			pitch = lerp(pitch, -0.3, crouched)
			shL, shR = lerp(shL, -0.9, crouched), lerp(shR, -0.9, crouched)
			-- in the air: the arc (his whole body: the root rises), legs trailing
			if up then
				y = height * 4 * k * (1 - k)
				hipL, hipR = lerp(0, -0.35, smooth(k / 0.3)), lerp(0, -0.15, smooth(k / 0.3))
				pitch = lerp(0.1, -0.35, slam)
				shL = lerp(lerp(-0.9, 2.9, raise), 0.6, slam)
				shR = shL
				outL, outR = lerp(0.3, 0.05, raise), lerp(0.3, 0.05, raise)
				neck = lerp(0.1, -0.3, slam)
			end
			-- landed: crouched over the impact, arms down in front, getting up again
			if landed > 0 then
				spreadL, spreadR = lerp(spreadL, -0.35, landed), lerp(spreadR, 0.35, landed)
				y = lerp(y, -L * (1 - math.cos(0.35)) - 0.3, landed)
				pitch = lerp(pitch, -0.4, landed)
				shL, shR = lerp(shL, 0.6, landed), lerp(shR, 0.6, landed)
				outL, outR = lerp(outL, 0.15, landed), lerp(outR, 0.15, landed)
				neck = lerp(neck, -0.3, landed)
				hipL, hipR = lerp(hipL, 0, landed), lerp(hipR, 0, landed)
			end
		end
	end

	-- THE KILL: grab, lift overhead between his fists, tear them in two
	local k = s.killStart and clock(s.killStart, "KillPreviewAt") or nil
	if k and k < K.DONE + 0.4 then
		local settle = 1 - smooth((k - (K.RIP + 0.4)) / (K.DONE + 0.4 - K.RIP - 0.4))
		local grab = smooth(k / K.GRAB) * settle
		local hold = smooth((k - K.GRAB) / (K.LIFT - K.GRAB)) * settle
		local fling = smooth((k - K.RIP) / 0.12) * settle
		local struggle = math.clamp((k - K.LIFT) / (K.RIP - K.LIFT), 0, 1) * (1 - fling)
		local shake = math.sin(k * 45) * 0.07 * struggle
		local strain = math.clamp((k - K.LIFT) / (K.RIP - K.LIFT), 0, 1) * (1 - fling)
		-- grabbing: both arms out in front, closing
		shL, shR = lerp(shL, 1.35, grab), lerp(shR, 1.35, grab)
		outL, outR = lerp(outL, -0.1, grab), lerp(outR, -0.1, grab)
		-- holding them up: arms straight overhead, a little apart, pulling outward harder and harder
		-- (the fists as far apart as the victim's chest from their thighs, then pulling wider)
		local v = mt.victim
		local span = (v and v.span or 2.6) * (1 + GRIP_STRAIN * strain)
		local out = gripSpread(mt, 2.75, span)
		shL, shR = lerp(shL, 2.75 + shake, hold), lerp(shR, 2.75 - shake, hold)
		outL, outR = lerp(outL, out, hold), lerp(outR, out, hold)
		-- the rip: arms flung down and out to the sides
		shL, shR = lerp(shL, 1.9, fling), lerp(shR, 1.9, fling)
		outL, outR = lerp(outL, 1.35, fling), lerp(outR, 1.35, fling)
		neck = lerp(neck, 0.55 * (1 - fling * 0.6), hold)
		pitch = lerp(pitch, 0.12 * (1 - fling), hold)
		roll = lerp(roll, 0, grab)
		yaw = lerp(yaw, 0, grab)
		hipL, hipR = lerp(hipL, 0, grab), lerp(hipR, 0, grab)
		spreadL, spreadR = lerp(spreadL, -0.12, hold), lerp(spreadR, 0.12, hold)
		y = lerp(y, -L * (1 - math.cos(0.12)), hold)
	end

	-- (no walking footsteps while a charge or leap is under way: they have their own sounds)
	local chargeOn = chargeAt and not (chargeEnd and chargeEnd >= chargeAt) and now - chargeAt < 30
	local leapOn = leapAt and now - leapAt < (model:GetAttribute("LeapWindup") or CRUSH.windup) + 0.5
	mt.busy = (chargeOn or leapOn) and true or false

	j.Root.Transform = CFrame.new(0, y, 0) * CFrame.Angles(pitch, yaw, roll)
	if j.Neck then j.Neck.Transform = CFrame.Angles(neck, neckYaw, 0) end
	if j.LeftShoulder then j.LeftShoulder.Transform = CFrame.Angles(shL, 0, -outL) end
	if j.RightShoulder then j.RightShoulder.Transform = CFrame.Angles(shR, 0, outR) end
	-- (the sideways part of the walk fades out wherever another pose has taken the legs over)
	local walking = math.clamp(1 - math.abs(hipL - legSwing * ahead) * 4, 0, 1)   -- (left leg as the walk left it?)
	if j.LeftHip then j.LeftHip.Transform = CFrame.Angles(hipL, 0, spreadL + sideL * walking) end
	if j.RightHip then j.RightHip.Transform = CFrame.Angles(hipR, 0, spreadR + sideR * walking) end

	-- the victim struggling in his grip until the rip
	local v = mt.victim
	if v and v.joints and v.character.Parent and k and k < K.RIP then
		Victims.flail(v.joints, k, FLAIL_POWER * smooth(k / 0.3) * (0.7 + 0.3 * math.clamp((k - K.LIFT) / (K.RIP - K.LIFT), 0, 1)))
	end
end

---------------------------------------------------------------- the victim
-- Held in his fists, face up, head toward his left fist: his left fist round their upper chest, just
-- below the neck, and his right round their shins (near their ends, so only the head and feet stick
-- out past his fists, clear of his arms). -> their root's CFrame, and the way their head is
local function gripFrame(mt, v)
	local l, r = fistAt(mt, "Left"), fistAt(mt, "Right")
	if not (l and r) then return nil end
	local along = (l - r).Magnitude > 0.1 and (l - r).Unit or Vector3.xAxis
	local back = -Vector3.yAxis - along * along:Dot(-Vector3.yAxis)        -- their back: toward the floor
	back = back.Magnitude > 0.01 and back.Unit or Vector3.zAxis
	local frame = CFrame.fromMatrix(Vector3.zero, along:Cross(back), along, back)
	-- the middle of their grip (between chest and thighs) on the middle of his fists, lifted onto them
	local held = (l + r) / 2 - back * GRIP_LIFT
	return CFrame.new(held - frame:VectorToWorldSpace(v.gripMid)) * frame, along
end

local function updateVictim(model, mt)
	local killStart = model:GetAttribute("KillStart")
	if killStart and killStart ~= mt.killSeen then
		mt.killSeen = killStart
		local character = Characters.of(model:GetAttribute("KillVictim"))
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			character.Archivable = true
			-- where he grips them, in their root's space, along their spine: the upper chest (just below
			-- the top of the torso), and the shins (the middle of the lower legs; R6: low on the legs)
			local function y(name) local p = character:FindFirstChild(name) return p and root.CFrame:PointToObjectSpace(p.Position).Y, p and p.Size.Y end
			local torsoY, torsoH = y("UpperTorso")
			if not torsoY then torsoY, torsoH = y("Torso") end
			local upper = torsoY and (torsoY + torsoH / 2 - 0.45) or 1.4
			local shinL, shinR = y("LeftLowerLeg"), y("RightLowerLeg")
			if not (shinL and shinR) then
				local legL, legH = y("Left Leg")
				shinL = legL and legL - legH / 4
				shinR = shinL
			end
			local shins = shinL and shinR and (shinL + shinR) / 2 or -2.2
			local chest, thighs = Vector3.new(0, upper, 0), Vector3.new(0, shins, 0)
			mt.victim = { character = character, root = root, from = root.CFrame, copy = character:Clone(),
				start = killStart, joints = Victims.joints(character),
				gripMid = (chest + thighs) / 2, span = math.max(1.5, chest.Y - thighs.Y) }
		end
	end
	local v = mt.victim
	if not v then return end
	local k = clock(v.start, "KillPreviewAt")
	local monsterHidden = model:GetAttribute("FogState") == "hidden"
	if k < K.RIP then
		if not v.root.Parent then return end
		if v.hidden ~= monsterHidden then
			v.hidden = monsterHidden
			Victims.hide(v.character, monsterHidden)
		end
		local grip, along = gripFrame(mt, v)
		if grip then
			v.root.CFrame = v.from:Lerp(grip, smooth(k / K.GRAB))
			v.side = along
		end
		return
	end
	if v.character.Parent and v.copy then
		if monsterHidden then
			Victims.hide(v.character)                   -- torn apart out of sight: no pieces to see
		else
			Victims.tear(v.character, v.copy, v.side or Vector3.xAxis, THROW_SPEED, REMAINS_TIME)
		end
	end
	mt.victim = nil
end

---------------------------------------------------------------- Charge: the lane, the dust, the impact
local function chargeEffects(model, mt)
	local now = workspace:GetServerTimeNow()
	local chargeAt, chargeEnd, go = model:GetAttribute("ChargeAt"), model:GetAttribute("ChargeEnd"), model:GetAttribute("ChargeGo")
	local ended = chargeAt and chargeEnd and chargeEnd >= chargeAt
	local running = chargeAt and go and go >= chargeAt and not ended
	local winding = chargeAt and not ended and not running and now - chargeAt < (model:GetAttribute("ChargeWindup") or 1) + 0.5

	-- THE LANE (the windup): from him along his path to where it ends, a charge's width across, bent
	-- at each ricochet (the edges mitred there)
	local dir, to = model:GetAttribute("ChargeDir"), model:GetAttribute("ChargeTo")
	if winding and typeof(dir) == "Vector3" and typeof(to) == "Vector3" then
		if not mt.lane then
			mt.lane = { fills = {}, lefts = {}, rights = {}, front = part("ChargeEdge", nil, RED, 0.2) }
		end
		local y = floorY() + 0.12
		local lift = aboveFog(y)
		local from = model:GetPivot().Position
		local points = ChargePath.decode(model:GetAttribute("ChargePath"), y)
		if #points < 2 then points = { Vector3.zero, Vector3.new(to.X, y, to.Z) } end
		points[1] = Vector3.new(from.X, y, from.Z)
		for i, p in points do points[i] = p + lift end
		-- each leg's way; the last runs on to the wall (his body's front)
		local dirs = {}
		for i = 1, #points - 1 do
			local d = (points[i + 1] - points[i]) * Vector3.new(1, 0, 1)
			dirs[i] = d.Magnitude > 0.01 and d.Unit or (dirs[i - 1] or dir)
		end
		local n = #points
		points[n] += dirs[n - 1] * CHARGE.bodyRadius
		if (points[n] - points[n - 1]):Dot(dirs[n - 1]) < 1 then points[n] = points[n - 1] + dirs[n - 1] end
		local function side(d) return Vector3.new(-d.Z, 0, d.X) end
		-- the edges' corners: straight out at the ends, mitred at each ricochet
		local lefts, rights = {}, {}
		for i = 1, n do
			local dIn, dOut = dirs[i - 1] or dirs[i], dirs[i] or dirs[i - 1]
			local m = side(dIn) + side(dOut)
			m = m.Magnitude > 0.01 and m.Unit or side(dIn)
			local offset = m * (CHARGE.halfWidth / math.max(0.3, m:Dot(side(dIn))))
			lefts[i], rights[i] = points[i] + offset, points[i] - offset
		end
		local k = math.clamp((now - chargeAt) / (model:GetAttribute("ChargeWindup") or 1), 0, 1)
		local pulse = 0.5 + 0.5 * math.sin(now * (8 + 16 * k))
		local function pooled(list, i, name, transparency)
			list[i] = list[i] or part(name, nil, RED, transparency)
			return list[i]
		end
		local fillT = 0.82 - 0.12 * pulse * k
		for i = 1, n - 1 do
			-- the fill: per leg, its ends cut along the mitres so the legs meet edge to edge at each
			-- ricochet - a bar across the full width, and one wedge for each slanted end (as few
			-- pieces, so as few seams, as can be: a straight lane is the bar alone)
			local fill = mt.lane.fills[i]
			if not fill then
				fill = { part("ChargeLane", nil, RED, 0.75), wedge("ChargeLane", RED, 0.75), wedge("ChargeLane", RED, 0.75) }
				mt.lane.fills[i] = fill
			end
			local d, sd = dirs[i], side(dirs[i]) * CHARGE.halfWidth
			local p0, p1 = points[i], points[i + 1]
			local aL, aR = (lefts[i] - p0):Dot(d), (rights[i] - p0):Dot(d)
			local bL, bR = (lefts[i + 1] - p1):Dot(d), (rights[i + 1] - p1):Dot(d)
			local t0, t1 = math.max(aL, aR), math.min(bL, bR)
			local barFrom, barTo = p0 + d * t0, p1 + d * t1
			if (barTo - barFrom):Dot(d) < 0.05 then barTo = barFrom + d * 0.05 end
			bar(fill[1], barFrom, barTo, CHARGE.halfWidth * 2)
			-- (the slanted end's triangle: right angle where the bar's corner meets the edge)
			if aL < aR then
				rightTriangle(fill[2], barFrom + sd, lefts[i] - (barFrom + sd), -2 * sd, 0.1)
			else
				rightTriangle(fill[2], barFrom - sd, rights[i] - (barFrom - sd), 2 * sd, 0.1)
			end
			if bL > bR then
				rightTriangle(fill[3], barTo + sd, lefts[i + 1] - (barTo + sd), -2 * sd, 0.1)
			else
				rightTriangle(fill[3], barTo - sd, rights[i + 1] - (barTo - sd), 2 * sd, 0.1)
			end
			for _, w in fill do w.Transparency = fillT end
			bar(pooled(mt.lane.lefts, i, "ChargeEdge", 0.2), lefts[i], lefts[i + 1], 0.35)
			bar(pooled(mt.lane.rights, i, "ChargeEdge", 0.2), rights[i], rights[i + 1], 0.35)
		end
		local function destroy(x)
			if typeof(x) == "Instance" then x:Destroy() else for _, w in x do w:Destroy() end end
		end
		for _, list in { mt.lane.fills, mt.lane.lefts, mt.lane.rights } do
			for i = #list, n, -1 do
				destroy(list[i])
				list[i] = nil
			end
		end
		bar(mt.lane.front, rights[n], lefts[n], 0.35)
		local edgeT = 0.45 - 0.35 * k
		mt.lane.front.Transparency = edgeT
		for i = 1, n - 1 do mt.lane.lefts[i].Transparency, mt.lane.rights[i].Transparency = edgeT, edgeT end
		-- the horns, repeated along it (fading in at his end and out at the far end)
		mt.laneHorns = mt.laneHorns or {}
		local length = ChargePath.length(points)
		local front = HORN_SIZE.Y / 2
		local used = 0
		local first = HORN_START + (now * HORN_SCROLL) % HORN_EVERY
		local at = first
		while at + front <= length - 1 do
			used += 1
			local mark = mt.laneHorns[used]
			if not mark then
				local piece = part("ChargeHorn", Vector3.new(HORN_SIZE.X, 0.05, HORN_SIZE.Y), HORN_COLOR, 1)
				local decal = Instance.new("Decal")
				decal.Texture = HORN_IMAGE
				decal.Face = Enum.NormalId.Top
				decal.Color3 = HORN_COLOR
				decal.Parent = piece
				mark = { part = piece, decal = decal }
				mt.laneHorns[used] = mark
			end
			local spot, way = ChargePath.at(points, at)
			local center = spot + Vector3.new(0, 0.03, 0)
			-- (on a part's top face, the picture's top is toward the part's back: so it looks backwards)
			mark.part.CFrame = CFrame.lookAt(center, center - way)
			mark.part.Parent = folder
			local fade = math.min(1, (at - HORN_START) / 4, (length - 1 - at - front) / 4)
			mark.decal.Transparency = 1 - (0.75 + 0.25 * k) * math.clamp(fade, 0, 1)
			at += HORN_EVERY
		end
		for i = used + 1, #mt.laneHorns do mt.laneHorns[i].part.Parent = nil end
	elseif mt.lane then
		for _, list in { mt.lane.fills, mt.lane.lefts, mt.lane.rights } do
			for _, p in list do
				if typeof(p) == "Instance" then p:Destroy() else for _, w in p do w:Destroy() end end
			end
		end
		mt.lane.front:Destroy()
		mt.lane = nil
		for _, mark in mt.laneHorns or {} do mark.part:Destroy() end
		mt.laneHorns = nil
	end

	-- SOUNDS: the snort as the windup starts, the bellow as he sets off, a hoof striking twice a
	-- gallop cycle while he runs (fog or not: they're how survivors hear it coming)
	local here = model:GetPivot().Position
	if chargeAt and chargeAt ~= mt.snortSeen then
		mt.snortSeen = chargeAt
		if now - chargeAt < 0.5 then playAt("ChargeSnort", here) end
	end
	if running and go ~= mt.goSeen then
		local first = mt.goSeen == nil or mt.goSeen < chargeAt
		mt.goSeen = go
		if first and now - go < 0.5 then playAt("ChargeBellow", here) end   -- (not again when the path changes)
	end
	if running then
		local strikes = math.floor((now - (mt.goSeen or now)) * GALLOP_RATE * 2)
		if strikes ~= mt.strikes then
			mt.strikes = strikes
			playAt("HoofGallop", here)
		end
	else
		mt.strikes = nil
	end

	-- DUST kicked up while he runs
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and not mt.dust then
		local e = Instance.new("ParticleEmitter")
		e.Name = "ChargeDust"
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(DUST)
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 6) })
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(2, 5)
		e.SpreadAngle = Vector2.new(60, 20)
		e.Rate = 50
		e.Enabled = false
		local at = Instance.new("Attachment")
		at.Position = Vector3.new(0, mt.floor + 0.5, 1.5)
		at.Parent = root
		e.Parent = at
		mt.dust = e
	end
	if mt.dust then mt.dust.Enabled = running == true and model:GetAttribute("FogState") ~= "hidden" end

	-- RICOCHETS: as he reaches each one (timed from when he set off), a crash and a puff of dust
	-- against the wall he glances off
	if running then
		if mt.ricochetFor ~= chargeAt then
			mt.ricochetFor, mt.ricochetGo, mt.ricochetsDone = chargeAt, go, 1
		end
		local points = ChargePath.decode(model:GetAttribute("ChargePath"), floorY() + 2)
		local walked = (now - mt.ricochetGo) * CHARGE.speed
		local along = 0
		for i = 2, #points - 1 do
			along += ((points[i] - points[i - 1]) * Vector3.new(1, 0, 1)).Magnitude
			if i > mt.ricochetsDone and walked >= along then
				mt.ricochetsDone = i
				local turn = ((points[i] - points[i - 1]).Unit - (points[i + 1] - points[i]).Unit) * Vector3.new(1, 0, 1)
				if turn.Magnitude > 0.01 then
					local wall = points[i] + turn.Unit * (CHARGE.bodyRadius + 0.5)
					playAt("ChargeCrash", wall)
					if model:GetAttribute("FogState") ~= "hidden" then dustBurst(wall, 20, 12) end
				end
			end
		end
	end

	-- THE IMPACT: a burst of dust against the wall
	if ended and chargeEnd ~= mt.impactSeen then
		mt.impactSeen = chargeEnd
		local stopAt = model:GetAttribute("ChargeStopAt")
		local points = ChargePath.decode(model:GetAttribute("ChargePath"), 0)
		if #points >= 2 then
			local last = (points[#points] - points[#points - 1]) * Vector3.new(1, 0, 1)
			if last.Magnitude > 0.01 then dir = last.Unit end
		end
		if now - chargeEnd < 0.6 and (model:GetAttribute("ChargeRecovery") or 0) > 0 and typeof(stopAt) == "Vector3"
			and typeof(dir) == "Vector3" then
			local wall = Vector3.new(stopAt.X, floorY() + 2, stopAt.Z) + dir * (CHARGE.bodyRadius + 0.5)
			playAt("ChargeCrash", wall)                                       -- (heard through the fog)
			if model:GetAttribute("FogState") ~= "hidden" then dustBurst(wall, 40, 18) end
		end
	end
end

---------------------------------------------------------------- Crush: the ring
-- Who's shown it: his side, and survivors within its threatRange of the landing (fog or not)
local function threatened(at)
	if onMonsterSide() then return true end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and ((root.Position - at) * Vector3.new(1, 0, 1)).Magnitude <= CRUSH.threatRange
end

-- The warning: his landing glyph (a heavy edge and ticks) with his head in the middle (the Charge
-- lane's horns picture, upright on the screen) over a faint hatched fill, and a ring closing in
-- from outside onto its edge - the slam comes as they meet.
local CLOSE_FROM = 1.7      -- the closing ring starts this many times the radius out
local CRUSH_HEAD = 1.25     -- the head's width, x the radius (its picture is 2:1)
local function crushEffects(model, mt)
	local leapAt, to = model:GetAttribute("LeapAt"), model:GetAttribute("LeapTo")
	local windup = model:GetAttribute("LeapWindup") or CRUSH.windup
	if leapAt and leapAt ~= mt.leapSeen then                -- a snort as he crouches to leap
		mt.leapSeen = leapAt
		if workspace:GetServerTimeNow() - leapAt < 0.5 then playAt("CrushLeap", model:GetPivot().Position) end
	end
	local left = leapAt and (windup - clock(leapAt, "CastPreviewAt")) or -1
	local show = typeof(to) == "Vector3" and left > 0 and left <= CRUSH.telegraph and threatened(to)
	if not show then
		if mt.ring then
			for _, p in mt.ring do if typeof(p) == "Instance" then p:Destroy() end end
			mt.ring = nil
		end
		return
	end
	if not mt.ring then
		mt.ring = {
			fill = FxKit.flat("CrushFill", "warn_fill", folder),
			glyph = FxKit.flat("CrushEdge", "crush_glyph", folder),
			closer = FxKit.flat("CrushCloser", "ring_edge", folder),
			yaw = math.random() * math.pi * 2,      -- (the ticks lie differently each time)
		}
		local head = part("CrushHead", nil, HORN_COLOR, 1)
		local decal = Instance.new("Decal")
		decal.Texture = HORN_IMAGE
		decal.Face = Enum.NormalId.Top
		decal.Color3 = HORN_COLOR
		decal.Parent = head
		mt.ring.head, mt.ring.headDecal = head, decal
	end
	local y = floorY() + 0.1
	local lift = aboveFog(y)
	local center = Vector3.new(to.X, y, to.Z) + lift
	local r = CRUSH.radius
	local k = 1 - left / CRUSH.telegraph            -- 0 when it shows, 1 at the slam
	FxKit.place(mt.ring.fill, center, r)
	FxKit.tint(mt.ring.fill, RED, 1, 0.55 - 0.25 * k)
	FxKit.place(mt.ring.glyph, center + Vector3.new(0, 0.02, 0), r, nil, mt.ring.yaw)
	FxKit.tint(mt.ring.glyph, RED, 1.6 + 0.8 * k, 0.1)
	FxKit.place(mt.ring.closer, center + Vector3.new(0, 0.04, 0), r * (1 + (CLOSE_FROM - 1) * (1 - k)))
	FxKit.tint(mt.ring.closer, RED, 2, 0.6 - 0.5 * k)
	-- his head, upright on the screen (horns at the top: turned any other way, the hooked horns read
	-- poorly). On a part's top face the picture's top is toward the part's back: so it looks backwards.
	local way = workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1)
	way = way.Magnitude > 0.05 and way.Unit or Vector3.new(0, 0, -1)
	local headAt = center + Vector3.new(0, 0.03, 0)
	mt.ring.head.Size = Vector3.new(r * CRUSH_HEAD, 0.05, r * CRUSH_HEAD / 2)
	mt.ring.head.CFrame = CFrame.lookAt(headAt, headAt - way)
	mt.ring.headDecal.Transparency = 0.35 - 0.3 * k
end

---------------------------------------------------------------- Charge: carried on his horns
-- Where carried victim `slot` (1, 2, ...) lies: on their back across the front of his head (along
-- his shoulders, head toward `side`), facing up and out, each further out than the last
local function carryFrame(model, slot, side)
	local head = model:FindFirstChild("Head")
	local pivot = model:GetPivot()
	local ahead = pivot.LookVector * Vector3.new(1, 0, 1)
	ahead = ahead.Magnitude > 0.01 and ahead.Unit or Vector3.new(0, 0, -1)
	local across = Vector3.new(-ahead.Z, 0, ahead.X) * side
	local face = head and (head.Position + ahead * (head.Size.Z / 2)) or (pivot.Position + ahead * 3 + Vector3.new(0, 4, 0))
	local look = (Vector3.yAxis * 0.75 + ahead * 0.65).Unit          -- (which way they face)
	local at = face + ahead * (CARRY_OUT + (slot - 1) * CARRY_EACH) + look * 0.6
	return CFrame.fromMatrix(at, across:Cross(-look), across, -look)
end

local function carryVictims(model, mt)
	local chargeAt, chargeEnd = model:GetAttribute("ChargeAt"), model:GetAttribute("ChargeEnd")
	if mt.carryFor ~= chargeAt then
		mt.carryFor, mt.carried, mt.carrySeen = chargeAt, {}, {}
	end
	local carried = mt.carried
	if not carried then return end
	-- the ones he's run down since (their bodies cloned now, for the pieces later)
	local list = model:GetAttribute("ChargeCarry")
	if typeof(list) == "string" then
		for id in string.gmatch(list, "[^,]+") do
			if mt.carrySeen[id] then continue end
			mt.carrySeen[id] = true
			local character = Characters.of(tonumber(id))
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root then
				character.Archivable = true
				table.insert(carried, { character = character, root = root, from = root.CFrame, copy = character:Clone(),
					joints = Victims.joints(character), start = os.clock(), side = #carried % 2 == 0 and 1 or -1 })
			end
		end
	end
	local ended = chargeAt and chargeEnd and chargeEnd >= chargeAt
	local hidden = model:GetAttribute("FogState") == "hidden"
	for i, v in carried do
		if not v.root.Parent then continue end                   -- (their body's gone already)
		if v.hidden ~= hidden then
			v.hidden = hidden
			Victims.hide(v.character, hidden)
		end
		-- (snatched up from where they stood in a moment: he's moving fast)
		local k = ended and 1 or smooth((os.clock() - v.start) / 0.08)
		v.root.CFrame = v.from:Lerp(carryFrame(model, i, v.side), k)
		if v.joints then Victims.flail(v.joints, os.clock() - v.start, CARRY_STRUGGLE) end
	end
	if not ended then return end
	-- the end of the charge: smashed into pieces, flying back off the wall (out of sight: just gone)
	local points = ChargePath.decode(model:GetAttribute("ChargePath"), 0)
	local way = model:GetPivot().LookVector
	if #points >= 2 then
		local last = (points[#points] - points[#points - 1]) * Vector3.new(1, 0, 1)
		if last.Magnitude > 0.01 then way = last.Unit end
	end
	for _, v in carried do
		if not v.character.Parent then continue end
		if hidden then
			Victims.hide(v.character)
		else
			Victims.shatter(v.character, v.copy, -way, SHATTER_SPEED, REMAINS_TIME)
			dustBurst(v.root.Position, 16, 10)
		end
		mt.broken = mt.broken or {}
		table.insert(mt.broken, v.character)
	end
	mt.carried = nil
end

-- (a body broken into pieces stays hidden until the server removes it: fog would show it again)
local function keepBrokenHidden(mt)
	if not mt.broken then return end
	for i = #mt.broken, 1, -1 do
		local character = mt.broken[i]
		if character.Parent then Victims.hide(character) else table.remove(mt.broken, i) end
	end
	if #mt.broken == 0 then mt.broken = nil end
end

function animate.victim(model, s)
	local mt = s.mt
	-- (posed again now, straight after MonsterAnimate has moved his body for this frame and before
	-- it's drawn: otherwise the frame shows the body moved on with the legs still where they were,
	-- and his hooves slide. Nothing that runs on time moves with dt = 0.)
	animate.pose(model, s, 0)
	chargeEffects(model, mt)
	carryVictims(model, mt)
	keepBrokenHidden(mt)
	crushEffects(model, mt)
	updateVictim(model, mt)
end

---------------------------------------------------------------- the server's word
-- Crush's impact: a shockwave out over the ring (where it's shown) and dust (where you can see it)
local function crushImpact(at, radius, casterId)
	-- the screen shakes: his (whoever cast it), and anyone's near the landing
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local strength = 0
	if casterId == player.UserId then strength = SHAKE_MAX end
	if root then
		local d = ((root.Position - at) * Vector3.new(1, 0, 1)).Magnitude
		if d <= SHAKE_RANGE then strength = math.max(strength, SHAKE_MAX * (1 - 0.7 * d / SHAKE_RANGE)) end
	end
	if strength > 0 then
		player:SetAttribute("CameraShakeStrength", strength)
		player:SetAttribute("CameraShakeAt", os.clock())
	end
	local y = floorY() + 0.1
	playAt("CrushSlam", Vector3.new(at.X, y + 1, at.Z))       -- (everyone hears it, fog or not)
	playAt("CrushRubble", Vector3.new(at.X, y + 1, at.Z))
	if not threatened(at) then return end
	local lift = aboveFog(y)
	-- the shockwave: a hollow ring (bright leading edge, fading wake) running out past the edge
	local wave = FxKit.flat("CrushWave", "pulse_ring", folder)
	FxKit.place(wave, Vector3.new(at.X, y, at.Z) + lift, radius * 0.3)
	FxKit.tint(wave, RED, 2.2, 0)
	local out = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local across = 2 * radius * 1.25 / FxKit.EDGE
	TweenService:Create(wave, out, { Size = Vector3.new(across, 0.05, across) }):Play()
	TweenService:Create(FxKit.decal(wave), out, { Transparency = 1 }):Play()
	Debris:AddItem(wave, 0.6)
	-- and cracks left in the floor, fading
	local cracks = FxKit.flat("CrushCracks", "floor_cracks", folder)
	FxKit.place(cracks, Vector3.new(at.X, floorY() + 0.06, at.Z), nil, Vector2.one * radius * 1.9, math.random() * math.pi * 2)
	FxKit.tint(cracks, CRACK_COLOR, 1, 0.1)
	TweenService:Create(FxKit.decal(cracks), TweenInfo.new(CRACK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }):Play()
	Debris:AddItem(cracks, CRACK_TIME + 0.1)
	dustBurst(Vector3.new(at.X, y + 1, at.Z), 50, 25)
end

-- Trampled by the charge: a thump, and dust where they're snatched up (he carries them: carryVictims)
local function trampled(userId)
	local character = Characters.of(userId)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	playAt("Trample", root.Position)
	if character:GetAttribute("FogState") ~= "hidden" then dustBurst(root.Position, 20, 12) end
end

fxEvent.OnClientEvent:Connect(function(kind, userId, a, b)
	if kind == "Trampled" and typeof(a) == "Vector3" then
		trampled(userId)
	elseif kind == "CrushImpact" and typeof(a) == "Vector3" then
		crushImpact(a, b or CRUSH.radius, userId)
	end
end)

---------------------------------------------------------------- aiming Crush (hold E)
-- his range: a dashed outline (a filled circle that size, above the fog, would tint the whole
-- screen); where he'd land: a target turning slowly, over a faint fill
local aimRange = FxKit.flat("CrushRange", "ring_dashed", nil)
local aimFill = FxKit.flat("CrushAimFill", "warn_fill", nil)
local aimSpot = FxKit.flat("CrushAim", "reticle", nil)
FxKit.tint(aimRange, RED, 1.8, 0.2)
FxKit.tint(aimFill, RED, 1, 0.7)
FxKit.tint(aimSpot, RED, 2, 0.05)
local RETICLE_EDGE = 0.86      -- (the target's arcs sit at this fraction of its half-width)
local RETICLE_TURN = 0.6       -- radians a second it turns
-- At the target's centre a small X, lined up with the screen: four of the reticle's own ticks (the
-- triangles pointing in at its gaps), cut out of its picture and turned to the diagonals, points in
local CROSS_SIZE = 3.5         -- studs across the square the X fills
local CROSS_CANVAS = 200       -- (that square in the SurfaceGui's units)
local CROSS_ARM = 84           -- each tick's length...
local CROSS_GAP = 12           -- ...and how far its point stops short of the middle
local TICK_RECT = { Vector2.new(204, 117), Vector2.new(48, 22) }   -- the +x tick in reticle.png (256 px): point on the left
local aimCross = FxKit.flat("CrushAimCross", "reticle", nil)
aimCross:FindFirstChildOfClass("Decal"):Destroy()
do
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.one * CROSS_CANVAS
	gui.LightInfluence = 0
	gui.Brightness = 2         -- (as the reticle's tint: glow 2)
	gui.Parent = aimCross
	local scale = CROSS_ARM / TICK_RECT[2].X
	local h = TICK_RECT[2].Y * scale
	for q = 0, 3 do
		local angle = math.rad(45 + 90 * q)
		local out = CROSS_GAP + CROSS_ARM / 2
		local i = Instance.new("ImageLabel")
		i.BackgroundTransparency = 1
		i.Image = FxKit.IMAGES.reticle
		i.ImageRectOffset, i.ImageRectSize = TICK_RECT[1], TICK_RECT[2]
		i.ImageColor3 = RED
		i.ImageTransparency = 0.05
		i.AnchorPoint = Vector2.new(0.5, 0.5)
		i.Size = UDim2.fromOffset(CROSS_ARM, h)
		i.Position = UDim2.fromOffset(CROSS_CANVAS / 2 + math.cos(angle) * out, CROSS_CANVAS / 2 + math.sin(angle) * out)
		i.Rotation = math.deg(angle)   -- (its wide end outward, its point in)
		i.Parent = gui
	end
end
local aimLanding = nil         -- { from, want, offset }: the last landing worked out for the preview

local UserInputService = game:GetService("UserInputService")
Minotaur.aim = {
	Ultimate = {
		update = function(_, def, point)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root then return end
			local y = floorY() + 0.1
			local at = Vector3.new(root.Position.X, y, root.Position.Z)
			-- where he'd land: the point given (the touch look stick: AbilityControls), else the mouse
			-- on the floor, brought within range
			local target = at + root.CFrame.LookVector * Vector3.new(1, 0, 1) * def.range
			if point then
				target = Vector3.new(point.X, y, point.Z)
			elseif UserInputService.MouseEnabled then
				local m = UserInputService:GetMouseLocation()
				local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
				if math.abs(ray.Direction.Y) > 1e-4 then
					local t = (y - ray.Origin.Y) / ray.Direction.Y
					if t > 0 then target = ray.Origin + ray.Direction * t end
				end
			end
			-- where he'd really land (as the server works it out: CrushLanding), worked out again only
			-- when he or the aim has moved
			local m = maze()
			local offset = (target - at) * Vector3.new(1, 0, 1)
			if offset.Magnitude > def.range then offset = offset.Unit * def.range end
			if m then
				local last = aimLanding
				if not (last and (last.from - at).Magnitude < 0.25 and (last.want - target).Magnitude < 0.25) then
					last = { from = at, want = target, offset = CrushLanding.find(at, target, def, m) - at }
					aimLanding = last
				end
				offset = last.offset
			end
			-- (both drawn above the fog and the walls, lined up with the floor on screen)
			local lift = aboveFog(y)
			local center = at + lift
			FxKit.place(aimRange, center, def.range)
			local spot = at + offset + lift
			FxKit.place(aimFill, spot + Vector3.new(0, 0.02, 0), def.radius)
			FxKit.place(aimSpot, spot + Vector3.new(0, 0.04, 0), nil,
				Vector2.one * (2 * def.radius / RETICLE_EDGE), os.clock() * RETICLE_TURN)
			local up = workspace.CurrentCamera.CFrame.LookVector
			FxKit.place(aimCross, spot + Vector3.new(0, 0.06, 0), nil, Vector2.one * CROSS_SIZE,
				math.atan2(-up.X, -up.Z))   -- (its top along the screen's up)
			aimRange.Parent, aimFill.Parent, aimSpot.Parent, aimCross.Parent = folder, folder, folder, folder
			player:SetAttribute("CameraPanRange", def.range + PAN_MARGIN)   -- (the camera comes loose: edge panning)
		end,
		hide = function()
			player:SetAttribute("CameraPanRange", nil)
			aimRange.Parent, aimFill.Parent, aimSpot.Parent, aimCross.Parent = nil, nil, nil, nil
		end,
	},
}

return Minotaur
