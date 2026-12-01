import SwiftUI

/// The one way to make a guest in PocketVPhone: choose an IPSW, and run it.
///
/// PocketVPhone is an iOS/iPadOS runner. macOS, watchOS, tvOS and audioOS installs that the
/// engine still carries are not surfaced here.
struct InstallView: View {
    @ObservedObject private var devices = DeviceInstaller.shared
    @State private var jitReady = JITBootstrap.ready

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if devices.phase != .idle {
                        DeviceProgressView(installer: devices)
                    } else {
                        if let r = devices.resumable, GuestKind.localIPSW(r.kind) != nil {
                            resumeCard(r)
                        }
                        scopeCard
                        IPSWImportView(jitReady: jitReady)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .deskColumn()
            }
            .background { Desk.backdrop }
            .navigationTitle(devices.busy ? "Installing" : "New device")
            .task {
                while !Task.isCancelled { // the region may be claimed after a hand-off to StikDebug
                    jitReady = JITBootstrap.ready
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        }
    }

    /// What this app is for, said once at the top of the only install screen.
    private var scopeCard: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Desk.accent.opacity(0.16))
                Image(systemName: Device.isPad ? "ipad" : "iphone")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Desk.accentLight)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text("iOS and iPadOS")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Desk.text)
                Text("Pick an iPhone or iPad firmware. PocketVPhone makes the virtual device and starts it here.")
                    .font(.system(size: 14))
                    .foregroundStyle(Desk.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .deskCard()
    }

    private func resumeCard(_ r: DeviceInstaller.Resume) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("\(r.name) is not finished")
                .font(.system(size: 18, weight: .bold))
            Text("Its restore is done; the last steps did not complete. They can run again without a new download or restore.")
                .font(.system(size: 14))
                .foregroundStyle(Desk.dim)
            Button("Retry the last steps") { devices.resume() }
                .buttonStyle(DeskButtonStyle(enabled: jitReady))
                .disabled(!jitReady)
                .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .deskCard(radius: 24)
    }
}

/// The last lines of PocketVPhone's log.
private struct LogTail: View {
    @State private var lines: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            while !Task.isCancelled {
                lines = Array(HengeLog.recentLines(14))
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }
}

/// An iOS/iPadOS device being installed.
private struct DeviceProgressView: View {
    @ObservedObject var installer: DeviceInstaller

    var body: some View {
        VStack(spacing: 0) {
            switch installer.phase {
            case .done(let text):
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 54)).foregroundStyle(Desk.good).padding(.top, 8)
                    Text("Installed").font(.system(size: 24, weight: .bold))
                    Text(text).font(.system(size: 15)).foregroundStyle(Desk.dim).multilineTextAlignment(.center)
                    Button("Done") { installer.reset() }.buttonStyle(DeskButtonStyle())
                }
                .padding(20).frame(maxWidth: .infinity).deskCard(radius: 24).padding(.top, 8)
            case .failed(let text):
                VStack(alignment: .leading, spacing: 10) {
                    Text("It did not work").font(.system(size: 22, weight: .bold))
                    Text(text).font(.system(size: 15))
                    if installer.resumable != nil {
                        Button("Retry the last steps") { installer.resume() }.buttonStyle(DeskButtonStyle()).padding(.top, 6)
                        Text("The restored device is kept: no new download or restore.")
                            .font(.system(size: 13)).foregroundStyle(Desk.dim)
                    }
                    Button("Back") { installer.reset() }.buttonStyle(DeskButtonStyle()).padding(.top, 6)
                }
                .padding(18).deskCard(radius: 24).padding(.top, 8)
            default:
                Text("\(installer.title). Keep PocketVPhone open.")
                    .font(.system(size: 16)).foregroundStyle(Desk.dim)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.bottom, 16)
                VStack(spacing: 0) {
                    ForEach(Array(DeviceInstaller.stages.enumerated()), id: \.offset) { i, title in
                        HStack {
                            Text(title)
                                .font(.system(size: 16, weight: i == installer.stage ? .semibold : .regular))
                                .foregroundStyle(i > installer.stage ? Desk.faint : Desk.text)
                            Spacer()
                            if i < installer.stage {
                                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Desk.good)
                            } else if i == installer.stage {
                                if i == 0, installer.expected > 0, installer.downloaded < installer.expected {
                                    ProgressView().controlSize(.small)
                                } else if i == 2, installer.stepProgress > 0 {
                                    Text("\(Int(installer.stepProgress * 100))%").font(.system(size: 14)).monospacedDigit().foregroundStyle(Desk.dim)
                                } else {
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .padding(.horizontal, 17).padding(.vertical, 13)
                        if i < DeviceInstaller.stages.count - 1 { Rectangle().fill(Desk.hairline).frame(height: 0.5) }
                    }
                }
                .deskCard()
                if installer.stage == 0, installer.expected > 0 {
                    let fraction = min(Double(installer.downloaded) / Double(installer.expected), 1)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(Int(fraction * 100))%").font(.system(size: 44, weight: .bold)).monospacedDigit()
                        Text("\(ByteText.string(UInt64(installer.downloaded))) of \(ByteText.string(UInt64(installer.expected)))"
                             + (installer.speed > 1 ? " · \(ByteText.string(UInt64(installer.speed)))/s" : "")
                             + (installer.speed > 1 && installer.downloaded < installer.expected
                                ? " · about \(max(1, Int(Double(installer.expected - installer.downloaded) / installer.speed / 60))) min left" : ""))
                            .font(.system(size: 15)).foregroundStyle(Desk.dim).monospacedDigit()
                        DeskBar(fraction: fraction, height: 11)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .deskCard(radius: 24)
                    .padding(.top, 12)
                }
            }
            DeskHeading("Log")
            LogTail().padding(14).frame(maxWidth: .infinity, alignment: .leading).deskCard()
        }
    }
}
