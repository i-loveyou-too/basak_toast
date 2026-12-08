--!nonstrict
-- 바삭토스트 UI 디자인 토큰. 모든 HUD·패널·카드는 이 값만 쓴다(직접 색·크기를 정하지 않는다).
-- 원칙 (docs/UX_RENEWAL.md 2장)
--   · 따뜻한 크림 바탕 + 버터 강조 + 브라운 글자. 상태색은 세이지(좋음)·토마토(나쁨)만 쓴다.
--   · 모서리는 둥글게, 터치 대상은 최소 44px, 글자는 3단계 위계(제목·본문·보조)만 쓴다.
--   · 움직임은 짧고 부드럽게(0.12~0.3초). 성공은 통통, 실패는 살짝 흔들림.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Palette = require(ReplicatedStorage:WaitForChild("Shared").Config.Palette)

local hex = Color3.fromHex

local Theme = {}

Theme.Color = {
	-- 면
	Surface = Palette.CreamLight, -- 카드·패널 바탕
	SurfaceAlt = Palette.MilkCream, -- 강조된 카드, 시트
	Sunken = Palette.CreamShade, -- 목록 행, 입력칸, 보조 버튼
	Overlay = hex("3C2D23"), -- 모달 뒤 어둡게
	-- 강조
	Primary = Palette.ButterYellow,
	PrimaryDeep = Palette.ButterDeep,
	-- 글자
	Text = Palette.ToastBrown,
	TextStrong = Palette.BrownDeep,
	TextMuted = Palette.BrownSoft,
	TextOnDark = Palette.CreamLight,
	-- 상태
	Success = Palette.SageGreen,
	SuccessSoft = hex("E3EAD9"),
	SuccessText = hex("5F7A52"),
	Danger = Palette.TomatoRed,
	DangerSoft = hex("F7DCD2"),
	DangerText = hex("B5523A"),
	Warning = hex("F0A85A"),
	Disabled = hex("EDE3D4"),
	DisabledText = hex("B7A898"),
	Guide = hex("7BC67E"), -- 튜토리얼 안내 (호버용 버터색과 구분)
	Stroke = Palette.ToastBrown,
}

Theme.Font = {
	Display = Enum.Font.FredokaOne, -- 제목·숫자·버튼
	Body = Enum.Font.GothamMedium, -- 긴 설명
	Bold = Enum.Font.GothamBold,
}

-- 글자 크기 3단계 + 보조. 모바일은 Theme.text(size, mobile)로 한 단계 줄인다.
Theme.Text = {
	Caption = 12,
	Small = 14,
	Body = 16,
	Title = 20,
	Headline = 24,
	Display = 30,
}
local MOBILE_TEXT = { [30] = 24, [24] = 20, [20] = 17, [16] = 14, [14] = 13, [12] = 12 }

function Theme.text(size: number, mobile: boolean?): number
	return mobile and (MOBILE_TEXT[size] or size) or size
end

Theme.Radius = {
	Small = UDim.new(0, 8),
	Medium = UDim.new(0, 12),
	Large = UDim.new(0, 16),
	XLarge = UDim.new(0, 22),
	Pill = UDim.new(1, 0),
}

Theme.Space = { XS = 4, S = 8, M = 12, L = 16, XL = 24 }

Theme.Touch = {
	Min = 44, -- 최소 터치 영역 (Apple HIG / Material 기준)
	Icon = 34, -- 아이콘 버튼의 보이는 면
	Action = 56, -- 모바일 상황별 행동 버튼
}

Theme.Stroke = { Thin = 1.5, Thick = 2.5, Transparency = 0.55, Subtle = 0.75 }

Theme.Motion = {
	Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Release = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Open = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Close = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Fill = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}

-- 겹침 순서. 같은 ScreenGui(Sibling) 안에서만 의미가 있다.
Theme.Z = {
	Hud = 1,
	Floating = 10, -- 툴팁, 행동 버튼
	Panel = 25, -- 관리 패널, 레시피북
	Modal = 30, -- 은행 등 확인 창
	Celebration = 40, -- 레벨업
	Tip = 45, -- 상황별 첫 이용 안내
}

return Theme
