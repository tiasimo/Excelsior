package it.tiasimo.excelsior

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Attiva una delle icone (activity-alias) e spegne le altre: l'icona segue il tema evento. */
class MainActivity : FlutterActivity() {
    private val icons = mapOf(
        "classico" to "IconClassico",
        "doomsday" to "IconDoomsday",
        "brandnewday" to "IconBrandNewDay",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "excelsior/icona").setMethodCallHandler { call, result ->
            when (call.method) {
                "imposta" -> {
                    val wanted = icons[call.arguments as? String] ?: "IconClassico"
                    try {
                        for (alias in icons.values) {
                            val state = if (alias == wanted) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                            packageManager.setComponentEnabledSetting(
                                ComponentName(packageName, "$packageName.$alias"), state, PackageManager.DONT_KILL_APP
                            )
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("icona", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
