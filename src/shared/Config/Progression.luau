--!nonstrict
-- 플레이어 성장 곡선 (레벨·경험치·평판·해금). 모든 수치는 여기서만 조정한다.
--
-- 설계 기준 (docs/UX_RENEWAL.md 4장)
--   · 숙련 플레이어 기준 분당 1.5~2개 판매, 판매 1개당 평균 약 16 XP.
--   · 레벨 2~5는 첫 30분 안에 빠르게 오르며 핵심 기능(메뉴·직원·매장)을 하나씩 연다.
--   · 레벨 6 이후는 간격이 넓어져 매장 확장·자동화와 함께 수 시간에 걸쳐 진행된다.
--   · 재료비보다 판매가가 항상 높아 어떤 레벨에서도 손해 보는 판매는 없다.

local Progression = {}

-- 레벨 L에서 L+1로 가는 데 필요한 경험치. 마지막 값 이후는 MaxLevel에서 멈춘다.
Progression.XpToNext = { 30, 60, 100, 150, 210, 280, 360, 450, 550, 660, 780, 910, 1050, 1200 }
Progression.MaxLevel = #Progression.XpToNext + 1

-- 판매 1개당 경험치: 기본 + 품질 보너스 + 메뉴 난이도(재료 수) 보너스
Progression.Xp = {
	Base = 8,
	QualityBonus = 8, -- 품질 1.0일 때 받는 추가 경험치 (품질에 비례)
	PerLayer = 0.5, -- 레시피 재료(소스 제외) 1개당
	WrongOrder = 2, -- 주문과 다른 토스트도 최소 경험치는 준다 (진행이 멈추지 않게)
}

-- 기존 저장 데이터 이관: 누적 판매량으로 시작 경험치를 추정한다.
Progression.MigrationXpPerServed = 14

-- 레벨 보상. unlock 항목은 해당 레벨부터 구매·이용 가능해진다(이미 가진 것은 그대로 유지).
--   cash: 레벨 달성 즉시 지급하는 축하금
--   menu: 해금되는 메뉴 id (Recipes/Menu.luau 의 unlockLevel과 같은 값)
--   feature: 기능 해금 키 (Progression.Features)
Progression.Rewards = {
	[2] = { cash = 1000, menu = "BasakHamEgg" },
	[3] = { cash = 1500, feature = "Staff" },
	[4] = { cash = 2000, menu = "BasakBacon", feature = "EggMolds" },
	[5] = { cash = 2500, feature = "Shop" },
	[6] = { cash = 3000, feature = "Assembly" },
	[7] = { cash = 3500, menu = "BasakDeluxe", feature = "Kiosk" },
	[8] = { cash = 4000, feature = "TruckExpansion" }, -- 확장과 함께 8칸 철판·2구 계란 틀도 열린다
	[9] = { cash = 4500, feature = "DeliveryTablet" },
	[10] = { cash = 6000 },
	[12] = { cash = 8000 },
	[15] = { cash = 12000 },
}

-- 기능별 필요 레벨. 서버(구매·고용)와 클라이언트(버튼 상태)가 같은 표를 쓴다.
Progression.Features = {
	Staff = 3,
	EggMolds = 4,
	Shop = 5,
	Assembly = 6,
	Kiosk = 7,
	Griddle = 8,
	TruckExpansion = 8,
	DoubleEggMold = 8,
	DeliveryTablet = 9,
}

-- 조리 품질 → 기본 판매가 배율. 품질 Full 이상이면 정가, 0이면 Min 배율.
-- 튜토리얼 주문에는 적용하지 않는다(첫 판매에서 손해 보지 않게).
Progression.QualityPay = { Min = 0.7, Full = 0.85, Round = 10 }

