package de.omegadiag.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import de.omegadiag.kw71.L
import de.omegadiag.kw71.Reading
import de.omegadiag.kw71.Vehicle
import java.util.Locale

// The palette of the iPad app in dark mode.
private val Orange = Color(0xFFFF9F0A)
private val Green = Color(0xFF30D158)
private val Yellow = Color(0xFFFFD60A)
private val Red = Color(0xFFFF453A)
private val Gray = Color(0xFF8E8E93)
private val Secondary = Color.White.copy(alpha = 0.6f)
private val Tertiary = Color.White.copy(alpha = 0.3f)
private val CardFill = Color.White.copy(alpha = 0.07f)
private val CardLine = Color.White.copy(alpha = 0.08f)
private val BarFill = Color.White.copy(alpha = 0.05f)
private val CardShape = RoundedCornerShape(12.dp)

/** `title` is the German text, which is also the L10n key. */
enum class Page(val title: String, val icon: ImageVector) {
    Readings("Messwerte", AppIcons.Gauge),
    Learned("Lernwerte", AppIcons.Sliders),
    Faults("Fehlerspeicher", AppIcons.Triangle),
    Log("Protokoll", AppIcons.Lines),
}

/** The typeface for the title and the big numbers; bold system font when no font file is bundled. */
@Composable
private fun omega(size: TextUnit, color: Color = Color.White): TextStyle {
    val family = OmegaFont.family(LocalContext.current)
    return TextStyle(fontFamily = family ?: FontFamily.Default, fontWeight = FontWeight.Bold,
                     fontSize = size, color = color, fontFeatureSettings = "tnum")
}

@Composable
fun OmegaApp(model: DiagModel = viewModel()) {
    val colors = darkColorScheme(
        primary = Color.White, onPrimary = Color.Black,
        background = Color.Black, onBackground = Color.White,
        surface = Color.Black, onSurface = Color.White,
        surfaceContainerHigh = Color(0xFF1C1C1E), onSurfaceVariant = Secondary,
        error = Red,
    )
    // The values only arrive while the app is in front, so keep the screen on.
    val view = LocalView.current
    val busy = model.isBusy
    DisposableEffect(busy) {
        view.keepScreenOn = busy
        onDispose { view.keepScreenOn = false }
    }

    MaterialTheme(colorScheme = colors) {
        var page by rememberSaveable { mutableStateOf(Page.Readings) }
        BoxWithConstraints(
            Modifier.fillMaxSize().background(Color.Black).windowInsetsPadding(WindowInsets.safeDrawing)
        ) {
            val width = maxWidth
            // A phone held sideways has little height for the side list.
            val low = maxHeight < 500.dp
            if (width >= 600.dp) {
                // Tablets and phones held sideways: pages in a list at the side, like the iPad app.
                Row(Modifier.fillMaxSize()) {
                    SidePanel(model, page, { page = it }, low, Modifier.width(if (width >= 840.dp) 320.dp else 270.dp))
                    Box(Modifier.fillMaxHeight().width(1.dp).background(CardLine))
                    Column(Modifier.weight(1f).fillMaxHeight()) {
                        TitleBar(L(page.title), model, display = false)
                        PageContent(model, page, wide = true, Modifier.weight(1f))
                    }
                }
            } else {
                Column(Modifier.fillMaxSize()) {
                    TitleBar(model.title, model, display = true)
                    PortPicker(model, Modifier.padding(horizontal = 12.dp))
                    StatusPanel(model, compact = true)
                    PageContent(model, page, wide = false, Modifier.weight(1f))
                    BottomBar(page) { page = it }
                }
            }
        }
    }
}

// Navigation

