--!strict
local Driving = {}

Driving.MaxSpeed = 24
Driving.ReverseSpeed = 10
Driving.ParkSpeed = 2
Driving.ParkLongitudinal = 5
Driving.ParkLateral = 3.5
Driving.ParkAlignment = math.cos(math.rad(25))

function Driving.validAxis(value: any): boolean
	return type(value) == "number" and value >= -1 and value <= 1
end

function Driving.speed(speed: number, throttle: number, dt: number): number
	local target = throttle * (if throttle < 0 then Driving.ReverseSpeed else Driving.MaxSpeed)
	local rate = if throttle == 0 or speed * target < 0 then 38 else 19
	return speed + math.clamp(target - speed, -rate * dt, rate * dt)
end

function Driving.canPark(speed: number, x: number, z: number, alignment: number): boolean
	return math.abs(speed) <= Driving.ParkSpeed
		and math.abs(x) <= Driving.ParkLongitudinal
		and math.abs(z) <= Driving.ParkLateral
		and alignment >= Driving.ParkAlignment
end

return Driving
