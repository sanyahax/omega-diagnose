import CarPlay
import Combine

/// The CarPlay screen: one list, one row per reading.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private let receiver = RelayReceiver.shared
    private let list = CPListTemplate(title: "Omega", sections: [])
    private var controller: CPInterfaceController?
    private var feed: AnyCancellable?
    private var items: [CPListItem] = []
    private var shownIDs: [String] = []
    private var shownHeadline = ""

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController) {
        controller = interfaceController
        interfaceController.setRootTemplate(list, animated: false, completion: nil)
        refresh()
        // objectWillChange fires before the change; hop once so refresh sees the new values.
        feed = receiver.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.refresh() }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        feed = nil
        controller = nil
    }

    private func refresh() {
        let readings = Array(receiver.readings.prefix(CPListTemplate.maximumItemCount))
        let headline = receiver.headline
        let ids = readings.map(\.id)

        if ids == shownIDs, headline == shownHeadline {
            // Same rows: change the text in place, which does not disturb scrolling.
            for (item, reading) in zip(items, readings) { item.setDetailText(Self.detail(reading)) }
            return
        }
        shownIDs = ids
        shownHeadline = headline
        items = readings.map { CPListItem(text: $0.name, detailText: Self.detail($0)) }
        list.emptyViewTitleVariants = [headline]
        list.emptyViewSubtitleVariants = [L("Die Werte kommen vom iPad am Diagnosestecker.")]
        list.updateSections(items.isEmpty ? [] : [CPListSection(items: items)])
    }

    private static func detail(_ reading: RelayReading) -> String {
        let value = reading.unit.isEmpty ? reading.value : "\(reading.value) \(reading.unit)"
        return reading.inTarget == false ? L("%@ – außerhalb Soll", value) : value
    }
}
