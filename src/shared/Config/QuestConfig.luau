--!strict
--[[
	QuestConfig — four quests a day and four a week, one from each tier, and a prize for doing
	all of a set. Everyone gets the same ones. Days change at midnight UTC, weeks on Monday.

	What is counted is QuestService's Count: the kind of an enemy (EnemyConfig), or
	  Kills     any enemy        Bosses     a boss, for the whole team
	  Waves     waves survived   HardWaves  on Hard or Nightmare      NightWaves  on Nightmare
	  Reach     the highest wave of one run, for anyone there from the start of it
	  Crystals  picked up, by you or your pets
	  Coins     from fighting    Town       saving the town, for the whole team
	  Relic     won at a camp, for the whole team
	  Elites    any elite        As:<class> any enemy, while playing that class
	  Skulls    broken in the air           Leaps  enemies shot out of a leap
	  Levels    levelling up     Boons      picked up       Potions  health potions drunk
	  Eggs      hatched          Spins      of the wheel

	Nothing here may need friends, or a class that costs Robux, or it could not be done by
	everyone. Adding one: an entry in a Pool. Never change what an Id means, as progress is
	saved by it, and no Id may be in two sets: the weekly ones start with "W_".
]]

local ShopConfig = require(script.Parent.ShopConfig)

export type Quest = { Id: string, Name: string, What: string, Goal: number, Model: string, Tier: number }
export type Tier = { Name: string, Color: Color3, Reward: ShopConfig.Reward, Pool: { any } }
export type Set = {
	Id: string, Title: string,
	Field: string, -- where the profile keeps it: Day (or the week), Count and Taken, by quest id
	Tiers: { Tier }, Bonus: ShopConfig.Reward,
	BonusId: string, -- where Taken keeps that the prize for all of them was taken
	Salt: number,
}

local QuestConfig = {}

local rgb = Color3.fromRGB
local GREEN, AMBER, RED, VIOLET = rgb(110, 230, 130), rgb(255, 186, 70), rgb(255, 92, 96), rgb(186, 124, 255)

-- The same for the daily ones and the weekly ones: play a class you might not.
local CLASSES = {
	{ "Scout", "the Scout" }, { "Sheriff", "the Sheriff" }, { "Gunner", "the Gunner" },
	{ "Warlock", "the Warlock" }, { "BloodKnight", "the Blood Knight" }, { "Jester", "the Jester" },
}

local function asClasses(before: string, goal: number, words: string, pool: { any }): { any }
	for _, class in ipairs(CLASSES) do
		table.insert(pool, { Id = before .. class[1], Name = string.format("Defeat %s enemies as %s", words, class[2]), What = "As:" .. class[1], Goal = goal, Model = class[1] })
	end
	return pool
end

