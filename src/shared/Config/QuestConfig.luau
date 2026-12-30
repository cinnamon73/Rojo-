--!strict
--[[
	QuestConfig — three quests a day, an easy one, a medium one and a hard one, and a prize
	for doing all three. Everyone gets the same three, and they change at midnight UTC.

	What is counted is QuestService's Count: the kind of an enemy (EnemyConfig), or
	  Kills     any enemy        Bosses    a boss, for the whole team
	  Waves     waves survived   Crystals  picked up, by you or your pets
	  Coins     from fighting    Town      saving the town, for the whole team
	  Relic     won at a camp, for the whole team

	Adding one: an entry in a Pool. Never change what an Id means, as progress is saved by it.
]]

local ShopConfig = require(script.Parent.ShopConfig)

export type Quest = { Id: string, Name: string, What: string, Goal: number, Model: string, Tier: number }

local QuestConfig = {}

local rgb = Color3.fromRGB

QuestConfig.Tiers = {
	{
		Name = "EASY", Color = rgb(110, 230, 130), Reward = { Coins = 7500 } :: ShopConfig.Reward,
		Pool = {
			{ Id = "Kills200", Name = "Defeat 200 enemies", What = "Kills", Goal = 200, Model = "GoblinWarrior" },
			{ Id = "Goblins100", Name = "Defeat 100 Goblins", What = "Goblin", Goal = 100, Model = "Goblin" },
			{ Id = "Slimes25", Name = "Splat 25 Slimes", What = "Slime", Goal = 25, Model = "Slime" },
			{ Id = "Skeletons20", Name = "Shatter 20 Skeletons", What = "Skeleton", Goal = 20, Model = "Skeleton" },
			{ Id = "Waves5", Name = "Survive 5 waves", What = "Waves", Goal = 5, Model = "WingHeart" },
			{ Id = "Crystals100", Name = "Collect 100 crystals", What = "Crystals", Goal = 100, Model = "StarPotion" },
		},
	},
	{
		Name = "MEDIUM", Color = rgb(255, 186, 70), Reward = { Item = "CoinBoost" } :: ShopConfig.Reward,
		Pool = {
			{ Id = "Kills600", Name = "Defeat 600 enemies", What = "Kills", Goal = 600, Model = "GoblinWarrior" },
			{ Id = "Wolves40", Name = "Hunt 40 Wolves", What = "Wolf", Goal = 40, Model = "Wolf" },
			{ Id = "Warriors40", Name = "Defeat 40 Goblin Warriors", What = "GoblinWarrior", Goal = 40, Model = "GoblinWarrior" },
			{ Id = "Bosses1", Name = "Beat a boss", What = "Bosses", Goal = 1, Model = "GoblinKing" },
			{ Id = "Waves12", Name = "Survive 12 waves", What = "Waves", Goal = 12, Model = "WingHeart" },
			{ Id = "Coins10000", Name = "Earn 10,000 coins fighting", What = "Coins", Goal = 10000, Model = "CoinPile" },
			{ Id = "Town1", Name = "Save the town once", What = "Town", Goal = 1, Model = "Crown" },
		},
	},
	{
		Name = "HARD", Color = rgb(255, 92, 96), Reward = { Coins = 30000 } :: ShopConfig.Reward,
		Pool = {
			{ Id = "Kills1500", Name = "Defeat 1,500 enemies", What = "Kills", Goal = 1500, Model = "GoblinWarrior" },
			{ Id = "Warlocks12", Name = "Banish 12 Bone Warlocks", What = "BoneWarlock", Goal = 12, Model = "BoneWarlock" },
			{ Id = "Bosses3", Name = "Beat 3 bosses", What = "Bosses", Goal = 3, Model = "Alpha" },
			{ Id = "Waves25", Name = "Survive 25 waves", What = "Waves", Goal = 25, Model = "WingHeart" },
			{ Id = "Catapults3", Name = "Destroy 3 Catapults", What = "Catapult", Goal = 3, Model = "Catapult" },
			{ Id = "Relic1", Name = "Win a relic from a camp", What = "Relic", Goal = 1, Model = "Treasure" },
		},
	},
}

QuestConfig.Bonus = { Item = "EggMoon" } :: ShopConfig.Reward
QuestConfig.BonusId = "All" -- where the profile keeps that it was taken

local lists: { [number]: { Quest } } = {}

--[[ The quests of a day, one from each tier and never two that count the same thing. ]]
function QuestConfig.List(day: number): { Quest }
	local list = lists[day]
	if not list then
		list = {}
		local random = Random.new(day * 6151 + 29)
		local used: { [string]: boolean } = {}
		for tier, entry in ipairs(QuestConfig.Tiers) do
			local fresh = {}
			for _, quest in ipairs(entry.Pool) do
				if not used[quest.What] then
					table.insert(fresh, quest)
				end
			end
			local quest = table.clone(fresh[random:NextInteger(1, #fresh)]) :: any
			quest.Tier = tier
			used[quest.What] = true
			list[tier] = quest
		end
		lists = { [day] = list }
	end
	return list
end

return QuestConfig
