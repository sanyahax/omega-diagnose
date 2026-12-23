import SwiftUI
import KW71

@main
struct OmegaDiagApp: App {
    @StateObject private var model = AppModel()

    init() {
        // Lets the window come to the front when the program is started outside an app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Omega Diagnose") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 720, minHeight: 520)
                .preferredColorScheme(.dark)
                .tint(.white)
                .onAppear {
                    model.refreshPorts()
                    if CommandLine.arguments.contains("--demo") { model.connect() }
                }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            TitleBar()
            ConnectionBar(showSettings: $showSettings)
            Divider().overlay(Color.white.opacity(0.12))
            TabView {
                ReadingsView().tabItem { Text(L("Messwerte")) }
                LearnedView().tabItem { Text(L("Lernwerte")) }
                FaultsView().tabItem { Text(L("Fehlerspeicher")) }
                LogView().tabItem { Text(L("Protokoll")) }
            }
            .padding(12)
        }
        .background(Color.black)
        .sheet(isPresented: $showSettings) { SettingsSheet().preferredColorScheme(.dark) }
    }
}

/// Same header as on the iPad and iPhone: the Ω mark and the vehicle name once the control unit is recognised.
struct TitleBar: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Text("Ω").font(.system(size: 26, weight: .semibold))
            Text(title).font(.omega(20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    private var title: String {
        guard model.status == .connected else { return "OPEL OMEGA" }
        return Vehicle.title(idStrings: model.idStrings)
    }
}

/// The dark card behind every block of values; `alert` turns the border orange.
private struct Card: ViewModifier {
    var alert = false

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(alert ? Color.orange : Color.white.opacity(0.08), lineWidth: 1))
    }
}

private extension View {
    func card(alert: Bool = false) -> some View { modifier(Card(alert: alert)) }
}

struct ConnectionBar: View {
    @EnvironmentObject private var model: AppModel
    @Binding var showSettings: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Picker(L("Anschluss"), selection: $model.selection) {
                    Text(L("Simulation (ohne Auto)")).tag(AppModel.simulation)
                    ForEach(model.ports, id: \.self) { Text($0.replacingOccurrences(of: "/dev/cu.", with: "")).tag($0) }
                }
                .frame(maxWidth: 320)
                .disabled(model.isBusy)

