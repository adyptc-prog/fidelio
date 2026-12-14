package app.sayitapp.fidelio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class BirthdaySmsLogicTest {

    private fun customer(id: String, month: Int, day: Int, phone: String = "0712345678") =
        BirthdaySmsCustomer(id = id, phone = phone, message = "La multi ani!", month = month, day = day)

    private fun config(vararg customers: BirthdaySmsCustomer, enabled: Boolean = true, validUntil: Long? = null) =
        BirthdaySmsConfig(enabled = enabled, licenseValidUntilMs = validUntil, hour = 10, customers = customers.toList())

    private val today = LocalDate.of(2026, 12, 14)

    @Test
    fun picksOnlyCustomersWhoseBirthdayIsToday() {
        val due = BirthdaySmsLogic.dueToday(
            config(customer("a", 12, 14), customer("b", 12, 13), customer("c", 1, 14)),
            today,
            emptyMap(),
        )
        assertEquals(listOf("a"), due.map { it.id })
    }

    @Test
    fun skipsCustomersAlreadyTextedThisYearEvenIfItFailed() {
        val sent = mapOf(
            "a" to BirthdaySmsSent(today, BirthdaySmsLogic.STATUS_SENT),
            "b" to BirthdaySmsSent(today, BirthdaySmsLogic.STATUS_FAILED, "code 1"),
            "c" to BirthdaySmsSent(LocalDate.of(2025, 12, 14), BirthdaySmsLogic.STATUS_SENT),
        )
        val due = BirthdaySmsLogic.dueToday(
            config(customer("a", 12, 14), customer("b", 12, 14), customer("c", 12, 14)),
            today,
            sent,
        )
        assertEquals(listOf("c"), due.map { it.id })
    }

    @Test
    fun skipsCustomersWithoutAUsablePhoneNumber() {
        val due = BirthdaySmsLogic.dueToday(
            config(customer("a", 12, 14, phone = ""), customer("b", 12, 14, phone = "null")),
            today,
            emptyMap(),
        )
        assertTrue(due.isEmpty())
    }

    @Test
    fun february29IsTextedOnFebruary28InNonLeapYears() {
        val leapling = config(customer("a", 2, 29))
        assertEquals(1, BirthdaySmsLogic.dueToday(leapling, LocalDate.of(2027, 2, 28), emptyMap()).size)
        assertTrue(BirthdaySmsLogic.dueToday(leapling, LocalDate.of(2027, 3, 1), emptyMap()).isEmpty())
        assertTrue(BirthdaySmsLogic.dueToday(leapling, LocalDate.of(2028, 2, 28), emptyMap()).isEmpty())
        assertEquals(1, BirthdaySmsLogic.dueToday(leapling, LocalDate.of(2028, 2, 29), emptyMap()).size)
    }

    @Test
    fun sendsOnlyBetweenTheChosenHourAndNinePm() {
        assertFalse(BirthdaySmsLogic.isSendingHour(LocalDateTime.of(2026, 12, 14, 9, 59), 10))
        assertTrue(BirthdaySmsLogic.isSendingHour(LocalDateTime.of(2026, 12, 14, 10, 0), 10))
        assertTrue(BirthdaySmsLogic.isSendingHour(LocalDateTime.of(2026, 12, 14, 20, 59), 10))
        assertFalse(BirthdaySmsLogic.isSendingHour(LocalDateTime.of(2026, 12, 14, 21, 0), 10))
    }

    @Test
    fun isInactiveWhenTurnedOffOrTheLicenseExpired() {
        val now = 1_000_000L
        assertTrue(BirthdaySmsLogic.isActive(config(validUntil = null), now))
        assertTrue(BirthdaySmsLogic.isActive(config(validUntil = now + 1), now))
        assertFalse(BirthdaySmsLogic.isActive(config(validUntil = now), now))
        assertFalse(BirthdaySmsLogic.isActive(config(enabled = false), now))
    }

    @Test
    fun nextRunIsTodayBeforeTheHourOtherwiseTomorrow() {
        assertEquals(
            LocalDateTime.of(2026, 12, 14, 10, 0),
            BirthdaySmsLogic.nextRunAt(LocalDateTime.of(2026, 12, 14, 8, 30), 10),
        )
        assertEquals(
            LocalDateTime.of(2026, 12, 15, 10, 0),
            BirthdaySmsLogic.nextRunAt(LocalDateTime.of(2026, 12, 14, 10, 0), 10),
        )
        assertEquals(
            LocalDateTime.of(2027, 1, 1, 10, 0),
            BirthdaySmsLogic.nextRunAt(LocalDateTime.of(2026, 12, 31, 18, 0), 10),
        )
    }
}
