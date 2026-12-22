package de.omegadiag.android.car

import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.car.app.CarAppService
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.constraints.ConstraintManager
import androidx.car.app.model.Action
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import de.omegadiag.android.LiveHub
import de.omegadiag.android.RelayReceiver
import de.omegadiag.android.applyLanguage
import de.omegadiag.kw71.RelayPicture

/** Android Auto: one list, one row per reading. Mirrors the CarPlay list of the iPhone app. */
class OmegaCarService : CarAppService() {
    // The app is installed by hand, not from the Play Store, so any head unit may connect.
    override fun createHostValidator(): HostValidator = HostValidator.ALLOW_ALL_HOSTS_VALIDATOR

    override fun onCreateSession(): Session = object : Session() {
        override fun onCreateScreen(intent: Intent): Screen {
            applyLanguage(carContext.resources)
            return ReadingsScreen(carContext)
        }
    }
}

class ReadingsScreen(carContext: CarContext) : Screen(carContext), DefaultLifecycleObserver {
    private val main = Handler(Looper.getMainLooper())
    private var lastDraw = 0L
    private var pending = false
    private val hubListener: () -> Unit = { changed() }
    private val relayListener: (RelayPicture) -> Unit = { changed() }

    init {
        lifecycle.addObserver(this)
    }

    override fun onCreate(owner: LifecycleOwner) {
        LiveHub.listeners.add(hubListener)
        RelayReceiver.listeners.add(relayListener)
        // Without the phone's own connection the values can only come over Bluetooth.
        RelayReceiver.acquire(this, carContext)
    }

    override fun onDestroy(owner: LifecycleOwner) {
        main.removeCallbacksAndMessages(null)
        LiveHub.listeners.remove(hubListener)
        RelayReceiver.listeners.remove(relayListener)
        RelayReceiver.release(this)
    }

    /** Redraws at most once a second; the values arrive several times a second. */
    private fun changed() {
        if (pending) return
        pending = true
        val wait = (lastDraw + 1000 - SystemClock.elapsedRealtime()).coerceAtLeast(0)
        main.postDelayed({
            pending = false
            lastDraw = SystemClock.elapsedRealtime()
            invalidate()
        }, wait)
    }

    private fun rowLimit(): Int = runCatching {
        carContext.getCarService(ConstraintManager::class.java)
            .getContentLimit(ConstraintManager.CONTENT_LIMIT_TYPE_LIST)
    }.getOrDefault(6)

    override fun onGetTemplate(): Template {
        val board = LiveHub.board(rowLimit())
        val list = ItemList.Builder()
        if (board.rows.isEmpty()) {
            list.setNoItemsMessage(if (board.hint.isEmpty()) board.headline else board.headline + "\n" + board.hint)
        }
        for (entry in board.rows) {
            val row = Row.Builder().setTitle(entry.title)
            entry.lines.take(2).forEach { row.addText(it) }
            list.addItem(row.build())
        }
        return ListTemplate.Builder()
            .setTitle(board.title)
            .setHeaderAction(Action.APP_ICON)
            .setSingleList(list.build())
            .build()
    }
}
