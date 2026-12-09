--!nonstrict
-- 튜토리얼 + "지금 할 일" 안내.
-- 0.25초마다 트럭 주인의 주방 상태를 스냅샷으로 만들어 Shared/Util/Coach 에 넘기고,
-- 결과(문구 키 + 강조할 Instance)를 바뀔 때만 클라이언트에 보낸다.
-- 튜토리얼은 단계 번호를 저장하지 않는다: 첫 판매를 끝낼 때까지 같은 코치가 크게 안내하고,
-- 끝나면 data.tutorial.done = true 로 저장한다. (재접속해도 중간부터 자연스럽게 이어짐)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Coach = require(Shared.Util.Coach)
local Cooking = require(Shared.Config.Cooking)
local Doneness = require(Shared.Util.Doneness)
local Menu = require(Shared.Recipes.Menu)
local Net = require(Shared.Constants.Net)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local CoachService = {}

local lastSignature = {}
local lastSent = {}
local practiceParked = {} -- 연습 중 보관대를 한 번 써 봤는지 (보관 단계를 꼭 거치게)
local OPEN_ORDER = { Accepted = true, Cooking = true, Ready = true }

function CoachService:Init(S)
	self.S = S
end

function CoachService:Start()
	Players.PlayerRemoving:Connect(function(player)
		lastSignature[player] = nil
		lastSent[player] = nil
		practiceParked[player] = nil
	end)
	Net.get("Tutorial").OnServerEvent:Connect(function(player, action, id)
		local refs = self.S.PlotService:getTruck(player)
		if not refs then return end
		if action == "skip" then
			self:completeTutorial(player, refs.isShop == true, true)
		elseif action == "restart" then
			self:restartTutorial(player, refs.isShop == true)
		elseif action == "seen" then
			self:markSeen(player, id)
		elseif action == "help" and type(player:GetAttribute("CoachEnabled")) == "boolean" then
			player:SetAttribute("CoachEnabled", not player:GetAttribute("CoachEnabled"))
			lastSignature[player] = nil
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		for _, refs in self.S.PlotService.trucks do
			local owner = refs.owner
			if owner and owner.Parent and self.S.PlotService:getTruck(owner) == refs then
				local ok, err = pcall(self.update, self, owner, refs)
				if not ok then
					warn("[Coach] 계산 오류:", err)
				end
			end
		end
	end)
end

----------------------------------------------------------------------------- 튜토리얼 상태

-- 상황별 첫 이용 안내(tip)와 설비 소개(intro)를 본 기록. 정해진 id만 저장한다.
CoachService.SeenIds = {
	bank = true, staff = true, equipment = true, venue = true, shop = true, kiosk = true,
	delivery = true, cosmetics = true, layout = true,
	["intro.Window"] = true, ["intro.Customer"] = true, ["intro.BreadBin"] = true, ["intro.ButterDish"] = true,
	["intro.GriddleSlot"] = true, ["intro.MoldRack"] = true, ["intro.PitcherHome"] = true, ["intro.HamTray"] = true,
	["intro.BaconTray"] = true, ["intro.CheeseTray"] = true, ["intro.Board"] = true, ["intro.SauceBottle"] = true,
	["intro.HoldingSlot"] = true, ["intro.WrapStation"] = true, ["intro.Trash"] = true, ["intro.ShopPickup"] = true,
}

function CoachService:markSeen(player: Player, id)
	if type(id) ~= "string" or not CoachService.SeenIds[id] then return end
	local data = self.S.PlayerDataService:get(player)
	if not data or data.tutorial.seen[id] then return end
	data.tutorial.seen[id] = true
	self.S.PlayerDataService:markDirty(player)
end

-- Keep legacy truck saves intact and track the shop walkthrough independently.
function CoachService:selectVenue(player: Player, isShop: boolean)
	local attribute = isShop and "ShopTutorialDone" or "TutorialDone"
	player:SetAttribute("CoachEnabled", player:GetAttribute(attribute) ~= true)
	lastSignature[player] = nil
	lastSent[player] = nil
