--!nonstrict
-- 주문 시스템 (GDD 9장). 상태: Waiting → Accepted → Cooking → Ready → Served (+ Cancelled)
-- 주문 채널은 확장 가능하게 두되 초기에는 Verbal(직접 구두 주문)만 사용한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Menu = require(Shared.Recipes.Menu)
local Cooking = require(Shared.Config.Cooking)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)

local OrderService = {}

OrderService.byOwner = {} -- [userId] = { tickets }
OrderService.counters = {}
OrderService.nextId = 0

local CLOSED = { Served = true, Cancelled = true }

function OrderService:Init(S)
	self.S = S
end

function OrderService:Start()
	Players.PlayerRemoving:Connect(function(player)
		self.byOwner[player.UserId] = nil
		self.counters[player.UserId] = nil
	end)
end

local function now()
	return workspace:GetServerTimeNow()
end

function OrderService:list(ownerId: number)
	local list = self.byOwner[ownerId]
	if not list then
		list = {}
		self.byOwner[ownerId] = list
	end
	return list
end

function OrderService:broadcast(ownerId: number)
	local player = Players:GetPlayerByUserId(ownerId)
	if not player then
		return
	end
	local out = {}
	for _, t in self:list(ownerId) do
		table.insert(out, {
			id = t.id,
			number = t.number,
			menuId = t.menuId,
			quantity = t.quantity,
			status = t.status,
			channel = t.channel,
			fulfilment = t.fulfilment,
			staffAssigned = t.staffClaim == true,
			createdAt = t.createdAt,
			acceptedAt = t.acceptedAt,
			deadline = t.deadline,
			patienceTotal = t.patienceTotal,
		})
	end
	Net.get("Orders"):FireClient(player, out)
end

-- 손님이 줄에 도착하면 생성 (Waiting)
function OrderService:create(ownerId: number, customerId: number, menuId: string, deadline: number, patienceTotal: number, fulfilment: string?)
	self.nextId += 1
	self.counters[ownerId] = (self.counters[ownerId] or 0) + 1
	local ticket = {
		id = self.nextId,
		number = self.counters[ownerId],
		ownerId = ownerId,
		customerId = customerId,
		menuId = menuId,
		quantity = 1,
		bread = Menu.Items[menuId].bread,
		extras = {},
		createdAt = now(),
		acceptedAt = nil,
		deadline = deadline,
		patienceTotal = patienceTotal,
		status = "Waiting",
		channel = "Verbal",
		fulfilment = fulfilment or "Takeout",
	}
	table.insert(self:list(ownerId), ticket)
	self:broadcast(ownerId)
	return ticket
end

function OrderService:accept(ticket, deadline: number, patienceTotal: number)
	if ticket.status ~= "Waiting" then
		return false
	end
	ticket.status = "Accepted"
	ticket.acceptedAt = now()
	ticket.deadline = deadline
	ticket.patienceTotal = patienceTotal
	self:broadcast(ticket.ownerId)
	return true
end

local function oldest(list, statuses, fulfilment)
	local best
	for _, t in list do
		if statuses[t.status] and not t.staffClaim and (not fulfilment or t.fulfilment == fulfilment) and (not best or t.acceptedAt < best.acceptedAt) then
			best = t
		end
	end
	return best
end

function OrderService:markCooking(player: Player)
	local t = oldest(self:list(player.UserId), { Accepted = true })
	if t then
		t.status = "Cooking"
		self:broadcast(player.UserId)
	end
end

function OrderService:markReady(player: Player, ticketId)
	local list = self:list(player.UserId)
	if ticketId then
		for _, ticket in list do
			if ticket.id == ticketId then return self:staffStatus(ticket, "Ready") end
		end
		return
	end
	local t = oldest(list, { Cooking = true }, "Takeout") or oldest(list, { Accepted = true }, "Takeout")
	if t then
		t.status = "Ready"
		self:broadcast(player.UserId)
	end
end

