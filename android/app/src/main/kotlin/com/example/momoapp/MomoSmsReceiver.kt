package com.example.momoapp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Runs the app's Dart code for each MoMo SMS, even when the app is closed, so
 * the notification uses the same parsing and budget rules as the app.
 */
class MomoSmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        // A long SMS arrives in several parts from the same sender.
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            ?.filter { MomoSms.isMomoSender(it.originatingAddress) }
            .orEmpty()
        if (parts.isEmpty()) return
        val message = JSONObject()
            .put("address", parts[0].originatingAddress)
            .put("body", parts.joinToString("") { it.messageBody.orEmpty() })
            .put("date", parts[0].timestampMillis)

        val pending = goAsync()
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationCompleteAsync(app, null, main) {
            val engine = FlutterEngine(app)
            var finished = false
            val finish = Runnable {
                if (!finished) {
                    finished = true
                    engine.destroy()
                    pending.finish()
                }
            }
            MethodChannel(engine.dartExecutor.binaryMessenger, MomoSms.CHANNEL)
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getSmsMessages" -> result.success(MomoSms.readInbox(app))
                        "done" -> {
                            result.success(null)
                            // Not destroyed inside its own message handler.
                            main.post(finish)
                        }
                        else -> result.notImplemented()
                    }
                }
            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "momoSmsArrived"),
                listOf(message.toString())
            )
            // Android stops a receiver after about 10 seconds.
            main.postDelayed(finish, TIME_LIMIT_MS)
        }
    }

    private companion object {
        const val TIME_LIMIT_MS = 9_000L
    }
}
