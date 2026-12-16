import Foundation

@MainActor
final class RouteDatabase: ObservableObject {
    @Published private(set) var zones: [SpeedZone] = []
    @Published private(set) var routeTitle: String = "QL20 & DT725"
    @Published private(set) var disclaimer: String = ""

    private let fileManager = FileManager.default
    private let userFileName = "routes_v1.json"

    init() {
        load()
    }

    private var userFileURL: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(userFileName)
    }

    func load() {
        if let data = try? Data(contentsOf: userFileURL),
           let dataset = try? JSONDecoder().decode(RouteDataset.self, from: data) {
            apply(dataset)
            return
        }
        loadBundledDefault()
    }

    func loadBundledDefault() {
        guard let url = Bundle.main.url(forResource: "ql20_dt725_sample", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dataset = try? JSONDecoder().decode(RouteDataset.self, from: data) else {
            return
        }
        apply(dataset)
        save()
    }

    func resetToDefault() {
        try? fileManager.removeItem(at: userFileURL)
        loadBundledDefault()
    }

    func addZone(_ zone: SpeedZone) {
        zones.insert(zone, at: 0)
        save()
    }

    func updateZone(_ zone: SpeedZone) {
        if let index = zones.firstIndex(where: { $0.id == zone.id }) {
            zones[index] = zone
            save()
        }
    }

    func deleteZone(id: String) {
        zones.removeAll { $0.id == id }
        save()
    }

    func exportJSONData() throws -> Data {
        let formatter = ISO8601DateFormatter()
        let dataset = RouteDataset(
            version: 1,
            routeName: routeTitle,
            updatedAt: formatter.string(from: Date()),
            disclaimer: disclaimer.isEmpty
                ? "Dữ liệu vùng giới hạn tốc độ offline cho xe máy."
                : disclaimer,
            zones: zones
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(dataset)
    }

    @discardableResult
    func importJSONData(_ data: Data, merge: Bool = false) throws -> Int {
        let dataset = try JSONDecoder().decode(RouteDataset.self, from: data)
        if merge {
            let existingIDs = Set(zones.map(\.id))
            let newItems = dataset.zones.filter { !existingIDs.contains($0.id) }
            zones.append(contentsOf: newItems)
            save()
            return newItems.count
        } else {
            apply(dataset)
            save()
            return dataset.zones.count
        }
    }

    private func apply(_ dataset: RouteDataset) {
        self.zones = dataset.zones
        self.routeTitle = dataset.routeName
        self.disclaimer = dataset.disclaimer
    }

    private func save() {
        if let data = try? exportJSONData() {
            try? data.write(to: userFileURL, options: [.atomic])
        }
    }
}
