package dev.merdan.wallet

import android.content.SharedPreferences

/**
 * Whether the period ending at [key] (epoch milliseconds as text, empty for
 * no end) is over, so its figures belong to the past. Checked on each update,
 * which Android runs every half hour even when the app isn't opened.
 */
internal fun SharedPreferences.isPast(key: String): Boolean {
    val end = getString(key, null)?.toLongOrNull() ?: return false
    return System.currentTimeMillis() >= end
}

/**
 * The amount saved under [key]; zero once its period [isOver], and a dash
 * until the app has run.
 */
internal fun SharedPreferences.figure(key: String, isOver: Boolean): String =
    getString(if (isOver) "zero" else key, null) ?: "—"
