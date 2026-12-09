--!nonstrict
-- 주문 시스템 (GDD 9장). 배달은 포장 후 AwaitingPickup을 거친다.
-- 키오스크·배달 선결제는 전달이 끝날 때 매출로 확정한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Menu = require(Shared.Recipes.Menu)
local Cooking = require(Shared.Config.Cooking)
local Channels = require(Shared.Config.OrderChannels)
local Net = require(Shared.Constants.Net)
local Progression = require(Shared.Config.Progression)

local OrderService = {}

OrderService.byOwner = {} -- [userId] = { tickets }
OrderService.counters = {}
OrderService.nextId = 0

local CLOSED = { Served = true, Cancelled = true, Rejected = true }
local ACTIVE = { Accepted = true, Cooking = true, Ready = true }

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
			prepaid = t.prepaid,
			createdAt = t.createdAt,
			acceptedAt = t.acceptedAt,
			deadline = t.deadline,
			patienceTotal = t.patienceTotal,
		})
	end
	Net.get("Orders"):FireClient(player, out)
end

-- 현장 손님 도착 또는 배달앱 주문 수신 (Waiting)
function OrderService:create(ownerId: number, customerId: number?, menuId: string, deadline: number?, patienceTotal: number?, fulfilment: string?, channel: string?)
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
		channel = channel or "Verbal",
		fulfilment = fulfilment or "Takeout",
	}
	table.insert(self:list(ownerId), ticket)
	self:broadcast(ownerId)
	return ticket
end

function OrderService:find(ownerId, ticketId)
	for _, ticket in self:list(ownerId) do
		if ticket.id == ticketId then return ticket end
	end
end

function OrderService.isExpired(ticket, time)
	return ticket.deadline ~= nil and time >= ticket.deadline
end

function OrderService:accept(ticket, deadline: number?, patienceTotal: number?)
	if ticket.status ~= "Waiting" or self.isExpired(ticket, now()) then
		return false
	end
	if ticket.channel ~= "Verbal" then ticket.prepaid = Menu.Items[ticket.menuId].price end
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
		if statuses[t.status] and not t.staffClaim and (not fulfilment or t.fulfilment == fulfilment) and (not best or t.acceptedAt < best.acceptedAt or (t.acceptedAt == best.acceptedAt and t.id < best.id)) then
			best = t
		end
	end
	return best
end

function OrderService:tutorialOrder(player: Player)
	local practice = player:GetAttribute("PracticeMode") == true
	for _, ticket in self:list(player.UserId) do
		if ticket.tutorial and ACTIVE[ticket.status] and (ticket.practice == true) == practice then
			return ticket
		end
	end
end

function OrderService:markCooking(player: Player)
	local t = self:tutorialOrder(player) or oldest(self:list(player.UserId), { Accepted = true })
	if t and t.status == "Accepted" then
		t.status = "Cooking"
		self:broadcast(player.UserId)
	end
end

function OrderService:markReady(player: Player, ticketId, toast)
	local list = self:list(player.UserId)
	if ticketId then
		for _, ticket in list do
			if ticket.id == ticketId then return self:staffStatus(ticket, "Ready") end
		end
		return
	end
	local candidates = {}
	for _, ticket in list do
		if not toast or Menu.sameIngredients(Menu.Items[ticket.menuId].layers, toast.layers) then
			table.insert(candidates, ticket)
		end
	end
	local t = oldest(candidates, { Cooking = true, Accepted = true }, "Takeout")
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

function OrderService:cancel(ticket, rejected)
	if CLOSED[ticket.status] then return end
	ticket.status = rejected and "Rejected" or "Cancelled"
	ticket.prepaid = nil
	ticket.deliveryFood = nil
	self:broadcast(ticket.ownerId)
	self:removeLater(ticket)
end

function OrderService:clearOwner(ownerId: number)
	for _, ticket in self:list(ownerId) do
		if not CLOSED[ticket.status] then
			ticket.status = "Cancelled"
			ticket.prepaid = nil
			ticket.deliveryFood = nil
		end
	end
	self.byOwner[ownerId] = {}
	self:broadcast(ownerId)
end

