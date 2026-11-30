-- THE SCOREBOARD: who is in this match, on which side, as which hero, and how they're doing.
-- Published for players' computers (HUD: the small in-game panel and the results table) as
-- ReplicatedStorage.Match.Scoreboard, one Configuration per participant, with attributes:
--   Name        - display name ("Bot 1", "Monster Bot 1", "Maze Master Bot" for bots)
--   Role        - Config.Roles: Survivor / Monster / MazeMaster
--   Hero        - hero id (survivors and monsters; follows a player's own Hero attribute)
--   UserId      - a player's or survivor bot's UserId (nil for AI monsters and the AI Maze Master)
--   Bot         - true for bots
--   Score       - relics collected (survivors) or captures (monsters; the Maze Master's crushing walls)
--   Identified  - the survivors have seen this monster (their computers show "?" until then;
--                 everyone sees every hero on the results screen: RevealAll)
--   Order       - the order it joined (rows are listed in it)
--   Left        - the player left the match
--
--   Scoreboard.reset(status)                   -- a new match: empty (status: ReplicatedStorage.Match)
--   Scoreboard.add(key, fields) -> entry       -- fields: { name, role, hero, userId, bot, player }
--   Scoreboard.keyOf(who)                      -- the key for a player or survivor bot ("u<UserId>")
--   Scoreboard.score(key, delta)
--   Scoreboard.identify(key)
--   Scoreboard.revealAll()
--   Scoreboard.remove(key)
local Players = game:GetService("Players")

local Scoreboard = {}

local folder = Instance.new("Folder")
folder.Name = "Scoreboard"

local entries = {}       -- [key] = Configuration
local watchers = {}      -- [key] = a player's Hero attribute connection
local order = 0

function Scoreboard.keyOf(who)
	return "u" .. tostring(who.UserId)
end

function Scoreboard.reset(status)
	folder.Parent = status
	for _, connection in watchers do connection:Disconnect() end
	table.clear(watchers)
	table.clear(entries)
	folder:ClearAllChildren()
	order = 0
end

function Scoreboard.add(key, fields)
	local entry = entries[key]
	if not entry then
		order += 1
		entry = Instance.new("Configuration")
		entry.Name = key
		entry:SetAttribute("Order", order)
		entry:SetAttribute("Score", 0)
		entries[key] = entry
	end
	entry:SetAttribute("Name", fields.name)
	entry:SetAttribute("Role", fields.role)
	entry:SetAttribute("Hero", fields.hero)
	entry:SetAttribute("UserId", fields.userId)
	entry:SetAttribute("Bot", fields.bot or nil)
	entry:SetAttribute("Left", nil)
	if watchers[key] then watchers[key]:Disconnect() end
	watchers[key] = nil
	local player = fields.player
	if player then          -- (the Sandbox can switch a player's hero mid-match)
		watchers[key] = player:GetAttributeChangedSignal("Hero"):Connect(function()
			entry:SetAttribute("Hero", player:GetAttribute("Hero"))
		end)
	end
	entry.Parent = folder
	return entry
end

function Scoreboard.score(key, delta)
	local entry = key and entries[key]
	if entry then entry:SetAttribute("Score", (entry:GetAttribute("Score") or 0) + delta) end
end

function Scoreboard.identify(key)
	local entry = key and entries[key]
	if entry and not entry:GetAttribute("Identified") then entry:SetAttribute("Identified", true) end
end

-- is this monster still unknown to the survivors?
function Scoreboard.unidentified(key)
	local entry = key and entries[key]
	return entry ~= nil and not entry:GetAttribute("Identified")
end

function Scoreboard.revealAll()
	for _, entry in entries do
		if entry:GetAttribute("Role") ~= nil then entry:SetAttribute("Identified", true) end
	end
end

function Scoreboard.remove(key)
	local entry = entries[key]
	if not entry then return end
	if watchers[key] then watchers[key]:Disconnect() end
	watchers[key] = nil
	entries[key] = nil
	entry:Destroy()
end

Players.PlayerRemoving:Connect(function(player)
	local key = Scoreboard.keyOf(player)
	local entry = entries[key]
	if entry then entry:SetAttribute("Left", true) end
	if watchers[key] then watchers[key]:Disconnect() end
	watchers[key] = nil
end)

return Scoreboard
