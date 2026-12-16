import SwiftUI
import MapKit
import UniformTypeIdentifiers

struct RouteJSONTransfer: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { item in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(item.filename)
            try item.data.write(to: url, options: [.atomic])
            return SentTransferredFile(url)
        }
    }
}

struct RouteMapView: View {
    @EnvironmentObject private var routeDatabase: RouteDatabase
    @State private var displayMode: Int = 0 // 0 = Map, 1 = List
    @State private var routeFilter: String = "Tất cả"
    @State private var isTapToAddEnabled = false
    @State private var pendingAddCoordinate: CLLocationCoordinate2D?
    @State private var editingZone: SpeedZone?
    @State private var showImporter = false
    @State private var alertMessage: String?

    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 11.32, longitude: 107.65),
            span: MKCoordinateSpan(latitudeDelta: 1.15, longitudeDelta: 1.25)
        )
    )

    private var filteredZones: [SpeedZone] {
        if routeFilter == "Tất cả" { return routeDatabase.zones }
        return routeDatabase.zones.filter { $0.route == routeFilter }
    }

    private var availableRoutes: [String] {
        var routes = ["Tất cả", "QL20", "DT725", "Ghim nhanh"]
        for z in routeDatabase.zones where !routes.contains(z.route) {
            routes.append(z.route)
        }
        return routes
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Hiển thị", selection: $displayMode) {
                    Text("Bản đồ").tag(0)
                    Text("Danh sách (\(filteredZones.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                if displayMode == 0 {
                    mapSection
                } else {
                    listSection
                }
            }
            .navigationTitle("Tuyến QL20 & ĐT725")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showImporter = true
                        } label: {
                            Label("Nhập file JSON cung đường", systemImage: "square.and.arrow.down")
                        }

                        if let exportData = try? routeDatabase.exportJSONData() {
                            ShareLink(
                                item: RouteJSONTransfer(data: exportData, filename: "sh_speed_guard_routes.json"),
                                preview: SharePreview("Dữ liệu tuyến QL20 & ĐT725")
                            ) {
                                Label("Xuất / Chia sẻ JSON", systemImage: "square.and.arrow.up")
                            }
                        }

                        Divider()

                        Button(role: .destructive) {
                            routeDatabase.resetToDefault()
                            alertMessage = "Đã khôi phục bộ dữ liệu mẫu QL20 & ĐT725."
                        } label: {
                            Label("Khôi phục mẫu mặc định", systemImage: "arrow.counterclockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .sheet(isPresented: Binding(
                get: { pendingAddCoordinate != nil },
                set: { if !$0 { pendingAddCoordinate = nil } }
            )) {
                if let coord = pendingAddCoordinate {
                    ZoneEditorSheet(
                        existingZone: nil,
                        initialCoordinate: coord
                    ) { newZone in
                        routeDatabase.addZone(newZone)
                    }
                }
            }
            .sheet(item: $editingZone) { zone in
                ZoneEditorSheet(
                    existingZone: zone,
                    initialCoordinate: zone.coordinate
                ) { updated in
                    routeDatabase.updateZone(updated)
                }
            }
            .alert("Thông báo", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private var mapSection: some View {
        ZStack(alignment: .bottom) {
            MapReader { proxy in
                Map(position: $cameraPosition) {
                    UserAnnotation()
                    ForEach(filteredZones) { zone in
                        MapCircle(center: zone.coordinate, radius: zone.radiusMeters)
                            .foregroundStyle(color(for: zone.kind).opacity(0.22))
                            .stroke(color(for: zone.kind), lineWidth: 2)

                        Marker("\(zone.speedLimit) - \(zone.name)", coordinate: zone.coordinate)
                            .tint(color(for: zone.kind))
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                }
                .onTapGesture { screenPoint in
                    guard isTapToAddEnabled,
                          let coord = proxy.convert(screenPoint, from: .local) else { return }
                    pendingAddCoordinate = coord
                    isTapToAddEnabled = false
                }
            }

            HStack {
                Button {
                    isTapToAddEnabled.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isTapToAddEnabled ? "xmark.circle.fill" : "plus.circle.fill")
                        Text(isTapToAddEnabled ? "Chạm lên bản đồ để thả điểm..." : "Thêm vùng KDC / Chốt")
                            .fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(isTapToAddEnabled ? Color.orange : Color.green))
                    .foregroundStyle(.black)
                    .shadow(radius: 6)
                }
            }
            .padding(.bottom, 16)
        }
    }

    private var listSection: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableRoutes, id: \.self) { route in
                        Button {
                            routeFilter = route
                        } label: {
                            Text(route)
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(routeFilter == route ? Color.green : Color(.secondarySystemBackground))
                                )
                                .foregroundStyle(routeFilter == route ? .black : .primary)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }

            List {
                if !routeDatabase.disclaimer.isEmpty {
                    Section {
                        Text(routeDatabase.disclaimer)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Danh sách vùng (\(filteredZones.count))") {
                    ForEach(filteredZones) { zone in
                        Button {
                            editingZone = zone
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(zone.speedLimit)")
                                    .font(.headline.weight(.black))
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(color(for: zone.kind)))
                                    .foregroundStyle(.white)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(zone.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(zone.route) • Bán kính \(Int(zone.radiusMeters))m • \(zone.kind.title)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if !zone.note.isEmpty {
                                        Text(zone.note)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                routeDatabase.deleteZone(id: zone.id)
                            } label: {
                                Label("Xóa", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private func color(for kind: ZoneKind) -> Color {
        switch kind {
        case .residential: return .orange
        case .checkpoint: return .red
        case .passWarning: return .yellow
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let count = try routeDatabase.importJSONData(data, merge: false)
                alertMessage = "Đã nhập thành công \(count) vùng giới hạn tốc độ."
            } catch {
                alertMessage = "Không đọc được file JSON: \(error.localizedDescription)"
            }
        case .failure(let error):
            alertMessage = "Lỗi chọn file: \(error.localizedDescription)"
        }
    }
}

private struct ZoneEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let existingZone: SpeedZone?
    let initialCoordinate: CLLocationCoordinate2D
    let onSave: (SpeedZone) -> Void

    @State private var name: String = ""
    @State private var route: String = "QL20"
    @State private var radiusMeters: Double = 1000
    @State private var limit: SpeedLimit = .km50
    @State private var kind: ZoneKind = .residential
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin vùng") {
                    TextField("Tên vùng (VD: KDC Gia Kiệm)", text: $name)
                    TextField("Tuyến đường (VD: QL20, DT725)", text: $route)
                    Picker("Loại vùng", selection: $kind) {
                        ForEach(ZoneKind.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    Picker("Giới hạn tốc độ", selection: $limit) {
                        ForEach(SpeedLimit.allCases) { item in
                            Text("\(item.rawValue) km/h").tag(item)
                        }
                    }
                }

                Section("Phạm vi & Ghi chú") {
                    VStack(alignment: .leading) {
                        Text("Bán kính vùng: \(Int(radiusMeters)) m")
                        Slider(value: $radiusMeters, in: 150...3500, step: 50)
                    }
                    TextField("Ghi chú (tùy chọn)", text: $note)
                    Text(String(format: "Tọa độ: %.5f, %.5f", initialCoordinate.latitude, initialCoordinate.longitude))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(existingZone == nil ? "Thêm vùng mới" : "Sửa vùng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let zone = SpeedZone(
                            id: existingZone?.id ?? "custom-\(UUID().uuidString.prefix(8))",
                            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Vùng mới" : name,
                            route: route.trimmingCharacters(in: .whitespaces).isEmpty ? "QL20" : route,
                            latitude: existingZone?.latitude ?? initialCoordinate.latitude,
                            longitude: existingZone?.longitude ?? initialCoordinate.longitude,
                            radiusMeters: radiusMeters,
                            speedLimit: limit.rawValue,
                            kind: kind,
                            note: note
                        )
                        onSave(zone)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if let z = existingZone {
                    name = z.name
                    route = z.route
                    radiusMeters = z.radiusMeters
                    limit = z.limitEnum
                    kind = z.kind
                    note = z.note
                }
            }
        }
    }
}
