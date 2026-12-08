--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config.OrderChannels).Delivery
local Menu = require(Shared.Recipes.Menu)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local Guest = require(script.Parent.ShopCustomer)

local Delivery = {}
local rng = Random.new()
local LIVE = { Waiting = true, Accepted = true, Cooking = true, Ready = true, AwaitingPickup = true }

local function now()
	return workspace:GetServerTimeNow()
end

function Delivery.open(store, time)
	store.nextDelivery = time + Config.FirstDelay
end

local function discard(S, player, store)
	local dispatch = store.delivery
	if not dispatch then return end
	store.delivery = nil
	if dispatch.food then
		S.ItemService:destroy(dispatch.food)
		S.EconomyService:recordWaste(player)
	end
	dispatch.courier.model:Destroy()
end

function Delivery.close(S, refs, store)
	if store.delivery then S.OrderService:cancel(store.delivery.ticket) end
	discard(S, refs.owner, store)
end

function Delivery.tick(S, refs, store, time)
	local player = refs.owner
	local orders = S.OrderService
	local count = 0
	for _, ticket in orders:list(player.UserId) do
		if ticket.channel ~= "Delivery" or not LIVE[ticket.status] then continue end
		if orders.isExpired(ticket, time) then
			orders:cancel(ticket)
			if store.delivery and store.delivery.ticket == ticket then discard(S, player, store) end
			Feedback.notify(player, "delivery.expired", { number = ticket.number }, "bad")
		else
			count += 1
		end
	end
	if time < store.nextDelivery or count >= Config.MaxOpen then return end
	local data = S.PlayerDataService:get(player)
	if not data then return end
	store.nextDelivery = time + rng:NextNumber(Config.SpawnMin, Config.SpawnMax)
	orders:create(player.UserId, nil, Menu.pickRandom(rng, data.unlocks.menus),
		time + Config.AcceptTime, Config.AcceptTime, "Takeout", "Delivery")
	Feedback.notify(player, "delivery.incoming", nil, "info")
	Feedback.fx(player, "Order")
end

function Delivery.request(S, player, action, id)
	if (action ~= "accept" and action ~= "reject") or type(id) ~= "number" then return end
	local refs = S.PlotService:getTruck(player)
	if not refs or not refs.isShop or not refs.plan.devices.DeliveryTablet then return end
	local store = S.CustomerService.stores[refs.id]
	if not store.open then return end
	local time = now()
	if time < (store.nextDeliveryRequest or 0) then return end
	local orders = S.OrderService
	local ticket = orders:find(player.UserId, id)
	if not ticket or ticket.channel ~= "Delivery" or ticket.status ~= "Waiting" or orders.isExpired(ticket, time) then return end
	store.nextDeliveryRequest = time + 0.15
	if action == "reject" then
		orders:cancel(ticket, true)
	else
		orders:accept(ticket, time + Config.FulfilTime, Config.FulfilTime)
	end
end

function Delivery.stage(S, player, refs, ticket, food, manual)
	local store = S.CustomerService.stores[refs.id]
	if not store or not store.open or not refs.plan.devices.DeliveryTablet then return false end
	if store.delivery then
		if manual then Feedback.notify(player, "delivery.pickupBusy", nil, "info") end
		return false
	end
	if not S.OrderService:stageDelivery(player, ticket, food) then
		if manual then Feedback.notify(player, "delivery.needMeal", nil, "info") end
		return false
	end
	local items = S.ItemService
	if manual then items:release(player) end
	items:unregister(food)
	food.location = "DeliveryPickup"
	food.model:SetAttribute("Interact", nil)
	food.model:PivotTo(refs.deliveryPickup.CFrame * CFrame.new(0, 0.35, 0))
	food.model.Parent = refs.itemsFolder
	local courier = { model = S.CustomerService:buildCourier(refs) }
	local dispatch = { ticket = ticket, food = food, courier = courier }
	store.delivery = dispatch
	task.spawn(function()
		local arrived = Guest.arrive(refs, courier) and Guest.move(refs, courier, 1, 1)
		if store.delivery ~= dispatch then return end
		if not arrived then
			S.OrderService:cancel(ticket)
			discard(S, player, store)
			return
		end
		local result = S.OrderService:serve(player, ticket, food)
		if not result then
			S.OrderService:cancel(ticket)
			discard(S, player, store)
			Feedback.notify(player, "delivery.expired", { number = ticket.number }, "bad")
			return
		end
		dispatch.food = nil
		Guest.carry(courier, food.model)
		Feedback.fx(player, "Cash", refs.deliveryPickup.Position)
		Feedback.notify(player, "delivery.completed", { number = ticket.number, fee = result.fee }, "good")
		Guest.exit(refs, courier)
		if store.delivery == dispatch then discard(S, player, store) end
	end)
	return true
end

return Delivery
