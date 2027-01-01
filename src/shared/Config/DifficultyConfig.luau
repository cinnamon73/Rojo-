--!strict
--[[
	DifficultyConfig — how hard a run is, as chosen on the dais before it starts. Mostly it is
	how much health enemies have; the rest only leans the same way.

	Every number is times what WaveConfig says, so Normal is all ones and the game is tuned
	there. LobbyService counts the votes, WaveConfig.SetDifficulty puts one into force, and
	its id is the Difficulty attribute on RunState. DifficultyController draws the choice.
]]

local DifficultyConfig = {}

export type Difficulty = {
	Name: string, Blurb: string, Color: Color3,
	Health: number, Damage: number, -- of enemies. Damage is what the castle and pets feel
	Hurt: number, -- times that again for players, who can train. The castle cannot
	Training: number, -- how much of TrainingConfig's it is meant for, all five together
	Count: number, -- how many come
	Elites: number, -- how often one is an elite
	Haste: number, -- their wait between attacks, so less is worse
	Coins: number, -- for everything killed
	Ranked: boolean, -- does a wave reached on it count as your highest
}

DifficultyConfig.Order = { "Easy", "Normal", "Hard", "Nightmare" }
DifficultyConfig.Default = "Normal"

DifficultyConfig.List = {
	Easy = {
		Name = "Easy", Blurb = "For learning the ropes", Color = Color3.fromRGB(104, 222, 122),
		Health = 0.6, Damage = 0.8, Hurt = 1, Training = 0, Count = 0.9, Elites = 0.5, Haste = 1, Coins = 0.75, Ranked = false,
	},
	Normal = {
		Name = "Normal", Blurb = "A fair fight", Color = Color3.fromRGB(150, 118, 255),
		Health = 1, Damage = 1, Hurt = 1, Training = 0, Count = 1, Elites = 1, Haste = 1, Coins = 1, Ranked = true,
	},
	Hard = {
		Name = "Hard", Blurb = "For a trained class", Color = Color3.fromRGB(255, 158, 58),
		Health = 1.35, Damage = 1.1, Hurt = 1.5, Training = 20, Count = 1.05, Elites = 1.5, Haste = 1, Coins = 1.5, Ranked = true,
	},
	Nightmare = {
		Name = "Nightmare", Blurb = "Nobody is coming to save you", Color = Color3.fromRGB(255, 58, 66),
		Health = 2.3, Damage = 1.2, Hurt = 3.2, Training = 35, Count = 1.1, Elites = 2, Haste = 0.9, Coins = 2.5, Ranked = true,
	},
} :: { [string]: Difficulty }

function DifficultyConfig.Get(id: any): Difficulty
	return DifficultyConfig.List[id] or DifficultyConfig.List[DifficultyConfig.Default]
end

--[[ What these votes come to. The most wins, and of two with as many, the easier. ]]
function DifficultyConfig.Winner(votes: { [string]: number }): string
	local best, most = DifficultyConfig.Default, 0
	for _, id in ipairs(DifficultyConfig.Order) do
		if (votes[id] or 0) > most then
			best, most = id, votes[id]
		end
	end
	return best
end

return DifficultyConfig
