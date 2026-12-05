--!nonstrict
-- 서버 측 간단한 트윈 도우미 (Anchored 모델 이동)

local TweenService = game:GetService("TweenService")

local Anim = {}

-- 모델 피벗을 target까지 트윈한다. 완료될 때까지 yield.
function Anim.pivot(model: Model, target: CFrame, duration: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	if not model.Parent then
		return
	end
	local value = Instance.new("CFrameValue")
	value.Value = model:GetPivot()
	local conn = value.Changed:Connect(function(cf)
		if model.Parent then
			model:PivotTo(cf)
		end
	end)
	local tween = TweenService:Create(
		value,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		{ Value = target }
	)
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	value:Destroy()
	if model.Parent then
		model:PivotTo(target)
	end
end

-- 일직선 걷기 (손님 이동). 진행 방향을 바라보게 한다.
function Anim.walk(model: Model, to: Vector3, speed: number)
	local from = model:GetPivot().Position
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local dist = (to - from).Magnitude
	if dist < 0.05 then
		return
	end
	local look = flat.Magnitude > 0.05 and CFrame.lookAt(from, from + flat) or model:GetPivot()
	model:PivotTo(CFrame.new(from) * look.Rotation)
	Anim.pivot(model, CFrame.new(to) * look.Rotation, dist / speed, Enum.EasingStyle.Linear)
end

function Anim.tween(instance: Instance, duration: number, props, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	tween:Play()
	return tween
end

return Anim
