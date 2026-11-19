# Play store listing text for Android 1.1.0 (accessibility-service model). Printed as JSON for the console script.
import json
L = {
"en-US": {
"short": "Dims the screen the moment a chosen app opens. Leave it to get it back.",
"full": """Open a chosen app and the screen dims right away. Leave it and your own brightness comes back.

HOW IT WORKS
Choose the apps to dim (for example, short-video or social apps) and the brightness to use inside them (1–100%, default 15%). Opening a chosen app from its icon, a notification, or Recents dims the screen within a fraction of a second. Leaving it restores your brightness. If the screen is already darker, MolReel leaves it as it is. Move the brightness slider inside a chosen app and MolReel leaves the screen to you until you leave.

ONE PERMISSION: ACCESSIBILITY SERVICE
MolReel uses the Android AccessibilityService API for one purpose: to know which app is on screen, so it can dim the moment a chosen app opens and restore brightness when you leave. It receives only window-change events (which app is in front). It does not read screen content, what you type, messages, or notifications, and it does not perform actions for you. This information is used on the device at that moment and discarded; it is never stored, sent, or shared. The app explains this and asks for your consent before you turn the service on, and does nothing without it. You can turn it off anytime in Settings › Accessibility.

YOUR BRIGHTNESS STAYS YOURS
MolReel never changes your brightness setting or adaptive brightness. It asks Android for a lower brightness only while a chosen app is on screen, so turning the service off or uninstalling restores everything at once.

FREE AND LOCAL
No ads, subscriptions, account, analytics, or internet permission. Your chosen apps and brightness stay on the device.

MolReel does not detect video playback, disable HDR, or promise health benefits. It is independent and not affiliated with any app you choose. Available in 17 languages. Requires Android 10 or later. Support: studio@cdjstudio.xyz"""},
"ko-KR": {
"short": "고른 앱을 여는 순간 바로 어둡게. 나가면 원래 밝기로 돌아와요.",
"full": """고른 앱을 여는 순간 화면이 바로 어두워지고, 나가면 원래 밝기로 돌아와요.

이렇게 동작해요
어둡게 할 앱(예: 짧은 영상·SNS 앱)과 그 안에서 쓸 밝기(1–100%, 기본 15%)를 골라요. 아이콘·알림·최근 앱 어디서 열든 1초도 안 돼 어두워지고, 나가면 원래 밝기로 돌아와요. 화면이 이미 더 어두우면 그대로 둬요. 고른 앱 안에서 밝기 막대를 움직이면 그 앱에서 나갈 때까지 그대로 둬요.

필요한 권한은 하나: 접근성 서비스
MolReel은 Android 접근성 서비스(AccessibilityService) API를 한 가지 목적에만 써요. 지금 화면에 어떤 앱이 열려 있는지 알아, 고른 앱을 여는 순간 어둡게 하고 나가면 되돌리기 위해서예요. 받는 정보는 화면 전환 이벤트(앞에 있는 앱)뿐이며, 화면 내용·입력한 글·메시지·알림은 읽지 않고 사용자를 대신해 조작하지도 않아요. 이 정보는 기기 안에서 그때그때 쓰고 버리며 저장·전송·공유하지 않아요. 켜기 전에 앱 안에서 이 내용을 알리고 동의를 받으며, 동의 없이는 동작하지 않아요. 설정 › 접근성에서 언제든 끌 수 있어요.

내 밝기 설정은 그대로
밝기 설정과 자동 밝기는 바꾸지 않아요. 고른 앱이 화면에 있을 때만 더 낮은 밝기를 요청하므로, 서비스를 끄거나 앱을 지우면 바로 원래대로예요.

무료, 기기 안에서만
광고·구독·계정·분석 도구·인터넷 권한이 없어요. 고른 앱과 밝기는 기기에만 저장돼요.

영상 재생을 감지하거나 HDR을 끄지 않으며 건강 효과를 약속하지 않아요. 고른 앱과 제휴하지 않은 독립 앱이에요. 17개 언어 지원, Android 10 이상. 문의: studio@cdjstudio.xyz"""},
}
if __name__ == "__main__":
    for k, v in L.items():
        assert len(v["short"]) <= 80 and len(v["full"]) <= 4000, (k, len(v["short"]), len(v["full"]))
    print(json.dumps(L, ensure_ascii=False))