                Button {
                    model.refreshPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(L("Anschlüsse neu suchen"))
                .disabled(model.isBusy)

                Button(L("Einstellungen …")) { showSettings = true }
                    .disabled(model.isBusy)

                Spacer()

                if model.isBusy {
                    Button(L("Trennen")) { model.disconnect() }
                } else {
                    Button(L("Verbinden")) { model.connect() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            HStack(spacing: 6) {
                Circle().fill(statusColor).frame(width: 9, height: 9)
                Text(statusText).foregroundStyle(.secondary).textSelection(.enabled)
            }
            .font(.callout)
        }
        .padding(12)
    }

    private var statusColor: Color {
        switch model.status {
        case .disconnected: return .gray
        case .connecting: return .yellow
        case .connected: return .green
        case .failed: return .red
        }
    }

    private var statusText: String {
        switch model.status {
        case .disconnected:
            return L("Nicht verbunden") + " · " + L("Am besten bei stehendem Motor verbinden.")
        case .connecting:
            return L("Steuergerät wird geweckt, das dauert etwa 2 Sekunden …")
        case .connected:
            let id = Vehicle.identification(idStrings: model.idStrings).joined(separator: " · ")
            let simulated = model.isSimulation ? L(" (Simulation, erfundene Werte)") : ""
            let unverified = Vehicle.isVerified(idStrings: model.idStrings) ? "" : "\n" + Vehicle.unverifiedNotice
            return L("Verbunden") + simulated + (id.isEmpty ? "" : " – " + id) + unverified
        case .failed(let message):
            return message
        }
    }
}

struct ReadingsView: View {
    @EnvironmentObject private var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 200), spacing: 12)]

    var body: some View {
        if model.readings.isEmpty {
            Placeholder(text: model.status == .connected ? L("Warte auf Messwerte …") : L("Verbinde dich, um Messwerte zu sehen."))
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(model.readings) { reading in
                        let alert = reading.inTarget == false
                        VStack(alignment: .leading, spacing: 4) {
                            Text(reading.name).font(.headline).foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(reading.value)
                                    .font(.omega(30, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(alert ? Color.orange : Color.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                                Text(reading.unit).font(.title3).foregroundStyle(.secondary)
                            }
                            if let target = reading.target {
                                HStack(spacing: 4) {
                                    if let ok = reading.inTarget {
                                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                            .foregroundStyle(ok ? .green : .orange)
                                    }
                                    Text(target).lineLimit(1)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Text(reading.raw)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .card(alert: alert)
                    }
                }
                Text(L("Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }
        }
    }
}

struct LearnedView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(L("Lernwerte lesen")) { model.readLearned() }
                    .disabled(model.status != .connected)
                Spacer()
                if let message = model.learnedMessage {
                    Text(message).foregroundStyle(.secondary)
                }
            }
            SnapshotBar()
            RecordingBar()
            if let blocks = model.learned {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(blocks) { block in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("Speicher ab %@", String(format: "%04X", block.address))).font(.headline)
                                HStack(spacing: 6) {
                                    ForEach(Array(block.bytes.enumerated()), id: \.offset) { offset, byte in
                                        let before = model.learnedChanges[block.address + offset]
                                        let name = Motronic15.cellName(block.address + offset)
                                        VStack(spacing: 2) {
                                            Text("\(byte)")
                                                .font(.omega(15, weight: .semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(before == nil ? Color.primary : Color.orange)
                                            Text(String(format: "%04X", block.address + offset))
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(.secondary)
                                            Text(name?.short ?? " ")
                                                .font(.caption2)
                                                .foregroundStyle(.cyan)
                                                .lineLimit(1)
                                                .fixedSize()
                                            Text(before.map { L("vorher %@", "\($0)") } ?? " ")
                                                .font(.caption2)
                                                .foregroundStyle(.orange)
                                        }
                                        .frame(minWidth: 58)
                                        .help(name?.detail ?? "")
                                    }
                                }
                            }
                            .card()
                            .textSelection(.enabled)
                        }
                        Text("""
                        Hier liegen die Lernwerte des Steuergeräts, als Zahlen von 0 bis 255 („Schritte“). \
                        Die blauen Namen sind aus Messungen an einem Omega A abgeleitet und vermutlich richtig, aber nicht \
                        gesichert; der Mauszeiger über einer Zelle zeigt, wie sie sich verhalten hat. Lesen ändert nichts am Steuergerät.

                        Sollwerte laut Prüfanleitung (Motor warm, Leerlauf): Leerlaufregler Abweichung 82–153, \
                        Integrator 96–160, Kennfeldkorrektur 75–175 · Lambda-Integrator 108–148, \
                        Leerlauf-Kennfeld 68–188, Teillast-Kennfeld 112–144. Die Mitte ist 128.
                        """)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            } else {
                Placeholder(text: model.status == .connected ? L("Noch nicht gelesen.") : L("Verbinde dich, um die Lernwerte zu lesen."))
            }
        }
    }
}

/// Remembering the learned values, to see later which cells moved.
struct SnapshotBar: View {
    @EnvironmentObject private var model: AppModel
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField(L("Notiz, z. B. „kalt, Motor aus“"), text: $note)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 320)
                Button(L("Stand merken")) {
                    model.rememberLearned(note: note)
                    note = ""
                }
                .disabled(model.learned == nil)
                Spacer()
                if !model.snapshots.isEmpty {
                    Text(L("Gemerkte Stände: %@", "\(model.snapshots.count)")).foregroundStyle(.secondary)
                    Button(L("Alle kopieren")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(LearnedSnapshot.report(model.snapshots), forType: .string)
                    }
                    Button(L("Stände löschen"), role: .destructive) { model.forgetSnapshots() }
                }
            }
            if let last = model.snapshots.last {
                Text(L("Orange: seit dem zuletzt gemerkten Stand (%@) geändert.",
                       last.date.formatted(date: .abbreviated, time: .shortened) + (last.note.isEmpty ? "" : ", " + last.note)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(L("Merken speichert die Zellen mit Uhrzeit und Messwerten in der App. Am Steuergerät ändert das nichts."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Writing the learned values down round after round, to see what they follow.
struct RecordingBar: View {
    @EnvironmentObject private var model: AppModel
    @State private var mark = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if model.recording {
                    Button(L("Aufzeichnung stoppen")) { model.stopRecording() }
                    TextField(L("Marke, z. B. „Licht an“"), text: $mark)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                        .onSubmit(setMark)
                    Button(L("Marke setzen"), action: setMark)
                        .disabled(mark.trimmingCharacters(in: .whitespaces).isEmpty)
                } else {
                    Button(L("Aufzeichnung starten")) { model.startRecording() }
                        .disabled(model.status != .connected)
                }
                Spacer()
                if !model.samples.isEmpty {
                    Text(L("Messungen: %@", "\(model.samples.count)")).foregroundStyle(.secondary).monospacedDigit()
                    Button(L("Aufzeichnung kopieren")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(LearnedSample.table(model.samples), forType: .string)
                    }
                    Button(L("Sichern …"), action: save)
                    if !model.recording {
                        Button(L("Verwerfen"), role: .destructive) { model.discardRecording() }
                    }
                }
            }
            if model.recording, let first = model.samples.first {
                Text(L("Aufzeichnung läuft seit %@.", first.date.formatted(date: .omitted, time: .standard)))
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if model.samples.isEmpty {
                Text(L("Die Aufzeichnung liest die Lernwerte bei jedem Durchgang mit und schreibt sie zusammen mit den Messwerten auf. Am Steuergerät ändert das nichts."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func setMark() {
        model.mark(mark)
        mark = ""
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "lernwerte.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? LearnedSample.table(model.samples).write(to: url, atomically: true, encoding: .utf8)
    }
}

struct FaultsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(L("Fehlerspeicher lesen")) { model.readFaults() }
                Button(L("Fehlerspeicher löschen …"), role: .destructive) { confirmClear = true }
                Spacer()
                if let message = model.faultMessage {
                    Text(message).foregroundStyle(.secondary)
                }
            }
            .disabled(model.status != .connected)

            if let faults = model.faults {
                if faults.isEmpty {
                    Placeholder(text: L("Fehlerspeicher leer."))
                } else {
                    List(faults) { fault in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(fault.code)")
                                .font(.omega(22, weight: .semibold))
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(fault.title).font(.headline)
                                Text(fault.detail)
                                Text(fault.status.joined(separator: " · "))
                                    .foregroundStyle(.secondary)
                                Text(L("Eintrag roh: %@", fault.raw))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            .textSelection(.enabled)
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(Color.white.opacity(0.07))
                    }
                    .scrollContentBackground(.hidden)
                    Text(L("Die Zuordnung der Codes ist noch nicht am Auto geprüft."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Placeholder(text: model.status == .connected ? L("Noch nicht gelesen.") : L("Verbinde dich, um den Fehlerspeicher zu lesen."))
            }
        }
        .confirmationDialog(L("Fehlerspeicher im Steuergerät löschen?"), isPresented: $confirmClear) {
            Button(L("Löschen"), role: .destructive) { model.clearFaults() }
            Button(L("Abbrechen"), role: .cancel) {}
        } message: {
            Text(L("Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen."))
        }
    }
}

struct LogView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle(L("Mitschreiben"), isOn: $model.logging)
                Spacer()
                Button(L("Protokolldateien zeigen")) { NSWorkspace.shared.open(LogFile.folder) }
                Button(L("Kopieren")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.log.joined(separator: "\n"), forType: .string)
                }
                Button(L("Leeren")) { model.log.removeAll() }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(model.log.enumerated()), id: \.offset) { index, line in
                            Text(line).font(.caption.monospaced()).textSelection(.enabled).id(index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: model.log.count) { count in
                    if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Verbindung")).font(.title3.bold())
            Form {
                Picker(L("Adapter"), selection: $model.adapter) {
                    ForEach(AppModel.Adapter.allCases) { Text(L($0.rawValue)).tag($0) }
                }
                TextField(L("Adresse (hex)"), text: $model.address)
                TextField(L("Baudrate"), text: $model.baud)
                Toggle(L("Jedes Byte mit Komplement bestätigen"), isOn: $model.byteHandshake)
                Toggle(L("Schlüsselbyte 2 beantworten"), isOn: $model.kw2Ack)
                Toggle(L("Kabel liest eigene Sendebytes zurück"), isOn: $model.cableEcho)
            }
            Text(L("Voreinstellung für Motronic 1.5: Adresse 10, 9600 Baud, Bestätigung je Byte an. „Automatisch“ erkennt einen OP-COM-Adapter am Namen des Anschlusses. Bei OP-COM gilt nur die Adresse; Anwahl und Bestätigungen übernimmt der Adapter selbst."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L("Fertig")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

struct Placeholder: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