-- 서빙 검증과 정산. 중복 완료/중복 지급을 막기 위해 상태를 먼저 닫는다.
function OrderService.foodKind(fulfilment)
	return fulfilment == "DineIn" and "Toast" or "WrappedToast"
end

function OrderService:staffStatus(ticket, status)
	if not ACTIVE[ticket.status] then return end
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
	return not toast.served and (not toast.deliveryTicket or toast.deliveryTicket == ticket.id)
		and (not linked or linked == ticket) and (not ticket.staffClaim or ticket.staffManual or linked == ticket)
end

function OrderService:stageDelivery(player, ticket, toast)
	if ticket.ownerId ~= player.UserId or ticket.channel ~= "Delivery" or not ACTIVE[ticket.status]
		or self.isExpired(ticket, now()) or not toast or toast.kind ~= "WrappedToast" or not toast.layers
		or not self:canServe(ticket, toast) or not Menu.sameIngredients(Menu.Items[ticket.menuId].layers, toast.layers) then
		return false
	end
	ticket.status = "AwaitingPickup"
	-- 픽업대에 올린 순간 플레이어의 일은 끝났다. 기사 이동 시간 때문에 실패하지 않도록 마감 시계를 멈춘다(감사 F-07).
	ticket.readyAt = now()
	ticket.deadline = nil
	ticket.deliveryFood = toast
	ticket.staffClaim = nil
	toast.deliveryTicket = ticket.id
	self:broadcast(ticket.ownerId)
	return true
end

function OrderService:serve(player: Player, ticket, toast)
	if ticket.ownerId ~= player.UserId or self.isExpired(ticket, now()) then
		return nil
	end
	local delivery = ticket.channel == "Delivery"
	if delivery then
		if ticket.status ~= "AwaitingPickup" or ticket.deliveryFood ~= toast then return nil end
	elseif not ACTIVE[ticket.status] then
		return nil
	end
	if not toast or toast.kind ~= OrderService.foodKind(ticket.fulfilment) or not toast.layers or not self:canServe(ticket, toast) then
		return nil
	end
	ticket.status = "Served"
	ticket.deliveryFood = nil
	toast.served = true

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
	local finishedAt = ticket.readyAt or now()
	local elapsed = finishedAt - (ticket.acceptedAt or finishedAt)
	local timeScore = 1
	if elapsed > Cooking.TargetServeTime then
		timeScore = math.max(0.4, 1 - (elapsed - Cooking.TargetServeTime) / 90)
	end
	local final = quality * 0.5 + accuracy * 0.35 + timeScore * 0.15

	-- 기본 판매가: 재료가 틀리면 정확도만큼, 재료가 맞으면 조리 품질만큼 받는다(감사 F-02).
	-- 튜토리얼 주문은 품질 감액을 하지 않는다.
	local pay = menu.price
	if accuracy < 0.75 then
		pay = math.floor(menu.price * accuracy / 100) * 100
	elseif not ticket.tutorial then
		pay = Progression.qualityPay(menu.price, quality)
	end
	local data = self.S.PlayerDataService:get(player)
	local reputation = data and data.progress and data.progress.reputation or nil
	local tip = 0
	if final >= 0.75 then
		tip = math.floor(menu.price * 0.4 * (final - 0.75) / 0.25 * Progression.tipMultiplier(reputation) / 10) * 10
	end
	local stars = math.clamp(math.floor(final * 5 + 0.5), 1, 5)

	local fee = delivery and math.floor(pay * Channels.Delivery.FeeRate + 0.5) or 0
	ticket.prepaid = nil
	self.S.EconomyService:earnSale(player, pay, tip, fee)
	if data and quality >= 0.95 then
		data.stats.perfectToasts += 1
	end
	local xp = 0
	if self.S.ProgressionService then
		xp = self.S.ProgressionService:award(player, { quality = quality, accuracy = accuracy, stars = stars }, ticket.menuId)
	end
	self:broadcast(player.UserId)
	self:removeLater(ticket)

	return {
		pay = pay,
		fee = fee,
		tip = tip,
		stars = stars,
		quality = quality,
		accuracy = accuracy,
		timeScore = timeScore,
		final = final,
		xp = xp,
		basePrice = menu.price,
		correct = accuracy >= 0.75,
	}
end

return OrderService
