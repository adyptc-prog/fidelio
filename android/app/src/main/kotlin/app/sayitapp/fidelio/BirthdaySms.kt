package app.sayitapp.fidelio

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SmsManager
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.concurrent.atomic.AtomicInteger

/**
 * Birthday SMS bot: every day at the chosen hour the phone itself texts the
 * customers who have their birthday and agreed to it. Dart keeps the list
 * (with each message already written) up to date through [BirthdaySmsStore];
 * the sending works with the app closed, from an alarm.
 */
object BirthdaySmsStore {
    private const val PREFS = "fidelio_birthday_sms"
    private const val KEY_CONFIG = "config"
    private const val KEY_SENT = "sent"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun saveConfig(context: Context, json: String) {
        prefs(context).edit().putString(KEY_CONFIG, json).commit()
    }

    fun config(context: Context): BirthdaySmsConfig? {
        val raw = prefs(context).getString(KEY_CONFIG, null) ?: return null
        return try {
            val root = JSONObject(raw)
            val list = root.optJSONArray("customers") ?: JSONArray()
            val customers = (0 until list.length()).mapNotNull { index ->
                val item = list.optJSONObject(index) ?: return@mapNotNull null
                BirthdaySmsCustomer(
                    id = item.optString("id"),
                    phone = item.optString("phone"),
                    message = item.optString("message"),
                    month = item.optInt("month"),
                    day = item.optInt("day"),
                )
            }
            BirthdaySmsConfig(
                enabled = root.optBoolean("enabled", false),
                licenseValidUntilMs = if (root.isNull("licenseValidUntil")) {
                    null
                } else {
                    root.optLong("licenseValidUntil")
                },
                hour = root.optInt("hour", 10),
                customers = customers,
            )
        } catch (_: Exception) {
            null
        }
    }

    /** The sent log as JSON: {customerId: {date, status, error}}. */
    fun sentJson(context: Context): String =
        prefs(context).getString(KEY_SENT, null) ?: "{}"

    fun sent(context: Context): Map<String, BirthdaySmsSent> {
        return try {
            val root = JSONObject(sentJson(context))
            root.keys().asSequence().mapNotNull { id ->
                val item = root.optJSONObject(id) ?: return@mapNotNull null
                val date = try {
                    LocalDate.parse(item.optString("date"))
                } catch (_: Exception) {
                    return@mapNotNull null
                }
                id to BirthdaySmsSent(
                    date = date,
                    status = item.optString("status"),
                    error = if (item.isNull("error")) null else item.optString("error"),
                )
            }.toMap()
        } catch (_: Exception) {
            emptyMap()
        }
    }

    @Synchronized
    fun record(context: Context, customerId: String, entry: BirthdaySmsSent) {
        val root = try {
            JSONObject(sentJson(context))
        } catch (_: Exception) {
            JSONObject()
        }
        // One failed segment marks the whole message failed: a later "sent"
        // report for another segment of the same message must not hide it.
        val previous = root.optJSONObject(customerId)
        if (previous != null &&
            previous.optString("date") == entry.date.toString() &&
            previous.optString("status") == BirthdaySmsLogic.STATUS_FAILED &&
            entry.status == BirthdaySmsLogic.STATUS_SENT
        ) {
            return
        }
        root.put(
            customerId,
            JSONObject()
                .put("date", entry.date.toString())
                .put("status", entry.status)
                .put("error", entry.error ?: JSONObject.NULL),
        )
        prefs(context).edit().putString(KEY_SENT, root.toString()).commit()
    }
}

object BirthdaySmsRunner {
    private val lock = Any()

    /**
     * Sends today's due birthday messages (if within the sending hours) and
     * arms the alarm for the next daily run. Safe to call often: a customer
     * is recorded before sending, so nobody gets the message twice.
     */
    fun run(context: Context) {
        val app = context.applicationContext
        synchronized(lock) {
            val config = BirthdaySmsStore.config(app)
            val active = config != null &&
                BirthdaySmsLogic.isActive(config, System.currentTimeMillis())
            if (config != null && active) {
                val now = LocalDateTime.now()
                if (BirthdaySmsLogic.isSendingHour(now, config.hour)) {
                    val today = now.toLocalDate()
                    val due = BirthdaySmsLogic.dueToday(
                        config,
                        today,
                        BirthdaySmsStore.sent(app),
                    )
                    for (customer in due) {
                        BirthdaySmsStore.record(
                            app,
                            customer.id,
                            BirthdaySmsSent(today, BirthdaySmsLogic.STATUS_QUEUED),
                        )
                        BirthdaySmsSender.send(app, customer, today)
                    }
                }
                BirthdaySmsScheduler.schedule(app, config.hour)
            } else {
                BirthdaySmsScheduler.cancel(app)
            }
        }
    }

