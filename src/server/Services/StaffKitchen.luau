--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Doneness = require(Shared.Util.Doneness)
local Menu = require(Shared.Recipes.Menu)
local Shapes = require(Shared.Visuals.Shapes)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local Kitchen = {}
local GRILLED = { Bread = true, Egg = true, Ham = true, Bacon = true }

function Kitchen.live(ticket)
	return ticket.status == "Accepted" or ticket.status == "Cooking" or ticket.status == "Ready"
end

function Kitchen.firstTicket(orders, predicate)
	for _, ticket in orders do
		if Kitchen.live(ticket) and predicate(ticket) then return ticket end
	end
end

function Kitchen.claim(state, ticket)
	local job = { ticket = ticket, parts = {}, ts = state.ts }
	state.job = job
	ticket.staffClaim = true
	return job
end

function Kitchen.missing(job)
	local missing = {}
	local available = Menu.counts(job.parts)
	for _, kind in Menu.Items[job.ticket.menuId].layers do
		if GRILLED[kind] then
			local count = available[kind] or 0
			if count == 0 then table.insert(missing, kind) else available[kind] = count - 1 end
		end
	end
	return missing
end

local function setRackQuery(item, visible)
	if not visible then item.staffQuery = {} end
	Shapes.forEachPart(item.model, function(part)
		if visible then
			part.CanQuery = item.staffQuery[part]
		else
			item.staffQuery[part] = part.CanQuery
			part.CanQuery = false
		end
	end)
	if visible then item.staffQuery = nil end
end

function Kitchen.unstage(item)
	if item.staffQuery then setRackQuery(item, true) end
end

function Kitchen.stage(refs, item, index)
	local shelf = refs.staffHandoff
	item.location = "StaffHandoff"
	item.model:SetAttribute("Interact", nil)
	item.model.Parent = refs.itemsFolder
	if not item.staffQuery then setRackQuery(item, false) end
	local x = index and ((index - 1) % 2 - 0.5) * 1.03 or 0
	local z = index and (math.floor((index - 1) / 2) - 0.5) * 0.55 or 0
	item.model:PivotTo(shelf.CFrame * CFrame.new(x, 0.19 + (index and math.floor((index - 1) / 2) * 0.11 or 0), z))
end

function Kitchen.discard(S, state)
	local job = state.job
	if not job then return end
	local ts = job.ts
	local waste = job.meal ~= nil or #job.parts > 0 or (job.board and #job.board.layers > 0)
	for _, slot in job.slots or {} do
		if slot.staffJob == job then
			waste = waste or slot.item ~= nil
			S.CookingService:releaseStaffSlot(ts, slot, true)
		end
	end
	if job.board and job.board.staffJob == job then S.CookingService:releaseStaffBoard(job.board) end
	if ts.staffWrap == job then
		ts.staffWrap = nil
		S.CookingService:updateWrapStation(ts)
	end
	for _, item in job.parts do S.ItemService:destroy(item) end
	if job.meal then S.ItemService:destroy(job.meal) end
	if waste then S.EconomyService:recordWaste(state.owner) end
	job.ticket.staffClaim = nil
	job.ticket.staffManual = nil
	state.job = nil
end

