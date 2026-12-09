--!nonstrict
-- 조리 시스템 (GDD 10장). 서버 권한 기반.
-- 철판 슬롯마다 독립적인 상태와 조리 시간을 가지며, 하나의 작업이 다른 작업을 막지 않는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Menu = require(Shared.Recipes.Menu)
local Equipment = require(Shared.Config.Equipment)
local Palette = require(Shared.Config.Palette)
local Doneness = require(Shared.Util.Doneness)
local ItemVisuals = require(Shared.Visuals.ItemVisuals)
local Shapes = require(Shared.Visuals.Shapes)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local Anim = require(script.Parent.Parent.Util.Anim)

local Appearance = require(Shared.Visuals.CosmeticVisuals)

local CookingService = {}
CookingService.trucks = {}

local COOKABLE = { Bread = true, Egg = true, Ham = true, Bacon = true }
local STACKABLE = { Bread = true, Egg = true, Ham = true, Bacon = true, Cheese = true }
local SOURCE_KIND = { BreadBin = "Bread", HamTray = "Ham", BaconTray = "Bacon", CheeseTray = "Cheese", ButterDish = "Butter" }

local IS -- ItemService (Init에서 연결)

----------------------------------------------------------------------------- 초기화

function CookingService:Init(S)
	self.S = S
	IS = S.ItemService
end

function CookingService:Start()
	for _, refs in self.S.PlotService.trucks do
		self:setupTruck(refs)
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		self:step(dt)
		acc += dt
		if acc >= 0.1 then
			acc = 0
			self:refresh()
		end
	end)
end

local function slotTop(slot): CFrame
	return slot.part.CFrame * CFrame.new(0, slot.part.Size.Y / 2, 0)
end

local function makeSheen(slotPart: BasePart)
	return Shapes.part({
		name = "ButterSheen",
		size = Vector3.new(1.7, 0.012, 1.48),
		cf = slotPart.CFrame * CFrame.new(0, 0.014, 0),
		color = Palette.ButterYellow,
		alpha = 1,
		collide = false,
		query = false,
		shadow = false,
		reflect = 0.2,
		parent = slotPart.Parent,
	})
end

local function makeSteam(): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Steam"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 250, 242))
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.82),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Size = NumberSequence.new(0.35, 0.9)
	e.Lifetime = NumberRange.new(0.8, 1.3)
	e.Rate = 3
	e.Speed = NumberRange.new(1.0, 1.6)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.LightInfluence = 0.6
	e.Enabled = false
	return e
end

function CookingService:setupTruck(refs)
	local ts = {
		refs = refs,
		id = refs.id,
		slots = {},
		board = { layers = {}, part = refs.board, top = refs.boardTop, index = 0 },
		boards = {},
		activeBoard = 0,
		holdingSlots = {},
		molds = Cooking.StartEggMolds,
		moldCapacity = Cooking.StartEggMolds,
		pitcherOut = false,
		butter = 0, -- 철판 전체 버터 잔량 (식빵 몇 장 분량)
		wrapBusy = false,
	}
	for i, part in refs.slots do
		ts.slots[i] = { index = i, part = part, item = nil, mold = nil, ts = ts, sheen = makeSheen(part), base = part.CFrame, enabled = i <= Equipment.Items.Griddle.starter }
	end
	for i, part in refs.holdingSlots do
		ts.holdingSlots[i] = { index = i, part = part, item = nil, board = { layers = {}, part = part, top = part.CFrame * CFrame.new(0, part.Size.Y / 2, 0), index = i } }
		part:SetAttribute("Occupied", false)
		part:SetAttribute("StoredKind", "")
		ts.boards[i] = ts.holdingSlots[i].board
	end
	for i, part in refs.extraBoards do
		local index = #refs.holdingSlots + i
		ts.boards[index] = { layers = {}, part = part, top = part.CFrame * CFrame.new(0, part.Size.Y / 2, 0), index = index }
	end
	ts.boards[0] = ts.board
	for _, board in ts.boards do self:updateBoard(board) end
	self.trucks[refs.id] = ts
	self:updateRack(ts)
	self:updateButter(ts)
	self:updateWrapStation(ts)
	return ts
end

function CookingService:resetTruck(truckId: string): number
	local ts = self.trucks[truckId]
	if not ts then return 0 end

	local wasted = 0
	local function discard(item)
		if not item then return end
		if item.kind ~= "EggMold" and item.kind ~= "EggPitcher" then wasted += 1 end
		IS:destroy(item)
	end

	local owner = ts.refs.owner
	if owner and owner:GetAttribute("TruckId") == truckId then
		discard(IS:release(owner))
		IS:setBusy(owner, false)
		owner:SetAttribute("SauceReady", false)
	end

	ts.butter = 0
	for _, slot in ts.slots do
		discard(slot.item)
		IS:destroy(slot.mold)
		slot.item, slot.mold, slot.staffJob = nil, nil, nil
		slot.part:SetAttribute("StaffReserved", nil)
		self:updateSlot(slot)
	end
	for _, board in ts.boards do
		if #board.layers > 0 then wasted += 1 end
		self:releaseStaffBoard(board)
	end
	for _, tray in ts.holdingSlots do
		discard(tray.item)
		tray.item = nil
		tray.part:SetAttribute("StoredKind", "")
	end

	discard(ts.wrapping)
	discard(ts.wrapWaiting)
	ts.wrapBusy, ts.wrapping, ts.wrapWaiting, ts.staffWrap = false, nil, nil, nil
	self:updateWrapStation(ts)
	ts.gauged = {}
	ts.activeBoard = 0
	ts.molds = ts.moldCapacity
	ts.pitcherOut = false
	self:updateRack(ts)
	ts.refs.itemsFolder:ClearAllChildren()
	return wasted
end

----------------------------------------------------------------------------- 표시 상태

local function setVisible(model: Instance?, visible: boolean)
	if not model then
		return
	end
	Shapes.forEachPart(model, function(p)
		if not p:GetAttribute("AlwaysHidden") then
			p.Transparency = visible and (p:GetAttribute("BaseAlpha") or 0) or 1
		end
		p.CanQuery = visible and not p:GetAttribute("AlwaysHidden")
	end)
end

function CookingService:updateRack(ts)
	local rack = ts.refs.stations.MoldRack
	rack:SetAttribute("Available", ts.molds > 0)
	for i = 1, Equipment.Items.EggMolds.capacity do
		setVisible(rack:FindFirstChild("Mold" .. i), i <= ts.molds)
	end
	local home = ts.refs.stations.PitcherHome
	home:SetAttribute("Available", not ts.pitcherOut)
	setVisible(home:FindFirstChild("Pitcher"), not ts.pitcherOut)
