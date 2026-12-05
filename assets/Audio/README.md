# 바삭토스트 자체 제작 오디오

`scripts/generate_audio.py`로 재생성할 수 있는 원본 PCM WAV 18개다. 외부 게임·영상·음원을 샘플링하지 않았다.

- `BasakKitchenLoop.wav`: 8마디 루프 BGM
- `Warning.wav`: 재료가 타기 직전 두 번 울리는 경고
- 나머지 16개: 집기·놓기·철판·버터·뒤집기·계란물·소스·포장·주문·결제 등의 효과음

Roblox 런타임의 `Sound.SoundId`는 로컬 WAV 경로를 재생하지 못한다. Studio Asset Manager에서 이 파일들을 경험 소유 계정으로 업로드한 후 발급된 ID를 `src/shared/Config/Audio.luau`의 같은 이름 칸에 `rbxassetid://...` 형태로 넣는다. 업로드와 경험 사용 권한이 확인되기 전까지 BGM/효과음은 게임에서 무음이다.
