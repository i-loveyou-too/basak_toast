--!nonstrict
-- 1인칭 상호작용 (GDD 7장, 10.1)
-- PC: 실제 커서 위치 레이캐스트 / 모바일: 터치한 지점 레이캐스트
-- 클라이언트는 대상 Instance만 보내고, 실제 판정은 모두 서버에서 한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalizationService = game:GetService("LocalizationService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Palette = require(Shared.Config.Palette)
local Menu = require(Shared.Recipes.Menu)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)

local player = Players.LocalPlayer
local function locale() return player:GetAttribute("Language") or "ko" end

local InteractionController = {}

local deps
local highlight: Highlight
local current: Instance? = nil
local lastSend = 0

local function T(key, args)
	return Localize.get(locale(), key, args)
end

local function findInteractable(inst: Instance?): Instance?
	while inst and inst ~= workspace do
		if inst:GetAttribute("Interact") then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

local function raycast(ray: Ray): Instance?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { workspace.CurrentCamera }
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(ray.Origin, ray.Direction.Unit * Cooking.RaycastRange, params)
	if not result then
		return nil
	end
	local target = findInteractable(result.Instance)
	if target and target:GetAttribute("TruckId") ~= player:GetAttribute("TruckId") then
		return nil
	end
	return target
end

local function cursorRay(): Ray
	local camera = workspace.CurrentCamera
	local point = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(point.X, point.Y)
end

----------------------------------------------------------------------------- 안내 문구

local SOURCES = { BreadBin = "Bread", HamTray = "Ham", BaconTray = "Bacon", CheeseTray = "Cheese", ButterDish = "Butter" }
local STACKABLE = { Bread = true, Egg = true, Ham = true, Bacon = true, Cheese = true }

local function hintFor(target: Instance): string?
	local kind = target:GetAttribute("Interact")
	local held = player:GetAttribute("Held") or ""
	local empty = held == ""
	if player:GetAttribute("SauceReady") == true then
		if kind == "SauceBottle" then return T("hint.sauceCancel") end
		if kind == "Board" or kind == "HoldingSlot" then
			local occupied = (target:GetAttribute("Count") or 0) > 0 or (kind == "Board" and target:IsA("Model"))
			return occupied and T("hint.sauceHere") or T("notify.sauceNeedsBase")
		end
		return T("notify.sauceChooseBoard")
	end

	if SOURCES[kind] then
		local item = SOURCES[kind]
		if empty then
			return T("hint.take", { item = T("item." .. item) })
		elseif held == item then
			return T("hint.return", { item = T("item." .. item) })
		end
		return T("hint.handsFull")
	elseif kind == "PitcherHome" then
		if held == "EggPitcher" then
			return T("hint.return", { item = T("item.EggPitcher") })
		end
		return empty and T("hint.take", { item = T("item.EggPitcher") }) or T("hint.handsFull")
	elseif kind == "MoldRack" then
		if held == "EggMold" then
			return T("hint.return", { item = T("item.EggMold") })
		end
		return empty and T("hint.takeMold") or T("hint.handsFull")
	elseif kind == "GriddleSlot" then
		if held == "Butter" then
			return T("hint.butter")
		elseif held == "EggMold" then
			return T("hint.placeMold")
		elseif held == "EggPitcher" then
			return target:GetAttribute("HasMold") and T("hint.pour") or T("notify.needMold")
		elseif STACKABLE[held] and held ~= "Cheese" then
			return T("hint.placeOnGriddle")
		end
		return nil
	elseif kind == "HoldingSlot" then
		if (target:GetAttribute("Count") or 0) > 0 then
			if STACKABLE[held] then return T("hint.stack") end
			return target:GetAttribute("Complete") and T("hint.takeToast") or T("hint.undoLayer")
		end
		if empty then
			if target:GetAttribute("StoredKind") == "WrappedToast" then return T("hint.trayTakeReady") end
			return target:GetAttribute("Occupied") and T("hint.trayTake") or T("hint.trayEmpty")
		end
		if held == "WrappedToast" or held == "Toast" then
			return target:GetAttribute("Occupied") and T("notify.trayFull") or T("hint.trayStoreReady")
		end
		if not STACKABLE[held] then return T("notify.trayCookableOnly") end
		return target:GetAttribute("Occupied") and T("notify.trayFull") or T("hint.trayPlace")
	elseif kind == "Item" then
		if target:GetAttribute("OnHoldingTray") then
			return empty and T(target:GetAttribute("Kind") == "WrappedToast" and "hint.trayTakeReady" or "hint.trayTake") or T("hint.handsFull")
		end
		local itemKind = target:GetAttribute("Kind")
		if itemKind == "EggMold" then
			if held == "EggPitcher" then
				return target:GetAttribute("HasEgg") and T("notify.moldFull") or T("hint.pour")
			end
			return T("hint.liftMold") -- 틀은 자동으로 거치대로 돌아가므로 손이 차 있어도 된다
		end
		local down, up = target:GetAttribute("DownState"), target:GetAttribute("UpState")
		local state = (down and up) and T("hint.doneness", { down = T("state." .. down), up = T("state." .. up) }) or ""
		if target:GetAttribute("InMold") then
			if target:GetAttribute("Set") == false then
				return T("hint.liftMold") .. "  ·  " .. T("hint.eggSetting")
			end
			return T("hint.liftMold") .. "  ·  " .. state
		end
		if target:GetAttribute("Flipped") then
			return (empty and T("hint.pickUp") or T("hint.handsFull")) .. "  ·  " .. T(deps.HUD.isMobile() and "hint.flipAgainTouch" or "hint.flipAgain") .. "  ·  " .. state
		end
		return T("hint.flip") .. "  ·  " .. state
	elseif kind == "Board" then
		if STACKABLE[held] then
			return T("hint.stack")
		end
		if empty then
			if target:GetAttribute("Complete") then
				return T("hint.takeToast")
			elseif (target:GetAttribute("Count") or 0) > 0 then
				return T("hint.undoLayer")
			end
		end
		return nil
	elseif kind == "SauceBottle" then
		return T("hint.sauce")
	elseif kind == "WrapStation" then
		return held == "Toast" and T("hint.wrap") or T("hint.needToastFirst")
	elseif kind == "Trash" then
		return not empty and T("hint.trash") or nil
	elseif kind == "Window" then
		return target:GetAttribute("Open") and T("hint.closeWindow") or T("hint.openWindow")
	elseif kind == "StaffHandoff" then
		return T("staff.handoffHint")
	elseif kind == "ShopPickup" then
		return T("shop.usePickup")
	elseif kind == "Customer" then
		local state = target:GetAttribute("State")
		local menuId = target:GetAttribute("MenuId")
		local menuName = menuId and Menu.Items[menuId] and T(Menu.Items[menuId].nameKey) or ""
		if state == "Ordering" then
			return T("hint.takeOrder")
		elseif state == "Waiting" then
			if player:GetAttribute("VenueType") == "Shop" then return T("shop.usePickup") end
			if held == "WrappedToast" then
				return T("hint.serve") .. "  ·  " .. menuName
			end
			return T("hint.waitingFor", { menu = menuName })
		end
		return nil
	end
	return nil
