--!nonstrict
-- 손님 NPC (GDD 12장): 영업 장소 탐색 → 이동 → 줄 서기 → 주문 → 대기 → 수령/결제 → 퇴장
-- Phase 1: 길찾기 대신 정해진 동선(산책로 → 줄 위치)을 따라 걷는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Palette = require(Shared.Config.Palette)
local Menu = require(Shared.Recipes.Menu)
local Shapes = require(Shared.Visuals.Shapes)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local Anim = require(script.Parent.Parent.Util.Anim)
local Guest = require(script.Parent.ShopCustomer)
local Channels = require(Shared.Config.OrderChannels)
local Progression = require(Shared.Config.Progression)
local Delivery = require(script.Parent.DeliveryOrders)
local ChannelVisual = require(script.Parent.Parent.World.ChannelVisual)

local CustomerService = {}

CustomerService.stores = {} -- [truckId] = { open, spots = {}, nextSpawn }
CustomerService.byId = {}
CustomerService.nextId = 0

local rng = Random.new()
local CFG = Cooking.Customer

local function now()
	return workspace:GetServerTimeNow()
end

function CustomerService:Init(S)
	self.S = S
end

function CustomerService:Start()
	Net.get("Orders").OnServerEvent:Connect(function(player, action, ticketId)
		Delivery.request(self.S, player, action, ticketId)
	end)
	for id in self.S.PlotService.trucks do
		self.stores[id] = { open = false, spots = {}, waiting = {}, nextSpawn = 0 }
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		self:tick()
	end)
end

----------------------------------------------------------------------------- 외형