@Composable
private fun TitleBar(title: String, model: DiagModel, display: Boolean) {
    Row(Modifier.fillMaxWidth().height(52.dp).padding(start = 16.dp, end = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        BasicText(title, Modifier.weight(1f),
                  style = if (display) omega(20.sp) else TextStyle(color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.SemiBold),
                  maxLines = 1, autoSize = TextAutoSize.StepBased(10.sp, if (display) 20.sp else 18.sp, 1.sp))
        // Bluetooth needs a permission Android asks for at the first try.
        val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { model.connect() }
        if (model.isBusy) {
            TextButton(onClick = { model.disconnect() }) { Text(L("Trennen"), fontSize = 16.sp) }
        } else {
            TextButton(onClick = {
                val missing = model.missingPermissions()
                if (missing.isEmpty()) model.connect() else ask.launch(missing)
            }) { Text(L("Verbinden"), fontSize = 16.sp, fontWeight = FontWeight.Bold) }
        }
    }
}

@Composable
private fun SidePanel(model: DiagModel, page: Page, select: (Page) -> Unit, low: Boolean, modifier: Modifier) {
    Column(modifier.fillMaxHeight()) {
        Box(Modifier.fillMaxWidth().height(if (low) 44.dp else 52.dp).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
            BasicText(model.title, style = omega(17.sp), maxLines = 1,
                      autoSize = TextAutoSize.StepBased(9.sp, 17.sp, 1.sp))
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
            for (entry in Page.entries) {
                val selected = entry == page
                Row(Modifier.fillMaxWidth().padding(vertical = 2.dp).clip(RoundedCornerShape(10.dp))
                        .background(if (selected) Color.White.copy(alpha = 0.14f) else Color.Transparent)
                        .clickable { select(entry) }.padding(horizontal = 12.dp, vertical = if (low) 7.dp else 11.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Icon(entry.icon, null, Modifier.size(22.dp), tint = Color.White)
                    Spacer(Modifier.width(12.dp))
                    Text(L(entry.title), fontSize = 17.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        PortPicker(model, Modifier.padding(horizontal = 12.dp))
        StatusPanel(model, compact = low)
    }
}

@Composable
private fun BottomBar(page: Page, select: (Page) -> Unit) {
    Row(Modifier.fillMaxWidth().background(BarFill)) {
        for (entry in Page.entries) {
            val tint = if (entry == page) Color.White else Gray
            Column(Modifier.weight(1f).clickable { select(entry) }.padding(top = 8.dp, bottom = 6.dp),
                   horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(entry.icon, null, Modifier.size(24.dp), tint = tint)
                BasicText(L(entry.title), Modifier.padding(horizontal = 2.dp),
                          style = TextStyle(color = tint, fontSize = 11.sp, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center),
                          maxLines = 1, autoSize = TextAutoSize.StepBased(8.sp, 11.sp, 0.5.sp))
            }
        }
    }
}

/** Simulation or adapter, as a two-part switch; locked while a connection is up. */
@Composable
private fun PortPicker(model: DiagModel, modifier: Modifier = Modifier) {
    val enabled = !model.isBusy
    Row(modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(Color.White.copy(alpha = 0.1f)).padding(2.dp)) {
        for (port in DiagModel.Port.entries) {
            val selected = port == model.port
            Box(Modifier.weight(1f).clip(RoundedCornerShape(7.dp))
                    .background(if (selected) Color.White.copy(alpha = if (enabled) 0.28f else 0.16f) else Color.Transparent)
                    .clickable(enabled = enabled) { model.port = port }.padding(vertical = 7.dp),
                contentAlignment = Alignment.Center) {
                Text(L(port.label), fontSize = 13.sp, maxLines = 1,
                     fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                     color = if (enabled) Color.White else Secondary)
            }
        }
    }
}

@Composable
private fun StatusPanel(model: DiagModel, compact: Boolean) {
    val status = model.status
    val color = when (status) {
        DiagModel.Status.Disconnected -> Gray
        DiagModel.Status.Connecting -> Yellow
        DiagModel.Status.Connected -> Green
        is DiagModel.Status.Failed -> Red
    }
    val title = when (status) {
        DiagModel.Status.Disconnected -> L("Nicht verbunden")
        DiagModel.Status.Connecting -> if (model.isRelay) model.relayHeadline else L("Steuergerät wird geweckt …")
        DiagModel.Status.Connected -> L("Verbunden")
        is DiagModel.Status.Failed -> L("Keine Verbindung")
    }
    val detail = when {
        status is DiagModel.Status.Failed -> status.message
        model.isRelay && model.isBusy -> L("Die Werte kommen vom Gerät am Diagnosestecker.")
        model.isRelay -> L("Ein zweites Gerät mit Omega Diagnose (zum Beispiel das iPad) hängt am Diagnosestecker und sendet die Messwerte. „Verbinden“ sucht es.")
        status == DiagModel.Status.Connected -> {
            val id = Vehicle.identification(model.idStrings).joinToString(" · ")
            val unverified = if (Vehicle.isVerified(model.idStrings)) "" else "\n" + Vehicle.unverifiedNotice
            (if (model.isSimulation) L("Simulation, erfundene Werte") else L("Am Auto")) +
                (if (id.isEmpty()) "" else "\n" + id) + unverified
        }
        model.awaitingPermission -> L("Warte auf die Erlaubnis für den USB-Adapter …")
        model.isSimulation -> L("Erfundene Werte, ohne Auto.")
        else -> L("Adapter per USB-OTG-Kabel am Gerät und am Auto anstecken, Zündung an, dann „Verbinden“.") + " " + L("Am besten bei stehendem Motor verbinden.")
    }
    Column(Modifier.padding(if (compact) PaddingValues(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 8.dp) else PaddingValues(12.dp))
               .fillMaxWidth().background(CardFill, CardShape)
               .padding(horizontal = 12.dp, vertical = if (compact) 8.dp else 12.dp),
           verticalArrangement = Arrangement.spacedBy(if (compact) 2.dp else 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).background(color, CircleShape))
            Spacer(Modifier.width(6.dp))
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
        }
        Text(detail, fontSize = 12.sp, lineHeight = 16.sp, color = Secondary)
    }
}

// Pages

@Composable
private fun PageContent(model: DiagModel, page: Page, wide: Boolean, modifier: Modifier) {
    Box(modifier.fillMaxWidth()) {
        when (page) {
            Page.Readings -> ReadingsPage(model, wide)
            Page.Learned -> LearnedPage(model)
            Page.Faults -> FaultsPage(model)
            Page.Log -> LogPage(model)
        }
    }
}

@Composable
private fun Card(modifier: Modifier = Modifier, warn: Boolean = false, content: @Composable () -> Unit) {
    // The orange border marks a value outside its nominal range.
    Box(modifier.fillMaxWidth().background(CardFill, CardShape)
            .border(1.dp, if (warn) Orange.copy(alpha = 0.7f) else CardLine, CardShape).padding(14.dp)) {
        content()
    }
}

@Composable
private fun Note(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.fillMaxWidth(), fontSize = 13.sp, lineHeight = 18.sp, color = Secondary)
}

@Composable
private fun Empty(model: DiagModel, connected: String, offline: String) {
    val isConnected = model.status == DiagModel.Status.Connected
    Placeholder(if (isConnected) AppIcons.Hourglass else AppIcons.Unplugged, if (isConnected) connected else offline)
}

@Composable
private fun Placeholder(icon: ImageVector, text: String) {
    Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center,
           horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(52.dp), tint = Gray)
        Spacer(Modifier.height(14.dp))
        Text(text, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center)
    }
}

@Composable
private fun ReadingsPage(model: DiagModel, wide: Boolean) {
    val readings = model.readings
    if (readings.isEmpty()) {
        Empty(model, L("Warte auf Messwerte …"), L("Verbinde dich, um Messwerte zu sehen."))
        return
    }
    LazyVerticalGrid(
        columns = GridCells.Adaptive(if (wide) 210.dp else 158.dp),
        contentPadding = PaddingValues(16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        items(readings, key = { it.id }) { ReadingCard(it) }
        item(span = { GridItemSpan(maxLineSpan) }) {
            Note(L("Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes."),
                 Modifier.padding(top = 4.dp))
        }
    }
}

@Composable
private fun ReadingCard(reading: Reading) {
    val warn = reading.inTarget == false
    Card(warn = warn) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(reading.name.uppercase(Locale.getDefault()),
                      style = TextStyle(color = Secondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold),
                      maxLines = 1, autoSize = TextAutoSize.StepBased(7.sp, 12.sp, 0.5.sp))
            Row {
                BasicText(reading.value, Modifier.alignByBaseline().weight(1f, fill = false),
                          style = omega(40.sp, if (warn) Orange else Color.White),
                          maxLines = 1, autoSize = TextAutoSize.StepBased(20.sp, 40.sp, 1.sp))
                Spacer(Modifier.width(4.dp))
                Text(reading.unit, Modifier.alignByBaseline(), fontSize = 20.sp, color = Secondary, maxLines = 1)
            }
            // Every card keeps room for two lines, so the cards of a row are equally tall
            // and the longer Russian texts still fit on a phone.
            Row(Modifier.height(30.dp), verticalAlignment = Alignment.CenterVertically) {
                val target = reading.target
                if (target != null) {
                    reading.inTarget?.let { ok ->
                        Icon(if (ok) AppIcons.CheckFilled else AppIcons.TriangleFilled, null,
                             Modifier.size(14.dp), tint = if (ok) Green else Orange)
                        Spacer(Modifier.width(4.dp))
                    }
                    BasicText(target, style = TextStyle(color = Secondary, fontSize = 12.sp, lineHeight = 14.sp),
                              maxLines = 2, overflow = TextOverflow.Ellipsis,
                              autoSize = TextAutoSize.StepBased(9.sp, 12.sp, 0.5.sp))
                }
            }
            BasicText(reading.raw, style = TextStyle(color = Tertiary, fontSize = 11.sp, fontFamily = FontFamily.Monospace),
                      maxLines = 1, overflow = TextOverflow.Ellipsis,
                      autoSize = TextAutoSize.StepBased(7.sp, 11.sp, 0.5.sp))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LearnedPage(model: DiagModel) {
    Column(Modifier.fillMaxSize()) {
        ActionBar(model, model.learnedMessage) { enabled ->
            BarButton(L("Lernwerte lesen"), enabled) { model.readLearned() }
        }
        val blocks = model.learned
        if (blocks == null) {
            Empty(model, L("Noch nicht gelesen."), L("Verbinde dich, um die Lernwerte zu lesen."))
            return
        }
        LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            items(blocks, key = { it.address }) { block ->
                Card {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(L("Speicher ab %@", "%04X".format(block.address)), fontSize = 17.sp,
                             fontWeight = FontWeight.SemiBold, color = Color.White)
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            block.bytes.forEachIndexed { offset, byte ->
                                Column(Modifier.width(52.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                    BasicText("$byte", style = omega(19.sp), maxLines = 1)
                                    Text("%04X".format(block.address + offset), fontSize = 11.sp,
                                         fontFamily = FontFamily.Monospace, color = Secondary)
                                }
                            }
                        }
                    }
                }
            }
            item {
                Note(L("Hier liegen die Lernwerte des Steuergeräts, als Zahlen von 0 bis 255 („Schritte“). Welche Zelle welcher Wert ist, ist noch nicht zugeordnet. Lesen ändert nichts am Steuergerät.") +
                     "\n\n" +
                     L("Sollwerte laut Prüfanleitung (Motor warm, Leerlauf): Leerlaufregler Abweichung 82–153, Integrator 96–160, Kennfeldkorrektur 75–175 · Lambda-Integrator 108–148, Leerlauf-Kennfeld 68–188, Teillast-Kennfeld 112–144. Die Mitte ist 128."))
            }
        }
    }
}

@Composable
private fun FaultsPage(model: DiagModel) {
    var confirmClear by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        ActionBar(model, model.faultMessage) { enabled ->
            BarButton(L("Lesen"), enabled) { model.readFaults() }
            BarButton(L("Löschen …"), enabled, destructive = true) { confirmClear = true }
        }
        val faults = model.faults
        when {
            faults == null ->
                Empty(model, L("Noch nicht gelesen."), L("Verbinde dich, um den Fehlerspeicher zu lesen."))
            faults.isEmpty() ->
                Placeholder(AppIcons.Check, L("Fehlerspeicher leer."))
            else -> LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                items(faults, key = { it.id }) { fault ->
                    Card {
                        Row {
                            BasicText("${fault.code}", Modifier.width(54.dp),
                                      style = omega(30.sp).copy(textAlign = TextAlign.End), maxLines = 1)
                            Spacer(Modifier.width(14.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(fault.title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                                Text(fault.detail, fontSize = 15.sp, lineHeight = 20.sp, color = Color.White)
                                Text(fault.status.joinToString(" · "), fontSize = 15.sp, lineHeight = 20.sp, color = Secondary)
                                Text(L("Eintrag roh: %@", fault.raw), fontSize = 12.sp,
                                     fontFamily = FontFamily.Monospace, color = Secondary)
                            }
                        }
                    }
                }
            }
        }
    }
    if (confirmClear) {
        // Clearing is the only thing that changes the control unit, so it is asked first.
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text(L("Fehlerspeicher im Steuergerät löschen?")) },
            text = { Text(L("Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen.")) },
            confirmButton = {
                TextButton(onClick = { confirmClear = false; model.clearFaults() }) {
                    Text(L("Löschen"), color = Red, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmClear = false }) { Text(L("Abbrechen")) }
            },
        )
    }
}

