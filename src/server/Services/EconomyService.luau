--!nonstrict
-- 게임 내 가상 화폐 관리. 모든 돈의 증감은 서버의 이 서비스만 거친다. (GDD 13장)
-- 순이익 = 판매 매출 − 재료비 − 운영비

local EconomyService = {}

EconomyService.ledgers = {}

local function newLedger()
	return { revenue = 0, tips = 0, ingredients = 0, refunds = 0, served = 0, wasted = 0 }
end

function EconomyService:Init(S)
	self.S = S
end

function EconomyService:Start() end

function EconomyService:ledger(player: Player)
	local l = self.ledgers[player]
	if not l then
		l = newLedger()
		self.ledgers[player] = l
	end
	return l
end

function EconomyService:clear(player: Player)
	self.ledgers[player] = nil
end

function EconomyService:beginShift(player: Player)
	self.ledgers[player] = newLedger()
	self.ledgers[player].openedAt = os.time()
	self.ledgers[player].active = true
end

function EconomyService:closeShift(player: Player)
	local l = self.ledgers[player]
	if not l or not l.active then
		return nil
	end
	local summary = {
		revenue = l.revenue,
		tips = l.tips,
		ingredients = l.ingredients,
		refunds = l.refunds,
		served = l.served,
		wasted = l.wasted,
		net = l.revenue + l.tips - l.ingredients,
		openedAt = l.openedAt,
		closedAt = os.time(),
	}
	local data = self.S.PlayerDataService:get(player)
	if data then
		data.stats.shifts = (data.stats.shifts or 0) + 1
		data.stats.tips = (data.stats.tips or 0) + summary.tips
		data.stats.ingredientsSpent = (data.stats.ingredientsSpent or 0) + summary.ingredients
		data.stats.netProfit = (data.stats.netProfit or 0) + summary.net
		data.stats.lastShift = summary
		self.S.PlayerDataService:markDirty(player)
	end
	l.active = false
	return summary
end

function EconomyService:getCash(player: Player): number
	local data = self.S.PlayerDataService:get(player)
	return data and data.cash or 0
end

function EconomyService:spend(player: Player, amount: number, reason: string): boolean
	if amount <= 0 then
		return true
	end
	local data = self.S.PlayerDataService:get(player)
	if not data or data.cash < amount then
		return false
	end
	data.cash -= amount
	if reason == "ingredient" then
		self:ledger(player).ingredients += amount
	end
	self.S.PlayerDataService:markDirty(player)
	return true
end

function EconomyService:refund(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	local data = self.S.PlayerDataService:get(player)
	if not data then
		return
	end
	data.cash += amount
	local l = self:ledger(player)
	l.refunds += amount
	l.ingredients -= amount
	self.S.PlayerDataService:markDirty(player)
end

function EconomyService:earnSale(player: Player, price: number, tip: number)
	local data = self.S.PlayerDataService:get(player)
	if not data then
		return
	end
	data.cash += price + tip
	data.stats.revenue += price + tip
	data.stats.served += 1
	local l = self:ledger(player)
	l.revenue += price
	l.tips += tip
	l.served += 1
	self.S.PlayerDataService:markDirty(player)
end

function EconomyService:recordWaste(player: Player)
	self:ledger(player).wasted += 1
end

function EconomyService:netProfit(player: Player): number
	local l = self:ledger(player)
	return l.revenue + l.tips - l.ingredients
end

return EconomyService
