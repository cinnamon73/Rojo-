--!strict
--[[
	RunPhase — what the run is to one player.

	RunState's Phase is the whole server's. Someone who was not on the dais when a run began
	stays on the island with a Waiting attribute, and for them it is still "Lobby", whatever
	the others are doing. So ask Of(player) for anything about one player, and Playing() for
	who the fight is made for. LobbyService sets Waiting.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RunPhase = {}

function RunPhase.Of(player: Player): string
	if player:GetAttribute("Waiting") then
		return "Lobby"
	end
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	return runState and runState:GetAttribute("Phase") :: string? or ""
end

--[[ Everyone who is not sitting this one out. ]]
function RunPhase.Playing(): { Player }
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if not player:GetAttribute("Waiting") then
			table.insert(list, player)
		end
	end
	return list
end

--[[ How many the run is scaled for. In Studio, TeamAsk on RunState stands in for more people. ]]
function RunPhase.TeamSize(): number
	local asked = if RunService:IsStudio() then ReplicatedStorage:FindFirstChild("RunState") else nil
	return asked and tonumber(asked:GetAttribute("TeamAsk")) or #RunPhase.Playing()
end

--[[ Calls back when it changes for this player, and not when it only does for others. ]]
function RunPhase.Changed(player: Player, call: (string) -> ())
	local last = RunPhase.Of(player)
	local function look()
		local now = RunPhase.Of(player)
		if now ~= last then
			last = now
			call(now)
		end
	end
	player:GetAttributeChangedSignal("Waiting"):Connect(look)
	ReplicatedStorage:WaitForChild("RunState"):GetAttributeChangedSignal("Phase"):Connect(look)
end

return RunPhase
