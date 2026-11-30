--[[ The Stonecarver's fists: his hands (from the generated avatar, concept B) come open, and the
skinned finger bones barely move the fingers (their weights are weak), so this bends the hand meshes
themselves into fists round a handle. Run in Studio (the MCP's execute_luau, Edit mode):

  local fists = <this file's text>        -- returns { make = function(hand, opts) ... }
  local em, size = fists.make(handMeshPart) -- an EditableMesh of that hand, bent, and the part's new size

Each finger's vertices turn about its three joints (the bones RightHandIndex1/2/3 etc. mark them:
knuckle, middle joint, last joint) toward the palm, blended across each joint so the skin bends
rather than tears; the thumb folds in about its base. UVs stay as they are, so the hand's
SurfaceAppearance still fits. Two tiny triangles keep the mesh's original bounding box, so the
bent mesh lines up exactly with the part (a mesh is centred on its box) and its joints.

The mesh space here: Y up, the knuckle line along Z, the palm facing -X (right hand) or +X (left);
the fingers hang down and a little out.
]]

local AssetService = game:GetService("AssetService")

local DEFAULT = {
	curl = { 60, 80, 40 },        -- degrees at the knuckle, middle and last joints (a grip round a handle)
	blend = 0.018,                -- (mesh units) how far either side of a joint the bend is spread
	thumb = { 30, 20, 15 },       -- degrees the thumb folds at its three joints...
	thumbAxis = Vector3.new(-1, 0, 0),  -- ...about this axis (right hand; mirrored for the left):
	                              -- from pointing down and forward to down, over the curled fingers
	thumbReach = 0.06,            -- (mesh units) from the thumb's line: all of it turns within this...
	thumbFade = 0.05,             -- ...fading to none this much further out (the palm stays put)
}

local FINGERS = { "Index", "Middle", "Ring", "Pinky" }

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- `p` turned by `angle` (radians) about the line through `c` along `axis`
local function turn(p, c, axis, angle)
	return c + CFrame.fromAxisAngle(axis, angle):VectorToWorldSpace(p - c)
end

local function make(hand, opts)
	opts = opts or {}
	for k, v in DEFAULT do if opts[k] == nil then opts[k] = v end end
	local side = hand.Name:match("^(%a-)Hand") -- "Right" or "Left"
	local mirror = side == "Left" and -1 or 1
	local em = AssetService:CreateEditableMeshAsync(hand.MeshContent)
	local k = hand.MeshSize / hand.Size
	local function joint(name)
		local b = hand:FindFirstChild(side .. "Hand" .. name, true)
		return hand.CFrame:PointToObjectSpace(b.WorldPosition) * k
	end

	-- curling toward the palm: about +Z for the left hand, -Z for the right
	local curlAxis = Vector3.new(0, 0, -mirror)
	local fingers = {}
	for _, f in FINGERS do
		local j = { joint(f .. "1"), joint(f .. "2"), joint(f .. "3") }
		local dir = (j[3] - j[1]).Unit
		table.insert(fingers, { j = j, dir = dir, z = j[1].Z })
	end
	local t = { joint("Thumb1"), joint("Thumb2"), joint("Thumb3") }
	local thumbDir = (t[3] - t[1]).Unit
	-- (an axis of turning mirrors as a pseudovector: across X, its Y and Z flip, not its X)
	local thumbAxis = (opts.thumbAxis * Vector3.new(1, mirror, mirror)).Unit

	-- where each vertex goes (and the turn its normals take)
	local moved, turned = {}, {}
	local verts = em:GetVertices()
	local original = {}
	for _, id in verts do original[id] = em:GetPosition(id) end
	for _, id in verts do
		local p = original[id]
		local rot = CFrame.identity
		-- the fingers: the one whose knuckle line (along Z) it's nearest, past that finger's knuckle
		local best, bestD
		for _, f in fingers do
			local past = (p - f.j[1]):Dot(f.dir)
			local zAt = f.j[1].Z + (f.j[3].Z - f.j[1].Z) * math.clamp(past / (f.j[3] - f.j[1]).Magnitude, 0, 1)
			local d = math.abs(p.Z - zAt)
			if not bestD or d < bestD then best, bestD = f, d end
		end
		for i = 3, 1, -1 do
			local past = (original[id] - best.j[i]):Dot(best.dir)
			local w = smooth((past + opts.blend) / (2 * opts.blend))
			local a = math.rad(opts.curl[i]) * w
			if a ~= 0 then
				p = turn(p, best.j[i], curlAxis, a)
				rot = CFrame.fromAxisAngle(curlAxis, a) * rot
			end
		end
		-- the thumb: everything near its line, fading out into the palm
		local q = original[id]
		local along = (q - t[1]):Dot(thumbDir)
		local off = ((q - t[1]) - thumbDir * along).Magnitude
		local near = 1 - smooth((off - opts.thumbReach) / opts.thumbFade)
		if near > 0 and along > -0.03 then
			for i = 3, 1, -1 do
				local past = (q - t[i]):Dot(thumbDir)
				local w = smooth((past + opts.blend) / (2 * opts.blend)) * near
				local a = math.rad(opts.thumb[i]) * w
				if a ~= 0 then
					p = turn(p, t[i], thumbAxis, a)
					rot = CFrame.fromAxisAngle(thumbAxis, a) * rot
				end
			end
		end
		moved[id] = p
		turned[id] = rot
	end
	for id, p in moved do em:SetPosition(id, p) end

	-- normals turn with their vertex
	local done = {}
	for _, f in em:GetFaces() do
		local vs, ns = em:GetFaceVertices(f), em:GetFaceNormals(f)
		for i = 1, #vs do
			local n = ns[i]
			if n and not done[n] then
				done[n] = true
				em:SetNormal(n, turned[vs[i]]:VectorToWorldSpace(em:GetNormal(n)))
			end
		end
	end

	-- keep the box centred where it was (a mesh is centred on its box): a speck of a triangle at two
	-- opposite corners of a box round the centre holding the old shape and the new. The part must
	-- then be sized to the new MeshSize / k (the returned size) to keep the hand's scale.
	local reach = Vector3.zero
	for _, p in original do reach = reach:Max(p:Abs()) end
	for _, p in moved do reach = reach:Max(p:Abs()) end
	for _, c in { -reach, reach } do
		local inward = (Vector3.zero - c).Unit * 0.002
		local a = em:AddVertex(c)
		local b = em:AddVertex(c + inward + Vector3.new(0.001, 0, 0))
		local d = em:AddVertex(c + inward + Vector3.new(0, 0.001, 0))
		em:AddTriangle(a, b, d)
	end
	return em, reach * 2 / k
end

return { make = make, DEFAULT = DEFAULT }
