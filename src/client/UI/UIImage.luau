--!nonstrict
-- 첨부 UI 에셋(PNG)을 화면에 그린다.
-- scripts/build_ui_images.py 가 만든 RGBA 데이터(Shared/Visuals/UIImages)를 EditableImage로 만들어
-- ImageLabel.ImageContent 에 연결한다. 업로드한 asset id 없이 Studio에서 바로 보인다.
-- 이미지 API가 막혀 있거나 메모리가 부족하면 nil을 돌려주고, 화면은 기존 글자·도형 표시를 그대로 쓴다.
-- 공개 경험에서는 Experience Settings → Security → Allow Mesh / Image APIs 를 켜야 한다.

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer

local Images = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Visuals"):WaitForChild("UIImages")

local UIImage = {}
local cache = {}
local failed = {}
local disabled = false

function UIImage.content(id: string)
	if id == "" or disabled or failed[id] then return nil end
	local cached = cache[id]
	if cached then return cached end
	local module = Images:FindFirstChild(id)
	if not module then
		failed[id] = true
		return nil
	end
	local ok, result = pcall(function()
		local info = require(module)
		local size = Vector2.new(info.width, info.height)
		local pixels = EncodingService:Base64Decode(buffer.fromstring((string.gsub(info.data, "%s", ""))))
		local image = AssetService:CreateEditableImage({ Size = size })
		image:WritePixelsBuffer(Vector2.zero, size, pixels)
		return Content.fromObject(image)
	end)
	if not ok then
		failed[id] = true
		local message = tostring(result)
		warn("[Basak UI images] " .. id .. ": " .. message)
		if string.find(string.lower(message), "permission") or string.find(string.lower(message), "not enabled") then
			disabled = true
		end
		return nil
	end
	cache[id] = result
	return result
end

-- 이미지를 붙이고 성공 여부를 돌려준다. 실패하면 label 은 숨긴다.
function UIImage.korean(): boolean
	return string.lower(player:GetAttribute("Language") or "ko"):sub(1, 2) == "ko"
end

function UIImage.apply(label: ImageLabel | ImageButton, id: string?): boolean
	local content = id and UIImage.content(id)
	if content then
		label.ImageContent = content
		label.Visible = true
		return true
	end
	label.Visible = false
	return false
end

-- parent 안에 이미지 하나를 만든다. 실패하면 nil (호출한 쪽이 기존 표시를 유지한다).
function UIImage.new(parent: Instance, id: string, props): ImageLabel?
	props = props or {}
	local label = Instance.new("ImageLabel")
	label.Name = props.name or "Art"
	label.BackgroundTransparency = 1
	label.ScaleType = Enum.ScaleType.Fit
	label.Size = props.size or UDim2.fromScale(1, 1)
	label.AnchorPoint = props.anchor or Vector2.zero
	label.Position = props.position or UDim2.fromScale(0, 0)
	if props.order then label.LayoutOrder = props.order end
	if props.z then label.ZIndex = props.z end
	if not UIImage.apply(label, id) then
		label:Destroy()
		return nil
	end
	label.Parent = parent
	return label
end

-- 글자와 같은 자리를 쓰는 이미지. 원래 글자는 크기 계산과 로드 실패 시의 표시를 위해 유지한다.
function UIImage.setText(gui: TextLabel | TextButton, fallback: string, id: string?, props): boolean
	gui.Text = fallback
	if id and not id:match("^icon_") and not UIImage.korean() then id = nil end
	local art = gui:FindFirstChild("Lettering")
	if id and not art then
		art = Instance.new("ImageLabel")
		art.Name = "Lettering"
		art.BackgroundTransparency = 1
		art.ScaleType = Enum.ScaleType.Fit
		art.Parent = gui
	end
	local shown = art ~= nil and UIImage.apply(art, id)
	if shown then
		props = props or {}
		art.AnchorPoint = props.anchor or Vector2.new(0.5, 0.5)
		art.Position = props.position or UDim2.fromScale(0.5, 0.5)
		art.Size = props.size or UDim2.new(1, -4, 1, -2)
		art.ZIndex = gui.ZIndex + 1
	end
	gui.TextTransparency = shown and 1 or 0
	return shown
end

-- 고정 구매/고용 문구 아래에 실제 가격을 유지한다.
function UIImage.priceButton(button, fallback, id, price)
	local shown = UIImage.setText(button, fallback, id, {
		position = UDim2.fromScale(0.5, 0.33), size = UDim2.new(1, -8, 0.63, -3),
	})
	local caption = button:FindFirstChild("Price")
	if shown and not caption then
		caption = Instance.new("TextLabel")
		caption.Name = "Price"
		caption.BackgroundTransparency = 1
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.fromScale(0.5, 0.96)
		caption.Size = UDim2.new(1, -6, 0, 14)
		caption.Font = Enum.Font.GothamBold
		caption.TextSize = 11
		caption.ZIndex = button.ZIndex + 1
		caption.Parent = button
	end
	if caption then
		caption.Text = price or ""
		caption.TextColor3 = button.TextColor3
		caption.Visible = shown
	end
end

-- 메뉴별 완성 음식, 분해도, 한글 이름은 동일한 메뉴 ID로 선택한다.
UIImage.Food = {
	BasakEgg = "food_egg",
	BasakHamEgg = "food_ham_egg",
	BasakHamCheese = "food_ham_cheese",
}

UIImage.Exploded = {
	BasakEgg = "food_exploded_egg",
	BasakHamEgg = "food_exploded_ham_egg",
	BasakHamCheese = "food_exploded_ham_cheese",
}

UIImage.MenuLabel = {
	BasakEgg = "lbl_basak_egg",
	BasakHamEgg = "lbl_basak_ham_egg",
	BasakHamCheese = "lbl_basak_ham_cheese",
}

UIImage.IngredientLabel = {
	Bread = "ingl_bread_toasted", Egg = "ingl_egg_patty", Ham = "ingl_ham",
	Cheese = "ingl_cheese", Sauce = "ingl_sauce_red",
}

-- 재료 종류 → 재료 아이콘
UIImage.Ingredient = {
	Bread = "ing_bread_toasted", Egg = "ing_egg_patty", Ham = "ing_ham", Bacon = "ing_bacon",
	Cheese = "ing_cheese", Butter = "ing_butter", Sauce = "ing_sauce_red_zigzag",
}

return UIImage