/** The row of commands above a page; disabled while nothing is connected. */
@Composable
private fun ActionBar(model: DiagModel, message: String?, buttons: @Composable (enabled: Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().background(BarFill).padding(horizontal = 16.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        // Fault memory and learned values need the K-line itself, not the relayed readings.
        buttons(model.status == DiagModel.Status.Connected && !model.isRelay)
        val shown = if (model.isRelay) L("Nur am Gerät, das am Diagnosestecker hängt.") else message
        if (shown != null) {
            Text(shown, Modifier.weight(1f), fontSize = 14.sp, lineHeight = 17.sp, color = Secondary,
                 textAlign = TextAlign.End, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun BarButton(text: String, enabled: Boolean = true, destructive: Boolean = false, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, enabled = enabled, shape = RoundedCornerShape(9.dp),
                   contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                   colors = ButtonDefaults.outlinedButtonColors(
                       containerColor = Color.White.copy(alpha = 0.1f),
                       contentColor = if (destructive) Red else Color.White,
                       disabledContainerColor = Color.White.copy(alpha = 0.05f),
                       disabledContentColor = Color.White.copy(alpha = 0.3f)),
                   border = null) {
        Text(text, fontSize = 15.sp, maxLines = 1)
    }
}

@Composable
private fun LogPage(model: DiagModel) {
    val context = LocalContext.current
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().background(BarFill).padding(horizontal = 16.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(L("Mitschreiben"), fontSize = 15.sp, color = Color.White, maxLines = 1)
            Switch(checked = model.logging, onCheckedChange = { model.logging = it },
                   colors = SwitchDefaults.colors(checkedTrackColor = Green, checkedThumbColor = Color.White,
                                                  uncheckedTrackColor = Color.White.copy(alpha = 0.15f),
                                                  uncheckedThumbColor = Color.White, uncheckedBorderColor = Color.Transparent))
            Spacer(Modifier.weight(1f))
            BarButton(L("Kopieren")) {
                val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.setPrimaryClip(ClipData.newPlainText(L("Protokoll"), model.log.joinToString("\n")))
            }
            BarButton(L("Leeren")) { model.clearLog() }
        }
        val state = rememberLazyListState()
        val count = model.log.size
        LaunchedEffect(count) { if (count > 0) state.scrollToItem(count - 1) }
        SelectionContainer(Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), state = state, contentPadding = PaddingValues(16.dp),
                       verticalArrangement = Arrangement.spacedBy(1.dp)) {
                itemsIndexed(model.log) { _, line ->
                    Text(line, fontSize = 12.sp, lineHeight = 15.sp, fontFamily = FontFamily.Monospace, color = Color.White)
                }
            }
        }
    }
}
