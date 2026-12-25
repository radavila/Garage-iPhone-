package com.sweatbuddy.app.domain

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters
import java.util.Locale

object Dates {
    private val zone: ZoneId get() = ZoneId.systemDefault()

    fun today(): LocalDate = LocalDate.now(zone)

    fun startOfDayMillis(date: LocalDate = today()): Long =
        date.atStartOfDay(zone).toInstant().toEpochMilli()

    fun localDate(millis: Long): LocalDate =
        Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()

    fun mondayStart(date: LocalDate = today()): LocalDate =
        date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

    fun dayIndexMonday(date: LocalDate = today()): Int =
        date.dayOfWeek.value - 1

    fun formatDay(date: LocalDate): String =
        date.format(DateTimeFormatter.ISO_LOCAL_DATE)

    fun parseDay(raw: String): LocalDate {
        val trimmed = raw.trim()
        val dayPart = trimmed.take(10)
        return try {
            LocalDate.parse(dayPart, DateTimeFormatter.ISO_LOCAL_DATE)
        } catch (_: Exception) {
            Instant.parse(trimmed).atZone(zone).toLocalDate()
        }
    }

    fun dateLabel(date: LocalDate = today()): String {
        val formatter = DateTimeFormatter.ofPattern("EEE·MMM d", Locale.getDefault())
        return date.format(formatter)
    }

    fun weekdayShort(millis: Long): String {
        val formatter = DateTimeFormatter.ofPattern("EEE", Locale.getDefault())
        return localDate(millis).format(formatter)
    }

    fun timeLabel(millis: Long): String {
        val formatter = DateTimeFormatter.ofPattern("h:mm a", Locale.getDefault())
        return Instant.ofEpochMilli(millis).atZone(zone).toLocalTime().format(formatter)
    }
}
