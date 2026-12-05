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
		price = 3200,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Ham", "Cheese", "Sauce", "Bread" },
		enabled = true,
		weight = 2, -- Phase 1 버티컬 슬라이스의 주력 메뉴
	},
	BasakBacon = {
		id = "BasakBacon",
		nameKey = "menu.BasakBacon",
		price = 4500,
		bread = "Basic",
		layers = { "Bread", "Sauce", "Egg", "Bacon", "Cheese", "Sauce", "Bread" },
		enabled = false, -- Phase 2에서 해금
		unlockServed = 5,
		weight = 1,
	},
}

Menu.DisplayOrder = { "BasakEgg", "BasakHamCheese", "BasakBacon" }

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
