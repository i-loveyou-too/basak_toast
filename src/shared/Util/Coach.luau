--!nonstrict
-- "지금 할 일" 코치.
-- 서버가 만든 주방 상태 스냅샷을 받아 다음 행동 하나와 클릭할 대상을 고른다.
-- 순수 함수라서 Studio 밖 테스트로 검증한다. 튜토리얼과 평상시 도움말이 같은 로직을 쓴다.
--
-- snapshot = {
--   inKitchen, windowOpen,
--   held = nil | { kind, fresh, burnt, layers? },
--   slots = { { index, butter, moldId?, item = nil | { id, kind, flips, downState, inMold, set, burnt } } },
--   board = { "Bread", ... },
--   orders = { { id, menuId, status, customerId } },   -- 오래된 순
--   customers = { { id, state } },
--   molds, pitcherOut, wrapWaiting,
-- }
-- 결과 = { key, args?, targets = { { kind = "door"|"window"|"station"|"slot"|"item"|"customer"|"board", ... } }, urgent?, passive? }
-- passive = true 인 결과의 대상은 "지켜볼 것"이지 클릭할 것이 아니다.

local Coach = {}

local COOKABLE = { Bread = true, Egg = true, Ham = true, Bacon = true }
local READY = { Perfect = true, Overcooked = true }
Coach.SOURCE = { Bread = "BreadBin", Ham = "HamTray", Bacon = "BaconTray", Cheese = "CheeseTray", Butter = "ButterDish" }

local function station(name)
	return { kind = "station", name = name }
end

local function result(key, targets, args, urgent)
	return { key = key, targets = targets or {}, args = args or {}, urgent = urgent == true }
end

local function freeSlot(s, needButter: boolean?)
	for _, slot in s.slots do
		if slot.item == nil and slot.moldId == nil and (not needButter or (slot.butter or 0) > 0) then
			return slot.index
		end
	end
	return nil
end

local function emptyMoldSlot(s)
	for _, slot in s.slots do
		if slot.moldId ~= nil and slot.item == nil then
			return slot
		end
	end
	return nil
end

local function freeTray(s)
	for _, tray in s.tray or {} do
		if not tray.item then return tray.index end
	end
	return nil
end

-- 주문이 없거나 필요 없는 물건을 들고 있을 때의 정리
local function putAway(s, held)
	local k = held.kind
	if held.burnt then
		return result("coach.trash", { station("Trash") })
	elseif COOKABLE[k] and not held.fresh and freeTray(s) then
		return result("coach.parkExtraOnTray", { { kind = "tray", index = freeTray(s) } }, { item = k })
	elseif s.practice and COOKABLE[k] and not held.fresh and freeSlot(s) then
		-- 연습(타지 않음): 보관대가 꽉 찼으면 익은 재료를 빈 철판 칸에 잠시 둔다
		return result("coach.parkOnGriddle", { { kind = "slot", index = freeSlot(s) } }, { item = k })
	elseif k == "EggPitcher" then
		return result("coach.returnTool", { station("PitcherHome") }, { item = k })
	elseif k == "EggMold" then
		return result("coach.returnTool", { station("MoldRack") }, { item = k })
	elseif Coach.SOURCE[k] and (held.fresh or k == "Cheese" or k == "Butter") then
		return result("coach.returnItem", { station(Coach.SOURCE[k]) }, { item = k })
	end
	return result("coach.trash", { station("Trash") })
end

