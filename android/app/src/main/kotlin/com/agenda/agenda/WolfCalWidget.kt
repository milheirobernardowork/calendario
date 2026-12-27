package com.agenda.agenda

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.widget.RemoteViews

/**
 * Widget do ecrã principal: semanas seguidas (a atual a meio), com scroll
 * para cima e para baixo e um botão "Hoje" que volta a pôr a semana atual a
 * meio.
 */
class WolfCalWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        // Atualiza também os dias (a marca de "hoje" muda à meia-noite).
        manager.notifyAppWidgetViewDataChanged(ids, R.id.weeks)
        for (id in ids) update(context, manager, id)
        centerToday(context, manager, ids, goAsync())
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_TODAY || intent.action == ACTION_REFRESH) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, WolfCalWidget::class.java))
            manager.notifyAppWidgetViewDataChanged(ids, R.id.weeks)
            for (id in ids) update(context, manager, id)
            centerToday(context, manager, ids, goAsync())
        }
    }

    companion object {
        const val ACTION_TODAY = "com.agenda.agenda.WIDGET_TODAY"
        const val ACTION_REFRESH = "com.agenda.agenda.WIDGET_REFRESH"

        /**
         * Põe a semana de hoje a meio do widget. A lista só sabe "mostrar a
         * linha N" (fica em cima se estiver acima do que se vê, em baixo se
         * estiver abaixo): primeiro vai bem para baixo e depois sobe até à
         * linha certa, que assim fica sempre no topo.
         */
        private fun centerToday(
            context: Context,
            manager: AppWidgetManager,
            ids: IntArray,
            pending: BroadcastReceiver.PendingResult?,
        ) {
            val data = WidgetData.load(context)
            if (data.weeks == 0) {
                pending?.finish()
                return
            }
            val tops = ids.map { id ->
                val opts = manager.getAppWidgetOptions(id)
                val h = opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                val listDp = (if (h > 0) h else 250) - 16 - 30 - 24
                val visible = maxOf(1, listDp / 56)
                val below = (data.todayWeek() + 3 * visible).coerceAtMost(data.weeks - 1)
                val first = RemoteViews(context.packageName, R.layout.wolfcal_widget)
                first.setScrollPosition(R.id.weeks, below)
                manager.partiallyUpdateAppWidget(id, first)
                data.topForCenteredToday(listDp)
            }
            Handler(Looper.getMainLooper()).postDelayed({
                try {
                    ids.forEachIndexed { i, id ->
                        val second = RemoteViews(context.packageName, R.layout.wolfcal_widget)
                        second.setScrollPosition(R.id.weeks, tops[i])
                        manager.partiallyUpdateAppWidget(id, second)
                    }
                } finally {
                    pending?.finish()
                }
            }, 700)
        }

        fun refreshAll(context: Context) {
            context.sendBroadcast(
                Intent(context, WolfCalWidget::class.java).setAction(ACTION_REFRESH),
            )
        }

        @Suppress("DEPRECATION")
        fun update(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.wolfcal_widget)

            val service = Intent(context, WolfCalWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            views.setRemoteAdapter(R.id.weeks, service)
            views.setEmptyView(R.id.weeks, R.id.empty)


            val todayIntent = PendingIntent.getBroadcast(
                context, 0,
                Intent(context, WolfCalWidget::class.java).setAction(ACTION_TODAY),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(R.id.today, todayIntent)

            val open = PendingIntent.getActivity(
                context, 1, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(R.id.month, open)
            views.setPendingIntentTemplate(
                R.id.weeks,
                PendingIntent.getActivity(
                    context, 2, Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            manager.updateAppWidget(id, views)
        }
    }
}
