--!nonstrict
-- 첨부 UI 에셋(PNG)을 화면에 그린다.
-- scripts/build_ui_images.py 가 만든 RGBA 데이터(Shared/Visuals/UIImages)를 EditableImage로 만들어
-- ImageLabel.ImageContent 에 연결한다. 업로드한 asset id 없이 Studio에서 바로 보인다.
-- 이미지 API가 막혀 있거나 메모리가 부족하면 nil을 돌려주고, 화면은 기존 글자·도형 표시를 그대로 쓴다.
-- 공개 경험에서는 Experience Settings → Security → Allow Mesh / Image APIs 를 켜야 한다.

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Images = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Visuals"):WaitForChild("UIImages")

local UIImage = {}
local cache = {}
local failed = {}
local disabled = false

function UIImage.size(id: string): Vector2?
	local module = Images:FindFirstChild(id)
	if not module then return nil end
	local info = require(module)
	return Vector2.new(info.width, info.height)
end

function UIImage.content(id: string)
	if disabled or failed[id] then return nil end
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

-- 메뉴 → 완성 음식 이미지 (이미지가 없는 메뉴는 nil → 3D 미리보기를 쓴다)
UIImage.Food = {
	BasakEgg = "food_egg",
	BasakHamEgg = "food_ham_egg",
	BasakHamCheese = "food_ham_cheese",
}

-- 재료 종류 → 재료 아이콘
UIImage.Ingredient = {
	Bread = "ing_bread_toasted", Egg = "ing_egg_patty", Ham = "ing_ham", Bacon = "ing_bacon",
	Cheese = "ing_cheese", Butter = "ing_butter", Sauce = "ing_sauce_red",
}

return UIImage