end

----------------------------------------------------------------------------- 연습 모드
-- 푸드트럭 첫 튜토리얼은 영업과 분리된 연습부터 한다: 손님 없이 연습 주문 하나를 천천히 만든다.
-- 연습 중에는 재료가 타지 않고(CookingService), 시간 제한·재료비·평판 변화가 없다.
-- 포장한 토스트를 손에 들면 연습 완료 → 영업창을 열고 첫 실제 손님을 받도록 안내한다.

function CoachService.inPractice(player: Player?): boolean
	return player ~= nil and player:GetAttribute("PracticeMode") == true
end

local function practiceTicket(S, player)
	for _, t in S.OrderService:list(player.UserId) do
		if t.practice and OPEN_ORDER[t.status] then return t end
	end
	return nil
end

function CoachService:ensurePracticeOrder(player: Player)
	local S = self.S
	if practiceTicket(S, player) then return end
	local Progression = require(Shared.Config.Progression)
	local ticket = S.OrderService:create(player.UserId, nil, Progression.TutorialMenu, nil, nil, "Takeout")
	ticket.practice = true
	ticket.tutorial = true
	S.OrderService:accept(ticket, nil, nil)
end

function CoachService:finishPractice(player: Player)
	local data = self.S.PlayerDataService:get(player)
	if not data then return end
	data.tutorial.practiceDone = true
	self.S.PlayerDataService:markDirty(player)
	local ticket = practiceTicket(self.S, player)
	if ticket then
		ticket.status = "Served"
		self.S.OrderService:broadcast(player.UserId)
		self.S.OrderService:removeLater(ticket)
	end
	-- 연습 토스트는 정리하고 빈손으로 영업을 시작한다
	local held = self.S.ItemService:getHeld(player)
	if held and (held.kind == "WrappedToast" or held.kind == "Toast") then
		self.S.ItemService:destroy(self.S.ItemService:release(player))
	end
	practiceParked[player] = nil
	player:SetAttribute("PracticeMode", false)
	lastSignature[player] = nil
end

function CoachService:completeTutorial(player: Player, isShop: boolean, skipped: boolean?)
	local data = self.S.PlayerDataService:get(player)
	if not data then return end
	local key = isShop and "shopDone" or "done"
	if data.tutorial[key] then return end
	data.tutorial[key] = true
	if not isShop then
		data.tutorial.skipped = skipped == true
		player:SetAttribute("TutorialSkipped", skipped == true)
		data.tutorial.practiceDone = true
		player:SetAttribute("PracticeMode", false)
		local ticket = practiceTicket(self.S, player)
		if ticket then self.S.OrderService:cancel(ticket) end
	end
	self.S.PlayerDataService:markDirty(player)
	player:SetAttribute(isShop and "ShopTutorialDone" or "TutorialDone", true)
	-- 첫 판매 축하 → 주문서 펼치기 → 자유 플레이 안내(클라이언트) 뒤 튜토리얼을 완전히 끝낸다:
	-- "지금 할 일"은 끄고, 필요하면 ? 버튼으로 다시 켠다.
	data.tutorial.coachAuto = false
	player:SetAttribute("CoachEnabled", false)
	lastSignature[player] = nil
	Feedback.notify(player, skipped and "notify.tutorialSkipped" or "notify.tutorialDone", nil, "good")
end

function CoachService:restartTutorial(player: Player, isShop: boolean)
	local data = self.S.PlayerDataService:get(player)
	if not data then return end
	data.tutorial[isShop and "shopDone" or "done"] = false
	if not isShop then
		data.tutorial.practiceDone = false
		player:SetAttribute("PracticeMode", true)
		practiceParked[player] = nil
	end
	-- 다시 하기: 설비 소개를 처음부터 다시 보여 준다
	for id in data.tutorial.seen do
		if string.sub(id, 1, 6) == "intro." then data.tutorial.seen[id] = nil end
	end
	self.S.PlayerDataService:markDirty(player)
	player:SetAttribute(isShop and "ShopTutorialDone" or "TutorialDone", false)
	self:selectVenue(player, isShop)
