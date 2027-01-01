--!strict
--[[
	EnemyNet — how the horde and its crystals travel from server to client.

	Enemies are not Instances on the server. It sends two streams of packed
	bytes, and every client draws the bodies itself:

	  EnemyMoved   unreliable, 10 a second. Where everything is. A lost packet is
	               replaced by the next one.
	  EnemyEvents  reliable. Things that must not be missed: spawned, died, swung,
	               was hurt, caught fire or froze, crystal dropped, fading, taken.

	150 enemies cost about 14 KB a second this way.
]]

local EnemyNet = {}

EnemyNet.Rate = 10

-- Positions are sent in sixteenths of a stud, which reaches 2048 studs out.
local SCALE = 16
local MOVE_BYTES = 9
-- Unreliable events are dropped if they go much over 900 bytes.
local MOVES_PER_PACKET = 95

EnemyNet.Op = { Spawn = 1, Die = 2, Swing = 3, Hurt = 4, Drop = 5, Take = 6, Status = 7, Shot = 8, Skull = 9, Pop = 10, Leap = 11, Act = 12, Shell = 13, Cast = 14, Fade = 15,
	Stage = 16, Mark = 17, Wave = 18, Burn = 19, Goo = 20 }
-- What a Leap event says it is doing now.
EnemyNet.Leap = { Ready = 1, Fly = 2, Land = 3, Knocked = 4, Thrown = 5, Down = 6 }

export type Move = { Id: number, X: number, Y: number, Z: number, Yaw: number }

function EnemyNet.PackMoves(records: { Move }): { buffer }
	local packets = {}
	for first = 1, #records, MOVES_PER_PACKET do
		local count = math.min(MOVES_PER_PACKET, #records - first + 1)
		local b = buffer.create(count * MOVE_BYTES)
		for i = 0, count - 1 do
			local r = records[first + i]
			local at = i * MOVE_BYTES
			buffer.writeu16(b, at, r.Id)
			buffer.writei16(b, at + 2, math.round(r.X * SCALE))
			buffer.writei16(b, at + 4, math.round(r.Y * SCALE))
			buffer.writei16(b, at + 6, math.round(r.Z * SCALE))
			buffer.writeu8(b, at + 8, math.floor((r.Yaw % (2 * math.pi)) / (2 * math.pi) * 255 + 0.5))
		end
		table.insert(packets, b)
	end
	return packets
end

function EnemyNet.ReadMoves(b: buffer, each: (id: number, x: number, y: number, z: number, yaw: number) -> ())
	for at = 0, buffer.len(b) - MOVE_BYTES, MOVE_BYTES do
		each(
			buffer.readu16(b, at),
			buffer.readi16(b, at + 2) / SCALE,
			buffer.readi16(b, at + 4) / SCALE,
			buffer.readi16(b, at + 6) / SCALE,
			buffer.readu8(b, at + 8) / 255 * 2 * math.pi
		)
	end
end

--[[
	Events are flat number lists: op, id, a, b, c, d, repeated. Everything is a
	fixed six numbers so a reader can never lose its place.

	  Spawn  type number, x, y, z          Die    0
	  Swing  0                             Hurt   health left, 0 to 1
	  Drop   tier, x, y, z                 Take   user id of who picked it up
	  Status bits, from ElementConfig      Shot   x, y, z of where it ends
	  Skull  x, y, z of where it starts    Pop    x, y, z of where it broke

	  Shot also says which shot of a burst it is, from 0

	  Leap   which part of it, from EnemyNet.Leap, and how many seconds it takes

	  Act    a boss's move, from EnemyAnimation.MoveOrder, how fast, and its stage less
	         one, so 0 is calm
	  Stage  which stage a boss is in, for someone who joined too late to see it change
	  Mark   x, y, z of somewhere about to be hit, its radius and how many seconds
	  Wave   x, y, z a shockwave starts from, how far it goes and how fast
	  Burn   x, y, z of burning ground, its radius and for how many seconds
	  Goo    that slime's ball has burst: x, y, z of the pool it leaves, its radius and
	         for how many seconds. Radius 0 is no pool, and the same place again is the
	         same pool lasting longer
	         The last four have two numbers in one place. See PackPair
	  Shell  x, y, z a grenade will land, and which of the volley, plus 100 at the ward

	  Cast   a spell, from EnemyAnimation.MoveOrder, and x, y, z of the caster

	  Fade   seconds until that crystal is gone

	  Skull also says who threw it, as a type number, because they look different. Plus
	  100 if it burns blue

	A haunted skull shares the enemies' numbers and travels in EnemyMoved too.
]]
EnemyNet.EventSize = 6

--[[ Two numbers up to 99, to a tenth, in the space of one. ]]
function EnemyNet.PackPair(a: number, b: number): number
	return math.round(a * 10) * 1000 + math.round(math.min(b, 99) * 10)
end
function EnemyNet.UnpackPair(both: number): (number, number)
	return both // 1000 / 10, both % 1000 / 10
end

function EnemyNet.Push(list: { number }, op: number, id: number, a: number?, b: number?, c: number?, d: number?)
	local n = #list
	list[n + 1] = op
	list[n + 2] = id
	list[n + 3] = a or 0
	list[n + 4] = b or 0
	list[n + 5] = c or 0
	list[n + 6] = d or 0
end

return EnemyNet
