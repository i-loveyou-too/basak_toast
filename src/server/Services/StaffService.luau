--!nonstrict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Staff = require(Shared.Config.Staff)
local Shop = require(Shared.Config.Shop)
local Net = require(Shared.Constants.Net)
local Builder = require(script.Parent.Parent.World.ShopBuilder)
local Visual = require(script.Parent.Parent.World.StaffVisual)
local Anim = require(script.Parent.Parent.Util.Anim)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local Guest = require(script.Parent.ShopCustomer)
local Kitchen = require(script.Parent.StaffKitchen)

local Appearance = require(Shared.Visuals.CosmeticVisuals)

local Service = { shifts = {}, listeners = {}, nextRequest = {} }

function Service:Init(S)
	self.S = S
end

function Service:Start()
	for _, refs in self.S.PlotService.trucks do
		local shelf = Visual.addHandoff(refs)
		self:showHandoff(shelf, false)
	end
	local remote = Net.get("Staff")
	remote.OnServerEvent:Connect(function(player, action, id, role, enabled)
		local refs = self.S.PlotService:getTruck(player)
		if not refs then return end
		if action == "hide" then
			self.listeners[player] = nil
			return
		end
		if action == "view" then
			self.listeners[player] = true
			return self:publish(player, refs)
		end
		local now = os.clock()
		if now < (self.nextRequest[player] or 0) then return end
		self.nextRequest[player] = now + 0.12
		self:publish(player, refs, self:manage(player, refs, action, id, role, enabled))
	end)
	Players.PlayerRemoving:Connect(function(player)
		self.listeners[player] = nil
		self.nextRequest[player] = nil
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.2 then return end
		elapsed = 0
		for _, state in self.shifts do self:tick(state) end
	end)
end

function Service:showHandoff(shelf, shown)
	shelf.Transparency = shown and 0 or 1
	shelf.CanQuery = shown
	shelf.Label.Enabled = shown
end

function Service:roster(player, refs)
	local data = self.S.PlayerDataService:get(player)
	if not data then return end
	local account = data.staff
	local roster = refs.isShop and account.Shop or account.Truck
	local extra = data.cosmetics.passes.StaffSlot and 1 or 0
	return roster, Staff.capacity(refs.isShop, data.shop.level, (roster.bonusSlots or 0) + extra), account
end

function Service:publish(player, refs, result)
	if not self.listeners[player] or not player.Parent then return end
	local roster, capacity = self:roster(player, refs)
	if not roster then return end
	local state = self.shifts[refs.id]
	local workers = {}
	local open = self.S.CustomerService:isOpen(refs.id)
	for _, employee in roster.workers do
		local worker = state and state.workers[employee.id]
		table.insert(workers, { id = employee.id, roles = employee.roles, xp = employee.xp,
			paid = worker ~= nil, task = worker and worker.role,
			reason = worker and (worker.reason or "idle") or (open and "wageDue" or "shiftClosed") })
	end
	Net.get("Staff"):FireClient(player, refs.id, workers, capacity, result)
end

function Service:manage(player, refs, action, id, role, enabled)
	if self.S.PlotService:getTruck(player) ~= refs then return end
	local roster, capacity, account = self:roster(player, refs)
	if not roster then return end
	local state = self.shifts[refs.id]
	local open = self.S.CustomerService:isOpen(refs.id)
	if action == "hire" then
		if open then return "closeFirst" end
		if #roster.workers >= capacity then return "limit" end
		if self.S.ProgressionService and self.S.ProgressionService:lockReason(player, "Staff") then return "locked" end
		if not self.S.EconomyService:spend(player, Staff.HireCost, "hire") then return "noCash" end
		account.nextId += 1
		table.insert(roster.workers, { id = account.nextId, roles = { Order = true }, xp = {} })
	elseif action == "pay" then
		if not state then return "closed" end
		return self:pay(state, roster) and "paid" or "noCash"
	elseif action == "fire" or action == "role" then
		if type(id) ~= "number" then return end
		for index, record in roster.workers do
			if record.id ~= id then continue end
			if action == "fire" then
				if open then return "closeFirst" end
				table.remove(roster.workers, index)
			elseif type(role) == "string" and table.find(Staff.Roles, role) and type(enabled) == "boolean" then
				record.roles[role] = enabled or nil
			else
				return
			end
			self.S.PlayerDataService:markDirty(player)
			return action == "fire" and "fired" or "assigned"
		end
		return
	else
		return
	end
	self.S.PlayerDataService:markDirty(player)
	return "hired"