end

function CookingService:isGriddleEmpty(truckId: string): boolean
	for _, slot in self.trucks[truckId].slots do
		if slot.item or slot.mold then return false end
	end
	return true
end

-- 푸드트럭 1회 확장: 철판 좌우의 작업대(재료통·도마·포장대·소스·쓰레기통)를 바깥으로 옮겨
-- 실제 조리 공간을 넓히고, 조리 카메라 기준점에 Expanded 속성을 달아 시점을 높인다(CameraController).
local EXPAND_SHIFT = 0.9
local CENTER_HALF = 3 -- 이 폭 안쪽(철판·보관대)은 움직이지 않는다

function CookingService:applyExpansion(ts, expanded: boolean)
	if (ts.truckExpanded == true) == expanded then return end
	ts.truckExpanded = expanded
	local refs = ts.refs
	local origin = refs.origin
	local sign = expanded and 1 or -1
	local function offsetFor(position: Vector3): Vector3
		local x = origin:PointToObjectSpace(position).X
		if math.abs(x) <= CENTER_HALF then return Vector3.zero end
		return origin:VectorToWorldSpace(Vector3.new((x > 0 and 1 or -1) * EXPAND_SHIFT * sign, 0, 0))
	end
	local stations = refs.model:FindFirstChild("Stations")
	for _, child in stations and stations:GetChildren() or {} do
		if child:IsA("Model") then
			local pivot = child:GetPivot()
			child:PivotTo(pivot + offsetFor(pivot.Position))
		elseif child:IsA("BasePart") then
			child.CFrame += offsetFor(child.Position)
		end
	end
	local boardOffset = offsetFor(refs.boardTop.Position)
	refs.boardTop += boardOffset
	ts.board.top = refs.boardTop
	refs.wrapPoint += offsetFor(refs.wrapPoint.Position)
	refs.cameraPoint:SetAttribute("Expanded", expanded)
	refs.model:SetAttribute("KitchenExpanded", expanded)
end

-- 철판 배치: base(기본 6칸) / compact(확장 전 8칸, 예전 구매) / wide(확장 후 8칸, 칸 크기 유지)
local GRIDDLE_WIDTH = { base = { 6.4, 6.2 }, compact = { 7.04, 6.94 }, wide = { 8.4, 8.2 } }

function CookingService:applyEquipment(truckId: string, owned)
	local ts = self.trucks[truckId]
	local refs = ts.refs
	local truckExpanded = not refs.isShop and Equipment.capacity(owned, "TruckExpansion") > 0
	self:applyExpansion(ts, truckExpanded)

	local slots = Equipment.capacity(owned, "Griddle")
	local expanded = slots > Equipment.Items.Griddle.starter
	local layout = not expanded and "base" or truckExpanded and "wide" or "compact"
	if layout ~= (ts.griddleLayout or "base") then
		ts.griddleLayout = layout
		ts.expandedGriddle = expanded
		local width = GRIDDLE_WIDTH[layout]
		local skin = refs.griddleSkin
		skin.Size = Vector3.new(width[1], skin.Size.Y, skin.Size.Z)
		for i, part in refs.griddleParts do
			part.Size = Vector3.new(i == 2 and width[2] or width[1], part.Size.Y, part.Size.Z)
		end
		for i, slot in ts.slots do
			local column = i > Equipment.Items.Griddle.starter and 3 or (i - 1) % 3
			local baseX = ((i - 1) % 3 - 1) * 2
			slot.enabled = i <= slots
			slot.part.Transparency = slot.enabled and 0 or 1
			slot.part.CanQuery = slot.enabled
			slot.part.CFrame = slot.base
			if layout == "compact" then
				slot.part.CFrame = slot.base * CFrame.new((column - 1.5) * 1.7 - baseX, 0, 0)
			elseif layout == "wide" then
				slot.part.CFrame = slot.base * CFrame.new((column - 1.5) * 2.05 - baseX, 0, 0)
			end
			local small = layout == "compact"
			slot.part.Size = Vector3.new(small and 1.65 or 1.85, 0.02, 1.62)
			slot.sheen.Size = Vector3.new(small and 1.55 or 1.7, 0.012, 1.48)
			slot.sheen.CFrame = slot.part.CFrame * CFrame.new(0, 0.014, 0)
			self:updateSlot(slot)
		end
	end
	ts.doubleMold = not refs.isShop and Equipment.capacity(owned, "DoubleEggMold") > 1

	local molds = Equipment.capacity(owned, "EggMolds")
	ts.molds += molds - ts.moldCapacity
	ts.moldCapacity = molds
	self:updateRack(ts)

	local assembly = Equipment.capacity(owned, "Assembly") > Equipment.Items.Assembly.starter
	for _, part in refs.extraBoards do
		part.Transparency = assembly and 0 or 1
		part.CanQuery = assembly
	end
	for i, part in refs.trayParts do
		part.Size = Vector3.new(assembly and 9.25 or (i == 1 and 6.5 or 6.3), part.Size.Y, part.Size.Z)
	end
end

function CookingService:updateButter(ts)
	for _, slot in ts.slots do
		self:updateSlot(slot)
	end
end

function CookingService:updateSlot(slot)
	local butter = slot.ts.butter
	slot.sheen.Transparency = slot.enabled and butter > 0 and math.clamp(0.8 - 0.08 * butter, 0.45, 0.8) or 1
	slot.part:SetAttribute("HasMold", slot.mold ~= nil)
	slot.part:SetAttribute("HasEgg", slot.item ~= nil and slot.item.kind == "Egg" and slot.item.inMold == true)
	slot.part:SetAttribute("Busy", slot.item ~= nil or slot.mold ~= nil)
	slot.part:SetAttribute("Butter", butter)
	if slot.mold then
		slot.mold.model:SetAttribute("HasEgg", slot.item ~= nil)
	end
end

function CookingService:boardHeight(board): number
	local h = 0
	for _, layer in board.layers do
		h += layer.layerHeight or 0
	end
	return h
end

-- 완성 판정: 맨 아래 식빵 위에 재료를 올리고 마지막 식빵을 덮은 순간.
-- 레시피와 달라도 완성으로 확정한다(품질·정확도는 판매 때 기존 방식으로 판정).
function CookingService:boardComplete(board): boolean
	local layers = board.layers
	return #layers >= 3 and layers[1].kind == "Bread" and layers[#layers].kind == "Bread"
