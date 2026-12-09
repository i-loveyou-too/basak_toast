--!nonstrict
-- 손님 머리 위 작은 말풍선에 주문한 완성 토스트를 그린다.
-- 서버(CustomerService)가 손님 모델에 OrderMenu 속성을 주문~대기 동안 달아 둔다.
-- 이미지가 있는 메뉴는 토스트 그림, 없는 메뉴는 작은 3D 미리보기. 반응(😋 등)은 서버 글자를 그대로 쓴다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Menu = require(Shared.Recipes.Menu)
local Cooking = require(Shared.Config.Cooking)
local ItemVisuals = require(Shared.Visuals.ItemVisuals)
local UIImage = require(script.Parent.Parent.UI.UIImage)

local Controller = {}
local BUBBLE = UDim2.fromOffset(64, 56)
local REACTION = UDim2.fromOffset(46, 40)

local function preview(parent, menuId)
	local menu = Menu.Items[menuId]
	if not menu then return end
	local view = Instance.new("ViewportFrame")
	view.Name = "Food"
	view.BackgroundTransparency = 1
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	view.Position = UDim2.fromScale(0.5, 0.45)
	view.Size = UDim2.fromScale(0.78, 0.78)
	view.Ambient = Color3.fromRGB(110, 102, 96)
	view.LightColor = Color3.fromRGB(196, 188, 178)
	view.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = view
	local y = 0
	for _, layer in menu.layers do
		local kind = type(layer) == "table" and layer.kind or layer
		local food = ItemVisuals.build(kind)
		food.Parent = world
		food:PivotTo(CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad(28), 0))
		y += Cooking.LayerHeight[kind] or 0.12
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(2.2, y / 2 + 2.4, 3.6), Vector3.new(0, y / 2, 0))
	camera.Parent = view
	view.CurrentCamera = camera
end

local function attach(bubble: BillboardGui)
	local model = bubble:FindFirstAncestorOfClass("Model")
	local frame = bubble:FindFirstChild("Frame")
	local text = frame and frame:FindFirstChild("Text")
	if not model or not frame or not text then return end

	local back = UIImage.new(bubble, "panel_speech_bubble", { name = "BubbleArt" })
	if back then
		back.ScaleType = Enum.ScaleType.Stretch
		back.Visible = false
	end
	local holder = Instance.new("Frame")
	holder.Name = "OrderFood"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 1, -8)
	holder.Visible = false
	holder.ZIndex = 2
	holder.Parent = bubble

	local function refresh()
		local menuId = model:GetAttribute("OrderMenu")
		local showFood = menuId ~= nil and Menu.Items[menuId] ~= nil
		if showFood and holder:GetAttribute("Menu") ~= menuId then
			holder:ClearAllChildren()
			holder:SetAttribute("Menu", menuId)
			local art = UIImage.new(holder, UIImage.Food[menuId] or "", { name = "Food",
				anchor = Vector2.new(0.5, 0.5), position = UDim2.fromScale(0.5, 0.48), size = UDim2.fromScale(0.74, 0.8) })
			if not art then preview(holder, menuId) end
		end
		holder.Visible = showFood
		-- 음식 말풍선: 말풍선 그림 위에 토스트. 반응: 기존 작은 글자 말풍선.
		frame.Visible = not (showFood and back ~= nil)
		text.Visible = not showFood
		if back then back.Visible = showFood end
		bubble.Size = showFood and BUBBLE or REACTION
		if showFood then bubble.Enabled = true end
	end
	model:GetAttributeChangedSignal("OrderMenu"):Connect(refresh)
	refresh()
end

function Controller.init()
	local function consider(object)
		if object:IsA("BillboardGui") and object.Name == "Bubble" then
			task.defer(attach, object)
		end
	end
	for _, object in workspace:GetDescendants() do consider(object) end
	workspace.DescendantAdded:Connect(consider)
end

return Controller