function Coach.next(s, Menu)
	if not s.inKitchen then
		return result("coach.enterTruck", { { kind = "door" } })
	end
	local held = s.held
	local active = nil
	for _, o in s.orders do
		if o.status == "Accepted" or o.status == "Cooking" or o.status == "Ready" then
			active = o
			break
		end
	end

	local recipe = active and Menu.Items[active.menuId].layers
	local board = s.board
	local prefix = recipe and Menu.matchingPrefix(recipe, board)
	if s.sauceReady then
		if s.singleBoard and (not recipe or prefix ~= #board or recipe[prefix + 1] ~= "Sauce") then
			return result("coach.cancelSauce", { station("SauceBottle") })
		end
		return result("coach.sauceHere", { { kind = "board" } })
	end
	-- 연습 모드는 영업과 분리: 영업창을 열지 않고 연습 주문 하나를 만든다.
	if not s.windowOpen and not s.practice then
		return result("coach.openWindow", { { kind = "window" } })
	end
	if s.singleBoard and s.wrapping then
		local waiting = result("coach.wrapping", { station("WrapStation") })
		waiting.passive = true
		return waiting
	end
	if s.singleBoard and s.wrapWaiting then
		if held then return putAway(s, held) end
		return result("coach.takeWrapped", { station("WrapStation") })
	end
	if s.singleBoard and held and held.layers and recipe
		and (#held.layers ~= #recipe or Menu.matchingPrefix(recipe, held.layers) ~= #recipe) then
		return result("coach.trash", { station("Trash") })
	end
	if s.singleBoard and s.toastTray and active then
		if held then return putAway(s, held) end
		return result("coach.takeStoredToast", { { kind = "tray", index = s.toastTray } })
	end

	-- 1. 포장된 토스트는 바로 손님에게
	if held and held.kind == "WrappedToast" then
		local target = nil
		for _, o in s.orders do
			local menu = Menu.Items[o.menuId]
			if menu and held.layers and Menu.sameIngredients(menu.layers, held.layers) and o.status ~= "Served" and o.status ~= "Cancelled" then
				target = o
				break
			end
		end
		target = target or active
		if target then
			if s.isShop then return result("shop.coachPickup", { station("ShopPickup") }) end
			return result("coach.serve", { { kind = "customer", id = target.customerId } }, { menu = target.menuId })
		end
		return result("coach.waitCustomers")
	end
	if held and held.kind == "Toast" then
		if s.isShop and active and active.fulfilment == "DineIn" then
			return result("shop.coachDine", { station("ShopPickup") })
		end
		return result("coach.wrap", { station("WrapStation") })
	end
	if s.wrapWaiting and not held then
		return result("coach.takeWrapped", { station("WrapStation") })
	end

	-- 2. 철판 위 급한 일 (뒤집기는 손에 무엇을 들고 있어도 가능)
	for _, slot in s.slots do
		local it = slot.item
		if it and not it.animating and not it.inMold and it.flips == 0 and READY[it.downState] then
			return result("coach.flip", { { kind = "item", id = it.id } }, { item = it.kind }, true)
		end
	end
	for _, slot in s.slots do
		local it = slot.item
		if it and it.inMold and it.set and slot.moldId and not (held and held.kind == "EggPitcher") then
			return result("coach.liftMold", { { kind = "item", id = slot.moldId } }, nil, true)
		end
	end

	-- 3. 주문 받기 (한 번 클릭, 손에 든 것과 무관)
	for _, c in s.customers do
		if c.state == "Ordering" then
			return result("coach.takeOrder", { { kind = "customer", id = c.id } })
		end
	end

	-- 튜토리얼(도마 하나): 보관대 칸에 쌓여 버린 재료는 다시 집어 메인 도마로 옮긴다 (예전 진행·실수 복구)
	if s.singleBoard and not held then
		for _, tray in s.tray or {} do
			if tray.stacked and tray.item then
				return result("coach.clearTray", { { kind = "tray", index = tray.index } }, { item = tray.item.kind })
			end
		end
	end

	if not active then
		if held then
			return putAway(s, held)
		end
		return result("coach.waitCustomers")
	end

	local recipeCounts, boardCounts = Menu.counts(recipe), Menu.counts(board)
	local extra = #board > 0 and board[1] ~= "Bread"
	for kind, count in boardCounts do
		if count > (recipeCounts[kind] or 0) then extra = true end
	end
	-- 튜토리얼은 주문서 순서 그대로 쌓는다: 순서가 어긋난 층(잘못 뿌린 소스 등)이 있으면 맨 위부터 다시 빼게 한다
	if s.singleBoard and prefix ~= #board then extra = true end
	if extra then
		if held then return putAway(s, held) end
		return result("coach.fixBoard", { { kind = "board" } }, { menu = active.menuId })
	end
	if Menu.sameIngredients(recipe, board) then
		if held then
			return putAway(s, held)
		end
		return result("coach.takeToast", { { kind = "board" } })
	end

	local nextKind
	local seen = {}
	for _, kind in recipe do
		seen[kind] = (seen[kind] or 0) + 1
		if (boardCounts[kind] or 0) < seen[kind] then
			nextKind = kind
			break
		end
	end
	local need, have, order = {}, {}, {}
	for _, k in recipe do
		if k ~= "Sauce" and (recipeCounts[k] or 0) > (boardCounts[k] or 0) then
			if not need[k] then
				table.insert(order, k)
			end
			need[k] = (recipeCounts[k] or 0) - (boardCounts[k] or 0)
		end
	end
	for _, slot in s.slots do
		local it = slot.item
		if it and not it.burnt then
			have[it.kind] = (have[it.kind] or 0) + 1
		end
	end
	for _, tray in s.tray or {} do
		local it = tray.item
		if it and not it.burnt then have[it.kind] = (have[it.kind] or 0) + 1 end
	end
	if held and not held.burnt then
		have[held.kind] = (have[held.kind] or 0) + 1
	end

	-- 4. 손에 든 것 처리
	if held then
		local k = held.kind
		if held.burnt then
			return result("coach.trash", { station("Trash") })
		elseif k == "Butter" then
			local f = freeSlot(s)
			return f and result("coach.applyButter", { { kind = "slot", index = f } }) or result("coach.noFreeSlot")
		elseif k == "EggPitcher" then
			local m = emptyMoldSlot(s)
			if m then
				return result("coach.pour", { { kind = "item", id = m.moldId } })
			end
			return result("coach.returnTool", { station("PitcherHome") }, { item = k })
		elseif k == "EggMold" then
			local f = freeSlot(s)
			if f and (need.Egg or 0) > (have.Egg or 0) and not emptyMoldSlot(s) then
				return result("coach.placeMold", { { kind = "slot", index = f } })
			end
			return result("coach.returnTool", { station("MoldRack") }, { item = k })
		elseif COOKABLE[k] then
			if held.fresh then
				if (need[k] or 0) >= (have[k] or 0) then
					local f = (k == "Bread" and freeSlot(s, true)) or freeSlot(s)
					if f then
						return result("coach.placeOnGriddle", { { kind = "slot", index = f } }, { item = k })
					end
					return result("coach.noFreeSlot")
				end
				return putAway(s, held)
			end
			-- 주문서 순서대로: 다음 층이면 쌓고, 아니면 보관대에 둔다(보관대가 꽉 찼을 때만 순서를 앞당겨 쌓는다).
			local fallback = (need[k] or 0) > 0 and not freeTray(s) and (#board > 0 or k == "Bread") and (k ~= "Bread" or nextKind == "Bread")
			-- 연습: 다 익은 재료를 처음 한 번은 보관대에 올려 보게 한다 (굽기 → 보관 → 조립 → 포장)
			if s.practice and not s.parkedOnce and freeTray(s) then
				return result("coach.parkExtraOnTray", { { kind = "tray", index = freeTray(s) } }, { item = k })
			end
			if k == nextKind or (fallback and not s.singleBoard) then
				return result("coach.stack", { { kind = "board" } }, { item = k })
			end
			if s.singleBoard and not freeTray(s) and (need[k] or 0) == 0 then
				return result("coach.trash", { station("Trash") })
			end
			return putAway(s, held)
		elseif k == "Cheese" then
			if (need.Cheese or 0) > 0 and (not s.singleBoard or nextKind == k) then
				return result("coach.stack", { { kind = "board" } }, { item = k })
			end
			return putAway(s, held)
		end
		return putAway(s, held)
	end

	-- 5. 빈손: 다음 재료
	if nextKind == "Sauce" then
		return result("coach.sauce", { station("SauceBottle") })
	elseif nextKind == "Cheese" then
		return result("coach.take", { station("CheeseTray") }, { item = "Cheese" })
	end
	for _, slot in s.slots do
		local it = slot.item
		if it and it.kind == nextKind and not it.animating and it.flips > 0 and READY[it.downState] and not it.burnt then
			return result("coach.pickUp", { { kind = "item", id = it.id } }, { item = it.kind }, true)
		end
	end
	for _, tray in s.tray or {} do
		local it = tray.item
		if it and it.kind == nextKind and not it.burnt then
			return result("coach.takeFromTray", { { kind = "item", id = it.id } }, { item = it.kind })
		end
	end
	-- 다 익었지만 아직 쌓을 차례가 아닌 재료는 타기 전에 보관대로 옮긴다(튜토리얼이 멈춰 보이던 원인)
	if freeTray(s) then
		for _, slot in s.slots do
			local it = slot.item
			if it and not it.animating and not it.inMold and it.flips > 0 and READY[it.downState] and not it.burnt and it.kind ~= nextKind then
				return result("coach.pickUpPark", { { kind = "item", id = it.id } }, { item = it.kind }, true)
			end
		end
	end
	for _, slot in s.slots do
		local it = slot.item
		if it and not it.animating and not it.inMold and it.burnt then
			return result("coach.discardBurnt", { { kind = "item", id = it.id } }, { item = it.kind })
		end
	end

	-- 6. 앞으로 필요한 재료를 미리 철판에
	for _, k in order do
		if COOKABLE[k] and (need[k] or 0) > (have[k] or 0) then
			if k == "Egg" then
				if emptyMoldSlot(s) then
					return result("coach.takePitcher", { station("PitcherHome") })
				elseif (s.molds or 0) > 0 and freeSlot(s) then
					return result("coach.takeMold", { station("MoldRack") })
				end
			elseif k == "Bread" then
				if freeSlot(s, true) then
					return result("coach.take", { station("BreadBin") }, { item = "Bread" })
				elseif freeSlot(s) then
					return result("coach.takeButter", { station("ButterDish") })
				end
			elseif freeSlot(s) then
				return result("coach.take", { station(Coach.SOURCE[k]) }, { item = k })
			end
		end
	end

	-- 7. 기다리기: 다음 재료가 익는 중
	local cooking = {}
	for _, slot in s.slots do
		local it = slot.item
		if it and it.kind == nextKind then
			table.insert(cooking, { kind = "item", id = it.id })
		end
	end
	if s.singleBoard and #cooking == 0 and not freeSlot(s) then
		for _, slot in s.slots do
			local it = slot.item
			if it and not it.animating and not it.inMold and it.flips > 0 and (need[it.kind] or 0) == 0 then
				return result("coach.clearGriddle", { { kind = "item", id = it.id } }, { item = it.kind })
			elseif slot.moldId and not it then
				return result("coach.liftMold", { { kind = "item", id = slot.moldId } })
			end
		end
	end
	local waiting = result("coach.waitCooking", cooking, { item = nextKind })
	waiting.passive = true -- 지켜보기만 하는 대상: 클릭을 유도하지 않는다
	return waiting
end

return Coach