end

local function tutorialRecipe(self, ts)
	if not self:singleBoard(ts) then return nil end
	local ticket = self.S.OrderService:tutorialOrder(ts.refs.owner)
	return ticket and Menu.Items[ticket.menuId].layers
end

local function canAddTutorialLayer(recipe, layers, kind)
	return not recipe or (Menu.matchingPrefix(recipe, layers) == #layers and recipe[#layers + 1] == kind)
end

-- 완성된 토스트는 재료를 하나의 묶음 모델로 합친다. 어느 재료를 눌러도 묶음 전체가 대상이 되고
-- (호버 강조도 토스트 전체), 서버는 잠긴 도마에서 재료 추가·분해를 받지 않는다.
function CookingService:lockBoard(board)
	local first = board.layers[1]
	if not first or not first.model then return end
	local group = board.group
	if not group or not group.Parent then
		group = Instance.new("Model")
		group.Name = "AssembledToast"
		group.Parent = first.model.Parent
		board.group = group
	end
	group:SetAttribute("Interact", "Board")
	group:SetAttribute("BoardIndex", board.index)
	group:SetAttribute("TruckId", first.truckId)
	group:SetAttribute("Complete", true)
	group:SetAttribute("Count", #board.layers)
	for _, layer in board.layers do
		if layer.model then
			layer.model:SetAttribute("Interact", nil)
			layer.model.Parent = group
		end
	end
end

function CookingService:unlockBoard(board)
	board.locked = false
	if board.group then
		board.group:Destroy()
		board.group = nil
	end
end

function CookingService:updateBoard(board, ts)
	board.part:SetAttribute("Count", #board.layers)
	-- 클라이언트 주문 카드가 '조립 진행도'를 보여 줄 수 있게 쌓인 순서를 공개한다 (표시 전용)
	local kinds = table.create(#board.layers)
	for i, layer in board.layers do kinds[i] = layer.kind end
	board.part:SetAttribute("Stack", table.concat(kinds, ","))
	local recipe = ts and board == ts.board and tutorialRecipe(self, ts)
	local complete = recipe and Menu.matchingPrefix(recipe, board.layers) == #recipe and #board.layers == #recipe
	if not recipe then complete = self:boardComplete(board) end
	board.part:SetAttribute("Complete", complete == true)
	board.locked = complete == true
	if board.locked then self:lockBoard(board) end
	local top = board.layers[#board.layers]
	board.part:SetAttribute("Top", top and top.kind or "")
	board.part:SetAttribute("Occupied", #board.layers > 0)
end

-- 굽기 색상과 상태 속성 갱신
function CookingService:applyVisual(item)
	local cook = item.cook
	if not cook then
		return
	end
	local kind = item.kind
	local model = item.model
	local downSide = cook.down
	local upSide = downSide == "a" and "b" or "a"
	local pDown = Doneness.profile(kind, downSide)
	local pUp = Doneness.profile(kind, upSide)
	local down = model:FindFirstChild("Down")
	local up = model:FindFirstChild("Up")
	if down then
		Shapes.setColor(down, Doneness.color(kind, cook[downSide], pDown))
	end
	if up then
		if kind == "Egg" and cook.flips == 0 then
			-- 뒤집기 전 계란 윗면: 액체 → 굳은 상태
			local set = math.clamp(cook.a / Cooking.EggSetTime, 0, 1)
			Shapes.setColor(up, Cooking.Colors.Egg.liquid:Lerp(Cooking.Colors.Egg.raw, set))
			Shapes.forEachPart(up, function(p)
				if not p:GetAttribute("KeepColor") then
					p.Transparency = 0.3 * (1 - set)
					p.Reflectance = 0.15 * (1 - set)
				end
			end)
		else
			Shapes.setColor(up, Doneness.color(kind, cook[upSide], pUp))
			Shapes.forEachPart(up, function(p)
				if not p:GetAttribute("AlwaysHidden") then
					p.Transparency = 0
					p.Reflectance = 0
				end
			end)
		end
	end
	local downState, upState = Doneness.state(cook[downSide], pDown), Doneness.state(cook[upSide], pUp)
	if kind == "Bread" then ItemVisuals.setBreadStage(model, downState, upState) end
	model:SetAttribute("DownState", downState)
	model:SetAttribute("UpState", upState)
	model:SetAttribute("Flipped", cook.flips > 0)
	model:SetAttribute("InMold", item.inMold == true)
	model:SetAttribute("Set", kind ~= "Egg" or cook.a >= Cooking.EggSetTime or cook.flips > 0)
end

----------------------------------------------------------------------------- 시간 진행

function CookingService:step(dt: number)
	for _, ts in self.trucks do
		-- 연습 모드: 재료가 완벽하게 익은 상태에서 멈춘다(타지 않음)
		local owner = ts.refs and ts.refs.owner
		local practice = owner ~= nil and not ts.refs.isShop and owner:GetAttribute("PracticeMode") == true
		for _, slot in ts.slots do
			local item = slot.item
			if item and item.cook then
				local side = item.cook.down
				local value = item.cook[side] + dt
				if practice then
					local profile = Doneness.profile(item.kind, side)
					if profile then value = math.min(value, math.max(item.cook[side], profile.perfectEnd)) end
				end
				item.cook[side] = value
			end
		end
	end
end

-- 클라이언트 조리 게이지용 속성. 면이 바뀔 때만 (기준 시간, 시작 시각)을 보내고 클라이언트가 보간한다.
function CookingService:publishGauge(ts, item)
	local cook = item.cook
	local model = item.model
	local side = cook.down
	if item.gaugeSide ~= side or item.gaugeFlips ~= cook.flips or not item.gaugeOn then
		item.gaugeSide, item.gaugeFlips, item.gaugeOn = side, cook.flips, true
		model:SetAttribute("CookSide", side)
		model:SetAttribute("CookFlips", cook.flips)
		model:SetAttribute("CookBase", cook[side])
		model:SetAttribute("CookOther", cook[side == "a" and "b" or "a"])
		model:SetAttribute("CookSince", workspace:GetServerTimeNow())
	end
	ts.gauged[item] = true
end

function CookingService:clearGauges(ts, seen)
	for item in ts.gauged do
		if not seen[item] then
			ts.gauged[item] = nil
			item.gaugeOn = nil
			if item.model and item.model.Parent then item.model:SetAttribute("CookSince", nil) end
		end
	end
end

function CookingService:refresh()
	for _, ts in self.trucks do
		local owner = ts.refs.owner
		ts.gauged = ts.gauged or {}
		local seen = {}
		for _, slot in ts.slots do
			local item = slot.item
			if item and item.cook then
				seen[item] = true
				self:publishGauge(ts, item)
				self:applyVisual(item)
				local side = item.cook.down
				local state = item.model:GetAttribute("DownState")
				if item.lastState[side] ~= state then
					item.lastState[side] = state
					if owner then
						local pos = item.model:GetPivot().Position
						if state == "Perfect" then
							Feedback.fx(owner, "Ding", pos)
						elseif state == "Overcooked" then
							Feedback.fx(owner, "Warning", pos)
						elseif state == "Burnt" then
							Feedback.fx(owner, "Burnt", pos)
						end
					end
				end
				local steam = item.model.PrimaryPart and item.model.PrimaryPart:FindFirstChild("Steam")
				if steam then
					steam.Rate = (state == "Burnt" or state == "Overcooked") and 8 or 3
					steam.Color = ColorSequence.new(state == "Burnt" and Color3.fromRGB(120, 110, 105) or Color3.fromRGB(255, 250, 242))
				end
			end
		end
		self:clearGauges(ts, seen)
	end
end

----------------------------------------------------------------------------- 품질

function CookingService:componentQuality(item): number
	if item.cook then
		local pa = Doneness.profile(item.kind, "a")
		local pb = Doneness.profile(item.kind, "b")
		local q = (Doneness.score(Doneness.state(item.cook.a, pa)) + Doneness.score(Doneness.state(item.cook.b, pb))) / 2
		if item.kind == "Bread" and not item.buttered then
			q *= Cooking.UnbutteredBreadMultiplier
		end
		if item.kind == "Egg" then
			q *= item.shape or 1
		end
		return q
	end
	return 1
end

----------------------------------------------------------------------------- 배치/이동

function CookingService:attachSteam(item, enabled: boolean)
	local root = item.model.PrimaryPart
	if not root then
		return
	end
	local steam = root:FindFirstChild("Steam")
	if not steam and enabled then
		steam = makeSteam()
		steam.Parent = root
	end
	if steam then
		steam.Enabled = enabled
	end
end

function CookingService:placeCookable(ts, slot, item, player)
	slot.item = item
	item.slot = slot
	item.holdingSlot = nil
	item.location = "Griddle"
	if item.kind == "Bread" and not item.buttered and ts.butter > 0 then
		item.buttered = true
		ts.butter -= 1
		self:updateButter(ts)
	end
	item.model:SetAttribute("Interact", "Item")
	item.model:SetAttribute("OnHoldingTray", false)
	item.model:SetAttribute("StaffReserved", slot.staffJob ~= nil)
	item.model.Parent = ts.refs.itemsFolder
	item.model:PivotTo(slotTop(slot) * CFrame.Angles(0, math.rad(math.random(-4, 4)), 0))
	self:attachSteam(item, true)
	self:applyVisual(item)
	self:updateSlot(slot)
	Feedback.fx(player, "Sizzle", item.model:GetPivot().Position)
end

function CookingService:placeOnHoldingTray(ts, tray, item, player)
	tray.item = item
	item.slot = nil
	item.holdingSlot = tray
	item.location = "HoldingTray"
	item.model:SetAttribute("Interact", "Item")
	item.model:SetAttribute("OnHoldingTray", true)
	item.model.Parent = ts.refs.itemsFolder
	item.model:PivotTo(tray.part.CFrame * CFrame.new(0, tray.part.Size.Y / 2, 0))
	self:attachSteam(item, false)
	tray.part:SetAttribute("Occupied", true)
	tray.part:SetAttribute("StoredKind", item.kind)
	Feedback.fx(player, "Place", tray.part.Position)
end

function CookingService:takeFromHoldingTray(player, tray)
	if IS:getHeld(player) then
		return Feedback.notify(player, "notify.handsFull", nil, "bad")
	end
	local item = tray.item
	if not item then return Feedback.notify(player, "notify.trayEmpty", nil, "info") end
	tray.item = nil
	tray.part:SetAttribute("Occupied", false)
	tray.part:SetAttribute("StoredKind", "")
	item.holdingSlot = nil
	IS:hold(player, item)
	Feedback.fx(player, "Pick")
end

function CookingService:placeMold(ts, slot, mold, player)
	slot.mold = mold
	mold.slot = slot
	mold.location = "Griddle"
	mold.model:SetAttribute("StaffReserved", slot.staffJob ~= nil)
	mold.model.Parent = ts.refs.itemsFolder
	mold.model:PivotTo(slotTop(slot))
	self:updateSlot(slot)
	Feedback.fx(player, "Place", slot.part.Position)
end

-- 튜토리얼 중에는 재료비를 받지 않는다(실수해도 경제적 손실이 없게). 환불도 실제로 낸 금액만 돌려준다.
function CookingService:ingredientCost(player, ts, kind): number
	local refs = ts and ts.refs
	if refs and self.S.CustomerService and self.S.CustomerService.inTutorial and self.S.CustomerService.inTutorial(refs) then
		return 0
	end
	return Cooking.IngredientCost[kind] or 0
end

function CookingService:pour(player, ts, slot)
	-- 2구 계란 틀: 한 번 부으면 짝 칸에도 계란물이 들어간다(계란 값은 칸마다)
	local targets = { slot }
	local pair = slot.mold and slot.mold.pair
	if pair and pair.slot and pair.slot.mold == pair and not pair.slot.item then table.insert(targets, pair.slot) end
	for index, target in targets do
		if not self.S.EconomyService:spend(player, self:ingredientCost(player, ts, "Egg"), "ingredient") then
			if index == 1 then return Feedback.notify(player, "notify.noMoney", nil, "bad") end
			break
		end
		local egg = IS:create("Egg", player, ts.id)
		egg.inMold = true
		egg.shape = 1
		self:placeCookable(ts, target, egg, player)
		Feedback.fx(player, "Pour", target.part.Position)
	end
	-- 계란물 통은 붓고 나면 자동으로 제자리로 (클릭 수 줄이기)
	local held = IS:getHeld(player)
	if held and held.kind == "EggPitcher" then
		IS:release(player)
		IS:destroy(held)
		ts.pitcherOut = false
		self:updateRack(ts)
	end
end

function CookingService:pushLayer(ts, board, item, player)
	local layers = board.layers
	item.layerQuality = self:componentQuality(item)
	item.layerHeight = Cooking.LayerHeight[item.kind] or 0.1
	local base = board.top * CFrame.new(0, self:boardHeight(board), 0)
	local jitter = (item.kind == "Bread" or item.kind == "Sauce") and 0 or math.rad(math.random(-5, 5))
	item.location = "Board"
	item.model:SetAttribute("Interact", "Board")
	item.model:SetAttribute("BoardIndex", board.index)
	item.model:SetAttribute("OnHoldingTray", false)
	item.model.Parent = ts.refs.itemsFolder
	item.model:PivotTo(base * CFrame.Angles(0, jitter, 0))
	self:attachSteam(item, false)
	table.insert(layers, item)
	self:updateBoard(board, ts)
	if not board.staffJob then
		if not self:singleBoard(ts) or board.index == 0 then ts.activeBoard = board.index end
		if #layers == 1 then self.S.OrderService:markCooking(player) end
	end
	Feedback.fx(player, item.kind == "Sauce" and "Sauce" or "Stack", item.model:GetPivot().Position)
end

----------------------------------------------------------------------------- 상호작용 처리

local H = {}

function CookingService:handle(player: Player, ts, target: Instance, kind: string, mode: string?)
	local slot, board
	if kind == "GriddleSlot" then slot = ts.slots[target:GetAttribute("SlotIndex")] end
	if kind == "Item" then
		local item = IS:fromModel(target)
		slot = item and item.slot
	end
	if kind == "Board" or kind == "HoldingSlot" then board = ts.boards[target:GetAttribute("BoardIndex") or 0] end
	if (slot and slot.staffJob) or (board and board.staffJob) or (kind == "WrapStation" and ts.staffWrap) then
		return Feedback.notify(player, "staff.stationBusy", nil, "info")
	end
	local fn = H[kind]
	if fn then
		fn(self, player, ts, target, mode)
	end
end

-- 재료 통: 빈손이면 집고, 방금 집은 같은 재료를 들고 있으면 되돌린다(환불)
local function source(self, player, ts, target)
	local kind = SOURCE_KIND[target:GetAttribute("Interact")]
	local held = IS:getHeld(player)
	local cost = self:ingredientCost(player, ts, kind)
	if held then
		local untouched = held.kind == kind and (not held.cook or (held.cook.a == 0 and held.cook.b == 0))
		if untouched then
			IS:release(player)
			IS:destroy(held)
			self.S.EconomyService:refund(player, held.paid or Cooking.IngredientCost[kind] or 0)
			Feedback.fx(player, "Place")
			return
		end
		return Feedback.notify(player, "notify.handsFull", nil, "bad")
	end
	if not self.S.EconomyService:spend(player, cost, "ingredient") then
		return Feedback.notify(player, "notify.noMoney", nil, "bad")
	end
	local item = IS:create(kind, player, ts.id)
	item.paid = cost
	IS:hold(player, item)
	Feedback.fx(player, "Pick")
end

H.BreadBin = source
H.HamTray = source
H.BaconTray = source
H.CheeseTray = source
H.ButterDish = source

H.PitcherHome = function(self, player, ts)
	local held = IS:getHeld(player)
	if held and held.kind == "EggPitcher" then
		IS:release(player)
		IS:destroy(held)
		ts.pitcherOut = false
		self:updateRack(ts)
		return Feedback.fx(player, "Place")
	end
	if held then
		return Feedback.notify(player, "notify.handsFull", nil, "bad")
	end
	if ts.pitcherOut then
		return Feedback.notify(player, "notify.pitcherAlreadyHeld", nil, "info")
	end
	ts.pitcherOut = true
	self:updateRack(ts)
	IS:hold(player, IS:create("EggPitcher", player, ts.id))
	Feedback.fx(player, "Pick")
end

H.MoldRack = function(self, player, ts)
	local held = IS:getHeld(player)
	if held and held.kind == "EggMold" then
		IS:release(player)
		IS:destroy(held)
		ts.molds += 1
		self:updateRack(ts)
		return Feedback.fx(player, "Place")
	end
	if held then
		return Feedback.notify(player, "notify.handsFull", nil, "bad")
	end
	if ts.molds <= 0 then
		return Feedback.notify(player, "notify.noMoldsOnRack", nil, "info")
	end
	ts.molds -= 1
	self:updateRack(ts)
	IS:hold(player, IS:create("EggMold", player, ts.id))
	Feedback.fx(player, "Pick")
end

H.GriddleSlot = function(self, player, ts, target, mode)
	local slot = ts.slots[target:GetAttribute("SlotIndex")]
	if slot and slot.enabled then
		self:useSlot(player, ts, slot, mode)
	end
end

H.HoldingSlot = function(self, player, ts, target)
	local tray = ts.holdingSlots[target:GetAttribute("HoldingIndex")]
	if not tray then return end
	if player:GetAttribute("SauceReady") == true then
		return self:applySauce(player, ts, tray.board)
	end
	if #tray.board.layers > 0 then
		return self:useBoard(player, ts, tray.board)
	end
	local held = IS:getHeld(player)
	if not held then return self:takeFromHoldingTray(player, tray) end
	if tray.item then return Feedback.notify(player, "notify.trayFull", nil, "bad") end
	if not (COOKABLE[held.kind] or held.kind == "Cheese" or held.kind == "Toast" or held.kind == "WrappedToast") then
		return Feedback.notify(player, "notify.trayCookableOnly", nil, "bad")
	end
	IS:release(player)
	if held.kind == "Bread" and not self:singleBoard(ts) then
		return self:pushLayer(ts, tray.board, held, player)
	end
	self:placeOnHoldingTray(ts, tray, held, player)
end

function CookingService:useSlot(player, ts, slot, mode)
	local held = IS:getHeld(player)
	if not held then
		if slot.mold then
			return self:clickMold(player, ts, slot.mold)
		elseif slot.item then
			return self:clickCookable(player, ts, slot.item, mode)
		end
		return
	end
	local k = held.kind
	if k == "Butter" then
		IS:release(player)
		IS:destroy(held)
		ts.butter = Cooking.ButterUses
		self:updateButter(ts)
		return Feedback.fx(player, "Butter", slot.part.Position)
	elseif k == "EggPitcher" then
		if slot.mold and not slot.item then
			return self:pour(player, ts, slot)
		elseif slot.mold then
			return Feedback.notify(player, "notify.moldFull", nil, "bad")
		end
		return Feedback.notify(player, "notify.needMold", nil, "bad")
	elseif k == "EggMold" then
		if slot.item or slot.mold then
			return Feedback.notify(player, "notify.slotBusy", nil, "bad")
		end
		IS:release(player)
		local partner = ts.doubleMold and self:pairSlot(ts, slot)
		self:placeMold(ts, slot, held, player)
		if partner then
			-- 2구 틀의 두 번째 칸. 거치대 개수에는 세지 않는다(틀 하나).
			local twin = IS:create("EggMold", player, ts.id)
			twin.twin = true
			held.pair, twin.pair = twin, held
			held.model:SetAttribute("Double", true)
			twin.model:SetAttribute("Double", true)
			self:placeMold(ts, partner, twin, player)
		end
		return
	elseif COOKABLE[k] then
		if slot.item or slot.mold then
			return Feedback.notify(player, "notify.slotBusy", nil, "bad")
		end
		IS:release(player)
		return self:placeCookable(ts, slot, held, player)
	end
	return Feedback.notify(player, "notify.cantPlaceHere", nil, "bad")
end

H.Item = function(self, player, ts, target, mode)
	local item = IS:fromModel(target)
	if not item or item.truckId ~= ts.id then
		return
	end
	if item.location == "HoldingTray" and item.holdingSlot then
		return self:takeFromHoldingTray(player, item.holdingSlot)
	end
	if item.location ~= "Griddle" then return end
	if item.kind == "EggMold" then
		return self:clickMold(player, ts, item)
	elseif COOKABLE[item.kind] then
		-- 틀 안의 계란을 누르면 틀을 들어 올린다
		if item.inMold and item.slot and item.slot.mold then
			return self:clickMold(player, ts, item.slot.mold)
		end
		return self:clickCookable(player, ts, item, mode)
	end
end

function CookingService:clickMold(player, ts, mold)
	local slot = mold.slot
	if not slot then
		return
	end
	local held = IS:getHeld(player)
	if held and held.kind == "EggPitcher" then
		if slot.item then
			return Feedback.notify(player, "notify.moldFull", nil, "bad")
		end
		return self:pour(player, ts, slot)
	end
	-- 2구 틀은 두 칸을 함께 들어 올린다
	local pair = mold.pair
	if pair and pair.slot and pair.slot.mold == pair then
		mold.pair, pair.pair = nil, nil
		self:liftMold(player, ts, pair)
	end
	return self:liftMold(player, ts, mold)
end

-- 틀 들어 올리기: 틀은 자동으로 거치대에 돌아가므로 손에 무엇을 들고 있어도 된다
function CookingService:liftMold(player, ts, mold)
	local slot = mold.slot
	if not slot then return end
	local egg = slot.item
	if egg and egg.kind == "Egg" and egg.inMold then
		egg.inMold = false
		local early = egg.cook.a < Cooking.EggSetTime
		egg.model:SetAttribute("EggLiftedEarly", early)
		egg.model:SetAttribute("EggLiftedAt", workspace:GetServerTimeNow())
		if early then
			egg.shape = Cooking.EggRunnyShapeQuality
			ItemVisuals.addSpill(egg.model)
			self:applyVisual(egg)
		else
			egg.shape = 1
		end
	end
	slot.mold = nil
	self:updateSlot(slot)
	if egg then
		self:applyVisual(egg)
	end
	mold.slot = nil
	IS:destroy(mold)
	if not mold.twin then ts.molds += 1 end
	self:updateRack(ts)
	Feedback.fx(player, "Lift", slot.part.Position)
end

-- 2구 틀의 짝 칸: 같은 줄에서 바로 옆(가장 가까운) 빈 칸
function CookingService:pairSlot(ts, slot)
	local origin = ts.refs.origin
	local here = origin:PointToObjectSpace(slot.part.Position)
	local best, bestGap
	for _, other in ts.slots do
		if other ~= slot and other.enabled and not other.item and not other.mold and not other.staffJob then
			local there = origin:PointToObjectSpace(other.part.Position)
			local gap = math.abs(there.X - here.X)
			if math.abs(there.Z - here.Z) < 0.5 and gap < 2.6 and (not bestGap or gap < bestGap) then
				best, bestGap = other, gap
			end
		end
	end
	return best
end

function CookingService:clickCookable(player, ts, item, mode)
	if item.inMold then
		return Feedback.notify(player, "notify.liftMoldFirst", nil, "bad")
	end
	if item.animating then
		return
	end
	if mode == "flip" or (item.cook.flips == 0 and item.model:GetAttribute("DownState") ~= "Burnt") then
		return self:flip(player, item)
	end
	if IS:getHeld(player) then
		return Feedback.notify(player, "notify.handsFull", nil, "bad")
	end
	local slot = item.slot
	if slot then
		slot.item = nil
		self:updateSlot(slot)
	end
	self:attachSteam(item, false)
	IS:hold(player, item)
	Feedback.fx(player, "Pick")
end

-- 뒤집기: 살짝 튀어 오르며 180도 회전 → 착지 순간 Down/Up 색을 교환
function CookingService:flip(player, item)
	item.animating = true
	item.model:SetAttribute("Flipping", true)
	item.cook.flips += 1
	local model = item.model
	local base = model:GetPivot()
	Feedback.fx(player, "Flip", base.Position)
	task.spawn(function()
		local lift = base * CFrame.new(0, 0.9, 0)
		Anim.pivot(model, lift * CFrame.Angles(0, 0, math.pi / 2), 0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Anim.pivot(model, lift * CFrame.Angles(0, 0, math.pi), 0.09, Enum.EasingStyle.Linear)
		if not model.Parent then return end
		model:PivotTo(lift)
		item.cook.down = item.cook.down == "a" and "b" or "a"
		self:applyVisual(item)
		Anim.pivot(model, base, 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		if not model.Parent then return end
		item.animating = false
		model:SetAttribute("Flipping", false)
	end)
end

-- 튜토리얼(푸드트럭 첫 토스트)에서는 메인 도마 하나에만 조립한다. 보관대는 재료를 잠시 두는 곳으로만 쓴다.
-- 일반 영업은 보관대 칸도 조립대로 쓰는 기존의 자유로운 방식을 그대로 둔다.
function CookingService:singleBoard(ts): boolean
	local owner = ts.refs and ts.refs.owner
	return owner ~= nil and not ts.refs.isShop and owner:GetAttribute("TutorialDone") == false
end

function CookingService:useBoard(player, ts, board)
	local single = self:singleBoard(ts) and board.index ~= 0
	local recipe = board == ts.board and tutorialRecipe(self, ts) or nil
	if board.locked and #board.layers > 0 then
		-- 완성된 토스트: 재료 추가·소스·분해 없이 토스트 전체만 집는다
		if not single then ts.activeBoard = board.index end
		if player:GetAttribute("SauceReady") == true or IS:getHeld(player) then
			return Feedback.notify(player, "notify.toastLocked", nil, "info")
		end
		return self:takeToast(player, ts, board)
	end
	if player:GetAttribute("SauceReady") == true then
		if single then return Feedback.notify(player, "notify.mainBoardOnly", nil, "info") end
		return self:applySauce(player, ts, board)
	end
	local held = IS:getHeld(player)
	local layers = board.layers
	if not single then ts.activeBoard = board.index end
	if held and single then
		-- 튜토리얼: 다른 칸에는 쌓지 않는다 (이전에 쌓인 재료를 집는 것은 허용 → 복구)
		return Feedback.notify(player, "notify.mainBoardOnly", nil, "info")
	end
	if held then
		if not STACKABLE[held.kind] then
			return Feedback.notify(player, "notify.cantStack", nil, "bad")
		end
		if #layers == 0 and held.kind ~= "Bread" then
			return Feedback.notify(player, "notify.breadFirst", nil, "bad")
		end
		if not canAddTutorialLayer(recipe, layers, held.kind) then
			return Feedback.notify(player, "notify.tutorialLayer", nil, "info")
		end
		IS:release(player)
		return self:pushLayer(ts, board, held, player)
	end
	if #layers == 0 then
		return Feedback.notify(player, "notify.boardEmpty", nil, "info")
	end
	local complete = recipe and #layers == #recipe and Menu.matchingPrefix(recipe, layers) == #recipe
	if complete or (not recipe and self:boardComplete(board)) then
		return self:takeToast(player, ts, board)
	end
	-- 미완성: 맨 위 재료를 다시 손으로
	local top = table.remove(layers)
	self:updateBoard(board, ts)
	if top.kind == "Sauce" then
		IS:destroy(top)
		return Feedback.fx(player, "Trash")
	end
	top.model:SetAttribute("Interact", "Item")
	IS:hold(player, top)
	Feedback.fx(player, "Pick")
end

H.Board = function(self, player, ts, target)
	local board = ts.boards[target:GetAttribute("BoardIndex") or 0]
	if board and board.part.CanQuery then self:useBoard(player, ts, board) end
end

H.SauceBottle = function(self, player, ts)
	if player:GetAttribute("SauceReady") == true then
		player:SetAttribute("SauceReady", false)
		return Feedback.notify(player, "notify.sauceCancelled", nil, "info")
	end
	local hasBase = false
	if self:singleBoard(ts) then
		hasBase = #ts.board.layers > 0 and not ts.board.locked
	else
		for _, board in ts.boards do
			if #board.layers > 0 and not board.locked then hasBase = true break end
		end
	end
	if not hasBase then
		return Feedback.notify(player, "notify.sauceNeedsBase", nil, "bad")
	end
	local recipe = tutorialRecipe(self, ts)
	if not canAddTutorialLayer(recipe, ts.board.layers, "Sauce") then
		return Feedback.notify(player, "notify.tutorialLayer", nil, "info")
	end
	player:SetAttribute("SauceReady", true)
	if not self:singleBoard(ts) then Feedback.notify(player, "notify.sauceChooseBoard", nil, "info") end
end

function CookingService:applySauce(player, ts, board)
	if self:singleBoard(ts) and board ~= ts.board then
		return Feedback.notify(player, "notify.mainBoardOnly", nil, "info")
	end
	local layers = board.layers
	if board.locked then
		return Feedback.notify(player, "notify.toastLocked", nil, "info")
	end
	if not canAddTutorialLayer(tutorialRecipe(self, ts), layers, "Sauce") then
		player:SetAttribute("SauceReady", false)
		return Feedback.notify(player, "notify.tutorialLayer", nil, "info")
	end
	if #layers == 0 then
		return Feedback.notify(player, "notify.sauceNeedsBase", nil, "bad")
	end
	local sauceCount = 0
	for _, layer in layers do
		if layer.kind == "Sauce" then sauceCount += 1 end
	end
	if sauceCount >= 2 then
		return Feedback.notify(player, "notify.sauceTwice", nil, "bad")
	end
	local sauce = IS:create("Sauce", player, ts.id)
	self:pushLayer(ts, board, sauce, player)
	player:SetAttribute("SauceReady", false)
	if not self:singleBoard(ts) then Feedback.notify(player, "notify.sauceAdded", nil, "good") end
end

function CookingService:finishToast(player, ts, board)
	local layers = board.layers
	board.layers = {}
	local toast = IS:createToast(player, ts.id, layers, board.top)
	self:unlockBoard(board)
	self:updateBoard(board)
	return toast
end

function CookingService:takeToast(player, ts, board)
	IS:hold(player, self:finishToast(player, ts, board))
	Feedback.fx(player, "Pick")
end

function CookingService:updateWrapStation(ts)
	local station = ts.refs.stations.WrapStation
	station:SetAttribute("Busy", ts.wrapBusy or ts.staffWrap ~= nil)
	station:SetAttribute("Ready", ts.wrapWaiting ~= nil)
end

function CookingService:beginWrap(player, ts, held)
	local model = held.model
	model:SetAttribute("Interact", nil)
	model.Parent = ts.refs.itemsFolder
	model:PivotTo(ts.refs.wrapPoint)
	local wrap = Appearance.wrap(held.height or 1, self.S.CosmeticService:equipped(player, "Wrap"))
	wrap:PivotTo(ts.refs.wrapPoint)
	wrap.Parent = model
	Feedback.fx(player, "Wrap", ts.refs.wrapPoint.Position)
	Shapes.forEachPart(wrap, function(p)
		local transparency = p.Transparency
		p.Transparency = 1
		Anim.tween(p, 0.45, { Transparency = transparency })
	end)
end

function CookingService:finishWrap(held)
	held.kind = "WrappedToast"
	held.model:SetAttribute("Kind", "WrappedToast")
	held.model:SetAttribute("Interact", "Item")
end

H.WrapStation = function(self, player, ts)
	local held = IS:getHeld(player)
	if not held or held.kind ~= "Toast" then
		return Feedback.notify(player, "notify.needToast", nil, "bad")
	end
	-- 포장대에 찾아가지 않은 토스트가 있으면 새 포장을 시작하지 않는다.
	-- (그대로 덮어쓰면 먼저 포장한 토스트가 포장대 위에 남은 채 집을 수 없게 된다)
	if ts.wrapBusy or ts.wrapWaiting then
		return Feedback.notify(player, "notify.wrapBusy", nil, "info")
	end
	ts.wrapBusy = true
	ts.wrapping = held
	self:updateWrapStation(ts)
	IS:setBusy(player, true)
	IS:release(player)
	self:beginWrap(player, ts, held)
	local model = held.model
	task.delay(0.6, function()
		if ts.wrapping ~= held then return end
		ts.wrapping = nil
		ts.wrapBusy = false
		self:updateWrapStation(ts)
		IS:setBusy(player, false)
		if not player.Parent or not model.Parent then
			IS:destroy(held)
			return
		end
		self:finishWrap(held)
		self.S.OrderService:markReady(player, held.staffTicket, held)
		if IS:getHeld(player) then
			-- 그 사이 손이 찼다면 포장대 위에 둔다 (빈손으로 포장대 클릭 시 집기)
			held.location = "Station"
			ts.wrapWaiting = held
			self:updateWrapStation(ts)
			return
		end
		IS:hold(player, held)
	end)
end

-- 포장대에 남겨진 포장 토스트 집기 (WrapStation 클릭 시 위 로직보다 먼저 확인)
local wrapHandler = H.WrapStation
H.WrapStation = function(self, player, ts, target)
	local waiting = ts.wrapWaiting
	if waiting and not IS:getHeld(player) then
		ts.wrapWaiting = nil
		self:updateWrapStation(ts)
		IS:hold(player, waiting)
		return Feedback.fx(player, "Pick")
	end
	return wrapHandler(self, player, ts, target)
end

H.Trash = function(self, player, ts)
	local held = IS:getHeld(player)
	if not held then
		return Feedback.notify(player, "notify.nothingToTrash", nil, "info")
	end
	IS:release(player)
	IS:destroy(held)
	if held.kind == "EggMold" then
		ts.molds += 1
		self:updateRack(ts)
		return Feedback.notify(player, "notify.toolReturned")
	elseif held.kind == "EggPitcher" then
		ts.pitcherOut = false
		self:updateRack(ts)
		return Feedback.notify(player, "notify.toolReturned")
	end
	self.S.EconomyService:recordWaste(player)
	Feedback.fx(player, "Trash")
	Feedback.notify(player, "notify.trashed")
end

-- Staff use the same slots, utensils, cooking clock and ingredient models.
function CookingService:reserveStaffSlots(ts, job, kinds)
	local slots = {}
	for _, slot in ts.slots do
		if slot.enabled and not slot.item and not slot.mold and not slot.staffJob then
			table.insert(slots, slot)
			if #slots == #kinds then break end
		end
	end
	if #slots ~= #kinds then return nil end
	for _, slot in slots do
		slot.staffJob = job
		slot.part:SetAttribute("StaffReserved", true)
	end
	return slots
end

function CookingService:staffBatchCost(ts, kinds)
	local cost, bread = 0, 0
	for _, kind in kinds do
		cost += Cooking.IngredientCost[kind]
		if kind == "Bread" then bread += 1 end
		if kind == "Egg" and (ts.molds < 1 or ts.pitcherOut) then return nil end
	end
	local butter = ts.butter < bread
	if butter then cost += Cooking.IngredientCost.Butter end
	return cost, butter
end

function CookingService:startStaffBatch(player, ts, slots, kinds)
	local cost, butter = self:staffBatchCost(ts, kinds)
	if not cost or not self.S.EconomyService:spend(player, cost, "ingredient") then return false end
	if butter then
		ts.butter = Cooking.ButterUses
		self:updateButter(ts)
		Feedback.fx(player, "Butter")
	end
	for index, slot in slots do
		local kind = kinds[index]
		local item = IS:create(kind, player, ts.id)
		if kind == "Egg" then
			ts.molds -= 1
			self:placeMold(ts, slot, IS:create("EggMold", player, ts.id), player)
			self:updateRack(ts)
			item.inMold, item.shape = true, 1
			Feedback.fx(player, "Pour", slot.part.Position)
		end
		self:placeCookable(ts, slot, item, player)
	end
	return true
end

function CookingService:liftStaffEgg(player, ts, slot)
	if not slot.mold or slot.item.cook.a < Cooking.EggSetTime then return end
	local egg, mold = slot.item, slot.mold
	egg.inMold = false
	slot.mold = nil
	IS:destroy(mold)
	ts.molds += 1
	self:updateRack(ts)
	self:updateSlot(slot)
	self:applyVisual(egg)
	Feedback.fx(player, "Lift", slot.part.Position)
end

function CookingService:releaseStaffSlot(ts, slot, discard)
	local item = slot.item
	if slot.mold then
		IS:destroy(slot.mold)
		slot.mold = nil
		ts.molds += 1
		self:updateRack(ts)
	end
	if item then
		if discard then IS:destroy(item) else
			item.slot = nil
			item.model:SetAttribute("Interact", nil)
			self:attachSteam(item, false)
		end
	end
	slot.item, slot.staffJob = nil, nil
	slot.part:SetAttribute("StaffReserved", nil)
	self:updateSlot(slot)
	return item
end

function CookingService:reserveStaffBoard(ts, job)
	local first = self:singleBoard(ts) and 1 or 0
	for index = first, #ts.holdingSlots + #ts.refs.extraBoards do
		local board = ts.boards[index]
		local tray = ts.holdingSlots[index]
		if board and board.part.CanQuery and #board.layers == 0 and not board.staffJob and (not tray or not tray.item) then
			board.staffJob = job
			board.part:SetAttribute("StaffReserved", true)
			return board
		end
	end
end

function CookingService:releaseStaffBoard(board)
	for _, item in board.layers do IS:destroy(item) end
	self:unlockBoard(board)
	board.layers, board.staffJob = {}, nil
	board.part:SetAttribute("StaffReserved", nil)
	self:updateBoard(board)
end

function CookingService:isBurnt(slot)
	local item = slot.item
	if not item or item.animating or slot.staffJob then return false end
	local cook = item.cook
	return Doneness.state(cook.a, Doneness.profile(item.kind, "a")) == "Burnt"
		or Doneness.state(cook.b, Doneness.profile(item.kind, "b")) == "Burnt"
end

function CookingService:discardBurnt(player, ts, slot, expected)
	if slot.item ~= expected or not self:isBurnt(slot) then return false end
	self:releaseStaffSlot(ts, slot, true)
	self.S.EconomyService:recordWaste(player)
	Feedback.fx(player, "Trash", slot.part.Position)
	return true
end

return CookingService
