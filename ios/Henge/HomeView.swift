import SwiftUI
import UniformTypeIdentifiers

/// Your virtual iPhone or iPad as you left it, and one big button.
struct HomeView: View {
    @ObservedObject private var machines = Machines.shared
    @ObservedObject private var devices = DeviceInstaller.shared
    @ObservedObject private var jit = JITCoordinator.shared
    @Binding var running: VirtualMac?
    @Binding var tab: RootView.Tab
    @State private var picking = false
    @State private var jitReady = JITBootstrap.ready
    @State private var chosen: UUID?

    /// The device on show: the one picked, or the one used last.
    private var machine: VirtualMac? {
        if let chosen, let machine = machines.all.first(where: { $0.id == chosen }) { return machine }
        return machines.all.max { ($0.lastUsed ?? $0.added) < ($1.lastUsed ?? $1.added) }
    }

    private var guestSymbol: String { Device.isPad ? "ipad" : "iphone" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    notices
                    if let machine {
                        DeviceHero(machine: machine, jitReady: jitReady, start: { running = machine }, turnOnJIT: { jit.enable() },
                                   jitNote: jitReady ? nil : (JITBootstrap.lastFailure ?? jit.automaticDescription))
                        HStack(spacing: 10) {
                            FactTile(title: "Disk", value: ByteText.string(UInt64(max(machine.bytesUsed, 0))))
                            FactTile(title: "Last used", value: machine.lastUsedText)
                        }
                        others(besides: machine)
                    } else {
                        firstDevice
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .deskColumn()
            }
            .background { Desk.backdrop }
            .navigationTitle("PocketVPhone")
            .navigationDestination(for: VirtualMac.self) { MacSettingsView(mac: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Choose IPSW…", systemImage: "arrow.down.circle") { tab = .install }
                        Button("Bring in a device from a folder…", systemImage: "folder") { picking = true }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add a virtual device")
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                if case let .success(url) = result { machines.importFolder(url) }
            }
            .task {
                while !Task.isCancelled { // the region may be claimed after a hand-off to StikDebug
                    jitReady = JITBootstrap.ready
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        }
    }

    @ViewBuilder private var notices: some View {
        if Device.chipTooOld {
            NoticeRow(symbol: "exclamationmark.triangle.fill", text: Device.chipTooOldText, tint: Desk.bad)
        }
        if devices.busy {
            Button { tab = .install } label: {
                NoticeRow(symbol: "arrow.down.circle.fill", text: "Installing \(devices.title)…", trailing: "See")
            }
        }
        if let name = machines.importing {
            NoticeRow(symbol: "square.and.arrow.down.fill",
                      text: machines.unpacked > 0 ? String(format: "Unpacking %@'s disk… %.0f%%", name, machines.unpacked * 100) : "Bringing in \(name)…")
        }
        if let error = machines.lastError {
            NoticeRow(symbol: "exclamationmark.triangle.fill", text: error, tint: Desk.bad)
        }
    }

    private var firstDevice: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Desk.raised.opacity(0.55))
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Desk.hairline, lineWidth: 0.5)
                VStack(spacing: 12) {
                    Image(systemName: guestSymbol)
                        .font(.system(size: 58, weight: .light))
                        .foregroundStyle(Desk.accentGradient)
                    HStack(spacing: 7) {
                        Circle().fill(Desk.signal).frame(width: 7, height: 7)
                        Text("iOS / iPadOS")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Desk.dim)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            Text("No virtual devices yet")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Desk.text)
            Text("Choose an iPhone or iPad firmware. PocketVPhone prepares the virtual device and starts it here.")
                .font(.system(size: 15)).foregroundStyle(Desk.dim).multilineTextAlignment(.center)
            Button("Choose IPSW") { tab = .install }.buttonStyle(DeskButtonStyle())
            Text("Prepared device folders still work as a development import.")
                .font(.system(size: 13)).foregroundStyle(Desk.faint).multilineTextAlignment(.center)
            Button("Bring in a device from a folder") { picking = true }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Desk.accentLight)
        }
        .padding(16)
        .deskCard(radius: 30)
    }

    @ViewBuilder private func others(besides shown: VirtualMac) -> some View {
        let rest = machines.all.filter { $0.id != shown.id }
        if !rest.isEmpty {
            DeskHeading("Other devices")
            VStack(spacing: 0) {
                ForEach(rest) { other in
                    Button { chosen = other.id } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(other.name).font(.system(size: 16, weight: .medium)).foregroundStyle(Desk.text)
                                Text(other.summary).font(.system(size: 13)).foregroundStyle(Desk.dim)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Desk.faint)
                        }
                        .padding(.horizontal, 17)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    if other.id != rest.last?.id { Rectangle().fill(Desk.hairline).frame(height: 0.5) }
                }
            }
            .deskCard()
        }
    }
}