    /** Runs [run] off the main thread (it reads and writes preferences). */
    fun runInBackground(context: Context, onDone: (() -> Unit)? = null) {
        val app = context.applicationContext
        Thread {
            try {
                run(app)
            } catch (_: Exception) {
                // Best effort: a failure must never crash the app or a receiver.
            } finally {
                onDone?.invoke()
            }
        }.start()
    }
}

object BirthdaySmsScheduler {
    private const val REQUEST_CODE = 8101

    private fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, BirthdaySmsAlarmReceiver::class.java)
        return PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Arms one alarm for the next daily run (no exact-alarm permission needed). */
    fun schedule(context: Context, hour: Int) {
        val next = BirthdaySmsLogic.nextRunAt(LocalDateTime.now(), hour)
        val atMs = next.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pendingIntent(context))
    }

    fun cancel(context: Context) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.cancel(pendingIntent(context))
    }
}

/** The daily alarm: sends the day's messages and arms the next day's alarm. */
class BirthdaySmsAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        BirthdaySmsRunner.runInBackground(context) { pending.finish() }
    }
}

/** Re-arms the alarm after a reboot or an app update (and catches up the day). */
class BirthdaySmsBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON" -> {
                val pending = goAsync()
                BirthdaySmsRunner.runInBackground(context) { pending.finish() }
            }
        }
    }
}

/**
 * Sends one birthday SMS from the phone's SIM. The text is always split into
 * parts: with Romanian diacritics a single SMS holds only 70 characters, and
 * a longer text sent in one piece fails silently.
 */
object BirthdaySmsSender {
    private val requestCodes =
        AtomicInteger((System.currentTimeMillis() % 1_000_000).toInt())

    fun hasPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.SEND_SMS) ==
            PackageManager.PERMISSION_GRANTED

    fun send(context: Context, customer: BirthdaySmsCustomer, date: LocalDate) {
        if (!hasPermission(context)) {
            BirthdaySmsStore.record(
                context,
                customer.id,
                BirthdaySmsSent(date, BirthdaySmsLogic.STATUS_FAILED, "permission"),
            )
            return
        }
        try {
            val sms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                context.getSystemService(SmsManager::class.java)
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            } ?: throw IllegalStateException("sms unavailable")

            val parts = sms.divideMessage(customer.message)
            val sentIntents = ArrayList<PendingIntent>(parts.size)
            for (i in parts.indices) sentIntents.add(sentIntent(context, customer.id, date))

            if (parts.size > 1) {
                sms.sendMultipartTextMessage(customer.phone, null, parts, sentIntents, null)
            } else {
                sms.sendTextMessage(customer.phone, null, customer.message, sentIntents.firstOrNull(), null)
            }
        } catch (e: Exception) {
            BirthdaySmsStore.record(
                context,
                customer.id,
                BirthdaySmsSent(date, BirthdaySmsLogic.STATUS_FAILED, e.message ?: e.toString()),
            )
        }
    }

    private fun sentIntent(context: Context, customerId: String, date: LocalDate): PendingIntent {
        val intent = Intent(context, BirthdaySmsSentReceiver::class.java).apply {
            putExtra(BirthdaySmsSentReceiver.EXTRA_CUSTOMER_ID, customerId)
            putExtra(BirthdaySmsSentReceiver.EXTRA_DATE, date.toString())
        }
        // A unique code per part, otherwise the PendingIntents would overlap.
        return PendingIntent.getBroadcast(
            context,
            requestCodes.incrementAndGet(),
            intent,
            PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

/** Receives the system's result for each SMS part sent. */
class BirthdaySmsSentReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val customerId = intent.getStringExtra(EXTRA_CUSTOMER_ID) ?: return
        val date = try {
            LocalDate.parse(intent.getStringExtra(EXTRA_DATE))
        } catch (_: Exception) {
            return
        }
        val entry = if (resultCode == Activity.RESULT_OK) {
            BirthdaySmsSent(date, BirthdaySmsLogic.STATUS_SENT)
        } else {
            BirthdaySmsSent(date, BirthdaySmsLogic.STATUS_FAILED, "code $resultCode")
        }
        BirthdaySmsStore.record(context, customerId, entry)
    }

    companion object {
        const val EXTRA_CUSTOMER_ID = "customer_id"
        const val EXTRA_DATE = "date"
    }
}
