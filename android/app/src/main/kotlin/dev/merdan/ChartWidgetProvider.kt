package dev.merdan.wallet

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Home-screen widget with this month's income and expense and a chart of its
 * expenses. `WidgetService` on the Flutter side draws the chart and saves it
 * as a picture, so it looks the same as on the app's Charts page.
 */
class ChartWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val monthOver = widgetData.isPast("chart_end")
        val chart = if (monthOver) {
            null
        } else {
            widgetData.getString("chart_image", null)?.let(BitmapFactory::decodeFile)
        }
        val views = RemoteViews(context.packageName, R.layout.chart_widget).apply {
            setTextViewText(R.id.chart_widget_title, widgetData.getString("chart_title", ""))
            setTextViewText(
                R.id.chart_widget_income,
                widgetData.figure("chart_income", monthOver),
            )
            setTextViewText(
                R.id.chart_widget_expense,
                widgetData.figure("chart_expense", monthOver),
            )
            setTextViewText(R.id.chart_widget_empty, widgetData.getString("chart_empty", "—"))
            setImageViewBitmap(R.id.chart_widget_image, chart)
            setViewVisibility(
                R.id.chart_widget_image,
                if (chart == null) View.GONE else View.VISIBLE,
            )
            setViewVisibility(
                R.id.chart_widget_empty,
                if (chart == null) View.VISIBLE else View.GONE,
            )
            setOnClickPendingIntent(
                R.id.chart_widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
            )
        }
        appWidgetIds.forEach { appWidgetManager.updateAppWidget(it, views) }
    }
}
