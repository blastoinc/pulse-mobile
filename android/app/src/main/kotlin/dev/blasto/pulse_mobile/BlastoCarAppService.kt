package dev.blasto.pulse_mobile

import android.content.Intent
import androidx.car.app.CarAppService
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.model.Action
import androidx.car.app.model.Header
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import java.util.Locale

class BlastoCarAppService : CarAppService() {
    override fun createHostValidator(): HostValidator =
        HostValidator.Builder(applicationContext)
            .addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample)
            .build()

    override fun onCreateSession(): Session = object : Session() {
        override fun onCreateScreen(intent: Intent): Screen = PulseScreen(carContext)
    }
}

private class PulseScreen(context: CarContext) : Screen(context), DefaultLifecycleObserver {
    private var answer = ""
    private val refresh: () -> Unit = {
        answer = ""
        invalidate()
    }

    init {
        lifecycle.addObserver(this)
    }

    override fun onStart(owner: LifecycleOwner) {
        CarVoiceBridgeHelper.changed = refresh
        CarVoiceBridgeHelper.current?.requestTemplate()
        refresh()
    }

    override fun onStop(owner: LifecycleOwner) {
        if (CarVoiceBridgeHelper.changed === refresh) CarVoiceBridgeHelper.changed = null
    }

    override fun onGetTemplate(): Template {
        val bridge = CarVoiceBridgeHelper.current
        val data = bridge?.template
        val rows = ItemList.Builder()
        val spanish = (data?.get("language") ?: Locale.getDefault().language) == "es"
        rows.setNoItemsMessage(if (spanish) "Abre Blasto Pulse en el teléfono" else "Open Blasto Pulse on your phone")
        (data?.get("items") as? List<*>)?.filterIsInstance<Map<*, *>>()?.take(5)?.forEach { item ->
            val id = item["id"] as? String ?: return@forEach
            val row = Row.Builder().setTitle(item["label"].toString())
            if (id == "listen" && answer.isNotEmpty()) row.addText(answer.take(80))
            row.setOnClickListener {
                bridge?.command(id) {
                    answer = it
                    invalidate()
                }
            }
            rows.addItem(row.build())
        }
        val header = Header.Builder().setTitle("Blasto Pulse").setStartHeaderAction(Action.APP_ICON).build()
        return ListTemplate.Builder().setHeader(header).setSingleList(rows.build()).build()
    }
}