end

----------------------------------------------------------------------------- 스냅샷

local function burnt(item): boolean
	local cook = item.cook
	if not cook then
		return false
	end
	return Doneness.state(cook.a, Doneness.profile(item.kind, "a")) == "Burnt"
		or Doneness.state(cook.b, Doneness.profile(item.kind, "b")) == "Burnt"
end

function CoachService:snapshot(player: Player, refs)
	local S = self.S
	local ts = S.CookingService.trucks[refs.id]
	local snap = {
		isShop = refs.isShop == true,
		inKitchen = player:GetAttribute("InKitchen") == true,
		windowOpen = S.CustomerService:isOpen(refs.id),
		board = {},
		tray = {},
		slots = {},
		orders = {},
		customers = {},
		molds = ts.molds,
		pitcherOut = ts.pitcherOut,
		wrapWaiting = ts.wrapWaiting ~= nil,
		wrapping = ts.wrapping ~= nil,
		sauceReady = player:GetAttribute("SauceReady") == true,
		practice = not refs.isShop and CoachService.inPractice(player),
	}
	-- 튜토리얼은 메인 도마 하나만 조립 대상으로 본다 (상단 안내·주문서 진행도·강조가 같은 도마를 가리키게)
	snap.singleBoard = S.CookingService:singleBoard(ts)
	local tutorialOrder = snap.singleBoard and S.OrderService:tutorialOrder(player) or nil
	local held = S.ItemService:getHeld(player)
	local trackedToast = (held and held.layers and held) or ts.wrapping or ts.wrapWaiting
	local activeBoard = ts.boards[ts.activeBoard] or ts.board
	if #activeBoard.layers == 0 or snap.singleBoard then activeBoard = ts.board end
	for _, layer in activeBoard.layers do
		table.insert(snap.board, layer.kind)
	end
	for i, tray in ts.holdingSlots do
		local it = tray.item
		local assembled = tray.board.layers[1]
		snap.tray[i] = { index = i, item = assembled and { id = assembled.id, kind = assembled.kind, burnt = false } or (it and { id = it.id, kind = it.kind, burnt = burnt(it) } or nil),
			stacked = assembled ~= nil }
		if snap.singleBoard and it and it.layers and not trackedToast then
			trackedToast = it
			snap.toastTray = i
		end
	end
	for i, slot in ts.slots do
		if not slot.enabled then continue end
		local entry = { index = i, butter = ts.butter, moldId = slot.mold and slot.mold.id or nil }
		local it = slot.item
		if it and it.cook then
			local down = it.cook.down
			entry.item = {
				id = it.id,
				kind = it.kind,
				flips = it.cook.flips,
				animating = it.animating == true,
				downState = Doneness.state(it.cook[down], Doneness.profile(it.kind, down)),
				inMold = it.inMold == true,
				set = it.kind ~= "Egg" or it.cook.a >= Cooking.EggSetTime or it.cook.flips > 0,
				burnt = burnt(it),
			}
		end
		table.insert(snap.slots, entry)
	end
	if held then
		local layers = nil
		if held.layers then
			layers = {}
			for _, l in held.layers do
				table.insert(layers, l.kind)
			end
		end
		snap.held = {
			kind = held.kind,
			fresh = held.cook == nil or (held.cook.a == 0 and held.cook.b == 0),
			burnt = burnt(held),
			layers = layers,
		}
	end
	if tutorialOrder then
		local recipe = Menu.Items[tutorialOrder.menuId].layers
		local layers = trackedToast and trackedToast.layers or snap.board
		local done = Menu.matchingPrefix(recipe, layers)
		snap.assembly = { id = tutorialOrder.id, done = done, valid = done == #layers }
	end
	for _, t in S.OrderService:list(player.UserId) do
		if OPEN_ORDER[t.status] and (not snap.singleBoard or t == tutorialOrder) then
			table.insert(snap.orders, { id = t.id, menuId = t.menuId, status = t.status, customerId = t.customerId, fulfilment = t.fulfilment })
		end
	end
	local customers = {}
	for _, c in S.CustomerService.byId do
		if c.truckId == refs.id and (c.state == "Ordering" or c.state == "Waiting") then
			table.insert(customers, { id = c.id, state = c.state })
		end
	end
	table.sort(customers, function(a, b)
		return a.id < b.id
	end)
	snap.customers = customers
	return snap, ts
end

----------------------------------------------------------------------------- 대상 → Instance

function CoachService:resolve(target, refs, ts): Instance?
	local S = self.S
	local kind = target.kind
	if kind == "door" then
		return refs.kitchenEntrance or refs.rearDoor
	elseif kind == "window" then
		return refs.shutter
	elseif kind == "station" then
		return target.name == "ShopPickup" and refs.pickup or refs.stations[target.name]
	elseif kind == "tray" then
		return refs.holdingSlots[target.index]
	elseif kind == "slot" then
		return refs.slots[target.index]
	elseif kind == "board" then
		if self.S.CookingService:singleBoard(ts) then return refs.board end
		local board = ts.boards[ts.activeBoard]
		if board and #board.layers > 0 then return board.part end
		for _, candidate in ts.boards do
			if #candidate.layers > 0 then return candidate.part end
		end
		return refs.board
	elseif kind == "item" then
		local item = S.ItemService.items[target.id]
		return item and item.model or nil
	elseif kind == "customer" then
		local c = S.CustomerService.byId[target.id]
		return c and c.model or nil
	end
	return nil
end

function CoachService:update(player: Player, refs)
	if not refs.isShop and CoachService.inPractice(player) and player:GetAttribute("InKitchen") == true then
		self:ensurePracticeOrder(player)
		local held = self.S.ItemService:getHeld(player)
		local ticket = practiceTicket(self.S, player)
		if held and held.kind == "WrappedToast" and ticket then
			local recipe = Menu.Items[ticket.menuId].layers
			if #held.layers == #recipe and Menu.matchingPrefix(recipe, held.layers) == #recipe then
				self:finishPractice(player)
			end
		end
	end
	local snap, ts = self:snapshot(player, refs)
	if snap.practice then
		for _, tray in snap.tray do
			if tray.item then practiceParked[player] = true end
		end
		snap.parkedOnce = practiceParked[player] == true
	end
	local r = Coach.next(snap, Menu)
	local instances = {}
	local names = {}
	for _, target in r.targets do
		local inst = self:resolve(target, refs, ts)
		if inst then
			table.insert(instances, inst)
			table.insert(names, inst:GetFullName())
		end
	end
	local tutorial = player:GetAttribute(refs.isShop and "ShopTutorialDone" or "TutorialDone") ~= true
	local parts = { r.key, tostring(tutorial), tostring(r.urgent), tostring(r.passive) }
	for k, v in r.args do
		table.insert(parts, tostring(k) .. "=" .. tostring(v))
	end
	table.sort(parts, function(a, b)
		return a < b
	end)
	local assembly = snap.assembly
	local assemblySignature = assembly and string.format("%d:%d:%s", assembly.id, assembly.done, tostring(assembly.valid)) or ""
	local signature = table.concat(parts, "|") .. "#" .. table.concat(names, ",") .. "#" .. assemblySignature
	local t = os.clock()
	if signature == lastSignature[player] and (lastSent[player] or 0) > t - 3 then
		return
	end
	lastSignature[player] = signature
	lastSent[player] = t
	Net.get("Coach"):FireClient(player, r.key, r.args, instances, {
		venue = refs.id,
		urgent = r.urgent,
		passive = r.passive == true,
		tutorial = tutorial,
		assembly = assembly,
	})
end

return CoachService
