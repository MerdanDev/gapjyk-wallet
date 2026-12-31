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
 * A home-screen widget showing a picture that `WidgetService` on the Flutter
 * side draws and saves, so it looks the same as in the app. A tap opens the
 * app. The arguments are the keys of the saved values.
 */
abstract class PictureWidgetProvider(
    private val titleKey: String,
    private val imageKey: String,
    private val emptyKey: String,
    private val showsTotals: Boolean,
) : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val picture = widgetData.getString(imageKey, null)?.let(BitmapFactory::decodeFile)
        val views = RemoteViews(context.packageName, R.layout.chart_widget).apply {
            setTextViewText(R.id.chart_widget_title, widgetData.getString(titleKey, ""))
            setViewVisibility(
                R.id.chart_widget_totals,
                if (showsTotals) View.VISIBLE else View.GONE,
            )
            setTextViewText(R.id.chart_widget_income, widgetData.getString("chart_income", "—"))
            setTextViewText(R.id.chart_widget_expense, widgetData.getString("chart_expense", "—"))
            setTextViewText(R.id.chart_widget_empty, widgetData.getString(emptyKey, "—"))
            setImageViewBitmap(R.id.chart_widget_image, picture)
            setViewVisibility(
                R.id.chart_widget_image,
                if (picture == null) View.GONE else View.VISIBLE,
            )
            setViewVisibility(
                R.id.chart_widget_empty,
                if (picture == null) View.VISIBLE else View.GONE,
            )
            setOnClickPendingIntent(
                R.id.chart_widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
            )
        }
        appWidgetIds.forEach { appWidgetManager.updateAppWidget(it, views) }
    }
}

/** A month's income and expense, and its expenses by category in one chart. */
abstract class ExpenseChartProvider(imageKey: String) :
    PictureWidgetProvider("chart_title", imageKey, "chart_empty", showsTotals = true)

/** The treemap. */
class ChartWidgetProvider : ExpenseChartProvider("chart_image_treemap")

class DonutWidgetProvider : ExpenseChartProvider("chart_image_donut")

class BarsWidgetProvider : ExpenseChartProvider("chart_image_bars")

/** How much of each budget this month has used. */
class BudgetWidgetProvider :
    PictureWidgetProvider("budget_title", "budget_image", "budget_empty", showsTotals = false)