-- 평판(별점 이동 평균, 1~5). 팁과 손님 방문 간격에 반영된다.
Progression.Reputation = {
	Start = 3.5,
	Weight = 0.12, -- 새 별점의 반영 비율
	TipAt = { [1] = 0.6, [3.5] = 1.0, [5] = 1.25 }, -- 평판별 팁 배율 (사이는 보간, 시작 평판에서 1.0)
	SpawnAt = { [1] = 1.2, [3.5] = 1.0, [5] = 0.85 }, -- 평판별 손님 간격 배율 (작을수록 자주 옴)
}

-- 사장님 부재(방치) 판정과 효과
Progression.Idle = {
	Seconds = 180, -- 이 시간 동안 조작·이동이 없으면 부재로 본다
	SpawnScale = 2.5, -- 부재 중 손님 간격 배율
}

-- 튜토리얼 이후 코치를 자동으로 끄기 전까지의 연습 판매 수
Progression.CoachPracticeSales = 3

-- 첫 튜토리얼 메뉴 (가장 단순한 메뉴)
Progression.TutorialMenu = "BasakEgg"

local function lerpTable(map, x)
	local lowKey, highKey
	for key in map do
		if key <= x and (not lowKey or key > lowKey) then lowKey = key end
		if key >= x and (not highKey or key < highKey) then highKey = key end
	end
	lowKey = lowKey or highKey
	highKey = highKey or lowKey
	if lowKey == highKey then return map[lowKey] end
	local a = (x - lowKey) / (highKey - lowKey)
	return map[lowKey] + (map[highKey] - map[lowKey]) * a
end
Progression.lerpTable = lerpTable

function Progression.xpToNext(level: number): number?
	return Progression.XpToNext[level]
end

-- 누적 경험치 → 레벨, 현재 레벨 안에서의 경험치, 다음 레벨까지 필요량(nil = 최고 레벨)
function Progression.levelFromXp(totalXp: number)
	local level, rest = 1, math.max(0, math.floor(totalXp or 0))
	while level < Progression.MaxLevel and rest >= Progression.XpToNext[level] do
		rest -= Progression.XpToNext[level]
		level += 1
	end
	return level, rest, Progression.XpToNext[level]
end

function Progression.saleXp(quality: number, accuracy: number, recipeLayers: { string }?): number
	if accuracy < 0.75 then return Progression.Xp.WrongOrder end
	local layers = 0
	for _, kind in recipeLayers or {} do
		if kind ~= "Sauce" then layers += 1 end
	end
	local q = math.clamp(quality or 0, 0, 1)
	return math.floor(Progression.Xp.Base + Progression.Xp.QualityBonus * q + Progression.Xp.PerLayer * layers + 0.5)
end

function Progression.payMultiplier(quality: number): number
	local cfg = Progression.QualityPay
	local a = math.clamp((quality or 0) / cfg.Full, 0, 1)
	return cfg.Min + (1 - cfg.Min) * a
end

function Progression.qualityPay(price: number, quality: number): number
	local round = Progression.QualityPay.Round
	return math.floor(price * Progression.payMultiplier(quality) / round + 0.5) * round
end

function Progression.nextReputation(current: number?, stars: number): number
	local cfg = Progression.Reputation
	local rep = current or cfg.Start
	return math.clamp(rep + (stars - rep) * cfg.Weight, 1, 5)
end

function Progression.tipMultiplier(reputation: number?): number
	return lerpTable(Progression.Reputation.TipAt, math.clamp(reputation or Progression.Reputation.Start, 1, 5))
end

function Progression.spawnMultiplier(reputation: number?): number
	return lerpTable(Progression.Reputation.SpawnAt, math.clamp(reputation or Progression.Reputation.Start, 1, 5))
end

function Progression.featureLevel(feature: string): number
	return Progression.Features[feature] or 1
end

function Progression.hasFeature(level: number?, feature: string): boolean
	return (level or 1) >= Progression.featureLevel(feature)
end

-- 다음에 열리는 보상 (없으면 nil)
function Progression.nextReward(level: number)
	for l = level + 1, Progression.MaxLevel do
		local reward = Progression.Rewards[l]
		if reward and (reward.menu or reward.feature) then
			return l, reward
		end
	end
	return nil
end

return Progression
