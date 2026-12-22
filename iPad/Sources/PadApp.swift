import SwiftUI
import KW71

@main
struct OmegaDiagPadApp: App {
    @StateObject private var model = PadModel()
    @StateObject private var relay = RelayBroadcaster()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(relay)
                // Black with white type, like the icon and the iPhone app.
                .preferredColorScheme(.dark)
                .tint(.white)
                .onAppear { relay.follow(model) }
                // The iPhone only gets values while this app is in front, so keep the screen on.
                .onChange(of: model.isBusy, initial: true) { _, busy in
                    UIApplication.shared.isIdleTimerDisabled = busy
                }
        }
    }
}

enum Page: String, CaseIterable, Identifiable {
    case readings = "Messwerte"
    case learned = "Lernwerte"
    case faults = "Fehlerspeicher"
    case log = "Protokoll"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .readings: return "gauge.with.dots.needle.50percent"
        case .learned: return "slider.horizontal.3"
        case .faults: return "exclamationmark.triangle"
        case .log: return "text.alignleft"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: PadModel
    @State private var page: Page? = .readings

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(L(page.rawValue), systemImage: page.symbol).tag(page)
            }
            .navigationTitle("Opel Omega")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(model.title).font(.omega(17, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Picker(L("Anschluss"), selection: $model.port) {
                        ForEach(PadModel.Port.allCases) { Text(L($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(model.isBusy)
                    .padding(.horizontal, 12)
                    StatusPanel()
                    RelayPanel()
                }
            }
        } detail: {
            Group {
                switch page ?? .readings {
                case .readings: ReadingsView()
                case .learned: LearnedView()
                case .faults: FaultsView()
                case .log: LogView()
                }
            }
            .navigationTitle(L((page ?? .readings).rawValue))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if model.isBusy {
                        Button(L("Trennen")) { model.disconnect() }
                    } else {
                        Button(L("Verbinden")) { model.connect() }.fontWeight(.semibold)
                    }
                }
            }
        }
    }
}

/// Whether an iPhone is picking up the readings for CarPlay.
struct RelayPanel: View {
    @EnvironmentObject private var relay: RelayBroadcaster

    var body: some View {
        Label(text, systemImage: relay.listeners > 0 ? "iphone.radiowaves.left.and.right" : "iphone.slash")
            .font(.system(size: 12))
            .foregroundStyle(relay.problem == nil ? Color.secondary : Color.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
    }

    private var text: String {
        if let problem = relay.problem { return problem }
        return relay.listeners > 0 ? L("iPhone empfängt die Werte") : L("Kein iPhone verbunden")
    }
}

struct StatusPanel: View {
    @EnvironmentObject private var model: PadModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(12)
    }

    private var color: Color {
        switch model.status {
        case .disconnected: return .gray
        case .connecting: return .yellow
        case .connected: return .green
        case .failed: return .red
        }
    }

    private var title: String {
        switch model.status {
        case .disconnected: return L("Nicht verbunden")
        case .connecting: return L("Steuergerät wird geweckt …")
        case .connected: return L("Verbunden")
        case .failed: return L("Keine Verbindung")
        }
    }

    private var detail: String {
        switch model.status {
        case .failed(let message):
            return message
        case .connected:
            let id = Vehicle.identification(idStrings: model.idStrings).joined(separator: " · ")
            let unverified = Vehicle.isVerified(idStrings: model.idStrings) ? "" : "\n" + Vehicle.unverifiedNotice
            return (model.isSimulation ? L("Simulation, erfundene Werte") : L("Am Auto")) + (id.isEmpty ? "" : "\n" + id) + unverified
        default:
            return model.isSimulation
                ? L("Erfundene Werte, ohne Auto.")
                : L("Adapter am iPad und am Auto anstecken, Zündung an, dann „Verbinden“.") + " " + L("Am besten bei stehendem Motor verbinden.")
        }
    }
}

struct Card<Content: View>: View {
    /// Draws the orange border of a value outside its nominal range.
    var warn = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(warn ? Color.orange.opacity(0.7) : Color.white.opacity(0.08))
            }
    }
}

struct Note: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Empty: View {
    @EnvironmentObject private var model: PadModel
    let connected: String
    let offline: String

    var body: some View {
        ContentUnavailableView(model.status == .connected ? connected : offline,
                               systemImage: model.status == .connected ? "hourglass" : "cable.connector.slash")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
    }
}

struct ReadingsView: View {
    @EnvironmentObject private var model: PadModel
    private let columns = [GridItem(.adaptive(minimum: 210), spacing: 12)]

    var body: some View {
        if model.readings.isEmpty {
            Empty(connected: L("Warte auf Messwerte …"), offline: L("Verbinde dich, um Messwerte zu sehen."))
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(model.readings) { reading in
                        Card(warn: reading.inTarget == false) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(reading.name.uppercased())
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text(reading.value)
                                        .font(.omega(40, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(reading.inTarget == false ? .orange : .white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.5)
                                    Text(reading.unit).font(.system(size: 20)).foregroundStyle(.secondary)
                                }
                                if let target = reading.target {
                                    HStack(spacing: 4) {
                                        if let ok = reading.inTarget {
                                            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                                .foregroundStyle(ok ? .green : .orange)
                                        }
                                        Text(target).lineLimit(1).minimumScaleFactor(0.7)
                                    }
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                }
                                Text(reading.raw)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                Note(text: L("Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes."))
                    .padding(.top, 4)
            }
            .contentMargins(16, for: .scrollContent)
            .background(Color.black)
        }
    }
}

struct LearnedView: View {
    @EnvironmentObject private var model: PadModel
    private let columns = [GridItem(.adaptive(minimum: 52), spacing: 6)]