local function buildCustomer(courier): Model
	local m = Instance.new("Model")
	m.Name = "Customer"
	local root = Shapes.part({ name = "Root", size = Vector3.new(0.4, 0.4, 0.4), cf = CFrame.identity, color = Palette.MilkCream, alpha = 1, collide = false, query = false, shadow = false, parent = m })
	m.PrimaryPart = root
	local skin = Palette.Skin[rng:NextInteger(1, #Palette.Skin)]
	local outfit = courier and Palette.SageGreen or Palette.Outfit[rng:NextInteger(1, #Palette.Outfit)]
	local pants = Palette.Pants[rng:NextInteger(1, #Palette.Pants)]
	local function part(t)
		t.parent = m
		t.collide = false
		return t
	end
	for _, x in { -0.32, 0.32 } do
		Shapes.cylinderY(part({ name = "Leg", height = 0.95, diameter = 0.5, cf = CFrame.new(x, 0.47, 0), color = pants }))
		Shapes.ball(part({ name = "Foot", size = Vector3.one * 0.55, cf = CFrame.new(x, 0.2, -0.1), color = Palette.BrownDeep }))
	end
	Shapes.cylinderY(part({ name = "Body", height = 1.5, diameter = 1.8, cf = CFrame.new(0, 1.65, 0), color = outfit }))
	Shapes.ball(part({ name = "Shoulders", size = Vector3.one * 1.8, cf = CFrame.new(0, 2.4, 0), color = outfit }))
	for _, x in { -1.0, 1.0 } do
		Shapes.ball(part({ name = "Hand", size = Vector3.one * 0.55, cf = CFrame.new(x, 1.75, -0.05), color = skin }))
	end
	local head = Shapes.ball(part({ name = "Head", size = Vector3.one * 2.6, cf = CFrame.new(0, 4.15, 0), color = skin }))
	for _, x in { -0.45, 0.45 } do
		Shapes.ball(part({ name = "Eye", size = Vector3.one * 0.3, cf = CFrame.new(x, 4.25, -1.2), color = Palette.Eye }))
		Shapes.ball(part({ name = "Cheek", size = Vector3.one * 0.38, cf = CFrame.new(x * 1.65, 3.9, -1.05), color = Palette.Cheek }))
	end
	-- 머리 장식: 모자 / 머리카락 / 없음
	local style = rng:NextInteger(1, 3)
	if style == 1 or courier then
		local hat = courier and Palette.ButterYellow or Palette.Outfit[rng:NextInteger(1, #Palette.Outfit)]
		Shapes.cylinderY(part({ name = "Hat", height = 0.5, diameter = 2.2, cf = CFrame.new(0, 5.35, 0.05), color = hat }))
		Shapes.cylinderY(part({ name = "Brim", height = 0.12, diameter = 2.8, cf = CFrame.new(0, 5.1, -0.25), color = hat }))
	elseif style == 2 then
		local hair = ({ Palette.BrownDeep, Palette.ToastBrown, Color3.fromHex("3E322C") })[rng:NextInteger(1, 3)]
		Shapes.ball(part({ name = "Hair", size = Vector3.one * 2.7, cf = CFrame.new(0, 4.45, 0.22), color = hair }))
		Shapes.ball(part({ name = "Bun", size = Vector3.one * 0.9, cf = CFrame.new(0, 5.6, 0.35), color = hair }))
	end

	-- 클릭 영역: 영업창 너머로 보이는 머리·어깨를 넉넉히 덮는 투명 판정 상자
	Shapes.part({ name = "ClickBox", size = Vector3.new(2.9, 3.4, 2.6), cf = CFrame.new(0, 4.0, 0), color = skin,
		alpha = 1, collide = false, query = true, shadow = false, parent = m })

	-- 말풍선: 손님 얼굴과 조리대를 가리지 않도록 작은 이모지 하나만 (메뉴·남은 시간은 주문 카드에 있다)
	local bubble = Instance.new("BillboardGui")
	bubble.Name = "Bubble"
	bubble.Adornee = head
	bubble.Size = UDim2.fromOffset(46, 40)
	bubble.StudsOffset = Vector3.new(0, 2.0, 0)
	bubble.MaxDistance = 70
	bubble.LightInfluence = 0
	bubble.Enabled = false
	bubble.Parent = head
	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Palette.CreamLight
	frame.Parent = bubble
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 16)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.ToastBrown
	stroke.Thickness = 2
	stroke.Transparency = 0.4
	stroke.Parent = frame
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(4, 3)
	text.Size = UDim2.new(1, -8, 1, -6)
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = Palette.ToastBrown
	text.TextScaled = true
	text.Text = ""
	text.Parent = frame
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.BackgroundColor3 = Palette.CreamShade
	barBack.Position = UDim2.new(0, 14, 1, -16)
	barBack.Size = UDim2.new(1, -28, 0, 7)
	barBack.Visible = false
	barBack.Parent = frame
	Instance.new("UICorner", barBack).CornerRadius = UDim.new(1, 0)
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundColor3 = Palette.SageGreen
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = barBack
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

	m.WorldPivot = CFrame.identity
	return m
end

function CustomerService:buildCourier(refs)
	local model = ChannelVisual.clone("Courier", refs.walkIn) or buildCustomer(true)
	model.Name = "ToastDashCourier"
	model:PivotTo(refs.walkIn)
	model.Parent = refs.itemsFolder.Parent
	return model
end

----------------------------------------------------------------------------- 영업창

-- 튜토리얼 중: 손님은 한 명씩, 메뉴는 바삭 햄치즈 고정, 시간 제한 없음
local function inTutorial(refs): boolean
	local owner = refs.owner
	local attribute = refs.isShop and "ShopTutorialDone" or "TutorialDone"
	return owner ~= nil and owner:GetAttribute(attribute) ~= true
end
CustomerService.inTutorial = inTutorial

function CustomerService:activeCount(truckId: string): number
	local n = 0
	for _, c in self.byId do
		if c.truckId == truckId and c.state ~= "Leaving" then
			n += 1
		end
	end
	return n
end

function CustomerService:isOpen(truckId: string): boolean
	local store = self.stores[truckId]
	return store ~= nil and store.open
end

function CustomerService:setOpen(truckId: string, open: boolean)
	local store = self.stores[truckId]
	local refs = self.S.PlotService.trucks[truckId]
	if not store or not refs then
		return
	end
	store.open = open
	store.closing = false
	if open then
		store.nextSpawn = now() + (inTutorial(refs) and 1 or CFG.FirstSpawnDelay)
		Delivery.open(store, now())
	end
	local target = open and refs.shutterOpen or refs.shutterClosed
	Anim.tween(refs.shutter, 0.6, { Size = target.size, CFrame = target.cf }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	refs.shutterGui.Enabled = not open
	refs.shutter:SetAttribute("Open", open)
	if refs.shutterHandle then
		refs.shutterHandle:SetAttribute("Open", open)
		refs.shutterHandle.Color = open and Palette.SageGreen or Palette.ButterYellow
	end
	local owner = refs.owner
	if owner then
		owner:SetAttribute("StoreOpen", open)
	end
end

-- 영업 시작 (영업창 열기 또는 휴식 화면의 [영업 시작])
function CustomerService:openStore(player: Player, refs)
	if self:isOpen(refs.id) then return end
	self:setOpen(refs.id, true)
	self.S.EconomyService:beginShift(player)
	self.S.StaffService:open(player, refs)
	Feedback.notify(player, "notify.storeOpened", nil, "good")
	Feedback.fx(player, "UIClick")
	if self.S.ShiftService then self.S.ShiftService:onOpened(player, refs) end
end

function CustomerService:toggleOpen(player: Player, ts)
	if not self:isOpen(ts.id) then
		return self:openStore(player, ts.refs)
	end
	-- 영업 중 영업창을 닫으면 바로 마감: 주방 정리 → 정산 → 휴식 (ShiftService)
	if self.S.ShiftService then
		self.S.ShiftService:finish(player, ts.refs)
	else
		local summary = self:clearTruck(ts.id)
		self.S.OrderService:clearOwner(player.UserId)
		if summary then Net.get("ShiftSummary"):FireClient(player, summary) end
	end
	Feedback.fx(player, "UIClick")
end

-- 영업시간 종료: 새 손님은 오지 않고, 아직 주문하지 않은 손님은 돌아간다(접수한 주문은 마무리할 수 있다)
function CustomerService:stopIntake(refs)
	local store = self.stores[refs.id]
	if not store then return end
	store.closing = true
	store.kiosk = nil
	for _, c in self.byId do
		if c.truckId == refs.id and (c.state == "Walking" or c.state == "Ordering"
			or c.state == "KioskQueued" or c.state == "KioskOrdering") then
			if c.ticket then self.S.OrderService:cancel(c.ticket) end
			self:leave(c, "")
		end
	end
	local owner = refs.owner
	if owner then
		for _, ticket in self.S.OrderService:list(owner.UserId) do
			if ticket.status == "Waiting" then self.S.OrderService:cancel(ticket, true) end
		end
	end
end

-- 마감 전에 끝내야 할 주문(접수했지만 아직 건네지 않은 주문)이 남았는지
function CustomerService:hasOpenWork(refs): boolean
	local owner = refs.owner
	if not owner then return false end
	for _, ticket in self.S.OrderService:list(owner.UserId) do
		local status = ticket.status
		if status == "Accepted" or status == "Cooking" or status == "Ready" or status == "AwaitingPickup" then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------------- 수명 주기

function CustomerService:setBubble(c, text: string?, fill: number?)
	local head = c.model:FindFirstChild("Head")
	local bubble = head and head:FindFirstChild("Bubble")
	if not bubble then
		return
	end
	if text then
		bubble.Frame.Text.Text = text
	end
	bubble.Enabled = text ~= ""
	if fill then
		local bar = bubble.Frame.BarBack.Bar
		bar.Size = UDim2.fromScale(math.clamp(fill, 0, 1), 1)
		bar.BackgroundColor3 = fill > 0.35 and Palette.SageGreen or Palette.TomatoRed
	end
end

local function freeSpot(spots): number?
	for i = 1, CFG.MaxQueue do
		if spots[i] == nil then
			return i
		end
	end
	return nil
end

-- 앞손님이 떠나면 기존 줄을 앞으로 당긴다. 새 손님은 항상 마지막 칸에 선다.
function CustomerService:advanceLine(truckId: string)
	local store = self.stores[truckId]
	local refs = self.S.PlotService.trucks[truckId]
	if not store or not refs then return end
	local line = {}
	for _, c in store.spots do
		if c and c.state ~= "Leaving" then table.insert(line, c) end
	end
	table.sort(line, function(a, b) return a.spot < b.spot end)
	store.spots = {}
	for index, c in line do
		local moved = c.spot ~= index
		c.spot = index
		store.spots[index] = c
		if moved and c.state ~= "Walking" then
			task.spawn(function()
				Anim.walk(c.model, refs.queue[index].Position, CFG.WalkSpeed)
				if c.model.Parent and c.state ~= "Leaving" then c.model:PivotTo(refs.queue[c.spot]) end
			end)
		end
	end
end

function CustomerService:spawn(truckId: string)
	local store = self.stores[truckId]
	local refs = self.S.PlotService.trucks[truckId]
	local owner = refs.owner
	local spot = freeSpot(store.spots)
	if not spot or not owner then
		return
	end
	self.nextId += 1
	local model = buildCustomer()
	local profile = self.S.PlayerDataService:get(owner)
	local c = {
		id = self.nextId,
		truckId = truckId,
		owner = owner,
		model = model,
		state = "Walking",
		spot = spot,
		menuId = inTutorial(refs) and Progression.TutorialMenu or Menu.pickRandom(rng, profile and profile.unlocks and profile.unlocks.menus or nil),
		tutorial = inTutorial(refs),
	}
	local kiosk = refs.isShop and refs.plan.devices and refs.plan.devices.Kiosk
		and not c.tutorial and rng:NextNumber() < Channels.KioskShare
	c.channel = kiosk and "Kiosk" or "Verbal"
	if refs.isShop and not kiosk and (c.tutorial or rng:NextNumber() < 0.65) then
		c.seat = self.S.ShopService:reserve(refs, c)
	end
	c.fulfilment = c.seat and "DineIn" or "Takeout"
	store.spots[spot] = c
	self.byId[c.id] = c
	if not kiosk then model:SetAttribute("Interact", "Customer") end
	model:SetAttribute("CustomerId", c.id)
	model:SetAttribute("TruckId", truckId)
	model:SetAttribute("State", c.state)
	model:SetAttribute("MenuId", c.menuId)
	model:SetAttribute("Fulfilment", c.fulfilment)
	model:PivotTo(refs.walkIn)
	model.Parent = refs.itemsFolder.Parent -- 트럭 모델 아래

	task.spawn(function()
		if refs.isShop then
			if not Guest.enter(refs, c) then
				if model.Parent then self:leave(c, "") end
				return
			end
		else
			local spotCF = refs.queue[c.spot]
			local lane = Vector3.new(spotCF.Position.X, refs.walkIn.Position.Y, refs.walkIn.Position.Z)
			Anim.walk(model, lane, CFG.WalkSpeed)
			Anim.walk(model, refs.queue[c.spot].Position, CFG.WalkSpeed)
			if not model.Parent or c.state ~= "Walking" then
				return
			end
			if (model:GetPivot().Position - refs.queue[c.spot].Position).Magnitude > 0.1 then
				Anim.walk(model, refs.queue[c.spot].Position, CFG.WalkSpeed)
			end
		end
		-- 트럭(영업창)을 바라본다
		model:PivotTo(refs.queue[c.spot])
		if kiosk then
			c.state = "KioskQueued"
			c.deadline = now() + CFG.OrderingPatience
			model:SetAttribute("State", c.state)
			self:setBubble(c, "", 1)
			return
		end
		c.state = "Ordering"
		model:SetAttribute("State", c.state)
		if c.tutorial then
			c.deadline = nil -- 튜토리얼 손님은 떠나지 않는다
			c.ticket = self.S.OrderService:create(owner.UserId, c.id, c.menuId, nil, nil, c.fulfilment)
			c.ticket.tutorial = true -- 튜토리얼 주문은 품질 감액 없이 정가로 정산한다
		else
			c.deadline = now() + CFG.OrderingPatience
			c.ticket = self.S.OrderService:create(owner.UserId, c.id, c.menuId, c.deadline, CFG.OrderingPatience, c.fulfilment)
		end
		-- 머리 위 말풍선에 주문한 완성 토스트를 그린다 (클라이언트 CustomerBubbleController)
		model:SetAttribute("OrderMenu", c.menuId)
		self:setBubble(c, " ", 1)
		Feedback.fx(owner, "Order", model:GetPivot().Position)
	end)
end

function CustomerService:leave(c, mood: string)
	if c.state == "Leaving" then
		return
	end
	c.state = "Leaving"
	c.model:SetAttribute("State", c.state)
	c.model:SetAttribute("Interact", nil)
	local store = self.stores[c.truckId]
	local refs = self.S.PlotService.trucks[c.truckId]
	if c.waitSpot and store.waiting[c.waitSpot] == c then store.waiting[c.waitSpot] = nil end
	if store.spots[c.spot] == c then
		store.spots[c.spot] = nil
		if not refs.isShop then self:advanceLine(c.truckId) end
	end
	c.model:SetAttribute("OrderMenu", nil)
	if mood == "happy" then
		self:setBubble(c, "😋", nil)
	elseif mood == "meh" then
		self:setBubble(c, "😐", nil)
	elseif mood == "angry" then
		self:setBubble(c, "😠", 0)
	else
		self:setBubble(c, "", nil)
	end
	task.spawn(function()
		task.wait(1.2)
		if not c.model.Parent then return end
		if refs.isShop then
			Guest.exit(refs, c)
			if not c.model.Parent then return end
			self.S.ShopService:releaseSeat(refs, c)
		else
			local pos = c.model:GetPivot().Position
			Anim.walk(c.model, Vector3.new(pos.X, pos.Y, refs.walkOut.Position.Z), CFG.WalkSpeed)
			self:setBubble(c, "", nil)
			Anim.walk(c.model, refs.walkOut.Position, CFG.WalkSpeed)
		end
		c.model:Destroy()
		self.byId[c.id] = nil
	end)
end

function CustomerService:clearTruck(truckId: string)
	local store = self.stores[truckId]
	local refs = self.S.PlotService.trucks[truckId]
	local wasOpen = store and store.open
	if not store or not refs then return end
	self:setOpen(truckId, false)
	if self.S.StaffService then self.S.StaffService:close(truckId) end
	store.spots = {}
	store.waiting = {}
	store.pickup = nil
	store.kiosk = nil
	if refs.isShop then Delivery.close(self.S, refs, store) end
	for id, c in self.byId do
		if c.truckId == truckId then
			if refs.isShop then
				if c.pickupFood then c.pickupFood:Destroy() end
				if c.served and c.seat and not c.diningTray then self.S.ShopService:plate(refs, c) end
				self.S.ShopService:releaseSeat(refs, c)
			end
			c.model:Destroy()
			self.byId[id] = nil
		end
	end
	local wasted = self.S.CookingService:resetTruck(truckId)
	if wasOpen and refs.owner then
		self.S.EconomyService:recordWaste(refs.owner, wasted)
		return self.S.EconomyService:closeShift(refs.owner)
	end
end

function CustomerService:tickKiosk(refs, store)
	local waitSpot = freeSpot(store.waiting)
	if store.kiosk or not waitSpot then return end
	local guest
	for _, customer in store.spots do
		if customer.channel == "Kiosk" and (not guest or customer.id < guest.id) then guest = customer end
	end
	if not guest or guest.state ~= "KioskQueued" or guest.deadline <= now() then return end
	store.kiosk = guest
	guest.waitSpot = waitSpot
	store.waiting[waitSpot] = guest
	guest.state = "KioskOrdering"
	guest.model:SetAttribute("State", guest.state)
	local device = refs.plan.devices.Kiosk
	local access = refs.plan.access[device]
	task.spawn(function()
		local arrived = Guest.move(refs, guest, access[1], access[2])
		if arrived then
			local model = guest.model
			local at = model:GetPivot().Position
			local to = refs.furnitureModels[device].model:GetPivot().Position
			model:PivotTo(CFrame.lookAt(at, Vector3.new(to.X, at.Y, to.Z)))
			task.wait(Channels.KioskOrderTime)
		end
		if store.kiosk ~= guest or not guest.model.Parent then return end
		store.kiosk = nil
		if not arrived or guest.deadline <= now() then
			self:leave(guest, "angry")
			return
		end
		guest.state = "Ordering"
		guest.ticket = self.S.OrderService:create(guest.owner.UserId, guest.id, guest.menuId, guest.deadline,
			CFG.OrderingPatience, guest.fulfilment, "Kiosk")
		self:acceptGuest(guest.owner, refs, guest)
	end)
end

-- 평판이 높을수록 손님이 자주 오고, 사장님이 오래 자리를 비우면 손님이 뜸해진다(방치 수익 완화, 감사 F-03).
function CustomerService:spawnScale(owner): number
	local progression = self.S.ProgressionService
	if not progression or not owner then return 1 end
	local data = self.S.PlayerDataService:get(owner)
	local scale = Progression.spawnMultiplier(data and data.progress and data.progress.reputation)
	if progression:isIdle(owner) then scale *= Progression.Idle.SpawnScale end
	return scale
end

function CustomerService:tick()
	local t = now()
	for truckId, store in self.stores do
		local refs = self.S.PlotService.trucks[truckId]
		if store.open and refs.owner and refs.isShop and refs.plan.devices then
			if refs.plan.devices.Kiosk then self:tickKiosk(refs, store) end
			if refs.plan.devices.DeliveryTablet and not inTutorial(refs) and not store.closing then Delivery.tick(self.S, refs, store, t) end
		end
		-- 연습 모드(첫 튜토리얼)에는 손님이 오지 않는다
		local practice = not refs.isShop and refs.owner ~= nil and refs.owner:GetAttribute("PracticeMode") == true
		if store.open and not store.closing and refs.owner and not practice and t >= store.nextSpawn then
			if inTutorial(refs) then
				store.nextSpawn = t + 2
				if self:activeCount(truckId) == 0 then
					self:spawn(truckId)
				end
			else
				store.nextSpawn = t + rng:NextNumber(CFG.SpawnMin, CFG.SpawnMax) * self:spawnScale(refs.owner)
				self:spawn(truckId)
			end
		end
	end
	for _, c in self.byId do
		if (c.state == "Ordering" or c.state == "Waiting" or c.state == "KioskQueued") and c.deadline then
			local total = c.state == "Waiting" and CFG.WaitingPatience or CFG.OrderingPatience
			local left = c.deadline - t
			self:setBubble(c, nil, left / total)
			if left <= 0 then
				if c.ticket then
					self.S.OrderService:cancel(c.ticket)
				end
				if c.owner then
					Feedback.notify(c.owner, "notify.customerLeft", nil, "bad")
				end
				self:leave(c, "angry")
			end
		end
	end
end

----------------------------------------------------------------------------- 상호작용

function CustomerService:canAccept(refs, c)
	return not refs.isShop or c.seat ~= nil or c.waitSpot ~= nil or freeSpot(self.stores[refs.id].waiting) ~= nil
end

function CustomerService:acceptGuest(player, refs, c)
	if c.owner ~= player or c.truckId ~= refs.id or c.state ~= "Ordering" or c.ticket.status ~= "Waiting"
		or self.S.OrderService.isExpired(c.ticket, now()) then
		return false
	end
	local model = c.model
	local store = self.stores[refs.id]
	local locale = player:GetAttribute("Language") or "ko"
	local menuName = Localize.get(locale, Menu.Items[c.menuId].nameKey)
	local waitSpot
	if refs.isShop and not c.seat then
		waitSpot = c.waitSpot or freeSpot(store.waiting)
		if not waitSpot then return Feedback.notify(player, "shop.waitFull", nil, "info") end
	end
	local patience = not c.tutorial and CFG.WaitingPatience or nil
	local deadline = patience and now() + patience or nil
	if not self.S.OrderService:accept(c.ticket, deadline, patience) then return false end
	c.deadline = deadline
	if waitSpot then
		c.waitSpot = waitSpot
		store.waiting[waitSpot] = c
	end
	c.state = refs.isShop and "MovingToWait" or "Waiting"
	model:SetAttribute("State", c.state)
	c.model:SetAttribute("OrderMenu", c.menuId)
	self:setBubble(c, " ", 1)
	local message = c.channel == "Kiosk" and "notify.kioskPaid" or "notify.orderTaken"
	Feedback.notify(player, message, { menu = menuName }, "good")
	Feedback.fx(player, "Order")
	if refs.isShop then
		store.spots[c.spot] = nil
		task.spawn(function()
			local arrived
			if c.seat then
				arrived = Guest.sit(refs, c)
			else
				arrived = Guest.move(refs, c, c.waitSpot + 3, 2)
			end
			if arrived then
				c.state = "Waiting"
				model:SetAttribute("State", c.state)
			elseif model.Parent then
				self.S.OrderService:cancel(c.ticket)
				self:leave(c, "angry")
			end
		end)
	end
	return true
end

function CustomerService:onInteract(player: Player, ts, model: Instance)
	local c = self.byId[model:GetAttribute("CustomerId")]
	if not c or c.owner ~= player or c.truckId ~= ts.refs.id then return end
	if c.state == "Ordering" then return self:acceptGuest(player, ts.refs, c) end
	if c.state ~= "Waiting" then return end
	if ts.refs.isShop then return Feedback.notify(player, "shop.usePickup", nil, "info") end
	local held = self.S.ItemService:getHeld(player)
	if not held or held.kind ~= "WrappedToast" then
		local menuName = Localize.get(player:GetAttribute("Language") or "ko", Menu.Items[c.menuId].nameKey)
		return Feedback.notify(player, "notify.customerWaiting", { menu = menuName })
	end
	return self:serveGuest(player, ts.refs, c, held, true)
end

function CustomerService:settle(c, held, manual)
	local player, S = c.owner, self.S
	local result = S.OrderService:serve(player, c.ticket, held)
	if not result then return end
	if manual then S.ItemService:release(player) end
	Feedback.fx(player, "Cash", c.model:GetPivot().Position)
	if result.correct then
		Feedback.notify(player, "notify.served", {
			pay = Localize.money(result.pay),
			tip = Localize.money(result.tip),
			stars = Localize.stars(result.stars),
		}, "good")
	else
		Feedback.notify(player, "notify.wrongOrder", { pay = Localize.money(result.pay) }, "bad")
	end
	if c.tutorial then
		local refs = S.PlotService.trucks[c.truckId]
		S.CoachService:completeTutorial(player, refs.isShop)
	end
	return result.correct and result.stars >= 3 and "happy" or "meh"
end

function CustomerService:stageDelivery(player, refs, ticket, food, manual)
	return Delivery.stage(self.S, player, refs, ticket, food, manual)
end

function CustomerService:pickup(player, refs, ticketId)
	local S = self.S
	local target = ticketId and S.OrderService:find(player.UserId, ticketId)
	if target and target.channel == "Delivery" then
		return self:stageDelivery(player, refs, target, S.ItemService:getHeld(player), true)
	end
	local store = self.stores[refs.id]
	if store.pickup then return Feedback.notify(player, "shop.pickupBusy", nil, "info") end
	local held = S.ItemService:getHeld(player)
	local guest, moving
	for _, c in self.byId do
		if c.owner ~= player or c.truckId ~= refs.id then continue end
		if not c.ticket or (ticketId and c.ticket.id ~= ticketId) then continue end
		if c.state == "MovingToWait" then moving = true end
		if c.state ~= "Waiting" then continue end
		if not ticketId and (not held or held.kind ~= S.OrderService.foodKind(c.fulfilment)
			or not S.OrderService:canServe(c.ticket, held)) then continue end
		if not guest or c.ticket.acceptedAt < guest.ticket.acceptedAt then guest = c end
	end
	if not guest then
		return Feedback.notify(player, moving and "shop.guestMoving" or "shop.noPickup", nil, "info")
	end
	if not held or held.kind ~= S.OrderService.foodKind(guest.fulfilment) then
		return Feedback.notify(player, guest.seat and "shop.needTrayToast" or "shop.needWrapped", nil, "info")
	end
	return self:serveGuest(player, refs, guest, held, true)
end

function CustomerService:serveGuest(player, refs, guest, held, manual)
	local S = self.S
	local store = self.stores[refs.id]
	if guest.owner ~= player or guest.truckId ~= refs.id or guest.state ~= "Waiting" or store.pickup then return false end
	if manual and not S.OrderService:canServe(guest.ticket, held) then
		return Feedback.notify(player, "staff.claimed", nil, "info")
	end
	local mood = self:settle(guest, held, manual)
	if not mood then return false end
	if not refs.isShop then
		S.ItemService:destroy(held)
		self:leave(guest, mood)
		return true
	end
	guest.served = true
	guest.state = "Collecting"
	guest.model:SetAttribute("State", guest.state)
	guest.model:SetAttribute("Interact", nil)
	self:setBubble(guest, "", nil)
	store.pickup = guest
	local food = held.model
	S.ItemService:unregister(held)
	food:SetAttribute("Interact", nil)
	local stand = refs.plan.pickup and refs.furnitureModels[refs.plan.pickup]
	food:PivotTo(stand and stand.surface or refs.pickup.CFrame * CFrame.new(0, 0.35, 0))
	food.Parent = refs.itemsFolder
	guest.pickupFood = food
	task.spawn(function()
		if not Guest.pickup(refs, guest) then
			if store.pickup == guest then store.pickup = nil end
			if guest.model.Parent then
				food:Destroy()
				self:leave(guest, mood)
			end
			return
		end
		guest.pickupFood = nil
		store.pickup = nil
		if guest.waitSpot then store.waiting[guest.waitSpot] = nil end
		Guest.carry(guest, food, guest.seat ~= nil)
		if guest.seat then
			if not Guest.sit(refs, guest) then
				if guest.model.Parent then self:leave(guest, mood) end
				return
			end
			guest.carryTray:Destroy()
			guest.diningTray = S.ShopService:plate(refs, guest, food)
			guest.state = "Eating"
			guest.model:SetAttribute("State", guest.state)
			Guest.eat(guest, food)
		end
		if guest.model.Parent then self:leave(guest, mood) end
	end)
	return true
end

return CustomerService