end

function Service:pay(state, roster)
	local fullyPaid = true
	for index, record in roster.workers do
		if state.workers[record.id] then continue end
		if not self.S.EconomyService:spend(state.owner, Staff.ShiftWage, "wage") then
			fullyPaid = false
			break
		end
		local x = index % 2 == 0 and -7.4 or 7.4
		local z = -1.95 - math.floor((index - 1) / 2) * 0.55
		local name = Staff.Names[(record.id - 1) % #Staff.Names + 1] .. " #" .. record.id
		local model = Visual.build(name, record.id, state.refs.model, state.refs.local_(x, 1.4, z))
		local uniform = self.S.PlayerDataService:get(state.owner).cosmetics.equipped.Uniform
		if uniform then Appearance.uniform(model, uniform) end
		model:SetAttribute("StaffId", record.id)
		state.workers[record.id] = { record = record, model = model, index = index }
	end
	local onDuty = next(state.workers) ~= nil
	if onDuty and not state.paidUntil then
		state.paidUntil = os.clock() + Staff.ShiftMinutes * 60
		state.owner:SetAttribute("StaffPaidUntil", workspace:GetServerTimeNow() + Staff.ShiftMinutes * 60)
	end
	self:showHandoff(state.refs.staffHandoff, onDuty)
	state.owner:SetAttribute("StaffOnDuty", onDuty)
	return fullyPaid
end

function Service:open(player, refs)
	if self.shifts[refs.id] then return end
	local roster = self:roster(player, refs)
	if not roster or #roster.workers == 0 then return end
	local state = { owner = player, refs = refs, ts = self.S.CookingService.trucks[refs.id], workers = {}, claims = {} }
	self.shifts[refs.id] = state
	local paid = self:pay(state, roster)
	if not paid then Feedback.notify(player, "staff.unpaid", nil, "info") end
	self:publish(player, refs)
end

function Service:close(id)
	local state = self.shifts[id]
	if not state then return end
	self.shifts[id] = nil
	Kitchen.discard(self.S, state)
	for _, worker in state.workers do worker.model:Destroy() end
	self:showHandoff(state.refs.staffHandoff, false)
	state.owner:SetAttribute("StaffOnDuty", false)
	state.owner:SetAttribute("StaffPaidUntil", nil)
	self:publish(state.owner, state.refs)
end

function Service:handoff(player, refs, ticketId)
	local state = self.shifts[refs.id]
	local result = state and state.owner == player and Kitchen.handoff(self.S, state, ticketId) or "closed"
	Feedback.notify(player, "staff." .. result, nil, "info")
end

local function walk(refs, worker, points, speed)
	for _, point in points do
		if not worker.model.Parent then return false end
		Anim.walk(worker.model, refs.local_(point[1], 1.4, point[2]).Position, speed, true)
	end
	return worker.model.Parent ~= nil
end

local function hallway(refs, worker, enter, speed)
	local entry = Guest.serviceCell
	local ex, ez = Shop.position(entry[1], entry[2])
	local aisle = ex - 0.4
	if enter then
		if worker.cell then return true end
		local x = refs.origin:PointToObjectSpace(worker.model:GetPivot().Position).X
		if not walk(refs, worker, { { x, -1.45 }, { aisle, -1.45 }, { aisle, ez }, { ex, ez } }, speed) then return false end
		worker.cell = entry
	elseif worker.cell then
		if not Guest.move(refs, worker, entry[1], entry[2], speed) then return false end
		if not walk(refs, worker, { { aisle, ez }, { aisle, -1.45 } }, speed) then return false end
		worker.cell = nil
	end
	return true
end

local function approach(refs, worker, target, speed)
	if not hallway(refs, worker, false, speed) then return false end
	local origin = refs.origin:PointToObjectSpace(worker.model:GetPivot().Position)
	local x = target and math.clamp(refs.origin:PointToObjectSpace(target).X, -8, 8) or 0
	if not walk(refs, worker, { { origin.X, -1.45 }, { x, -1.45 } }, speed) then return false end
	local at = worker.model:GetPivot().Position
	worker.model:PivotTo(CFrame.lookAt(at, at + refs.origin.ZVector))
	return true
end

function Service:run(state, worker, role, job, key, action, release)
	worker.role = role
	worker.reason = nil
	worker.model:SetAttribute("StaffTask", role)
	if job then job.busy = role end
	if key then state.claims[key] = true end
	local function valid()
		return self.shifts[state.refs.id] == state and worker.model.Parent ~= nil
			and (not job or (state.job == job and Kitchen.live(job.ticket)))
	end
	local xp = worker.record.xp[role] or 0
	local duration = Staff.duration(xp)
	local speed = 4.5 + Staff.level(xp) * 0.55
	self:publish(state.owner, state.refs)
	task.spawn(function()
		local ok, success = pcall(action, valid, duration, speed)
		if self.shifts[state.refs.id] ~= state then return end
		if release then release() end
		if key then state.claims[key] = nil end
		worker.role = nil
		worker.model:SetAttribute("StaffTask", nil)
		if job and state.job == job then
			job.busy = nil
			if not ok or not Kitchen.live(job.ticket) then
				Kitchen.discard(self.S, state)
			elseif job.meal and job.meal.model.Parent == worker.model then
				Kitchen.stage(state.refs, job.meal)
			end
		end
		if ok and success == true then
			worker.record.xp[role] = xp + 1
			self.S.PlayerDataService:markDirty(state.owner)
		elseif (not job or Kitchen.live(job.ticket)) and success ~= nil then
			worker.reason = not ok and "taskError" or success == "route" and "routeBlocked" or "retrying"
			worker.retryAt = os.clock() + 2
		end
		if not ok then warn("[Staff] " .. role .. ": " .. tostring(success)) end
		self:publish(state.owner, state.refs)
	end)
end

function Service:kitchenTask(state, worker)
	local S, refs, ts = self.S, state.refs, state.ts
	local job = state.job
	local roles = worker.record.roles
	if job and job.busy then return false, "coworkerBusy" end
	if job and job.meal then
		local delivery = job.ticket.channel == "Delivery"
		local guest = S.CustomerService.byId[job.ticket.customerId]
		local store = S.CustomerService.stores[refs.id]
		local canDeliver = delivery and not store.delivery
			or (guest and guest.state == "Waiting" and not store.pickup)
		if roles.Serve and canDeliver
			and job.meal.kind == S.OrderService.foodKind(job.ticket.fulfilment) then
			self:run(state, worker, "Serve", job, nil, function(valid, duration, speed)
				if not approach(refs, worker, refs.staffHandoff.Position, speed) then return "route" end
				if not valid() then return end
				local meal = job.meal
				meal.model:PivotTo(worker.model:GetPivot() * CFrame.new(0, 1.25, -0.69))
				meal.model.Parent = worker.model
				local target = delivery and refs.deliveryPickup.Position
					or (refs.isShop and refs.pickup.Position or guest.model:GetPivot().Position)
				if not approach(refs, worker, target, speed) then return "route" end
				if not valid() then return end
				Visual.reach(worker.model)
				task.wait(duration)
				if not valid() then return false end
				local served
				if delivery then
					served = S.CustomerService:stageDelivery(state.owner, refs, job.ticket, meal, false)
				else
					served = S.CustomerService:serveGuest(state.owner, refs, guest, meal, false)
				end
				if served then
					job.meal = nil
					return true
				end
				return false
			end)
			return true
		elseif roles.Pack and job.meal.kind == "Toast" and job.ticket.fulfilment == "Takeout" and not ts.wrapBusy
			and not ts.wrapWaiting and not ts.staffWrap then
			ts.staffWrap = job
			S.CookingService:updateWrapStation(ts)
			self:run(state, worker, "Pack", job, nil, function(valid, duration, speed)
				if not approach(refs, worker, refs.wrapPoint.Position, speed) then return "route" end
				if not valid() then return end
				Visual.reach(worker.model)
				return valid() and Kitchen.pack(S, state, job, valid, duration)
			end, function()
				if ts.staffWrap == job then
					ts.staffWrap = nil
					S.CookingService:updateWrapStation(ts)
				end
			end)
			return true
		end
		if job.meal.kind == "Toast" and job.ticket.fulfilment == "Takeout" then
			return false, roles.Pack and "wrapBusy" or "needsPack"
		end
		return false, roles.Serve and "pickupWait" or "needsServe"
	end
	if job and job.manual then return false, "manualHandoff" end
	local missing = job and Kitchen.missing(job)
	if job and #missing == 0 then
		if not roles.Assemble then return false, "needsAssembly" end
		if S.EconomyService:getCash(state.owner) < Kitchen.assemblyCost(job) then
			return false, "ingredientCash"
		end
		job.board = S.CookingService:reserveStaffBoard(ts, job)
		if job.board then
			self:run(state, worker, "Assemble", job, nil, function(valid, duration, speed)
				if not approach(refs, worker, job.board.top.Position, speed) then return "route" end
				if not valid() then return end
				Visual.reach(worker.model)
				return valid() and Kitchen.assemble(S, state, job, valid, duration)
			end, function()
				if job.board.staffJob == job then S.CookingService:releaseStaffBoard(job.board) end
				job.board = nil
			end)
			return true
		end
		return false, "boardBusy"
	elseif roles.Grill and (not missing or #missing > 0) then
		local created = job == nil
		if created then
			local ticket = Kitchen.firstTicket(S.OrderService:list(state.owner.UserId),
				function(t) return t.status == "Accepted" and not t.staffClaim end)
			if not ticket then return false, "noAcceptedOrder" end
			job = Kitchen.claim(state, ticket)
			missing = Kitchen.missing(job)
		end
		local cost = S.CookingService:staffBatchCost(ts, missing)
		if cost and S.EconomyService:getCash(state.owner) >= cost then
			job.slots = S.CookingService:reserveStaffSlots(ts, job, missing)
		end
		if not job.slots then
			if created then Kitchen.discard(S, state) end
			return false, cost and S.EconomyService:getCash(state.owner) < cost and "ingredientCash" or "grillBusy"
		end
		self:run(state, worker, "Grill", job, nil, function(valid, duration, speed)
			if not approach(refs, worker, job.slots[1].part.Position, speed) then return "route" end
				if not valid() then return end
			Visual.reach(worker.model)
			task.wait(duration)
			return valid() and Kitchen.grill(S, state, job, missing, valid, duration)
		end, function()
			for _, slot in job.slots do
				if slot.staffJob == job then
					if slot.item then S.EconomyService:recordWaste(state.owner) end
					S.CookingService:releaseStaffSlot(ts, slot, true)
				end
			end
			job.slots = nil
			if created and #job.parts == 0 and state.job == job then Kitchen.discard(S, state) end
		end)
		return true
	end
	return false, job and "needsGrill" or nil
end

function Service:cleanTable(state, worker)
	local refs = state.refs
	if not refs.isShop then return false end
	for id in refs.dirty do
		if state.claims[id] or not refs.furnitureModels[id].prompt.Enabled then continue end
		self:run(state, worker, "Clean", nil, id, function(valid, duration, speed)
			if not hallway(refs, worker, true, speed) then return "route" end
			if not valid() then return end
			local target = refs.plan.access[id]
			if not Guest.move(refs, worker, target[1], target[2], speed) then return "route" end
			local item = refs.layout[id]
			local at, to = worker.model:GetPivot().Position, Builder.cell(refs, item.x, item.z).Position
			worker.model:PivotTo(CFrame.lookAt(at, Vector3.new(to.X, at.Y, to.Z)))
			Visual.reach(worker.model)
			task.wait(duration)
			return valid() and self.S.ShopService:cleanTable(state.owner, refs, id)
		end)
		return true
	end
	return false
end

function Service:tickWorker(state, worker)
	local S, refs = self.S, state.refs
	local roles = worker.record.roles
	if not next(roles) then return "noRole" end
	-- Reset tables between orders so a busy kitchen cannot starve the dining room.
	if roles.Clean and not state.job and self:cleanTable(state, worker) then return end
	local started, reason = self:kitchenTask(state, worker)
	if started then return end
	local customer, waitingFull
	if roles.Order then
		for _, guest in S.CustomerService.byId do
			if guest.truckId ~= refs.id or guest.state ~= "Ordering" or not guest.ticket or state.claims[guest] then continue end
			if S.CustomerService:canAccept(refs, guest) then
				if not customer or guest.ticket.id < customer.ticket.id then customer = guest end
			else
				waitingFull = true
			end
		end
	end
	if customer then
		self:run(state, worker, "Order", nil, customer, function(valid, duration, speed)
			if customer.state ~= "Ordering" then return end
			if not approach(refs, worker, customer.model:GetPivot().Position, speed) then return "route" end
			if not valid() then return end
			Visual.reach(worker.model)
			task.wait(duration)
			return valid() and S.CustomerService:acceptGuest(state.owner, refs, customer)
		end)
		return
	end
	if roles.Clean then
		if state.job and self:cleanTable(state, worker) then return end
		for _, slot in state.ts.slots do
			if state.claims[slot] or not S.CookingService:isBurnt(slot) then continue end
			local item = slot.item
			self:run(state, worker, "Clean", nil, slot, function(valid, duration, speed)
				if not approach(refs, worker, slot.part.Position, speed) then return "route" end
				if not valid() then return end
				Visual.reach(worker.model)
				task.wait(duration)
				return valid() and S.CookingService:discardBurnt(state.owner, state.ts, slot, item)
			end)
			return
		end
	end
	if waitingFull then return "waitAreaFull" end
	if reason then return reason end
	if roles.Order then return "noGuests" end
	if roles.Clean then return "nothingToClean" end
	return "noAcceptedOrder"
end

-- 급여 시간이 끝나면: 사장님이 활동 중이면 자동 연장, 자리를 비웠거나 돈이 부족하면 직원이 쉬러 간다.
function Service:renewWages(state)
	if not state.paidUntil or os.clock() < state.paidUntil or not next(state.workers) then return end
	local owner = state.owner
	local progression = self.S.ProgressionService
	local away = progression and progression:isIdle(owner)
	local count = 0
	for _ in state.workers do count += 1 end
	if not away and self.S.EconomyService:spend(owner, Staff.ShiftWage * count, "wage") then
		state.paidUntil = os.clock() + Staff.ShiftMinutes * 60
		owner:SetAttribute("StaffPaidUntil", workspace:GetServerTimeNow() + Staff.ShiftMinutes * 60)
		Feedback.notify(owner, "staff.wageRenewed", { wage = Staff.ShiftWage * count }, "info")
		return
	end
	Kitchen.discard(self.S, state)
	for _, worker in state.workers do worker.model:Destroy() end
	table.clear(state.workers)
	state.paidUntil = nil
	owner:SetAttribute("StaffPaidUntil", nil)
	self:showHandoff(state.refs.staffHandoff, false)
	owner:SetAttribute("StaffOnDuty", false)
	Feedback.notify(owner, away and "staff.wentHomeAway" or "staff.wentHomeCash", nil, "info")
	self:publish(owner, state.refs)
end

function Service:tick(state)
	self:renewWages(state)
	if state.job and not Kitchen.live(state.job.ticket) then Kitchen.discard(self.S, state) end
	local changed = false
	for _, worker in state.workers do
		if worker.role or (worker.retryAt and os.clock() < worker.retryAt) then continue end
		local reason = self:tickWorker(state, worker)
		if reason ~= worker.reason then
			worker.reason = reason
			changed = true
		end
	end
	if changed then self:publish(state.owner, state.refs) end
end

return Service