extension VirtualMac {
    var bytesUsed: Int64 {
        Int64((try? disk.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
    }

    var lastUsedText: String {
        guard let lastUsed else { return "Never" }
        if Calendar.current.isDateInToday(lastUsed) { return "Today" }
        if Calendar.current.isDateInYesterday(lastUsed) { return "Yesterday" }
        return lastUsed.formatted(.dateTime.month(.abbreviated).day())
    }

    var summary: String {
        var parts: [String] = []
        if let osName { parts.append(osName) }
        parts.append("\(ramMB / 1024) GB")
        return parts.joined(separator: " · ")
    }
}

/// The picture of the device, its name, and Start.
private struct DeviceHero: View {
    let machine: VirtualMac
    let jitReady: Bool
    let start: () -> Void
    let turnOnJIT: () -> Void
    let jitNote: String?
    @AppStorage("henge.cpus") private var cpus = 4

    private var guestSymbol: String {
        if machine.name.localizedCaseInsensitiveContains("ipad") { return "ipad" }
        if machine.name.localizedCaseInsensitiveContains("iphone") { return "iphone" }
        return machine.screen.width >= machine.screen.height ? "ipad" : "iphone"
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationLink(value: machine) {
                VStack(spacing: 0) {
                    preview
                    HStack {
                        Text(machine.name).font(.system(size: 24, weight: .bold)).foregroundStyle(Desk.text).lineLimit(1)
                        Spacer()
                        Text(jitReady ? "JIT on" : "JIT off")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(jitReady ? Desk.signal : Desk.warn)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background((jitReady ? Desk.signal : Desk.warn).opacity(0.13), in: Capsule())
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Desk.faint)
                    }
                    .padding(.top, 15)
                    .padding(.horizontal, 5)
                    Text("\(machine.summary) · \(cpus) CPUs")
                        .font(.system(size: 15))
                        .foregroundStyle(Desk.dim)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 5)
                        .padding(.top, 3)
                }
            }
            .buttonStyle(.plain)
            if jitReady {
                Button(action: start) {
                    if InstantResume.enabled && InstantResume.hasSave(for: machine) {
                        Label("Resume", systemImage: "play.fill")
                    } else {
                        Label("Start", systemImage: "play.fill")
                    }
                }
                .buttonStyle(DeskButtonStyle())
                .padding(.top, 15)
            } else {
                if let jitNote {
                    Text(jitNote).font(.system(size: 13)).foregroundStyle(Desk.dim)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 5)
                        .padding(.top, 10)
                }
                Button("Turn On JIT", action: turnOnJIT)
                    .buttonStyle(DeskButtonStyle())
                    .padding(.top, 15)
            }
        }
        .padding(14)
        .deskCard(radius: 30)
    }

    @ViewBuilder private var preview: some View {
        ZStack {
            Desk.raised.opacity(0.5)
            if let image = UIImage(contentsOfFile: MacPreview.file(for: machine).path) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: guestSymbol)
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(Desk.faint)
            }
        }
        .aspectRatio(machine.aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Desk.hairline, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

private struct FactTile: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 13)).foregroundStyle(Desk.dim)
            Text(value).font(.system(size: 21, weight: .bold)).foregroundStyle(Desk.text).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .deskCard()
    }
}

struct NoticeRow: View {
    let symbol: String
    let text: String
    var trailing: String?
    var tint: Color = Desk.accentLight

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).font(.system(size: 15)).foregroundStyle(Desk.text).multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if let trailing { Text(trailing).font(.system(size: 15, weight: .semibold)).foregroundStyle(Desk.accentLight) }
        }
        .padding(14)
        .deskCard()
    }
}
