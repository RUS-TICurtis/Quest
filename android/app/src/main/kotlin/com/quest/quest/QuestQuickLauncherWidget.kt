package com.quest.quest

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class QuestQuickLauncherWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val unreadCount = widgetData.getInt("unread_count", 0)
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.quest_quick_launcher_widget)

            if (unreadCount > 0) {
                views.setViewVisibility(R.id.widget_unread_badge, View.VISIBLE)
                val label = if (unreadCount > 99) "99+" else unreadCount.toString()
                views.setTextViewText(R.id.widget_unread_badge, label)
            } else {
                views.setViewVisibility(R.id.widget_unread_badge, View.GONE)
            }

            val launchScheme = if (context.packageName.endsWith(".dev")) "quest-dev" else "quest"

            fun bindAction(viewId: Int, action: String) {
                val intent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("$launchScheme://launch/$action"),
                )
                views.setOnClickPendingIntent(viewId, intent)
            }

            bindAction(R.id.widget_root_logo, "home")
            bindAction(R.id.widget_action_chat, "new_chat")
            bindAction(R.id.widget_action_story, "new_story")
            bindAction(R.id.widget_action_cortex, "cortex_ai")
            bindAction(R.id.widget_action_radar, "radar")

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
