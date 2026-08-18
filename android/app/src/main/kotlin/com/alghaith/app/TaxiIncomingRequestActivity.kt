package com.alghaith.app

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager

/**
 * يُطلَق من FCM عند طلب تكسي جديد — يوقظ الشاشة ويفتح التطبيق على تنبيه الطلب.
 */
class TaxiIncomingRequestActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
        )

        val forward = Intent(this, MainActivity::class.java).apply {
            action = ACTION_TAXI_INCOMING
            intent?.extras?.let { putExtras(it) }
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
        }
        startActivity(forward)
        finish()
    }

    companion object {
        const val ACTION_TAXI_INCOMING = "com.alghaith.app.TAXI_INCOMING"
    }
}
