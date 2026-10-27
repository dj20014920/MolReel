package app.reeldim.notify

/**
 * Compatibility component name.
 *
 * Android grants notification-listener access per component, not per app. Keeping the original service class in
 * the manifest preserves that grant across the 1.1.0 update; all behavior lives in [TargetNotificationListener].
 */
class ReelListener : TargetNotificationListener()
