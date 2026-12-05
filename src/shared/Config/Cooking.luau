--!nonstrict
-- 조리 밸런스 데이터. 모든 수치는 플레이 테스트 후 조정한다. (GDD 10장, 13장)

local hex = Color3.fromHex

local Cooking = {}

-- 굽기 프로필 (초 단위, 한 면 기준)
--   rawUntil 전: Raw / perfectStart 전: Undercooked / perfectEnd 까지: Perfect
--   burntAt 전: Overcooked / 이후: Burnt
Cooking.Profiles = {
	Bread = { rawUntil = 1.5, perfectStart = 4.0, perfectEnd = 6.5, burntAt = 10.0 }, -- 한 면 약 5초 (GDD 10.3)
	EggA = { rawUntil = 2.0, perfectStart = 5.0, perfectEnd = 9.0, burntAt = 14.0 }, -- 계란 첫 면 (틀 안에서 굳는 면)
	EggB = { rawUntil = 1.0, perfectStart = 2.5, perfectEnd = 6.0, burntAt = 10.0 }, -- 계란 뒤집은 면
	Ham = { rawUntil = 1.0, perfectStart = 2.5, perfectEnd = 5.5, burntAt = 9.0 },
	Bacon = { rawUntil = 1.5, perfectStart = 3.5, perfectEnd = 6.5, burntAt = 10.0 },
}

-- 계란물이 틀 안에서 굳는 시간. 이 시간 전에 틀을 빼면 모양 품질이 떨어진다. (GDD 10.4)
Cooking.EggSetTime = 3.5
Cooking.EggRunnyShapeQuality = 0.55

-- 굽기 색상 (raw → perfect → burnt 로 자연스럽게 보간)
Cooking.Colors = {
	Bread = { raw = hex("F4E6C8"), perfect = hex("DDA45E"), burnt = hex("4E3528") },
	Egg = { liquid = hex("F8E27A"), raw = hex("F6D45E"), perfect = hex("EDB843"), burnt = hex("7A5230") },
	Ham = { raw = hex("F3B2AA"), perfect = hex("E28C7D"), burnt = hex("6E3A2E") },
	Bacon = { raw = hex("EBA59B"), perfect = hex("BF5D45"), burnt = hex("432419") },
}

-- 굽기 상태별 품질 점수 (GDD 10.8)
Cooking.DonenessScore = {
	Raw = 0.2,
	Undercooked = 0.6,
	Perfect = 1.0,
	Overcooked = 0.6,
	Burnt = 0.0,
}

-- 버터 미사용 식빵 품질 배수
Cooking.UnbutteredBreadMultiplier = 0.85
-- 철판 전체에 버터를 한 번 바르면 식빵 몇 장까지 버터 효과를 받는지 (토스트 2개 분량)
Cooking.ButterUses = 4

-- 장비 (Phase 1: 1구 계란 틀 2개)
Cooking.StartEggMolds = 2

-- 재료비 (집는 순간 차감, 집은 곳에 바로 되돌리면 환불)
Cooking.IngredientCost = {
	Bread = 300,
	Egg = 400, -- 계란물 한 번 붓기
	Ham = 350,
	Bacon = 600,
	Cheese = 250,
	Butter = 50,
	Sauce = 0,
}

-- 토스트 조립 시 재료 높이 (스택 스냅용)
Cooking.LayerHeight = {
	Bread = 0.24,
	Egg = 0.18,
	Ham = 0.1,
	Bacon = 0.09,
	Cheese = 0.05,
	Sauce = 0.03,
}

-- 상호작용
Cooking.InteractRange = 18 -- 서버 거리 검증 (stud)
Cooking.RaycastRange = 30 -- 클라이언트 조준 거리
Cooking.InteractCooldown = 0.08

-- 주문 처리 시간 점수 기준 (초)
Cooking.TargetServeTime = 75

-- 손님
Cooking.Customer = {
	SpawnMin = 14,
	SpawnMax = 24,
	FirstSpawnDelay = 3,
	MaxQueue = 3,
	OrderingPatience = 90, -- 주문을 받아주길 기다리는 시간
	WaitingPatience = 180, -- 주문 후 음식을 기다리는 시간
	WalkSpeed = 7,
}

return Cooking
