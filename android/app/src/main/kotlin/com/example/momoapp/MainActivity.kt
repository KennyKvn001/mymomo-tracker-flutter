package com.example.momoapp

import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val PAY_CHANNEL = "com.example.momoapp/pay"
    private val TAG = "SMSReader"
    private val PICK_CONTACT_REQUEST = 4242

    // Only USSD shapes like *182*1*1*0788123456*1000# may be dialled.
    private val USSD_CODE = Regex("^\\*[0-9*]+#$")

    private var pendingContactPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MomoSms.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSmsMessages" -> {
                    try {
                        result.success(MomoSms.readInbox(this))
                    } catch (e: Exception) {
                        Log.e(TAG, "Error reading SMS", e)
                        result.error("SMS_READ_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PAY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickContact" -> pickContact(result)
                "dialUssd" -> dialUssd(call.argument<String>("code"), result)
                else -> result.notImplemented()
            }
        }
    }

    // The system picker grants read access to the picked row only, so the
    // app needs no READ_CONTACTS permission.
    private fun pickContact(result: MethodChannel.Result) {
        if (pendingContactPick != null) {
            result.error("BUSY", "The contact picker is already open", null)
            return
        }
        pendingContactPick = result
        startActivityForResult(
            Intent(Intent.ACTION_PICK, Phone.CONTENT_URI),
            PICK_CONTACT_REQUEST
        )
    }

    @Deprecated("Flutter's FlutterActivity still routes results here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_CONTACT_REQUEST) return
        val result = pendingContactPick ?: return
        pendingContactPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        contentResolver.query(
            uri,
            arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER),
            null,
            null,
            null
        )?.use {
            if (it.moveToFirst()) {
                result.success(mapOf("name" to it.getString(0), "phone" to it.getString(1)))
                return
            }
        }
        result.success(null)
    }

    private fun dialUssd(code: String?, result: MethodChannel.Result) {
        if (code == null || !USSD_CODE.matches(code)) {
            result.error("BAD_CODE", "Not a USSD code", null)
            return
        }
        try {
            // "#" must be encoded, or the dialler drops everything after it.
            startActivity(Intent(Intent.ACTION_CALL, Uri.parse("tel:" + Uri.encode(code))))
            result.success(null)
        } catch (e: SecurityException) {
            result.error("NO_CALL_PERMISSION", e.message, null)
        }
    }
}
