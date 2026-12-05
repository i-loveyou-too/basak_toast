--!nonstrict
-- 효과음 ID 테이블.
-- 빈 문자열이면 재생하지 않는다. 직접 녹음/제작했거나 라이선스가 확인된 사운드만
-- Roblox에 업로드한 뒤 "rbxassetid://<id>" 형태로 채워 넣는다.
-- 레퍼런스 영상의 오디오를 추출해서 사용하지 않는다. (GDD 19장)

local Audio = {
	Volume = {
		Default = 0.6,
		Ambient = 0.35,
		Music = 0.22,
		Sizzle = 0.16,
		Burnt = 0.18,
	},

	Sfx = {
		Pick = "rbxassetid://133240825703908", -- 재료 집기
		Place = "rbxassetid://122186242051782", -- 내려놓기
		Butter = "rbxassetid://133431813882174", -- 버터 녹는 소리
		Sizzle = "rbxassetid://85677403517631", -- 부드러운 철판 지글음 (기존 저음 충격음 교체)
		Flip = "rbxassetid://104352303909718", -- 뒤집개 + 철판
		Pour = "rbxassetid://136317476936715", -- 계란물 붓기
		Lift = "rbxassetid://78355607353750", -- 계란 틀 들어 올리기
		Ding = "rbxassetid://115557980882681", -- 완벽한 굽기 알림
		Warning = "rbxassetid://114352263937529", -- 타기 전 두 번 울리는 경고
		Burnt = "rbxassetid://93591863430163", -- 탐
		Stack = "rbxassetid://137506242760818", -- 조리대에 쌓기
		Sauce = "rbxassetid://80777850969874", -- 소스
		Wrap = "rbxassetid://107758208193408", -- 포장지
		Trash = "rbxassetid://75372346700385",
		Order = "rbxassetid://94050818786116", -- 주문 알림
		Cash = "rbxassetid://78363975694513", -- 결제
		UIClick = "rbxassetid://135206599664370",
	},

	Ambient = {
		Birds = "",
		Wind = "",
		Music = "rbxassetid://113766801455382", -- 자체 제작 8마디 루프
	},
}

return Audio
