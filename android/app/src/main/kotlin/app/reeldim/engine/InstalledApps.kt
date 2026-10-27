package app.reeldim.engine

import android.content.Context
import android.content.Intent

/** One launchable app the user can select as a dim target. */
data class InstalledApp(val packageName: String, val label: String)

/**
 * Launcher apps only. The manifest declares a MAIN/LAUNCHER <queries> intent, so this works on Android 11+
 * without QUERY_ALL_PACKAGES and without reading any app data.
 */
object InstalledApps {
    private val koreanNames = mapOf(
        "com.instagram.android" to "인스타그램", "com.instagram.barcelona" to "스레드",
        "com.zhiliaoapp.musically" to "틱톡", "com.ss.android.ugc.trill" to "틱톡",
        "com.twitter.android" to "X (트위터)", "com.facebook.katana" to "페이스북",
        "co.benx.weverse" to "위버스", "com.nhn.android.band" to "밴드",
        "com.kakao.story" to "카카오스토리", "com.pinterest" to "핀터레스트",
        "com.snapchat.android" to "스냅챗", "com.reddit.frontpage" to "레딧",
        "com.kakao.talk" to "카카오톡", "org.telegram.messenger" to "텔레그램",
        "jp.naver.line.android" to "라인", "com.discord" to "디스코드", "com.whatsapp" to "왓츠앱",
        "com.facebook.orca" to "메신저", "com.viber.voip" to "바이버", "org.thoughtcrime.securesms" to "시그널",
    )
    // Ordering only. Selection always comes from the device's actual launchable apps.
    private val popularOrder = listOf(
        "com.instagram.android", "com.instagram.barcelona", "com.zhiliaoapp.musically", "com.ss.android.ugc.trill",
        "com.twitter.android", "com.facebook.katana", "co.benx.weverse", "com.nhn.android.band",
        "com.kakao.story", "com.pinterest", "com.snapchat.android", "com.reddit.frontpage",
        "com.kakao.talk", "org.telegram.messenger", "jp.naver.line.android", "com.discord", "com.whatsapp",
        "com.facebook.orca", "com.viber.voip", "org.thoughtcrime.securesms",
    ).withIndex().associate { it.value to it.index }

    fun launcherApps(context: Context): List<InstalledApp> {
        val manager = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolved = try {
            manager.queryIntentActivities(intent, 0)
        } catch (_: RuntimeException) {
            return emptyList()
        }
        return visible(
            resolved.map {
                val id = it.activityInfo.packageName
                val name = it.loadLabel(manager).toString()
                id to if (context.resources.configuration.locales[0].language == "ko") koreanNames[id] ?: name else name
            },
            context.packageName,
        )
    }

    /** Pure filter so the ordering/dedup rules are host-testable. */
    internal fun visible(entries: List<Pair<String, String>>, ownPackage: String): List<InstalledApp> =
        entries.asSequence()
            .filter { (packageName, label) -> packageName.isNotBlank() && packageName != ownPackage && label.isNotBlank() }
            .map { (packageName, label) -> InstalledApp(packageName, label) }
            .distinctBy { it.packageName }
            .sortedWith(compareBy({ popularOrder[it.packageName] ?: Int.MAX_VALUE }, { it.label.lowercase() }, { it.packageName }))
            .toList()
}