QuestConfig.Sets = {
	Daily = {
		Id = "Daily", Title = "DAILY QUESTS", Field = "Quests", BonusId = "All", Salt = 29,
		Bonus = { Item = "EggMoon" },
		Tiers = {
			{
				Name = "EASY", Color = GREEN, Reward = { Coins = 7500 },
				Pool = {
					{ Id = "Kills200", Name = "Defeat 200 enemies", What = "Kills", Goal = 200, Model = "GoblinWarrior" },
					{ Id = "Goblins100", Name = "Defeat 100 Goblins", What = "Goblin", Goal = 100, Model = "Goblin" },
					{ Id = "Slimes25", Name = "Splat 25 Slimes", What = "Slime", Goal = 25, Model = "Slime" },
					{ Id = "Skeletons20", Name = "Shatter 20 Skeletons", What = "Skeleton", Goal = 20, Model = "Skeleton" },
					{ Id = "Waves5", Name = "Survive 5 waves", What = "Waves", Goal = 5, Model = "WingHeart" },
					{ Id = "Crystals100", Name = "Collect 100 crystals", What = "Crystals", Goal = 100, Model = "StarPotion" },
					{ Id = "Levels10", Name = "Level up 10 times", What = "Levels", Goal = 10, Model = "StarPotion" },
					{ Id = "Reach5", Name = "Reach wave 5 in one run", What = "Reach", Goal = 5, Model = "BoardWave" },
					{ Id = "Boon1", Name = "Pick up a boon", What = "Boons", Goal = 1, Model = "Doombell" },
					{ Id = "Potion1", Name = "Drink a health potion", What = "Potions", Goal = 1, Model = "Mossbrew" },
					{ Id = "Spin1", Name = "Spin the Lucky Wheel", What = "Spins", Goal = 1, Model = "Wheel" },
				},
			},
			{
				Name = "MEDIUM", Color = AMBER, Reward = { Item = "CoinBoost" },
				Pool = {
					{ Id = "Kills600", Name = "Defeat 600 enemies", What = "Kills", Goal = 600, Model = "GoblinWarrior" },
					{ Id = "Wolves40", Name = "Hunt 40 Wolves", What = "Wolf", Goal = 40, Model = "Wolf" },
					{ Id = "Warriors40", Name = "Defeat 40 Goblin Warriors", What = "GoblinWarrior", Goal = 40, Model = "GoblinWarrior" },
					{ Id = "Bosses1", Name = "Beat a boss", What = "Bosses", Goal = 1, Model = "GoblinKing" },
					{ Id = "Waves12", Name = "Survive 12 waves", What = "Waves", Goal = 12, Model = "WingHeart" },
					{ Id = "Coins10000", Name = "Earn 10,000 coins fighting", What = "Coins", Goal = 10000, Model = "CoinPile" },
					{ Id = "Town1", Name = "Save the town once", What = "Town", Goal = 1, Model = "Crown" },
					{ Id = "Elites10", Name = "Take down 10 elites", What = "Elites", Goal = 10, Model = "Kingsblood" },
					{ Id = "Reach9", Name = "Reach wave 9 in one run", What = "Reach", Goal = 9, Model = "BoardWave" },
					{ Id = "Boons3", Name = "Pick up 3 boons", What = "Boons", Goal = 3, Model = "Stillglass" },
					{ Id = "Potions3", Name = "Drink 3 health potions", What = "Potions", Goal = 3, Model = "Hearthbrew" },
					{ Id = "Egg1", Name = "Hatch an egg", What = "Eggs", Goal = 1, Model = "ForestEgg" },
					{ Id = "Crystals350", Name = "Collect 350 crystals", What = "Crystals", Goal = 350, Model = "StarPotion" },
				},
			},
			{
				Name = "HARD", Color = RED, Reward = { Coins = 30000 },
				Pool = {
					{ Id = "Kills1500", Name = "Defeat 1,500 enemies", What = "Kills", Goal = 1500, Model = "GoblinWarrior" },
					{ Id = "Warlocks12", Name = "Banish 12 Bone Warlocks", What = "BoneWarlock", Goal = 12, Model = "BoneWarlock" },
					{ Id = "Bosses3", Name = "Beat 3 bosses", What = "Bosses", Goal = 3, Model = "Alpha" },
					{ Id = "Waves25", Name = "Survive 25 waves", What = "Waves", Goal = 25, Model = "WingHeart" },
					{ Id = "Catapults3", Name = "Destroy 3 Catapults", What = "Catapult", Goal = 3, Model = "Catapult" },
					{ Id = "Relic1", Name = "Win a relic from a camp", What = "Relic", Goal = 1, Model = "Treasure" },
					{ Id = "HardWaves8", Name = "Survive 8 waves on Hard or Nightmare", What = "HardWaves", Goal = 8, Model = "Sun" },
					{ Id = "NightWaves4", Name = "Survive 4 waves on Nightmare", What = "NightWaves", Goal = 4, Model = "Moon" },
					{ Id = "Reach13", Name = "Reach wave 13 in one run", What = "Reach", Goal = 13, Model = "BoardWave" },
					{ Id = "Elites30", Name = "Take down 30 elites", What = "Elites", Goal = 30, Model = "Kingsblood" },
					{ Id = "Town2", Name = "Save the town twice", What = "Town", Goal = 2, Model = "Crown" },
					{ Id = "Coins40000", Name = "Earn 40,000 coins fighting", What = "Coins", Goal = 40000, Model = "CoinChest" },
				},
			},
			{
				Name = "SHOW OFF", Color = VIOLET, Reward = { Item = "Reroll", Count = 2 },
				Pool = asClasses("As300", 300, "300", {
					{ Id = "Skulls15", Name = "Break 15 flying skulls", What = "Skulls", Goal = 15, Model = "Skull" },
					{ Id = "Skulls40", Name = "Break 40 flying skulls", What = "Skulls", Goal = 40, Model = "Skull" },
					{ Id = "Leaps6", Name = "Shoot 6 wolves out of a leap", What = "Leaps", Goal = 6, Model = "Wolf" },
					{ Id = "Leaps15", Name = "Shoot 15 wolves out of a leap", What = "Leaps", Goal = 15, Model = "Wolf" },
				}),
			},
		},
	},
	Weekly = {
		Id = "Weekly", Title = "WEEKLY QUESTS", Field = "Weekly", BonusId = "AllWeek", Salt = 71,
		Bonus = { Item = "EggSun" },
		Tiers = {
			{
				Name = "EASY", Color = GREEN, Reward = { Coins = 60000 },
				Pool = {
					{ Id = "W_Kills3000", Name = "Defeat 3,000 enemies", What = "Kills", Goal = 3000, Model = "GoblinWarrior" },
					{ Id = "W_Goblins1000", Name = "Defeat 1,000 Goblins", What = "Goblin", Goal = 1000, Model = "Goblin" },
					{ Id = "W_Waves40", Name = "Survive 40 waves", What = "Waves", Goal = 40, Model = "WingHeart" },
					{ Id = "W_Crystals1500", Name = "Collect 1,500 crystals", What = "Crystals", Goal = 1500, Model = "StarPotion" },
					{ Id = "W_Levels100", Name = "Level up 100 times", What = "Levels", Goal = 100, Model = "StarPotion" },
					{ Id = "W_Slimes250", Name = "Splat 250 Slimes", What = "Slime", Goal = 250, Model = "Slime" },
				},
			},
			{
				Name = "MEDIUM", Color = AMBER, Reward = { Item = "LuckBoost", Count = 2 },
				Pool = {
					{ Id = "W_Bosses8", Name = "Beat 8 bosses", What = "Bosses", Goal = 8, Model = "GoblinKing" },
					{ Id = "W_Town5", Name = "Save the town 5 times", What = "Town", Goal = 5, Model = "Crown" },
					{ Id = "W_Elites80", Name = "Take down 80 elites", What = "Elites", Goal = 80, Model = "Kingsblood" },
					{ Id = "W_Wolves200", Name = "Hunt 200 Wolves", What = "Wolf", Goal = 200, Model = "Wolf" },
					{ Id = "W_Warriors250", Name = "Defeat 250 Goblin Warriors", What = "GoblinWarrior", Goal = 250, Model = "GoblinWarrior" },
					{ Id = "W_Boons12", Name = "Pick up 12 boons", What = "Boons", Goal = 12, Model = "Doombell" },
					{ Id = "W_Spins7", Name = "Spin the Lucky Wheel 7 times", What = "Spins", Goal = 7, Model = "Wheel" },
					{ Id = "W_Potions12", Name = "Drink 12 health potions", What = "Potions", Goal = 12, Model = "PhoenixDraught" },
				},
			},
			{
				Name = "HARD", Color = RED, Reward = { Coins = 175000 },
				Pool = {
					{ Id = "W_Kills9000", Name = "Defeat 9,000 enemies", What = "Kills", Goal = 9000, Model = "GoblinWarrior" },
					{ Id = "W_Bosses18", Name = "Beat 18 bosses", What = "Bosses", Goal = 18, Model = "MegaSlime" },
					{ Id = "W_Relics3", Name = "Win 3 relics from camps", What = "Relic", Goal = 3, Model = "Treasure" },
					{ Id = "W_HardWaves35", Name = "Survive 35 waves on Hard or Nightmare", What = "HardWaves", Goal = 35, Model = "Sun" },
					{ Id = "W_NightWaves20", Name = "Survive 20 waves on Nightmare", What = "NightWaves", Goal = 20, Model = "Moon" },
					{ Id = "W_Reach16", Name = "Reach wave 16 in one run", What = "Reach", Goal = 16, Model = "BoardWave" },
					{ Id = "W_Warlocks50", Name = "Banish 50 Bone Warlocks", What = "BoneWarlock", Goal = 50, Model = "BoneWarlock" },
					{ Id = "W_Catapults12", Name = "Destroy 12 Catapults", What = "Catapult", Goal = 12, Model = "Catapult" },
				},
			},
			{
				Name = "SHOW OFF", Color = VIOLET, Reward = { Item = "EggMoon", Count = 2 },
				Pool = asClasses("W_As1500", 1500, "1,500", {
					{ Id = "W_Skulls200", Name = "Break 200 flying skulls", What = "Skulls", Goal = 200, Model = "Skull" },
					{ Id = "W_Leaps60", Name = "Shoot 60 wolves out of a leap", What = "Leaps", Goal = 60, Model = "Wolf" },
					{ Id = "W_Eggs8", Name = "Hatch 8 eggs", What = "Eggs", Goal = 8, Model = "MoonEgg" },
				}),
			},
		},
	},
} :: { [string]: Set }

QuestConfig.Order = { "Daily", "Weekly" }

--[[ The day, or the week, that it is now. ]]
function QuestConfig.Turn(set: Set, now: number): number
	local day = ShopConfig.Day(now)
	return if set.Id == "Weekly" then (day + 3) // 7 else day -- day 0 was a Thursday
end

--[[ Seconds until the next ones. ]]
function QuestConfig.EndsIn(set: Set, now: number): number
	local days = if set.Id == "Weekly" then 7 - (ShopConfig.Day(now) + 3) % 7 else 1
	return days * 86400 - now % 86400
end

local lists: { [string]: { Turn: number, List: { Quest } } } = {}

--[[ The quests of a day or a week, one from each tier and never two that count the same thing. ]]
function QuestConfig.List(set: Set, turn: number): { Quest }
	local kept = lists[set.Id]
	if kept and kept.Turn == turn then
		return kept.List
	end
	local list: { Quest } = {}
	local random = Random.new(turn * 6151 + set.Salt)
	local used: { [string]: boolean } = {}
	for tier, entry in ipairs(set.Tiers) do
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
	lists[set.Id] = { Turn = turn, List = list }
	return list
end

return QuestConfig
