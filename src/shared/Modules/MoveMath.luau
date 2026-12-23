--!strict
--[[
	MoveMath — the movement rules, as plain vector maths.

	Separate from MovementController so the feel can be tested without a
	character: no instances, no state, velocity in and velocity out.
]]

local MoveMath = {}

--[[
	One frame of walking, running or falling. `wish` is where the player is
	pushing (flat, length 0 to 1) and `top` is their run speed.

	Speed is eased rather than stepped, so starting, stopping and turning all
	curve. And speed above `top` is never taken away by steering: on the ground
	it bleeds off gently, in the air barely at all.
]]
function MoveMath.Steer(v: Vector3, wish: Vector3, top: number, grounded: boolean, grace: boolean, dt: number, cfg: any): Vector3
	local speed = v.Magnitude
	local pushing = wish.Magnitude > 0.05

	if grounded and not grace then
		local braking = pushing and speed > 0.1 and v:Dot(wish) < -0.3 * speed
		if speed <= top + 0.5 or not pushing or braking then
			local gap = wish * top - v
			local response = if pushing then cfg.GroundResponse else cfg.StopResponse
			local limit = (if pushing then cfg.GroundLimit else cfg.StopLimit) * dt
			local change = gap * (1 - math.exp(-response * dt))
			if change.Magnitude > limit then
				change = change.Unit * limit
			end
			local moved = v + change
			return if not pushing and moved.Magnitude < 0.3 then Vector3.zero else moved
		end
		-- Faster than running: bend the direction, let the speed fade.
		local direction = (v.Unit + wish * (cfg.FastTurn * dt)).Unit
		return direction * (top + (speed - top) * math.exp(-cfg.GroundBleed * dt))
	end

	if not pushing then
		return if speed > 0.01 then v.Unit * math.max(speed - cfg.AirDrag * dt, 0) else v
	end
	local turned = v + wish * cfg.AirAcceleration * dt
	local cap = math.max(top, speed - (if grace then 0 else cfg.AirDrag * dt))
	return if turned.Magnitude > cap then turned.Unit * cap else turned
end

--[[
	One frame on the rope. `rope` is the current rope length: it only ever gets
	shorter, so swinging past the hook keeps you on an arc.
	Returns the new velocity and rope length.
]]
function MoveMath.Swing(v: Vector3, toHook: Vector3, rope: number, wish: Vector3, pull: number, gravity: number, dt: number, cfg: any): (Vector3, number)
	local distance = toHook.Magnitude
	local direction = if distance > 0.01 then toHook / distance else Vector3.yAxis

	-- Sideways drift fades, or a near miss becomes an endless orbit.
	local inward = direction * v:Dot(direction)
	v = inward + (v - inward) * math.exp(-cfg.Homing * dt)

	v += direction * pull * dt
	v += wish * cfg.Steer * dt
	v -= Vector3.yAxis * gravity * cfg.Gravity * dt

	rope = math.min(rope, distance)
	local outward = -v:Dot(direction)
	if distance >= rope - 0.01 and outward > 0 then
		v += direction * outward
	end

	if v.Magnitude > cfg.MaxSpeed then
		v = v.Unit * cfg.MaxSpeed
	end
	return v, rope
end

--[[ True once the rope has done its job: arrived, or flying past the hook. ]]
function MoveMath.Arrived(v: Vector3, toHook: Vector3, cfg: any): boolean
	local distance = toHook.Magnitude
	return distance < cfg.MinRope or (distance < cfg.PassRope and v:Dot(toHook) < 0)
end

return MoveMath
