--!nonstrict
-- 메뉴/레시피 설정 데이터 (GDD 11장). 코드에 하드코딩하지 않고 여기서만 관리한다.
-- layers: 조리대에 아래에서 위로 쌓는 순서

local Menu = {}

Menu.Items = {
	BasakEgg = {
		id = "BasakEgg",
		nameKey = "menu.BasakEgg",
		price = 2500,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Sauce", "Bread" },
		enabled = true,
		weight = 1,
	},
	BasakHamCheese = {
		id = "BasakHamCheese",
		nameKey = "menu.BasakHamCheese",
		price = 3500, -- 가장 손이 많이 가는 기본 메뉴라 바삭 에그보다 마진을 높였다 (감사 B-01)
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Ham", "Cheese", "Sauce", "Bread" },
		enabled = true,
		weight = 2, -- Phase 1 버티컬 슬라이스의 주력 메뉴
	},
	BasakHamEgg = {
		id = "BasakHamEgg",
		nameKey = "menu.BasakHamEgg",
		price = 3000,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Ham", "Sauce", "Bread" },
		enabled = false,
		unlockLevel = 2, -- Config/Progression.Rewards 와 같은 값
		weight = 1,
	},
	BasakBacon = {
		id = "BasakBacon",
		nameKey = "menu.BasakBacon",
		price = 4500,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Bacon", "Cheese", "Sauce", "Bread" },
		enabled = false,
		unlockLevel = 4,
		weight = 1,
	},
	BasakDeluxe = {
		id = "BasakDeluxe",
		nameKey = "menu.BasakDeluxe",
		price = 5800,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Bacon", "Ham", "Cheese", "Sauce", "Bread" },
		enabled = false,
		unlockLevel = 7,
		weight = 1,
	},
}

Menu.DisplayOrder = { "BasakEgg", "BasakHamEgg", "BasakHamCheese", "BasakBacon", "BasakDeluxe" }

-- 재료의 종류와 수량으로 주문을 비교한다. 쌓는 순서는 취향에 맡긴다.
function Menu.counts(layers)
	local counts = {}
	for _, layer in layers do
		local kind = type(layer) == "table" and layer.kind or layer
		counts[kind] = (counts[kind] or 0) + 1
	end
	return counts
end

-- 아래부터 이어서 레시피와 일치하는 층 수. 조리 아이템과 종류 배열 모두 받는다.
function Menu.matchingPrefix(recipe, layers): number
	for i, layer in layers do
		local kind = type(layer) == "table" and layer.kind or layer
		if recipe[i] ~= kind then return i - 1 end
	end
	return #layers
end

function Menu.accuracy(expected, actual): number
	local need, got = Menu.counts(expected), Menu.counts(actual)
	local matched = 0
	for kind, count in need do
		matched += math.min(count, got[kind] or 0)
	end
	return matched / math.max(#expected, #actual, 1)
end

function Menu.sameIngredients(a, b): boolean
	return #a == #b and Menu.accuracy(a, b) == 1
end

function Menu.applyServedUnlocks(servedCount: number, unlocked: { [string]: boolean }): { string }
	local newlyUnlocked = {}
	for _, id in Menu.DisplayOrder do
		local item = Menu.Items[id]
		if item.unlockServed and servedCount >= item.unlockServed and not unlocked[id] then
			unlocked[id] = true
			table.insert(newlyUnlocked, id)
		end
	end
	return newlyUnlocked
end

-- 플레이어 레벨에 따라 메뉴를 연다. 이미 열린 메뉴는 그대로 둔다(레벨이 내려가는 일은 없지만 안전하게).
function Menu.applyLevelUnlocks(level: number, unlocked: { [string]: boolean }): { string }
	local newlyUnlocked = {}
	for _, id in Menu.DisplayOrder do
		local item = Menu.Items[id]
		if item.unlockLevel and level >= item.unlockLevel and not unlocked[id] then
			unlocked[id] = true
			table.insert(newlyUnlocked, id)
		end
	end
	return newlyUnlocked
end

function Menu.pickRandom(rng: Random, unlocked: { [string]: boolean }?)
	local total = 0
	for _, id in Menu.DisplayOrder do
		local item = Menu.Items[id]
		if item.enabled or (unlocked and unlocked[id]) then
			total += item.weight
		end
	end
	local roll = rng:NextNumber() * total
	for _, id in Menu.DisplayOrder do
		local item = Menu.Items[id]
		if item.enabled or (unlocked and unlocked[id]) then
			roll -= item.weight
			if roll <= 0 then
				return id
			end
		end
	end
	return "BasakHamCheese"
end

return Menu