function Kitchen.grill(S, state, job, kinds, valid, reaction)
	local ts, owner = state.ts, state.owner
	local CS = S.CookingService
	if not CS:startStaffBatch(owner, ts, job.slots, kinds) then return false end
	S.OrderService:staffStatus(job.ticket, "Cooking")
	local remaining = #job.slots
	while valid() do
		for _, slot in job.slots do
			local item = slot.staffJob == job and slot.item
			if not item or item.animating then continue end
			CS:liftStaffEgg(owner, ts, slot)
			local down = item.cook.down
			local profile = Doneness.profile(item.kind, down)
			if item.cook[down] < profile.perfectStart + reaction or item.inMold then continue end
			if down == "a" then
				CS:flip(owner, item)
			else
				local ready = CS:releaseStaffSlot(ts, slot, false)
				table.insert(job.parts, ready)
				Kitchen.stage(state.refs, ready, #job.parts)
				remaining -= 1
			end
		end
		if remaining == 0 then return true end
		task.wait(0.09)
	end
	return false
end

function Kitchen.assemblyCost(job)
	local cost = 0
	for _, kind in Menu.Items[job.ticket.menuId].layers do
		if not GRILLED[kind] then cost += Cooking.IngredientCost[kind] or 0 end
	end
	return cost
end

function Kitchen.assemble(S, state, job, valid, duration)
	local CS, IS = S.CookingService, S.ItemService
	local owner, ts = state.owner, state.ts
	local recipe = Menu.Items[job.ticket.menuId].layers
	local cost = Kitchen.assemblyCost(job)
	if not S.EconomyService:spend(owner, cost, "ingredient") then return false end
	for _, kind in recipe do
		if not valid() then return false end
		local item
		if GRILLED[kind] then
			for index, part in job.parts do
				if part.kind == kind then item = table.remove(job.parts, index) break end
			end
			Kitchen.unstage(item)
		else
			item = IS:create(kind, owner, ts.id)
		end
		CS:pushLayer(ts, job.board, item, owner)
		task.wait(duration / #recipe)
	end
	if not valid() then return false end
	local meal = CS:finishToast(owner, ts, job.board)
	meal.staffTicket = job.ticket.id
	job.meal = meal
	Kitchen.stage(state.refs, meal)
	if job.ticket.fulfilment == "DineIn" then S.OrderService:staffStatus(job.ticket, "Ready") end
	return true
end

function Kitchen.pack(S, state, job, valid, duration)
	local CS = S.CookingService
	Kitchen.unstage(job.meal)
	CS:beginWrap(state.owner, state.ts, job.meal)
	task.wait(duration)
	if not valid() then return false end
	CS:finishWrap(job.meal)
	Kitchen.stage(state.refs, job.meal)
	S.OrderService:staffStatus(job.ticket, "Ready")
	return true
end

function Kitchen.handoff(S, state, ticketId)
	local player = state.owner
	local held = S.ItemService:getHeld(player)
	local job = state.job
	if job and (job.busy or (ticketId and job.ticket.id ~= ticketId)) then return "stationBusy" end
	if job and not Kitchen.live(job.ticket) then return "nothing" end
	if not held then
		if not job then return "nothing" end
		local item = job.meal or table.remove(job.parts, 1)
		if not item then return "nothing" end
		job.manual = true
		if job.meal then
			job.meal = nil
		else
			job.ticket.staffManual = true
			for index, part in job.parts do Kitchen.stage(state.refs, part, index) end
		end
		Kitchen.unstage(item)
		item.model:SetAttribute("Interact", "Item")
		S.ItemService:hold(player, item)
		if #job.parts == 0 and not job.meal then
			Kitchen.discard(S, state)
			S.OrderService:broadcast(player.UserId)
		end
		return "received"
	end

	local dish = held.kind == "Toast" or held.kind == "WrappedToast"
	if not dish and (not GRILLED[held.kind] or not held.cook or held.cook.flips == 0) then return "foodOnly" end
	local function matches(ticket)
		if ticketId and ticket.id ~= ticketId then return false end
		local recipe = Menu.Items[ticket.menuId].layers
		if dish then
			local linked = S.OrderService:linkedTicket(player.UserId, held)
			return (not linked or linked == ticket)
				and (held.kind == "Toast" or ticket.fulfilment == "Takeout") and Menu.sameIngredients(recipe, held.layers)
		end
		return table.find(recipe, held.kind) ~= nil
	end
	local ticket = job and job.ticket or Kitchen.firstTicket(S.OrderService:list(player.UserId), matches)
	if not ticket or not matches(ticket) or (job and job.meal) then return "wrongFood" end
	if not dish and job and (job.manual or not table.find(Kitchen.missing(job), held.kind)) then return "wrongFood" end
	job = job or Kitchen.claim(state, ticket)
	S.ItemService:release(player)
	if dish then
		for _, part in job.parts do S.ItemService:destroy(part) end
		if #job.parts > 0 then S.EconomyService:recordWaste(player) end
		table.clear(job.parts)
		held.staffTicket = ticket.id
		job.meal = held
		Kitchen.stage(state.refs, held)
		S.OrderService:staffStatus(ticket, held.kind == S.OrderService.foodKind(ticket.fulfilment) and "Ready" or "Cooking")
	else
		table.insert(job.parts, held)
		Kitchen.stage(state.refs, held, #job.parts)
		S.OrderService:staffStatus(ticket, "Cooking")
	end
	Feedback.fx(player, "Place", state.refs.staffHandoff.Position)
	return "delivered"
end

return Kitchen
