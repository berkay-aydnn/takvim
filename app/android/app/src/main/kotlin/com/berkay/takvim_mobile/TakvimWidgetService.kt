package com.berkay.takvim_mobile

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Paint
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONObject

class TakvimWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return TakvimWidgetViewsFactory(applicationContext)
    }
}

private data class WidgetTaskItem(
    val title: String,
    val timeLabel: String,
    val subtitle: String,
    val colorHex: String,
    val isDone: Boolean,
)

private class TakvimWidgetViewsFactory(
    private val context: Context,
) : RemoteViewsService.RemoteViewsFactory {

    private var items: List<WidgetTaskItem> = emptyList()

    override fun onCreate() {
        loadItems()
    }

    override fun onDataSetChanged() {
        loadItems()
    }

    override fun onDestroy() {
        items = emptyList()
    }

    override fun getCount(): Int = items.size

    override fun getViewAt(position: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_item)
        if (position < 0 || position >= items.size) return views

        val item = items[position]
        views.setTextViewText(R.id.item_title, item.title)
        views.setTextViewText(R.id.item_time, item.timeLabel)

        val paintFlags = if (item.isDone) {
            Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG
        } else {
            Paint.ANTI_ALIAS_FLAG
        }
        views.setInt(R.id.item_title, "setPaintFlags", paintFlags)

        val titleColor = context.getColor(
            if (item.isDone) R.color.widget_text_muted else R.color.widget_text_primary,
        )
        views.setTextColor(R.id.item_title, titleColor)

        if (item.subtitle.isBlank()) {
            views.setViewVisibility(R.id.item_subtitle, View.GONE)
        } else {
            views.setViewVisibility(R.id.item_subtitle, View.VISIBLE)
            views.setTextViewText(R.id.item_subtitle, item.subtitle)
        }

        views.setInt(R.id.item_color, "setBackgroundColor", parseColorSafe(item.colorHex))
        views.setOnClickFillInIntent(R.id.widget_item_root, Intent())
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = false

    private fun loadItems() {
        val prefs = context.getSharedPreferences(
            TakvimWidgetProvider.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val raw = prefs.getString(TakvimWidgetProvider.KEY_PAYLOAD, null)
        if (raw.isNullOrBlank()) {
            items = emptyList()
            return
        }
        try {
            val json = JSONObject(raw)
            val array = json.optJSONArray("items")
            if (array == null) {
                items = emptyList()
                return
            }
            val parsed = ArrayList<WidgetTaskItem>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                parsed.add(
                    WidgetTaskItem(
                        title = obj.optString("title", ""),
                        timeLabel = obj.optString("timeLabel", ""),
                        subtitle = obj.optString("subtitle", ""),
                        colorHex = obj.optString("colorHex", "#7F77DD"),
                        isDone = obj.optBoolean("isDone", false),
                    ),
                )
            }
            items = parsed
        } catch (_: Exception) {
            items = emptyList()
        }
    }

    private fun parseColorSafe(hex: String): Int {
        return try {
            Color.parseColor(hex)
        } catch (_: Exception) {
            DEFAULT_ACCENT_COLOR
        }
    }

    companion object {
        private const val DEFAULT_ACCENT_COLOR = 0xFF7F77DD.toInt()
    }
}
