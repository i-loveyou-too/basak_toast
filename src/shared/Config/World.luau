--!nonstrict
-- 영업 구역 정의 (GDD 5장). 초기 개발: 학교 앞, 공원 두 곳.
-- 트럭 로컬 좌표계: +X = 운전석 방향, +Z = 영업창(손님) 방향, 원점 = 바닥 중앙

local World = {}

World.Zones = {
	{ id = "Park", nameKey = "zone.Park", truckCFrame = CFrame.new(0, 0, 30), shopCFrame = CFrame.new(78, -1.25, 10) },
	{ id = "School", nameKey = "zone.School", truckCFrame = CFrame.new(120, 0, 30), shopCFrame = CFrame.new(196, -1.25, 10) },
}

World.SpawnCFrame = CFrame.new(-24, 0.5, 36)

return World
