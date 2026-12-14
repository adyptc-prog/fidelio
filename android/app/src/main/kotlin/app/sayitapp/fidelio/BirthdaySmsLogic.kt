package app.sayitapp.fidelio

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.Year

/** A customer who agreed to a birthday SMS, with the text already written by Dart. */
data class BirthdaySmsCustomer(
    val id: String,
    val phone: String,
    val message: String,
    val month: Int,
    val day: Int,
)

/** What Dart sends to the native bot each time customers or settings change. */
data class BirthdaySmsConfig(
    /** The business turned the bot on and the license was active at sync time. */
    val enabled: Boolean,
    /** When the license ends (epoch ms), or null for a lifetime license. */
    val licenseValidUntilMs: Long?,
    /** Hour of the day (0-23) from which the day's messages are sent. */
    val hour: Int,
    val customers: List<BirthdaySmsCustomer>,
)

/** The last birthday SMS attempt for one customer. */
data class BirthdaySmsSent(
    val date: LocalDate,
    val status: String,
    val error: String? = null,
)

/**
 * The rules of the birthday SMS bot, kept free of Android classes so they can
 * be unit-tested on the computer.
 */
object BirthdaySmsLogic {
    /** No birthday SMS is sent from this hour on (e.g. after a late reboot). */
    const val LATEST_SEND_HOUR = 21

    const val STATUS_QUEUED = "queued"
    const val STATUS_SENT = "sent"
    const val STATUS_FAILED = "failed"

    /** The date of a [month]/[day] birthday in [year]; Feb 29 is Feb 28 in non-leap years. */
    fun birthdayIn(year: Int, month: Int, day: Int): LocalDate? {
        if (month == 2 && day == 29 && !Year.isLeap(year.toLong())) {
            return LocalDate.of(year, 2, 28)
        }
        return try {
            LocalDate.of(year, month, day)
        } catch (_: Exception) {
            null
        }
    }

    /** Whether the bot may send at all: turned on and the license not expired. */
    fun isActive(config: BirthdaySmsConfig, nowMs: Long): Boolean {
        val validUntil = config.licenseValidUntilMs
        return config.enabled && (validUntil == null || nowMs < validUntil)
    }

    /** Whether [now] falls in the daily sending window (from [hour] until 21:00). */
    fun isSendingHour(now: LocalDateTime, hour: Int): Boolean =
        now.hour >= hour && now.hour < LATEST_SEND_HOUR

    /**
     * Customers whose birthday is [today] and who have not had a birthday SMS
     * attempt this year. A failed attempt is not retried automatically, so a
     * customer never gets the message twice.
     */
    fun dueToday(
        config: BirthdaySmsConfig,
        today: LocalDate,
        sent: Map<String, BirthdaySmsSent>,
    ): List<BirthdaySmsCustomer> = config.customers.filter { customer ->
        customer.phone.any { it.isDigit() } &&
            customer.message.isNotBlank() &&
            birthdayIn(today.year, customer.month, customer.day) == today &&
            sent[customer.id]?.date?.year != today.year
    }

    /** The next time the daily run should happen: today at [hour]:00, or tomorrow if past it. */
    fun nextRunAt(now: LocalDateTime, hour: Int): LocalDateTime {
        val todayRun = now.toLocalDate().atTime(hour, 0)
        return if (now.isBefore(todayRun)) todayRun else todayRun.plusDays(1)
    }
}
