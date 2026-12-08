--!nonstrict
-- 영업 구역 정의 (GDD 5장). 초기 개발: 학교 앞, 공원 두 곳.
-- 트럭 로컬 좌표계: +X = 운전석 방향, +Z = 영업창(손님) 방향, 원점 = 바닥 중앙

local World = {}

World.Zones = {
	{ id = "Park", nameKey = "zone.Park", truckCFrame = CFrame.new(0, 0, 30), shopCFrame = CFrame.new(78, -1.25, 10) },
	{ id = "School", nameKey = "zone.School", truckCFrame = CFrame.new(120, 0, 30), shopCFrame = CFrame.new(196, -1.25, 10) },
}

-- 매장 안(홀 포함) 어디서든 [주방 들어가기] 버튼으로 조리대에 들어갈 수 있는 거리(stud).
-- 조리대 바로 앞까지 걸어가야 했던 동선을 줄인다. 매장 밖 먼 곳에서의 순간이동은 막는다.
World.ShopEnterRange = 48

World.SpawnCFrame = CFrame.new(-24, 0.5, 36)

return World