end

----------------------------------------------------------------------------- 입력

local function send(target: Instance?, mode: string?)
	if not target then
		return
	end
	local t = os.clock()
	if t - lastSend < Cooking.InteractCooldown then
		return
	end
	lastSend = t
	Net.get("Interact"):FireServer(target, mode)
	if deps.ViewModel then
		deps.ViewModel.poke()
	end
end

function InteractionController.init(dependencies)
	deps = dependencies

	highlight = Instance.new("Highlight")
	highlight.Name = "BasakHover"
	highlight.FillColor = Palette.ButterYellow
	highlight.FillTransparency = 0.82
	highlight.OutlineColor = Palette.ButterYellow
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = workspace.CurrentCamera

	RunService.RenderStepped:Connect(function()
		if player:GetAttribute("InKitchen") ~= true then
			current = nil
			highlight.Adornee = nil
			deps.HUD.setHint(nil)
			return
		end
		local target = nil
		if player:GetAttribute("RecipeBookOpen") ~= true and player:GetAttribute("CameraSettingsOpen") ~= true and UserInputService.MouseEnabled then
			local point = UserInputService:GetMouseLocation()
			if not deps.HUD.pointerOverUI(point, true) then
				target = raycast(cursorRay())
			end
		end
		current = target
		highlight.Adornee = target
		local sauceHere = player:GetAttribute("SauceReady") == true and target ~= nil
			and (target:GetAttribute("Interact") == "Board" or target:GetAttribute("Interact") == "HoldingSlot")
			and ((target:GetAttribute("Count") or 0) > 0 or target:IsA("Model"))
		highlight.FillColor = sauceHere and Palette.TomatoRed or Palette.ButterYellow
		highlight.OutlineColor = highlight.FillColor
		if highlight.Parent ~= workspace.CurrentCamera then
			highlight.Parent = workspace.CurrentCamera
		end
		deps.HUD.setHint(target and hintFor(target) or (player:GetAttribute("SauceReady") == true and T("notify.sauceChooseBoard") or nil))
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if player:GetAttribute("InKitchen") ~= true then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local point = UserInputService:GetMouseLocation()
			-- Studio/Roblox 기본 입력이 클릭을 processed로 표시할 수 있다.
			-- 실제 UI와 텍스트 입력 여부를 직접 검사해 3D 대상 클릭을 놓치지 않는다.
			if UserInputService:GetFocusedTextBox() or (processed and point.Y < 80) then return end
			if player:GetAttribute("RecipeBookOpen") ~= true and player:GetAttribute("CameraSettingsOpen") ~= true and not deps.HUD.pointerOverUI(point, true) then
				local flip = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
				send(raycast(cursorRay()), flip and "flip" or nil)
			end
		elseif input.KeyCode == Enum.KeyCode.F and not processed and current then
			send(current, "flip")
		end
	end)

	-- 모바일: 터치한 위치의 3D 오브젝트와 상호작용
	UserInputService.TouchTap:Connect(function(positions, processed)
		if processed or player:GetAttribute("InKitchen") ~= true or #positions == 0 then
			return
		end
		local camera = workspace.CurrentCamera
		local p = positions[1]
		if player:GetAttribute("RecipeBookOpen") ~= true and player:GetAttribute("CameraSettingsOpen") ~= true and not deps.HUD.pointerOverUI(p) then
			send(raycast(camera:ScreenPointToRay(p.X, p.Y)))
		end
	end)
	UserInputService.TouchLongPress:Connect(function(positions, state, processed)
		if processed or state ~= Enum.UserInputState.Begin or player:GetAttribute("InKitchen") ~= true or #positions == 0 then return end
		local p = positions[1]
		if not deps.HUD.pointerOverUI(p) then
			send(raycast(workspace.CurrentCamera:ScreenPointToRay(p.X, p.Y)), "flip")
		end
	end)
end

return InteractionController
