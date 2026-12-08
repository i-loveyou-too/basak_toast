--!strict
-- 플레이어 설정 (카메라·조작). 서버가 저장하고 클라이언트는 속성으로 읽는다.
-- 허용값 밖의 입력은 기본값으로 바꾼다(리모트 검증).

local Settings = {}

Settings.Sensitivities = { 0.5, 0.75, 1, 1.25, 1.5, 2 }
-- 조리 시점 확대 단계: 1 = 가까이, 2 = 기본, 3 = 넓게(높은 사선 시점)
Settings.ZoomLevels = 3
Settings.Defaults = { sensitivity = 1, invertX = false, invertY = false, zoom = 2 }

function Settings.sanitize(input: any)
	local out = table.clone(Settings.Defaults)
	if type(input) ~= "table" then return out end
	if type(input.sensitivity) == "number" and table.find(Settings.Sensitivities, input.sensitivity) then
		out.sensitivity = input.sensitivity
	end
	if type(input.invertX) == "boolean" then out.invertX = input.invertX end
	if type(input.invertY) == "boolean" then out.invertY = input.invertY end
	if type(input.zoom) == "number" and input.zoom % 1 == 0 and input.zoom >= 1 and input.zoom <= Settings.ZoomLevels then
		out.zoom = input.zoom
	end
	return out
end

return Settings
