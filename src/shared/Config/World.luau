--!nonstrict
-- 영업 구역 정의 (GDD 5장). 초기 개발: 학교 앞, 공원 두 곳.
-- 트럭 로컬 좌표계: +X = 운전석 방향, +Z = 영업창(손님) 방향, 원점 = 바닥 중앙

local World = {}

World.Zones = {
	{ id = "Park", nameKey = "zone.Park", truckCFrame = CFrame.new(0, 0, 30) },
	{ id = "School", nameKey = "zone.School", truckCFrame = CFrame.new(120, 0, 30) },
}

World.SpawnCFrame = CFrame.new(-24, 0.5, 36)

-- One continuous place. Regions own their local routes and supported bay types.
World.Regions = {
	{ id = "Town", minX = -108, maxX = 202, minZ = -48, maxZ = 106 },
	{ id = "PineCamp", minX = -187, maxX = -108, minZ = -48, maxZ = 55 },
}

World.Bays = {
	{ id = "Park", region = "Town", kind = "Food", zone = "Park", cf = World.Zones[1].truckCFrame },
	{ id = "ParkEast", region = "Town", kind = "Food", zone = "Park", cf = CFrame.new(46, 0, 30) },
	{ id = "School", region = "Town", kind = "Food", zone = "School", cf = World.Zones[2].truckCFrame },
	{ id = "SchoolEast", region = "Town", kind = "Food", zone = "School", cf = CFrame.new(168, 0, 30) },
	{ id = "CampArrival", region = "PineCamp", kind = "Camper", nameKey = "world.camping", cf = CFrame.new(-126, 0, 14) },
	{ id = "CampOverlook", region = "PineCamp", kind = "Camper", nameKey = "world.camping", cf = CFrame.new(-161, 0, 14) },
}

World.CamperHomeBayId = "CampArrival"

World.BayById = {}
for _, bay in World.Bays do
	World.BayById[bay.id] = bay
end

function World.regionAt(position: Vector3)
	for _, region in World.Regions do
		if position.X >= region.minX and position.X < region.maxX and position.Z >= region.minZ and position.Z <= region.maxZ then
			return region.id
		end
	end
	return nil
end

return World
