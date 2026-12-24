package co.edu.konradlorenz.kapp.data.schedule

import android.content.Context
import androidx.core.content.edit

/** What Horario remembers: only the view that was chosen, never the day, so it always opens on today. */
interface ScheduleViewStore {
    var view: ScheduleViewKey
}

/** The views, by the names iOS stores them under (`schedule.view`), so both apps say the same. */
enum class ScheduleViewKey(val stored: String) {
    Day("day"), TwoDays("twoDays"), Week("week"), Month("month");

    companion object {
        /** An unknown or missing value is Día. */
        fun of(stored: String?): ScheduleViewKey = entries.firstOrNull { it.stored == stored } ?: Day
    }
}

class PreferencesScheduleViewStore(context: Context) : ScheduleViewStore {
    private val prefs = context.getSharedPreferences("kapp.schedule", Context.MODE_PRIVATE)

    override var view: ScheduleViewKey
        get() = ScheduleViewKey.of(prefs.getString(KEY, null))
        set(value) = prefs.edit { putString(KEY, value.stored) }

    private companion object {
        const val KEY = "schedule.view"
    }
}
