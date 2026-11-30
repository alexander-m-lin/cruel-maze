-- The server sends this list only to the monster team.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local falseIds = {}
Net.event("FalseRelics").OnClientEvent:Connect(function(ids)
	table.clear(falseIds)
	for _, id in ids do falseIds[id] = true end
end)

return falseIds
