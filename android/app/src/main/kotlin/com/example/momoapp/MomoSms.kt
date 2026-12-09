package com.example.momoapp

import android.content.Context
import android.net.Uri
import android.util.Log

/** MoMo's SMS senders and the inbox read, shared by the app and the SMS listener. */
object MomoSms {
    const val CHANNEL = "com.example.momoapp/sms"
    private const val TAG = "SMSReader"

    // Only the sender is checked here. SmsService decides which bodies are
    // transactions, so that rule lives in one place. Payments made in the
    // MoMo app come from "MoMoApp"; MoKash notices come from "Mokash"/"MoKash".
    fun isMomoSender(address: String?): Boolean = address != null && (
        address.equals("M-Money", ignoreCase = true) ||
            address.equals("MoMoApp", ignoreCase = true) ||
            address.contains("mokash", ignoreCase = true)
        )

    /** Every MoMo SMS in the inbox, newest first. */
    fun readInbox(context: Context): List<Map<String, Any>> {
        val messages = mutableListOf<Map<String, Any>>()
        context.contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("body", "date", "address"),
            null,
            null,
            "date DESC"
        )?.use {
            while (it.moveToNext()) {
                val body = it.getString(0)
                val address = it.getString(2)
                if (body != null && isMomoSender(address)) {
                    messages.add(mapOf("body" to body, "date" to it.getLong(1), "address" to address))
                }
            }
        }
        Log.d(TAG, "Found ${messages.size} M-Money messages")
        return messages
    }
}
