-- Validate and open a single wall panel for either demolition ability.
local MazeLayout = require(script.Parent.MazeLayout)

local MazeBreach = {}

function MazeBreach.aim(ctx, cast, distance)
	local maze = ctx.match.maze
	local at = cast.root.Position
	local from = Vector3.new(at.X, maze.floorY + 3, at.Z)
	local offset = cast.point and (cast.point - from) * Vector3.new(1, 0, 1)
	local length = offset and offset.Magnitude
	local aim = length and length > 0.01 and length < math.huge and offset.Unit or cast.aim
	local reach = length and length < math.huge and math.min(length + 0.35, cast.def.range) or distance
	local hit = workspace:Raycast(from, aim * reach, ctx.rayParams)
	local target = from + aim * (hit and math.max(hit.Distance - 1.5, 0) or math.min(length or distance, cast.def.range))
	if not hit or not hit.Instance:GetAttribute("Breachable") then return nil, target end
	local panel = maze.wallPanels[hit.Instance]
	local x, z = ctx.match.objectives:CellOf(at)
	if x == panel.x and z == panel.z or x == panel.x + panel.dir[1] and z == panel.z + panel.dir[2] then
		return hit.Instance, hit.Position + hit.Normal * 0.55, hit.Normal
	end
	return nil, target
end

function MazeBreach.open(match, wall)
	local maze = match.maze
	local panel = wall and maze.wallPanels[wall]
	if not panel or wall.Parent ~= maze.model or not wall:GetAttribute("Breachable") then return false end

	local at, size = wall.Position, wall.Size
	MazeLayout.setWall(maze.walls, panel.x, panel.z, panel.dir, false)
	maze.wallPanels[wall] = nil
	wall:Destroy()
	for _, ending in panel.ends do
		local post = maze.wallPosts[ending]
		if post then
			post.panels -= 1
			if post.panels == 0 then
				post.part:Destroy()
				maze.wallPosts[ending] = nil
			end
		end
	end
	if match.doors then match.doors:mazeChanged() end
	if match.mazeChanged then match.mazeChanged() end
	return true, at, size
end

return MazeBreach
