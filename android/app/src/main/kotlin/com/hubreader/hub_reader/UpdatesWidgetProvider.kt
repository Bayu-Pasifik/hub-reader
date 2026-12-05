package com.hubreader.hub_reader

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/// Widget layar utama "Pembaruan": jumlah bab baru yang belum dilihat; ketuk
/// membuka tab Pembaruan lewat tautan hubreader://open/updates.
class UpdatesWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val label = widgetData.getString("updates_label", null) ?: context.getString(R.string.widget_updates_label)
        val title = widgetData.getString("updates_title", null) ?: context.getString(R.string.widget_updates_none)
        val subtitle = widgetData.getString("updates_subtitle", null) ?: context.getString(R.string.widget_updates_hint)

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_continue)
            views.setTextViewText(R.id.widget_label, label)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_subtitle, subtitle)

            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("hubreader://open/updates"))
                .setPackage(context.packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            val pending = PendingIntent.getActivity(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
