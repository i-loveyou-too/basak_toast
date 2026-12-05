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
	},

	Sfx = {
		Pick = "", -- 재료 집기
		Place = "", -- 내려놓기
		Butter = "", -- 버터 녹는 소리
		Sizzle = "", -- 철판에 올릴 때
		Flip = "", -- 뒤집개 + 철판
		Pour = "", -- 계란물 붓기
		Lift = "", -- 계란 틀 들어 올리기
		Ding = "", -- 완벽한 굽기 알림
		Warning = "", -- 타기 전 두 번 울리는 경고
		Burnt = "", -- 탐
		Stack = "", -- 조리대에 쌓기
		Sauce = "", -- 소스
		Wrap = "", -- 포장지
		Trash = "",
		Order = "", -- 주문 알림
		Cash = "", -- 결제
		UIClick = "",
	},

	Ambient = {
		Birds = "",
		Wind = "",
		Music = "", -- assets/Audio/BasakKitchenLoop.wav 업로드 후 ID 입력
	},
}

return Audio
