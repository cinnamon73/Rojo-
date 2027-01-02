--!strict
--[[
	SkinConfig — flashy Roblox outfits for figures that are nobody in particular: the ones
	keeping the donators' places until a player has earned them.

	Only things from the catalog, never an account or a name. Showing them costs nothing. A
	Wide one has wings that need the top step to itself; the others fit on the steps beside it.
]]

local Players = game:GetService("Players")

-- Head, torso, left arm, right arm, left leg, right leg. 0 is the plain one.
local MAN = { 0, 376532000, 376530220, 376531012, 376531300, 376531703 }
local SLIM = { 0, 86499666, 86499716, 86499698, 86499753, 86499793 }
local KORBLOX = { 0, 139607770, 139607570, 139607625, 139607673, 139607718 }
local KORBLOX_LEG = { 0, 86499666, 86499716, 86499698, 86499753, 139607718 }
local HEADLESS = { 134082579, 376532000, 376530220, 376531012, 376531300, 139607718 }

local WHITE_SUIT, GREY_SUIT, BLACK, EMERALD = 6553589977, 6554200369, 607785314, 6309333589
local SLACKS, EMERALD_LEGS = 129459077, 6309477450
local FACE = 128992838 -- Beast Mode
local SKIN, DARK = "eab892", "1b1b1b"

type Skin = { Name: string, Wide: boolean?, Shirt: number, Pants: number, Body: { number }, Color: string, Worn: { { any } } }

local SkinConfig = {}

SkinConfig.List = {
	{
		Name = "Golden Dominus", Wide = true, Shirt = WHITE_SUIT, Pants = SLACKS, Body = MAN, Color = SKIN,
		Worn = { { 138932314, "Hat" }, { 335079187, "Back" } },
	},
	{
		Name = "Crimson Dominus", Wide = true, Shirt = BLACK, Pants = SLACKS, Body = MAN, Color = DARK,
		Worn = { { 31101391, "Hat" }, { 409739014, "Back" } },
	},
	{
		Name = "Korblox Dominus", Wide = true, Shirt = 0, Pants = 0, Body = KORBLOX, Color = "6e99ca",
		Worn = { { 48545806, "Hat" }, { 188702967, "Back" }, { 286513125, "Shoulder" } },
	},
	{
		Name = "Cobalt Dominus", Wide = true, Shirt = BLACK, Pants = SLACKS, Body = KORBLOX_LEG, Color = DARK,
		Worn = { { 162067148, "Hat" }, { 553869736, "Back" } },
	},
	{
		Name = "Ice Valkyrie", Wide = true, Shirt = WHITE_SUIT, Pants = SLACKS, Body = MAN, Color = "f8f8f8",
		Worn = { { 4390891467, "Hat" }, { 192557913, "Back" }, { 20573078, "Hair" } },
	},
	{
		Name = "Emerald Valkyrie", Wide = true, Shirt = EMERALD, Pants = EMERALD_LEGS, Body = SLIM, Color = SKIN,
		Worn = { { 2830437685, "Hat" }, { 20573078, "Hair" }, { 215719598, "Back" } },
	},
	{
		Name = "Toxic Horns", Shirt = EMERALD, Pants = EMERALD_LEGS, Body = MAN, Color = DARK,
		Worn = { { 1744060292, "Hat" }, { 2470750640, "Back" } },
	},
	{
		Name = "Fiery Horns", Shirt = BLACK, Pants = SLACKS, Body = KORBLOX_LEG, Color = DARK,
		Worn = { { 215718515, "Hat" }, { 2222720521, "Back" }, { 1360039144, "Face" } },
	},
	{
		Name = "Sparkle Time", Shirt = GREY_SUIT, Pants = SLACKS, Body = MAN, Color = SKIN,
		Worn = { { 119916949, "Hat" }, { 11748356, "Face" }, { 1678356850, "Back" } },
	},
	{
		Name = "Headless", Shirt = GREY_SUIT, Pants = SLACKS, Body = HEADLESS, Color = DARK,
		Worn = { { 1285307, "Hat" }, { 416828455, "Back" } },
	},
	{
		Name = "Silver King", Shirt = 0, Pants = 0, Body = KORBLOX, Color = DARK,
		Worn = { { 439945661, "Hat" }, { 5890452566, "Back" } },
	},
	{
		Name = "Violet Valkyrie", Shirt = BLACK, Pants = SLACKS, Body = SLIM, Color = SKIN,
		Worn = { { 1402432199, "Hat" }, { 20573078, "Hair" }, { 11748356, "Face" }, { 2222720521, "Back" } },
	},
} :: { Skin }

local PARTS = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

--[[ Which ones stand on so many steps, by their place in the list: a Wide one first. ]]
function SkinConfig.Pick(count: number): { number }
	local wide, others = {}, {}
	for index, skin in ipairs(SkinConfig.List) do
		local list = if skin.Wide then wide else others
		table.insert(list, math.random(#list + 1), index)
	end
	return { wide[1], table.unpack(others, 1, count - 1) }
end

--[[ A body in one of them. Yields, and can fail: call it in a pcall. ]]
function SkinConfig.Make(index: number): Model
	local skin = SkinConfig.List[index]
	local looks = Instance.new("HumanoidDescription")
	local any = looks :: any
	looks.Shirt, looks.Pants, looks.Face = skin.Shirt, skin.Pants, FACE
	for i, part in ipairs(PARTS) do
		any[part], any[part .. "Color"] = skin.Body[i], Color3.fromHex(skin.Color)
	end
	local worn = {}
	for _, item in ipairs(skin.Worn) do
		table.insert(worn, { AssetId = item[1], AccessoryType = (Enum.AccessoryType :: any)[item[2]], IsLayered = false })
	end
	looks:SetAccessories(worn, true)
	return Players:CreateHumanoidModelFromDescriptionAsync(looks, Enum.HumanoidRigType.R15)
end

return SkinConfig
