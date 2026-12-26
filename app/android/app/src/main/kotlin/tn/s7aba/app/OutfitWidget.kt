package tn.s7aba.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * Home screen widget. The app writes a plan with one slot for each hour
 * (lib/home_widget/widget_plan.dart); this class draws the slot of the
 * current time. Android calls [onUpdate] every 30 minutes, the app after each
 * new forecast or changed setting.
 */
class OutfitWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        draw(context, manager, id)
    }

    private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
        val plan = readPlan(HomeWidgetPlugin.getData(context).getString("plan", null))
        val now = System.currentTimeMillis()
        val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The launcher chooses the layout that fits and changes it on resize.
            RemoteViews(
                Look.entries.associate { SizeF(it.minWidth, it.minHeight) to render(context, plan, now, it) }
            )
        } else {
            // Portrait size: the smallest width and the largest height.
            val options = manager.getAppWidgetOptions(id)
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 320)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 170)
            render(context, plan, now, Look.entries.lastOrNull { width >= it.minWidth && height >= it.minHeight } ?: Look.SMALL_SHORT)
        }
        manager.updateAppWidget(id, views)
    }

    /** Smallest size in dp for each look. A short look leaves out details to keep the clothes readable. */
    enum class Look(val minWidth: Float, val minHeight: Float, val wide: Boolean, val short: Boolean) {
        SMALL_SHORT(110f, 100f, false, true),
        SMALL(110f, 140f, false, false),
        WIDE_SHORT(250f, 100f, true, true),
        WIDE(300f, 145f, true, false),
    }

    companion object {
        private val WEAR = intArrayOf(R.id.wear1, R.id.wear2, R.id.wear3, R.id.wear4)
        private val TAKE = intArrayOf(R.id.take1, R.id.take2, R.id.take3, R.id.take4)

        fun readPlan(json: String?): JSONObject? = try {
            json?.let { JSONObject(it) }
        } catch (_: JSONException) {
            null
        }

        /** The slot that contains [now], or null if the forecast is too old. */
        fun slotAt(plan: JSONObject?, now: Long): JSONObject? {
            val slots = plan?.optJSONArray("slots") ?: return null
            return (0 until slots.length()).mapNotNull { slots.optJSONObject(it) }
                .firstOrNull { now >= it.optLong("from") && now < it.optLong("to") }
        }

        fun render(context: Context, plan: JSONObject?, now: Long, look: Look): RemoteViews {
            val slot = slotAt(plan, now)
            val layout = when {
                slot == null -> R.layout.widget_empty
                look.wide -> R.layout.widget_wide
                else -> R.layout.widget_small
            }
            val views = RemoteViews(context.packageName, layout)
            // The app language can differ from the phone language.
            if (plan != null) {
                val direction = if (plan.optBoolean("rtl")) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
                views.setInt(android.R.id.background, "setLayoutDirection", direction)
            }
            openApp(context)?.let { views.setOnClickPendingIntent(android.R.id.background, it) }
            if (slot == null) {
                plan?.optString("empty")?.takeIf { it.isNotEmpty() }?.let { views.setTextViewText(R.id.empty_text, it) }
                return views
            }

            views.setInt(
                android.R.id.background, "setBackgroundResource",
                drawable(context, "widget_sky_${slot.optString("mood")}", R.drawable.widget_sky_unknown),
            )
            for ((view, key) in listOf(
                R.id.title to "title", R.id.temp to "temp", R.id.range to "range",
                R.id.advice to "advice", R.id.source to "source", R.id.updated to "updated",
            )) views.setTextViewText(view, slot.optString(key))
            views.setImageViewResource(
                R.id.weather,
                drawable(context, "widget_weather_${slot.optString("weather")}", R.drawable.widget_weather_unknown),
            )
            views.setContentDescription(R.id.weather, slot.optString("weatherText"))
            items(context, views, slot.optJSONArray("wear"), WEAR)
            if (look.wide) {
                views.setImageViewResource(
                    R.id.mascot,
                    drawable(context, "widget_mascot_${slot.optString("mood")}", R.drawable.widget_mascot_unknown),
                )
                val take = slot.optJSONArray("take")
                items(context, views, take, TAKE)
                views.setViewVisibility(R.id.take, if ((take?.length() ?: 0) > 0) View.VISIBLE else View.GONE)
            }
            if (look.short) shorten(context, views, look)
            return views
        }

        private fun shorten(context: Context, views: RemoteViews, look: Look) {
            val dp = context.resources.displayMetrics.density
            val pad = (3 * dp).toInt()
            val edge = (7 * dp).toInt()
            views.setViewPadding(android.R.id.background, edge + pad, edge, edge + pad, edge)
            views.setViewVisibility(R.id.range, View.GONE)
            views.setViewPadding(R.id.wear, pad, pad, pad, pad)
            if (look.wide) {
                views.setViewPadding(R.id.take, pad, pad, pad, pad)
                views.setViewVisibility(R.id.mascot, View.GONE)
            } else {
                views.setViewVisibility(R.id.advice, View.GONE)
            }
        }

        private fun items(context: Context, views: RemoteViews, list: JSONArray?, slots: IntArray) {
            for ((i, view) in slots.withIndex()) {
                val item = list?.optJSONObject(i)
                val image = item?.let { drawable(context, "widget_item_${it.optString("id")}", 0) } ?: 0
                views.setViewVisibility(view, if (image == 0) View.GONE else View.VISIBLE)
                if (image == 0) continue
                views.setImageViewResource(view, image)
                views.setContentDescription(view, item!!.optString("text"))
            }
        }

        // The names come from the plan; res/raw/keep.xml protects the files from shrinking.
        @Suppress("DiscouragedApi")
        private fun drawable(context: Context, name: String, fallback: Int): Int =
            context.resources.getIdentifier(name, "drawable", context.packageName).takeIf { it != 0 } ?: fallback

        private fun openApp(context: Context): PendingIntent? {
            val intent = Intent(context, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
    }
}