    var body: some View {
        Group {
            if let blocks = model.learned {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SnapshotBar()
                        ForEach(blocks) { block in
                            Card {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(L("Speicher ab %@", String(format: "%04X", block.address))).font(.system(size: 17, weight: .semibold))
                                    LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                                        ForEach(Array(block.bytes.enumerated()), id: \.offset) { offset, byte in
                                            let before = model.learnedChanges[block.address + offset]
                                            VStack(spacing: 2) {
                                                Text("\(byte)")
                                                    .font(.omega(19, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundStyle(before == nil ? Color.white : Color.orange)
                                                Text(String(format: "%04X", block.address + offset))
                                                    .font(.caption2.monospaced())
                                                    .foregroundStyle(.secondary)
                                                Text(before.map { L("vorher %@", "\($0)") } ?? " ")
                                                    .font(.caption2)
                                                    .foregroundStyle(.orange)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Note(text: """
                        Hier liegen die Lernwerte des Steuergeräts, als Zahlen von 0 bis 255 („Schritte“). \
                        Welche Zelle welcher Wert ist, ist noch nicht zugeordnet. Lesen ändert nichts am Steuergerät.

                        Sollwerte laut Prüfanleitung (Motor warm, Leerlauf): Leerlaufregler Abweichung 82–153, \
                        Integrator 96–160, Kennfeldkorrektur 75–175 · Lambda-Integrator 108–148, \
                        Leerlauf-Kennfeld 68–188, Teillast-Kennfeld 112–144. Die Mitte ist 128.
                        """)
                    }
                }
                .contentMargins(16, for: .scrollContent)
                .background(Color.black)
            } else {
                Empty(connected: L("Noch nicht gelesen."), offline: L("Verbinde dich, um die Lernwerte zu lesen."))
            }
        }
        .safeAreaInset(edge: .top) {
            ActionBar(message: model.learnedMessage) {
                Button(L("Lernwerte lesen")) { model.readLearned() }.buttonStyle(.bordered)
            }
        }
    }
}

/// Remembering the learned values, to see later which cells moved.
struct SnapshotBar: View {
    @EnvironmentObject private var model: PadModel
    @State private var note = ""

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField(L("Notiz, z. B. „kalt, Motor aus“"), text: $note)
                        .textFieldStyle(.roundedBorder)
                    Button(L("Stand merken")) {
                        model.rememberLearned(note: note)
                        note = ""
                    }
                    .buttonStyle(.borderedProminent)
                }
                if let last = model.snapshots.last {
                    HStack {
                        Text(L("Gemerkte Stände: %@", "\(model.snapshots.count)")).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("Alle kopieren")) { UIPasteboard.general.string = LearnedSnapshot.report(model.snapshots) }
                            .buttonStyle(.bordered)
                        Button(L("Stände löschen"), role: .destructive) { model.forgetSnapshots() }
                            .buttonStyle(.bordered)
                    }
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
}

struct FaultsView: View {
    @EnvironmentObject private var model: PadModel
    @State private var confirmClear = false

    var body: some View {
        Group {
            if let faults = model.faults {
                if faults.isEmpty {
                    ContentUnavailableView(L("Fehlerspeicher leer."), systemImage: "checkmark.circle")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(faults) { fault in
                                Card {
                                    HStack(alignment: .top, spacing: 14) {
                                        Text("\(fault.code)")
                                            .font(.omega(30, weight: .semibold))
                                            .monospacedDigit()
                                            .frame(width: 54, alignment: .trailing)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(fault.title).font(.system(size: 17, weight: .semibold))
                                            Text(fault.detail)
                                            Text(fault.status.joined(separator: " · ")).foregroundStyle(.secondary)
                                            Text(L("Eintrag roh: %@", fault.raw))
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .contentMargins(16, for: .scrollContent)
                    .background(Color.black)
                }
            } else {
                Empty(connected: L("Noch nicht gelesen."), offline: L("Verbinde dich, um den Fehlerspeicher zu lesen."))
            }
        }
        .safeAreaInset(edge: .top) {
            ActionBar(message: model.faultMessage) {
                Button(L("Lesen")) { model.readFaults() }.buttonStyle(.bordered)
                Button(L("Löschen …"), role: .destructive) { confirmClear = true }.buttonStyle(.bordered)
            }
        }
        .alert(L("Fehlerspeicher im Steuergerät löschen?"), isPresented: $confirmClear) {
            Button(L("Löschen"), role: .destructive) { model.clearFaults() }
            Button(L("Abbrechen"), role: .cancel) {}
        } message: {
            Text(L("Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen."))
        }
    }
}

/// The row of commands above a page; disabled while nothing is connected.
struct ActionBar<Buttons: View>: View {
    @EnvironmentObject private var model: PadModel
    let message: String?
    @ViewBuilder var buttons: Buttons

    var body: some View {
        HStack(spacing: 10) {
            buttons.disabled(model.status != .connected)
            Spacer()
            if let message {
                Text(message).font(.system(size: 15)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct LogView: View {
    @EnvironmentObject private var model: PadModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(model.log.enumerated()), id: \.offset) { index, line in
                        Text(line).font(.caption.monospaced()).id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .contentMargins(16, for: .scrollContent)
            .background(Color.black)
            .onChange(of: model.log.count) { _, count in
                if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .top) {
            HStack(spacing: 10) {
                Toggle(L("Mitschreiben"), isOn: $model.logging).tint(.green).fixedSize()
                Spacer()
                Button(L("Kopieren")) { UIPasteboard.general.string = model.log.joined(separator: "\n") }
                    .buttonStyle(.bordered)
                Button(L("Leeren")) { model.log.removeAll() }.buttonStyle(.bordered)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}
