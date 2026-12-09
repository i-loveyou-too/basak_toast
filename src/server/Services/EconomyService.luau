--!nonstrict
-- 게임 내 가상 화폐 관리. 모든 돈의 증감은 서버의 이 서비스만 거친다. (GDD 13장)
-- 순이익 = 판매 매출 + 팁 − 순재료비 − 급여 − 배달 수수료

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Economy = require(ReplicatedStorage:WaitForChild("Shared").Config.Economy)

local EconomyService = {}

EconomyService.ledgers = {}
EconomyService.venues = {}

local function newLedger()
	return { revenue = 0, tips = 0, ingredients = 0, refunds = 0, wages = 0, fees = 0, served = 0, wasted = 0 }
end

function EconomyService:Init(S)
	self.S = S
end

function EconomyService:Start() end

function EconomyService:ledger(player: Player)
	local venue = self.venues[player] or "Truck"
	local ledgers = self.ledgers[player]
	if not ledgers then
		ledgers = {}
		self.ledgers[player] = ledgers
	end
	if not ledgers[venue] then ledgers[venue] = newLedger() end
	return ledgers[venue]
end

function EconomyService:selectVenue(player: Player, venue: string)
	self.venues[player] = venue
end

function EconomyService:clear(player: Player)
	self.ledgers[player] = nil
	self.venues[player] = nil
end

-- 주방 밖 운영 패널의 "오늘 매출" 표시용
local function publishSales(player, l)
	if player and player.SetAttribute then player:SetAttribute("ShiftSales", l and (l.revenue + l.tips) or 0) end
end

function EconomyService:beginShift(player: Player)
	local l = self:ledger(player)
	if l.active then return end
	l.openedAt = os.time()
	l.active = true
	publishSales(player, l)
end

function EconomyService:closeShift(player: Player)
	local ledgers = self.ledgers[player]
	local venue = self.venues[player] or "Truck"
	local l = ledgers and ledgers[venue]
	if not l or not l.active then
		return nil
	end
	local summary = {
		revenue = l.revenue,
		tips = l.tips,
		ingredients = l.ingredients,
		refunds = l.refunds,
		wages = l.wages,
		fees = l.fees,
		served = l.served,
		wasted = l.wasted,
		net = self:netProfit(player),
		openedAt = l.openedAt,
		closedAt = os.time(),
	}
	local data = self.S.PlayerDataService:get(player)
	if data then
		data.stats.shifts = (data.stats.shifts or 0) + 1
		data.stats.tips = (data.stats.tips or 0) + summary.tips
		data.stats.ingredientsSpent = (data.stats.ingredientsSpent or 0) + summary.ingredients
		data.stats.wages = (data.stats.wages or 0) + summary.wages
		data.stats.fees = (data.stats.fees or 0) + summary.fees
		data.stats.netProfit = (data.stats.netProfit or 0) + summary.net
		data.stats.lastShift = summary
		self.S.PlayerDataService:markDirty(player)
	end
	ledgers[venue] = nil
	publishSales(player, nil)
	return summary
end

function EconomyService:getCash(player: Player): number
	local data = self.S.PlayerDataService:get(player)
	return data and data.cash or 0
end

local function debit(data, amount, reserve)
	if not data or data.cash - amount < (reserve or 0) then return false end
	data.cash -= amount
	return true
end

-- 선택 지출 후에도 최소 영업 자금이 남는지 (재료를 못 사서 진행이 막히는 상황 방지)
function EconomyService.reserveFor(reason: string?): number
	return reason and Economy.OperatingReasons[reason] and 0 or Economy.OperatingReserve
end

function EconomyService:canAfford(player: Player, amount: number, reason: string?): boolean
	return self:getCash(player) - amount >= EconomyService.reserveFor(reason)
end

function EconomyService:spend(player: Player, amount: number, reason: string): boolean
	if amount <= 0 then
		return true
	end
	local data = self.S.PlayerDataService:get(player)
	if not debit(data, amount, EconomyService.reserveFor(reason)) then return false end
	if reason == "ingredient" then
		self:ledger(player).ingredients += amount
	elseif reason == "wage" then
		self:ledger(player).wages += amount
	end
	self.S.PlayerDataService:markDirty(player)
	return true
end

function EconomyService:repayLoan(player: Player, amount: number, expectedRepaid: number)
	local data = self.S.PlayerDataService:get(player)
	local loan = data and data.loan
	if not loan or loan.repaid >= loan.principal then return "unavailable" end
	if expectedRepaid ~= loan.repaid then return "updated" end
	if type(amount) ~= "number" or amount < 1 or amount > loan.principal - loan.repaid
		or amount % 1 ~= 0 then
		return "invalidAmount"
	end
	if not debit(data, amount, Economy.OperatingReserve) then return "insufficientCash" end

	-- Cash and the repayment are published and saved together in the same profile.
	loan.repaid += amount
	loan.revision = HttpService:GenerateGUID(false)
	self.S.PlayerDataService:markDirty(player)
	return loan.repaid == loan.principal and "paidOff" or "repaid"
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

function EconomyService:earnSale(player: Player, price: number, tip: number, fee: number?)
	local data = self.S.PlayerDataService:get(player)
	if not data then
		return
	end
	fee = fee or 0
	data.cash += price + tip - fee
	data.stats.revenue += price + tip
	data.stats.served += 1
	local l = self:ledger(player)
	l.revenue += price
	l.tips += tip
	l.fees += fee
	l.served += 1
	publishSales(player, l)
	self.S.PlayerDataService:markDirty(player)
end

function EconomyService:recordWaste(player: Player, count: number?)
	self:ledger(player).wasted += count or 1
end

function EconomyService:netProfit(player: Player): number
	local l = self:ledger(player)
	return l.revenue + l.tips - l.ingredients - l.wages - l.fees
end

return EconomyService
