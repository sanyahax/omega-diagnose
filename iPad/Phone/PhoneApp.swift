import SwiftUI

@main
struct OmegaAnzeigeApp: App {
    @StateObject private var receiver = RelayReceiver.shared

    var body: some Scene {
        WindowGroup {
            PhoneView()
                .environmentObject(receiver)
                .preferredColorScheme(.dark)
        }
    }
}

/// Black with white type, like the icon: an instrument panel, readable at a glance.
struct PhoneView: View {
    @EnvironmentObject private var receiver: RelayReceiver

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if receiver.readings.isEmpty {
                    waiting
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(receiver.readings) { Tile(reading: $0) }
                        }
                        .padding(16)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Ω").font(.system(size: 34, weight: .semibold))
            Text(receiver.title).font(.omega(20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(receiver.readings.isEmpty ? L("Keine Werte") : L("Live"))
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.1), in: Capsule())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var waiting: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("Ω")
                .font(.system(size: 120, weight: .semibold))
                .foregroundStyle(.white.opacity(0.15))
            Text(receiver.headline)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
            Text(L("Die iPad-App am Diagnosestecker öffnen und verbinden."))
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Spacer()
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
    }

    private var color: Color {
        if !receiver.readings.isEmpty { return .green }
        switch receiver.link {
        case .unavailable: return .red
        case .searching: return .gray
        case .connected: return .yellow
        }
    }
}

struct Tile: View {
    let reading: RelayReading

    private var warn: Bool { reading.inTarget == false }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 4) {
                Text(reading.name.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    // The extended face is wide: shrink long names instead of breaking them mid-word.
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                if warn {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(reading.value)
                    .font(.omega(32, weight: .semibold))
                    .foregroundStyle(warn ? .orange : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(reading.unit)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Text(reading.target.map { L("Soll %@", $0) } ?? " ")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(warn ? Color.orange.opacity(0.7) : Color.white.opacity(0.08))
        }
    }
}
