--!nonstrict
-- 성장·운영 HUD
--   · 레벨 배지(보유금 아래): Lv · 경험치 막대 · 평판. 누르면 "다음 목표" 시트가 열린다.
--   · 다음 목표 시트: 다음 레벨까지 남은 경험치, 다음 해금, 다음으로 살 만한 장비·매장까지 남은 돈.
--   · 레벨업 연출: 보상(축하금·메뉴·기능)을 카드로 보여 준다.
--   · 첫 판매 축하: 튜토리얼이 끝나면 다음에 할 일을 알려 준다("첫 판매 후 무엇을 해야 할지").
--   · 운영 패널(주방 밖): 주문 수·직원 상태·오늘 매출·치울 테이블·부재 표시와 [주방 들어가기].

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Config.Progression)
local Equipment = require(Shared.Config.Equipment)
local Shop = require(Shared.Config.Shop)
local Staff = require(Shared.Config.Staff)
local Channels = require(Shared.Config.OrderChannels)
local Economy = require(Shared.Config.Economy)
local Menu = require(Shared.Recipes.Menu)
local World = require(Shared.Config.World)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local UIImage = require(script.Parent.UIImage)

local player = Players.LocalPlayer
local ProgressHUD = {}
local refs = {}

local function T(key, args)
	return Localize.get(player:GetAttribute("Language") or "ko", key, args)
end

local function level() return player:GetAttribute("Level") or 1 end

----------------------------------------------------------------------------- 목표 계산

-- 아직 갖지 않았고 레벨로 열린 구매 목표 중 가장 싼 것
local function nextPurchase()
	local best
	local function consider(what, price, owned, feature)
		if owned or (feature and not Progression.hasFeature(level(), feature)) then return end
		if not best or price < best.price then best = { what = what, price = price } end
	end
	for _, id in Equipment.Order do
		consider(T("equipment." .. id), Equipment.Items[id].price, player:GetAttribute("Equipment" .. id) == true, id)
	end
	consider(T("feature.Shop"), Shop.Price, player:GetAttribute("ShopOwned") == true, "Shop")
	return best
end

local function goals()
	local list = {}
	local lv, xp, nextXp = level(), player:GetAttribute("LevelXp") or 0, player:GetAttribute("LevelXpNext") or 0
	if nextXp > 0 then
		table.insert(list, { icon = "⭐", text = T("progress.goalLevel", { level = lv + 1, xp = math.max(0, nextXp - xp) }),
			fraction = xp / nextXp })
	else
		table.insert(list, { icon = "⭐", text = T("progress.max"), fraction = 1 })
	end
	local unlockLevel, reward = Progression.nextReward(lv)
	if unlockLevel then
		local what = reward.menu and T(Menu.Items[reward.menu].nameKey) or T("feature." .. reward.feature)
		if reward.menu and reward.feature then what ..= " · " .. T("feature." .. reward.feature) end
		table.insert(list, { icon = "🔓", text = T("progress.goalUnlock", { level = unlockLevel, what = what }) })
	end
	local target = nextPurchase()
	if target then
		local cash = player:GetAttribute("Cash") or 0
		local need = target.price + Economy.OperatingReserve - cash
		table.insert(list, { icon = "🛒", text = need <= 0 and T("progress.goalReady", { what = target.what })
			or T("progress.goalBuy", { what = target.what, cash = Localize.money(need) }),
			fraction = math.clamp(cash / (target.price + Economy.OperatingReserve), 0, 1), action = "shop" })
	end
	table.insert(list, { icon = "★", text = T("progress.reputation", { value = string.format("%.1f", player:GetAttribute("Reputation") or 3.5) })
		.. " · " .. T("progress.reputationHelp") })
	return list
end

----------------------------------------------------------------------------- 레벨 배지

local function refreshBadge()
	local lv, xp, nextXp = level(), player:GetAttribute("LevelXp") or 0, player:GetAttribute("LevelXpNext") or 0
	refs.levelText.Text = T("progress.level", { level = lv })
	refs.xpBar.set(nextXp > 0 and xp / nextXp or 1)
	local art = refs.ratingArt
	local shown = art ~= nil and UIImage.korean()
	if art then art.Visible = shown end
	refs.repText.Text = (shown and "" or "★") .. string.format("%.1f", player:GetAttribute("Reputation") or 3.5)
