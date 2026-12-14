package app.sayitapp.fidelio

import android.app.Activity
import android.app.AppOpsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Background start on Xiaomi phones (MIUI / HyperOS), taken from Appunta.
 *
 * The birthday SMS bot runs from an alarm with the app closed, but on Xiaomi
 * the system does not start a swiped-away app for it unless "Autostart" is
 * allowed. It is denied by default and Android has no standard request for
 * it, so the user is sent to the MIUI screen.
 */
object BackgroundStart {

    // Internal MIUI AppOps operation for "Autostart" (not public).
    private const val OP_MIUI_AUTOSTART = 10008

    const val ALLOWED = "allowed"
    const val DENIED = "denied"
    const val UNKNOWN = "unknown"
    const val NOT_APPLICABLE = "notApplicable"

    fun isXiaomi(manufacturer: String = Build.MANUFACTURER): Boolean =
        manufacturer.lowercase() in setOf("xiaomi", "redmi", "poco")

    /** "Autostart" state: allowed / denied / unknown, or notApplicable outside Xiaomi. */
    fun autostartState(context: Context): String {
        if (!isXiaomi()) return NOT_APPLICABLE
        return try {
            val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val method = AppOpsManager::class.java.getMethod(
                "checkOpNoThrow", Int::class.javaPrimitiveType,
                Int::class.javaPrimitiveType, String::class.java,
            )
            val mode = method.invoke(
                ops, OP_MIUI_AUTOSTART, context.applicationInfo.uid, context.packageName,
            ) as Int
            if (mode == AppOpsManager.MODE_ALLOWED) ALLOWED else DENIED
        } catch (_: Exception) {
            UNKNOWN
        }
    }

    /** Opens the "Autostart" screen; if missing, the app's page in Settings. */
    fun openAutostartSettings(activity: Activity): Boolean {
        val candidates = listOf(
            Intent().setComponent(ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            )),
            Intent("miui.intent.action.APP_PERM_EDITOR")
                .setClassName("com.miui.securitycenter",
                    "com.miui.permcenter.permissions.PermissionsEditorActivity")
                .putExtra("extra_pkgname", activity.packageName),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", activity.packageName, null)),
        )
        for (intent in candidates) {
            try {
                activity.startActivity(intent)
                return true
            } catch (_: Exception) {
                // This screen does not exist on this version — try the next one.
            }
        }
        return false
    }
}