function OrderService:removeLater(ticket)
	task.delay(2.5, function()
		local list = self.byOwner[ticket.ownerId]
		if not list then
			return
		end
		local i = table.find(list, ticket)
		if i then
			table.remove(list, i)
			self:broadcast(ticket.ownerId)
		end
	end)
end

function OrderService:cancel(ticket)
	if CLOSED[ticket.status] then
		return
	end
	ticket.status = "Cancelled"
	self:broadcast(ticket.ownerId)
	self:removeLater(ticket)
end

function OrderService:clearOwner(ownerId: number)
	self.byOwner[ownerId] = {}
	self:broadcast(ownerId)
end

-- 서빙 검증과 정산. 중복 완료/중복 지급을 막기 위해 상태를 먼저 닫는다.
function OrderService.foodKind(fulfilment)
	return fulfilment == "DineIn" and "Toast" or "WrappedToast"
end

function OrderService:staffStatus(ticket, status)
	if CLOSED[ticket.status] or ticket.status == "Waiting" then return end
	ticket.status = status
	self:broadcast(ticket.ownerId)
end

function OrderService:linkedTicket(ownerId, toast)
	if not toast.staffTicket then return nil end
	for _, ticket in self:list(ownerId) do
		if ticket.id == toast.staffTicket and not CLOSED[ticket.status] then return ticket end
	end
	return nil
end

function OrderService:canServe(ticket, toast)
	local linked = self:linkedTicket(ticket.ownerId, toast)
	return (not linked or linked == ticket) and (not ticket.staffClaim or ticket.staffManual or linked == ticket)
end

function OrderService:serve(player: Player, ticket, toast)
	if ticket.ownerId ~= player.UserId or CLOSED[ticket.status] or ticket.status == "Waiting" then
		return nil
	end
	if not toast or toast.kind ~= OrderService.foodKind(ticket.fulfilment) or not toast.layers or not self:canServe(ticket, toast) then
		return nil
	end
	ticket.status = "Served"

	local menu = Menu.Items[ticket.menuId]
	local actual = {}
	local qSum, qCount = 0, 0
	for _, layer in toast.layers do
		table.insert(actual, layer.kind)
		if layer.kind ~= "Sauce" then
			qSum += layer.quality
			qCount += 1
		end
	end
	local quality = qCount > 0 and qSum / qCount or 0
	local accuracy = Menu.accuracy(menu.layers, actual)
	local elapsed = now() - (ticket.acceptedAt or now())
	local timeScore = 1
	if elapsed > Cooking.TargetServeTime then
		timeScore = math.max(0.4, 1 - (elapsed - Cooking.TargetServeTime) / 90)
	end
	local final = quality * 0.5 + accuracy * 0.35 + timeScore * 0.15

	local pay = menu.price
	if accuracy < 0.75 then
		pay = math.floor(menu.price * accuracy / 100) * 100
	end
	local tip = 0
	if final >= 0.75 then
		tip = math.floor(menu.price * 0.4 * (final - 0.75) / 0.25 / 10) * 10
	end
	local stars = math.clamp(math.floor(final * 5 + 0.5), 1, 5)

	self.S.EconomyService:earnSale(player, pay, tip)
	local data = self.S.PlayerDataService:get(player)
	local served = data and data.stats and data.stats.served or 0
	local unlockedMenus = data and data.unlocks and data.unlocks.menus
	if unlockedMenus then
		for _, menuId in Menu.applyServedUnlocks(served, unlockedMenus) do
			self.S.PlayerDataService:markDirty(player)
			Net.get("Notify"):FireClient(player, "notify.menuUnlocked", { menu = Localize.get((player:GetAttribute("Language") or "ko"), Menu.Items[menuId].nameKey) }, "good")
		end
	end
	if data and quality >= 0.95 then
		data.stats.perfectToasts += 1
	end
	self:broadcast(player.UserId)
	self:removeLater(ticket)

	return {
		pay = pay,
		tip = tip,
		stars = stars,
		quality = quality,
		accuracy = accuracy,
		timeScore = timeScore,
		final = final,
		correct = accuracy >= 0.75,
	}
end

return OrderService