end

local function renderGoals()
	for _, child in refs.goalList:GetChildren() do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	UIImage.setText(refs.goalTitle, T("progress.goalsTitle"), "fx_next_goal")
	for order, goal in goals() do
		local row = Instance.new("Frame")
		row.Name = "Goal" .. order
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = Theme.Color.Sunken
		row.Parent = refs.goalList
		Kit.corner(row, Theme.Radius.Medium)
		Kit.pad(row, 10, 8)
		Kit.list(row, Enum.FillDirection.Vertical, 4)
		local text = Kit.label(row, { text = goal.icon .. "  " .. goal.text, size = Theme.text(Theme.Text.Small, refs.mobile),
			wrap = true, width = UDim.new(1, 0), order = 1, font = Theme.Font.Body, color = Theme.Color.TextStrong })
		text.Name = "Text"
		if goal.fraction then
			Kit.progress(row, { size = UDim2.new(1, 0, 0, 6), order = 2 }).set(goal.fraction, true)
		end
		if goal.action and refs.showProgression then
			local b = Kit.button(row, { text = T("equipment.title"), variant = "primary", order = 3,
				size = UDim2.fromOffset(120, 36), textSize = 14 })
			UIImage.setText(b, T("equipment.title"), "lbl_equipment_shop")
			b.Activated:Connect(function()
				refs.sheet.Visible = false
				refs.showProgression(goal.action)
			end)
		end
	end
end

local function toggleGoals(force)
	local open = force
	if open == nil then open = not refs.sheet.Visible end
	if open then
		renderGoals()
		Kit.open(refs.sheet, refs.sheetCard)
	elseif refs.sheet.Visible then
		Kit.close(refs.sheet, refs.sheetCard)
	end
end
ProgressHUD.toggleGoals = toggleGoals

----------------------------------------------------------------------------- 축하 카드

local celebrationQueue = {}
local celebrating = false
local function nextCelebration()
	if celebrating then return end
	local item = table.remove(celebrationQueue, 1)
	if not item then return end
	celebrating = true
	local shown = UIImage.setText(refs.celebTitle, item.title, item.art)
	refs.celebTitle.Size = UDim2.new(1, 0, 0, shown and (refs.mobile and 44 or 60) or 34)
	refs.celebBody.Text = (shown and item.artBody or item.body) or ""
	refs.celebBody.Visible = refs.celebBody.Text ~= ""
	UIImage.setText(refs.celebButton, item.button or T("tip.ok"), item.buttonArt)
	refs.celebAction = item.action
	Kit.open(refs.celeb, refs.celebCard)
	Kit.pop(refs.celebStar, 1.5)
	if item.party then Kit.confetti(refs.celeb.Parent) end
	local token = (refs.celeb:GetAttribute("Token") or 0) + 1
	refs.celeb:SetAttribute("Token", token)
	if item.autoClose then
		task.delay(item.autoClose, function()
			if refs.celeb:GetAttribute("Token") == token and refs.celeb.Visible then
				Kit.close(refs.celeb, refs.celebCard, function()
					celebrating = false
					nextCelebration()
				end)
			end
		end)
	end
end

local function celebrate(item)
	table.insert(celebrationQueue, item)
	nextCelebration()
end
ProgressHUD.celebrate = celebrate

