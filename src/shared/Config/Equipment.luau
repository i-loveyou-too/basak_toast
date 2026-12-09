--!nonstrict
local Cooking = require(script.Parent.Cooking)

local Equipment = {}

-- requires: 먼저 갖춰야 하는 장비(푸드트럭에만 적용, 매장은 원래 넓다). truckOnly: 푸드트럭 전용.
Equipment.Order = { "TruckExpansion", "Griddle", "EggMolds", "DoubleEggMold", "Assembly" }
Equipment.Items = {
	-- 1회 확장: 좌우 작업대를 바깥으로 넓히고 조리 시점을 높인다. 이후 8칸 철판·2구 계란 틀을 살 수 있다.
	TruckExpansion = { price = 30000, capacity = 1, starter = 0, truckOnly = true },
	Griddle = { price = 34000, capacity = 8, starter = 6, requires = "TruckExpansion" },
	EggMolds = { price = 12000, capacity = 3, starter = Cooking.StartEggMolds },
	-- 2구 계란 틀: 틀 하나를 놓으면 옆 칸까지 두 칸을 덮고, 계란물을 한 번 부으면 계란 2개가 함께 익는다.
	DoubleEggMold = { price = 15000, capacity = 2, starter = 1, requires = "TruckExpansion" },
	Assembly = { price = 18000, capacity = 6, starter = 4 },
}

function Equipment.capacity(owned, id: string): number
	local spec = Equipment.Items[id]
	return owned and owned[id] == true and spec.capacity or spec.starter
end

return Equipment
