--!strict
--[[
	HudAtlas — where each piece is on the picture sheets of the class fight screens.
	Written by tools/hud/pack.py: run that rather than changing it here.

	At and Size are pixels on the sheet. Place and Room are where it goes and how big it is, in the
	units Skin lays things out in; for the crosshair (Arm, Middle, Plain) they are screen pixels from its middle.
]]

export type Piece = { At: Vector2, Size: Vector2, Place: Vector2, Room: Vector2 }

local function piece(x: number, y: number, w: number, h: number, left: number, top: number, wide: number, tall: number): Piece
	return { At = Vector2.new(x, y), Size = Vector2.new(w, h), Place = Vector2.new(left, top), Room = Vector2.new(wide, tall) }
end

local HudAtlas: { [string]: { [string]: Piece } } = {
	Scout = {
		Arm = piece(299, 491, 102, 16, 9, -4, 51, 8),
		Badge = piece(328, 3, 200, 199, 0, 14.62, 153.85, 153.08),
		Castle = piece(478, 413, 302, 39, 17.69, 278.46, 232.31, 30),
		CastleFill = piece(3, 491, 293, 30, 21.54, 278.46, 225.38, 23.08),
		Frame = piece(3, 310, 617, 100, 153.85, 65.38, 474.62, 76.92),
		Glow = piece(623, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 413, 472, 75, 201.54, 71.54, 363.08, 57.69),
		Level = piece(524, 491, 469, 11, 201.54, 128.46, 360.77, 8.46),
		Middle = piece(404, 491, 12, 12, -3, -3, 6, 6),
		Plain = piece(419, 491, 102, 12, 9, -3, 51, 6),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
	},
	Sheriff = {
		Arm = piece(537, 443, 17, 48, 14.5, -12, 8.5, 24),
		Badge = piece(328, 3, 197, 190, 9.23, 22.31, 151.54, 146.15),
		Castle = piece(557, 443, 297, 37, 17.69, 279.23, 228.46, 28.46),
		CastleFill = piece(3, 529, 288, 28, 21.54, 279.23, 221.54, 21.54),
		Frame = piece(3, 310, 749, 130, 139.23, 50, 576.15, 100),
		Glow = piece(755, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 443, 531, 83, 184.62, 58.46, 408.46, 63.85),
		Level = piece(294, 529, 508, 19, 194.62, 127.69, 390.77, 14.62),
		Middle = piece(805, 529, 14, 14, -3.5, -3.5, 7, 7),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
		Round = piece(857, 443, 32, 31, 655.38, 57.69, 24.62, 23.85),
	},
	Gunner = {
		Arm = piece(577, 427, 35, 48, 22, -12, 17.5, 24),
		Badge = piece(328, 3, 169, 170, 20, 33.08, 130, 130.77),
		Castle = piece(615, 427, 299, 42, 16.15, 277.69, 230, 32.31),
		CastleFill = piece(3, 514, 289, 32, 21.54, 277.69, 222.31, 24.62),
		Frame = piece(3, 310, 642, 114, 137.69, 64.62, 493.85, 87.69),
		Glow = piece(648, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 427, 571, 84, 166.15, 64.62, 439.23, 64.62),
		Level = piece(417, 514, 513, 21, 188.46, 128.46, 394.62, 16.15),
		Middle = piece(933, 514, 14, 14, -3.5, -3.5, 7, 7),
		Needle = piece(295, 514, 119, 31, 39.23, 83.08, 91.54, 23.85),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
	},
	Warlock = {
		Arcane = piece(651, 490, 37, 53, 357.69, 13.85, 28.46, 40.77),
		Arm = piece(295, 564, 28, 28, 18, -7, 14, 14),
		Badge = piece(328, 3, 213, 198, 3.08, 17.69, 163.85, 152.31),
		Castle = piece(691, 490, 298, 39, 17.69, 278.46, 229.23, 30),
		CastleFill = piece(3, 564, 289, 30, 21.54, 278.46, 222.31, 23.08),
		Fire = piece(531, 490, 37, 53, 207.69, 13.85, 28.46, 40.77),
		Frame = piece(3, 310, 601, 177, 147.69, 11.54, 462.31, 136.15),
		Frost = piece(571, 490, 37, 53, 257.69, 13.85, 28.46, 40.77),
		Glow = piece(607, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 490, 525, 71, 188.46, 67.69, 403.85, 54.62),
		Level = piece(326, 564, 492, 19, 198.46, 125.38, 378.46, 14.62),
		Middle = piece(706, 310, 78, 78, -19.5, -19.5, 39, 39),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
		Shock = piece(611, 490, 37, 53, 307.69, 13.85, 28.46, 40.77),
	},
	BloodKnight = {
		Arm = piece(608, 441, 47, 24, 7.5, -6, 23.5, 12),
		Badge = piece(3, 310, 195, 128, 10, 46.92, 150, 98.46),
		Castle = piece(3, 441, 303, 42, 17.69, 277.69, 233.08, 32.31),
		CastleFill = piece(309, 441, 296, 32, 21.54, 277.69, 227.69, 24.62),
		Frame = piece(328, 3, 646, 129, 127.69, 50.77, 496.92, 99.23),
		Glow = piece(201, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(300, 310, 524, 88, 192.31, 56.92, 403.08, 67.69),
		Level = piece(3, 486, 467, 19, 202.31, 127.69, 359.23, 14.62),
		Middle = piece(473, 486, 14, 14, -3.5, -3.5, 7, 7),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
	},
	Jester = {
		Arm = piece(293, 586, 34, 14, 10, -3.5, 17, 7),
		Badge = piece(328, 3, 238, 212, -8.46, 10, 183.08, 163.08),
		Cards = piece(592, 443, 378, 79, 191.54, -4.62, 290.77, 60.77),
		Castle = piece(3, 539, 296, 44, 17.69, 276.15, 227.69, 33.85),
		CastleFill = piece(3, 586, 287, 33, 21.54, 277.69, 220.77, 25.38),
		Frame = piece(3, 310, 630, 130, 156.92, 53.85, 484.62, 100),
		Glow = piece(636, 310, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 443, 586, 93, 163.85, 56.92, 450.77, 71.54),
		Level = piece(302, 539, 536, 41, 179.23, 115.38, 412.31, 31.54),
		Middle = piece(330, 586, 26, 12, -6.5, -3.5, 13, 6),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
	},
	Zealot = {
		Badge = piece(539, 3, 203, 206, 6.92, 18.46, 156.15, 158.46),
		Castle = piece(3, 545, 307, 46, 17.69, 276.15, 236.15, 35.38),
		CastleFill = piece(426, 545, 298, 34, 21.54, 277.69, 229.23, 26.15),
		Frame = piece(3, 310, 633, 133, 155.38, 49.23, 486.92, 102.31),
		Glow = piece(616, 446, 96, 96, 0, 10, 170, 170),
		Health = piece(3, 446, 610, 96, 166.15, 56.92, 469.23, 73.85),
		Level = piece(3, 594, 472, 19, 198.46, 130, 363.08, 14.62),
		Middle = piece(313, 545, 110, 45, -27.5, -13, 55, 22.5),
		Rays = piece(328, 3, 208, 208, 4.62, 15.38, 160, 160),
		Ring = piece(3, 3, 322, 304, 516.15, 183.08, 247.69, 233.85),
	},
}

return HudAtlas
