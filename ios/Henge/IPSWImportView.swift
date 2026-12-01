import SwiftUI
import UniformTypeIdentifiers
import VPhoneArchiveKit
import VPhoneCoreKit

/// Choose an IPSW, identify its guest, and hand the local source to the same
/// on-device installer used by the catalog. No prepared VM is required.
struct IPSWImportView: View {
    let jitReady: Bool
    @ObservedObject private var jit = JITCoordinator.shared
    @State private var choosing = false
    @State private var checking = false
    @State private var file: URL?
    @State private var metadata: IPSWMetadata?
    @State private var profiles: [IPSWMetadata.Profile] = []
    @State private var selected = ""
    @State private var error: String?
    @AppStorage("henge.cpus") private var cpus = 4

    private var guest: VPhoneGuestDevice? { VPhoneGuestDevice.named(selected) }
    private var kind: GuestKind? { GuestKind.localIPSW(selected) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Run an IPSW").font(.system(size: 26, weight: .bold))
            Text("Choose your firmware. PocketVPhone prepares a virtual device and starts it here.")
                .foregroundStyle(Desk.dim)
            Button(file == nil ? "Choose IPSW" : "Choose another IPSW") { choosing = true }
                .buttonStyle(DeskButtonStyle()).disabled(checking)
            if checking { ProgressView("Reading firmware…") }
            if let file, let metadata {
                Text(file.lastPathComponent).font(.system(size: 14)).lineLimit(2)
                Text("\(guest?.family.osName ?? "OS") \(metadata.version) · \(metadata.build)")
                    .font(.system(size: 17, weight: .semibold))
                if profiles.count > 1 {
                    Picker("Virtual device", selection: $selected) {
                        ForEach(profiles) { profile in
                            Text(VPhoneGuestDevice.named(profile.id)?.productName ?? profile.id).tag(profile.id)
                        }
                    }
                } else if let guest { Text(guest.productName).foregroundStyle(Desk.dim) }
                if let kind, kind.available {
                    if let note = kind.note { Text(note).font(.system(size: 13)).foregroundStyle(Desk.dim) }
                    Button("Create and Run") { install() }
                        .buttonStyle(DeskButtonStyle(enabled: jitReady && !Device.chipTooOld))
                        .disabled(!jitReady || Device.chipTooOld || checking)
                    Text("Additional firmware downloads automatically. Keep PocketVPhone open and your device plugged in.")
                        .font(.system(size: 13)).foregroundStyle(Desk.dim)
                } else {
                    Text(kind?.note ?? "This model is not supported by this build yet.")
                        .font(.system(size: 14)).foregroundStyle(Desk.dim)
                }
            }
            if let error { Text(error).font(.system(size: 14)).foregroundStyle(.red) }
            if Device.chipTooOld {
                Text(Device.chipTooOldText).font(.system(size: 13)).foregroundStyle(Desk.dim)
            } else if !jitReady {
                Text("Turn on JIT to prepare and run a virtual device.").font(.system(size: 13)).foregroundStyle(Desk.dim)
                Button("Turn On JIT") { jit.enable() }.buttonStyle(DeskButtonStyle())
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).deskCard(radius: 30)
        .fileImporter(isPresented: $choosing,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let files):
                guard let file = files.first else { return }
                guard file.pathExtension.lowercased() == "ipsw" else {
                    error = "That isn't an IPSW. Choose an Apple firmware file ending in .ipsw."
                    return
                }
                inspect(file)
            case .failure(let failure): error = failure.localizedDescription
            }
        }
    }

    private func inspect(_ url: URL) {
        checking = true
        error = nil
        file = nil
        metadata = nil
        profiles = []
        selected = ""
        Task { @MainActor in
            defer { checking = false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let info = try await Task.detached(priority: .userInitiated) {
                    let entries = try VPhoneArchiveReader.entries(of: url)
                    let manifests = entries.filter { $0.path == "BuildManifest.plist" }
                    guard manifests.count == 1, let manifest = manifests.first,
                          !manifest.isDirectory, !manifest.isSymlink,
                          manifest.size > 0, manifest.size <= 32 << 20 else {
                        throw IPSWMetadata.Failure.invalidManifest
                    }
                    return try IPSWMetadata(data: VPhoneArchiveReader.readMember("BuildManifest.plist", from: url))
                }.value
                let candidates = info.candidates(info.productTypes.compactMap { product in
                    guard let device = VPhoneGuestDevice.named(product), device.restoreBase == nil else { return nil }
                    return IPSWMetadata.Profile(id: device.productType, board: device.deviceClass)
                })
                guard !candidates.isEmpty else {
                    error = "This firmware targets \(info.productTypes.joined(separator: ", ")). This build has no matching virtual device profile."
                    return
                }
                metadata = info
                profiles = candidates
                selected = candidates[0].id
                file = url
            } catch { self.error = error.localizedDescription }
        }
    }

    private func install() {
        guard let file, let metadata, let guest, let kind, kind.available else { return }
        let companion = VPhoneFirmwareCatalog.recommendedCloudOS(forDevice: guest.productType,
                                                               version: metadata.version, url: file.path)
        let pairing = VPhoneFirmwarePairing(device: guest.productType,
            iosName: "\(guest.family.osName) \(metadata.version) (\(metadata.build))", iosURL: file.path,
            cloudosName: companion.name, cloudosURL: companion.url)
        DeviceInstaller.shared.start(kind, pairing, name: "\(guest.productName) · \(metadata.version)",
                                     cpus: cpus, localIPSW: file)
    }
}
