# 바삭토스트 자체 제작 오디오

`scripts/generate_audio.py`로 재생성할 수 있는 원본 PCM WAV 18개다. 외부 게임·영상·음원을 샘플링하지 않았다.

- `BasakKitchenLoop.wav`: 8마디 루프 BGM
- `Warning.wav`: 재료가 타기 직전 두 번 울리는 경고
- 나머지 16개: 집기·놓기·철판·버터·뒤집기·계란물·소스·포장·주문·결제 등의 효과음

2026-12-05 Roblox Creator Dashboard에 18개 WAV를 업로드하고, 발급된 ID를 `src/shared/Config/Audio.luau`에 연결했다. 바삭 토스트 체험(10781396785)에 각 오디오의 사용 권한을 추가했다. Studio에서 실제 청음과 볼륨 균형은 아직 확인하지 못했다.
