package de.omegadiag.android

import androidx.car.app.model.ListTemplate
import androidx.car.app.model.Row
import androidx.car.app.testing.TestCarContext
import androidx.test.core.app.ApplicationProvider
import de.omegadiag.android.car.ReadingsScreen
import de.omegadiag.kw71.Config
import de.omegadiag.kw71.L10n
import de.omegadiag.kw71.Language
import de.omegadiag.kw71.Motronic15
import de.omegadiag.kw71.RelayFrame
import de.omegadiag.kw71.RelayReading
import de.omegadiag.kw71.Session
import de.omegadiag.kw71.SimulatedECU
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config as RobolectricConfig

/** Builds the Android Auto list the way the car would ask for it; the library checks its own limits on build. */
@RunWith(RobolectricTestRunner::class)
@RobolectricConfig(sdk = [34])
class CarScreenTest {
    private val carContext = TestCarContext.createCarContext(ApplicationProvider.getApplicationContext())

    @Before fun german() { L10n.language = Language.de }
    @After fun reset() { LiveHub.local = null }

    private fun template(): ListTemplate = ReadingsScreen(carContext).onGetTemplate() as ListTemplate

    @Test fun showsTheReadingsOfThePhonesOwnConnection() {
        val session = Session(SimulatedECU(), Config())
        session.connect()
        val readings = Motronic15.poll(session).map(::RelayReading)
        LiveHub.local = RelayFrame(RelayFrame.State.connected, "OPEL OMEGA A 2.0i", readings)

        val list = template()
        assertEquals("OPEL OMEGA A 2.0i", list.title.toString())
        val rows = list.singleList!!.items.map { it as Row }
        assertEquals(listOf("Drehzahl", "Kühlmitteltemperatur", "Batteriespannung", "Lambdasonde / CO-Poti",
                            "Drosselklappe", "Einspritzzeit"), rows.map { it.title.toString() })
        // Ten values in six rows: four rows carry a second value.
        assertEquals(10, rows.sumOf { it.texts.size })
        assertTrue(rows[0].texts[0].toString().endsWith("1/min"))
    }

    @Test fun saysWhyThereAreNoValues() {
        val list = template()
        assertEquals("OPEL OMEGA", list.title.toString())
        assertTrue(list.singleList!!.items.isEmpty())
        val message = list.singleList!!.noItemsMessage.toString()
        assertTrue(message, message.contains("Telefon"))

        LiveHub.local = RelayFrame(RelayFrame.State.connecting, null, emptyList())
        assertEquals("Steuergerät wird geweckt …", template().singleList!!.noItemsMessage.toString())
    }
}