local function onLevelUp(payload)
	local lines = {}
	if payload.cash and payload.cash > 0 then table.insert(lines, "💰 " .. T("progress.rewardCash", { cash = Localize.money(payload.cash) })) end
	for _, id in payload.menus or {} do
		if Menu.Items[id] then table.insert(lines, "🍞 " .. T("progress.rewardMenu", { menu = T(Menu.Items[id].nameKey) })) end
	end
	if payload.feature then table.insert(lines, "🔓 " .. T("progress.rewardFeature", { feature = T("feature." .. payload.feature) })) end
	celebrate({
		title = T("progress.levelUpTitle", { level = payload.level }),
		art = "fx_level_up",
		artBody = T("progress.level", { level = payload.level }) .. (#lines > 0 and "\n" .. table.concat(lines, "\n") or ""),
		body = table.concat(lines, "\n"),
		button = T("progress.goalsTitle"),
		buttonArt = "fx_next_goal",
		action = function() toggleGoals(true) end,
		autoClose = 6,
	})
	Kit.pop(refs.badge, 1.25)
end

----------------------------------------------------------------------------- 운영 패널 (주방 밖)

local orderCount = 0
function ProgressHUD.setOrderCount(count)
	orderCount = count
	if refs.ops then ProgressHUD.refreshOps() end
end

local function nearShopKitchen(): boolean
	local truckId = player:GetAttribute("TruckId")
	local trucks = workspace:FindFirstChild("Trucks")
	local shop = trucks and truckId and trucks:FindFirstChild("Shop_" .. truckId)
	local spot = shop and shop:FindFirstChild("CookSpot")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return spot ~= nil and root ~= nil and (root.Position - spot.Position).Magnitude <= World.ShopEnterRange - 2
end
ProgressHUD.nearShopKitchen = nearShopKitchen

function ProgressHUD.refreshOps()
	local inKitchen = player:GetAttribute("InKitchen") == true
	local open = player:GetAttribute("StoreOpen") == true
	local staffOn = player:GetAttribute("StaffOnDuty") == true
	local show = not inKitchen and player:GetAttribute("TruckId") ~= nil and (open or staffOn)
	refs.ops.Visible = show
	if not show then return end
	refs.opsTitle.Text = T("ops.title")
	local parts = { "🧾 " .. T("ops.orders", { count = orderCount }), "💰 " .. T("ops.sales", { sales = Localize.money(player:GetAttribute("ShiftSales") or 0) }) }
	if staffOn then
		local paidUntil = player:GetAttribute("StaffPaidUntil")
		local left = paidUntil and math.max(0, math.ceil((paidUntil - workspace:GetServerTimeNow()) / 60))
		table.insert(parts, "👥 " .. (left and T("staff.timeLeft", { minutes = left }) or T("staff.title")))
	end
	refs.opsLine.Text = table.concat(parts, "   ")
	local dirty = player:GetAttribute("DirtyTables") or 0
	local isShop = player:GetAttribute("VenueType") == "Shop"
	refs.opsClean.Visible = isShop and dirty > 0
	local cleaning = player:GetAttribute("OpsCleaning") == true
	Kit.setEnabled(refs.opsClean, not cleaning, cleaning and T("ops.cleaning") or (T("ops.cleanAll") .. " · " .. dirty))
	refs.opsAway.Visible = player:GetAttribute("OwnerAway") == true
	refs.opsAway.Text = "💤 " .. T("ops.away")
end

----------------------------------------------------------------------------- 생성

function ProgressHUD.mount(safe: Frame, gui: ScreenGui, options)
	refs.mobile = options.mobile
	refs.showProgression = options.showProgression

	-- 레벨 배지
	local badge = Instance.new("TextButton")
	badge.Name = "LevelBadge"
	badge.Text = ""
	badge.AutoButtonColor = false
	badge.Size = UDim2.fromOffset(refs.mobile and 132 or 168, 28)
	badge.BackgroundColor3 = Theme.Color.Surface
	badge.BackgroundTransparency = 0.05
	badge.Parent = safe
	Kit.corner(badge, Theme.Radius.Pill)
	Kit.stroke(badge)
	Kit.press(badge)
	refs.badge = badge
	local levelText = Kit.label(badge, { text = "Lv.1", size = 14, color = Theme.Color.TextStrong })
	levelText.Position = UDim2.new(0, 10, 0.5, 0)
	levelText.AnchorPoint = Vector2.new(0, 0.5)
	refs.levelText = levelText
	refs.xpBar = Kit.progress(badge, { size = UDim2.new(1, refs.mobile and -110 or -122, 0, 6),
		position = UDim2.new(0, 50, 0.5, -3), color = Theme.Color.Primary })
	local repText = Kit.label(badge, { text = "★3.5", size = 13, color = Theme.Color.TextMuted })
	local ratingArt = UIImage.new(repText, "fx_rating", { anchor = Vector2.new(1, 0.5),
		position = UDim2.new(0, -3, 0.5, 0), size = UDim2.fromOffset(22, 14) })
	refs.ratingArt = ratingArt
	repText.AnchorPoint = Vector2.new(1, 0.5)
	repText.Position = UDim2.new(1, -10, 0.5, 0)
	refs.repText = repText
	badge.Activated:Connect(function() toggleGoals() end)
	refs.xpFloat = Kit.label(safe, { text = "", size = 14, color = Theme.Color.SuccessText })
	UIImage.new(refs.xpFloat, "fx_xp", { name = "XpArt", position = UDim2.new(1, 4, 0, 0), size = UDim2.fromOffset(42, 18) })
	refs.xpFloat.Visible = false

	-- 다음 목표 시트
	local sheet = Instance.new("Frame")
	sheet.Name = "GoalsSheet"
	sheet.BackgroundTransparency = 1
	sheet.Size = UDim2.fromOffset(refs.mobile and 260 or 320, 0)
	sheet.AutomaticSize = Enum.AutomaticSize.Y
	sheet.Visible = false
	sheet.ZIndex = Theme.Z.Floating
	sheet.Parent = safe
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Theme.Color.SurfaceAlt
	card.Parent = sheet
	Kit.corner(card, Theme.Radius.Large)
	Kit.stroke(card, 0.45)
	Kit.pad(card, 12, 10)
	Kit.list(card, Enum.FillDirection.Vertical, 8)
	refs.goalTitle = Kit.label(card, { text = "", size = Theme.text(Theme.Text.Title, refs.mobile), color = Theme.Color.TextStrong, order = 1 })
	local goalList = Instance.new("Frame")
	goalList.Name = "Goals"
	goalList.BackgroundTransparency = 1
	goalList.Size = UDim2.fromScale(1, 0)
	goalList.AutomaticSize = Enum.AutomaticSize.Y
	goalList.LayoutOrder = 2
	goalList.Parent = card
	Kit.list(goalList, Enum.FillDirection.Vertical, 6)
	local closeGoals = Kit.button(card, { text = T("ui.close"), variant = "secondary", order = 3, size = UDim2.new(1, 0, 0, Theme.Touch.Min) })
	closeGoals.Activated:Connect(function() toggleGoals(false) end)
	refs.sheet, refs.sheetCard, refs.goalList = sheet, card, goalList

	-- 축하 카드 (레벨업·첫 판매)
	local celeb = Instance.new("Frame")
	celeb.Name = "Celebration"
	celeb.BackgroundTransparency = 1
	celeb.AnchorPoint = Vector2.new(0.5, 0.5)
	celeb.Position = UDim2.fromScale(0.5, 0.42)
	celeb.Size = UDim2.new(1, -32, 0, 0)
	celeb.AutomaticSize = Enum.AutomaticSize.Y
	celeb.Visible = false
	celeb.ZIndex = Theme.Z.Celebration
	celeb.Parent = gui
	local celebLimit = Instance.new("UISizeConstraint")
	celebLimit.MaxSize = Vector2.new(400, 420)
	celebLimit.Parent = celeb
	local celebCard = Instance.new("Frame")
	celebCard.Name = "Card"
	celebCard.Size = UDim2.fromScale(1, 0)
	celebCard.AutomaticSize = Enum.AutomaticSize.Y
	celebCard.BackgroundColor3 = Theme.Color.SurfaceAlt
	celebCard.ClipsDescendants = true
	celebCard.ZIndex = Theme.Z.Celebration
	celebCard.Parent = celeb
	Kit.corner(celebCard, Theme.Radius.XLarge)
	Kit.stroke(celebCard, 0.1, Theme.Color.PrimaryDeep, 3)
	Kit.pad(celebCard, 18, 16)
	Kit.list(celebCard, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)
	local star = Kit.label(celebCard, { text = "🎉", size = 40, order = 1 })
	star.ZIndex = Theme.Z.Celebration
	local celebTitle = Kit.label(celebCard, { size = Theme.text(Theme.Text.Headline, refs.mobile), color = Theme.Color.TextStrong, order = 2,
		width = UDim.new(1, 0), height = 34, alignX = Enum.TextXAlignment.Center })
	celebTitle.TextScaled = true
	Instance.new("UITextSizeConstraint", celebTitle).MaxTextSize = Theme.text(Theme.Text.Headline, refs.mobile)
	celebTitle.ZIndex = Theme.Z.Celebration
	local celebBody = Kit.label(celebCard, { font = Theme.Font.Body, size = Theme.text(Theme.Text.Body, refs.mobile), wrap = true,
		width = UDim.new(1, 0), order = 3, alignX = Enum.TextXAlignment.Center })
	celebBody.ZIndex = Theme.Z.Celebration
	local celebButton = Kit.button(celebCard, { variant = "primary", order = 4, size = UDim2.fromOffset(200, Theme.Touch.Min), radius = Theme.Radius.Pill })
	celebButton.ZIndex = Theme.Z.Celebration
	local celebClose = Kit.button(celebCard, { variant = "ghost", order = 5, size = UDim2.fromOffset(200, 36), text = T("ui.close") })
	celebClose.ZIndex = Theme.Z.Celebration
	refs.celeb, refs.celebCard, refs.celebStar = celeb, celebCard, star
	refs.celebTitle, refs.celebBody, refs.celebButton = celebTitle, celebBody, celebButton
	local function finish(runAction)
		local action = refs.celebAction
		Kit.close(celeb, celebCard, function()
			celebrating = false
			if runAction and action then action() end
			nextCelebration()
		end)
	end
	celebButton.Activated:Connect(function() finish(true) end)
	celebClose.Activated:Connect(function() finish(false) end)

	-- 운영 패널
	local ops = Instance.new("Frame")
	ops.Name = "OpsPanel"
	ops.AutomaticSize = Enum.AutomaticSize.XY
	ops.Size = UDim2.fromOffset(0, 0)
	ops.BackgroundColor3 = Theme.Color.Surface
	ops.BackgroundTransparency = 0.04
	ops.Visible = false
	ops.Parent = safe
	Kit.corner(ops, Theme.Radius.Large)
	Kit.stroke(ops, 0.6)
	Kit.pad(ops, 10, 8)
	Kit.list(ops, Enum.FillDirection.Vertical, 6)
	refs.opsTitle = Kit.label(ops, { size = 15, color = Theme.Color.TextStrong, order = 1 })
	refs.opsLine = Kit.label(ops, { size = 13, font = Theme.Font.Body, order = 2 })
	refs.opsAway = Kit.label(ops, { size = 12, font = Theme.Font.Body, color = Theme.Color.DangerText, order = 3 })
	refs.opsClean = Kit.button(ops, { variant = "primary", order = 4, size = UDim2.fromOffset(170, 40), textSize = 14 })
	refs.opsClean.Activated:Connect(function() Net.get("Ops"):FireServer("cleanAll") end)
	refs.ops = ops

	for _, attr in { "Level", "LevelXp", "LevelXpNext", "Reputation", "Language" } do
		player:GetAttributeChangedSignal(attr):Connect(function()
			refreshBadge()
			if refs.sheet.Visible then renderGoals() end
		end)
	end
	local lastXp = player:GetAttribute("LevelXp")
	local lastLevel = player:GetAttribute("Level")
	player:GetAttributeChangedSignal("LevelXp"):Connect(function()
		local xp, lv = player:GetAttribute("LevelXp") or 0, player:GetAttribute("Level") or 1
		local gained = lastXp and lastLevel == lv and xp - lastXp or 0
		lastXp, lastLevel = xp, lv
		if gained > 0 then
			-- 판매 직후 배지 옆에 "+16 XP"를 잠깐 띄운다
			local float = refs.xpFloat
			local art = float:FindFirstChild("XpArt")
			local shown = art ~= nil and UIImage.korean()
			if art then art.Visible = shown end
			float.Text = shown and ("+" .. gained) or T("progress.saleXp", { xp = gained })
			-- 배지는 상단 통합 바(다른 화면 층)에 있으므로 화면 좌표로 바로 아래에 띄운다
			local origin = safe.AbsolutePosition
			float.Position = UDim2.fromOffset(badge.AbsolutePosition.X - origin.X + 40,
				math.max(0, badge.AbsolutePosition.Y + badge.AbsoluteSize.Y + 4 - origin.Y))
			float.Visible = true
			float.TextTransparency = 0
			Kit.pop(float, 1.3)
			local token = (float:GetAttribute("Token") or 0) + 1
			float:SetAttribute("Token", token)
			task.delay(1.4, function()
				if float:GetAttribute("Token") == token then float.Visible = false end
			end)
		end
	end)
	local goalAttrs = { "Cash" }
	for _, id in Equipment.Order do table.insert(goalAttrs, "Equipment" .. id) end
	for _, attr in goalAttrs do
		player:GetAttributeChangedSignal(attr):Connect(function()
			if refs.sheet.Visible then renderGoals() end
		end)
	end
	for _, attr in { "InKitchen", "StoreOpen", "StaffOnDuty", "StaffPaidUntil", "ShiftSales", "DirtyTables", "OpsCleaning", "OwnerAway", "VenueType", "TruckId", "Language" } do
		player:GetAttributeChangedSignal(attr):Connect(ProgressHUD.refreshOps)
	end
	task.spawn(function()
		while true do
			task.wait(15)
			ProgressHUD.refreshOps() -- 직원 남은 시간 갱신
		end
	end)

	Net.get("Progress").OnClientEvent:Connect(function(kind, payload)
		if kind == "levelUp" and type(payload) == "table" then onLevelUp(payload) end
	end)
	-- 첫 판매 축하 (튜토리얼 완료 순간)
	local wasDone = player:GetAttribute("TutorialDone")
	player:GetAttributeChangedSignal("TutorialDone"):Connect(function()
		local done = player:GetAttribute("TutorialDone")
		if wasDone == false and done == true and player:GetAttribute("TutorialSkipped") ~= true then
			-- 첫 판매 → 주문서 펼치기 안내 → 자유 플레이 안내 순서로 보여 주고 튜토리얼을 끝낸다
			celebrate({
				party = true,
				art = "fx_first_sale",
				title = T("tutorial.firstSaleTitle"),
				body = T("tutorial.firstSaleBody"),
				button = T("welcome.next"),
			})
			celebrate({
				art = "tut_expand_recipe",
				title = T("tutorial.expandTitle"),
				body = T("tutorial.expandBody"),
				artBody = "",
				button = T("welcome.next"),
			})
			celebrate({
				party = true,
				art = "tut_free_play",
				title = T("tutorial.freePlayTitle"),
				body = T("tutorial.freePlayBody"),
				button = T("tutorial.freePlayButton"),
			})
		end
		wasDone = done
	end)

	refreshBadge()
	ProgressHUD.refreshOps()
	return badge, ops, sheet
end

-- 보유금 배지 아래에 레벨 배지·운영 패널·목표 시트를 차례로 놓는다 (HUD 배치 계산에서 호출)
-- fromRight: 레벨 배지가 상단 통합 바에 들어가 있을 때. 시트·운영 패널을 Safe 오른쪽 위(x는 오른쪽 끝 기준)에 둔다.
function ProgressHUD.layout(x: number, y: number, fromRight: boolean?)
	if not refs.badge then return end
	if fromRight then
		for _, panel in { refs.sheet, refs.ops } do
			panel.AnchorPoint = Vector2.new(1, 0)
			panel.Position = UDim2.new(1, x, 0, y)
		end
		return
	end
	refs.badge.Position = UDim2.fromOffset(x, y)
	refs.sheet.Position = UDim2.fromOffset(x, y + 34)
	refs.ops.Position = UDim2.fromOffset(x, y + 34)
end

return ProgressHUD
