import Foundation
import Observation
import BackgroundAssets
import System

/// Which Roman images are on this device, and downloading the rest. Carina is built in; every
/// other image is an Apple-hosted, on-demand asset pack whose ID is the image's ID, holding
/// its tiles under `Images/<id>/` (see Scripts/make_asset_packs.sh).
@Observable
final class ImageLibrary {
    enum Status: Equatable {
        case notDownloaded
        /// Fraction complete, 0...1.
        case downloading(Double)
        case available
        /// Downloaded, but from an older or incomplete pack that doesn't match this version of
        /// the app (for example the half-scale Milky Way core before the full-resolution one).
        case outdated
        /// What went wrong, shown in small print under the friendly message.
        case failed(String)
    }

    private(set) var statuses: [String: Status] = [:]
    @ObservationIgnored private var progressByID: [String: Progress] = [:]

    init() {
        for image in RomanImage.all {
            statuses[image.id] = currentStatus(of: image)
        }
    }

    /// What's on the device for the image right now (ignoring downloads in progress).
    private func currentStatus(of image: RomanImage) -> Status {
        if locator(for: image) != nil { return .available }
        return AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id) ? .outdated : .notDownloaded
    }

    /// The image to show: the chosen one if it is on this device, otherwise Carina.
    func shownImage(selectedID: String) -> RomanImage {
        let chosen = RomanImage.with(id: selectedID) ?? .carina
        return status(of: chosen) == .available ? chosen : .carina
    }

    func status(of image: RomanImage) -> Status {
        statuses[image.id] ?? .notDownloaded
    }

    /// Finds the image's files, or nil if it isn't fully on this device.
    func locator(for image: RomanImage) -> TilePyramid.Locator? {
        if image.isBuiltIn {
            let folder = TilePyramid.builtInDirectory
            return { @Sendable name in folder.appendingPathComponent(name) }
        }
        if AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id) {
            let locate = Self.packLocator(for: image.id)
            if missingFile(of: image, locate: locate) == nil { return locate }
        }
        #if DEBUG
        // For trying images in the simulator without a download server: copy a tile folder to
        // the app's Documents/Images/<id>.
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let folder = documents.appendingPathComponent("Images/\(image.id)", isDirectory: true)
            let locate: TilePyramid.Locator = { @Sendable name in
                let url = folder.appendingPathComponent(name)
                return FileManager.default.fileExists(atPath: url.path) ? url : nil
            }
            if missingFile(of: image, locate: locate) == nil { return locate }
        }
        #endif
        return nil
    }

    /// Looks up each file through the asset pack manager. All downloaded packs share one
    /// namespace, and the system doesn't promise their files sit together in one folder.
    nonisolated private static func packLocator(for id: String) -> TilePyramid.Locator {
        { @Sendable name in
            guard let url = try? AssetPackManager.shared.url(for: FilePath("Images/\(id)/\(name)")),
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
            return url
        }
    }

    /// The first expected file that can't be found, or nil if the image is complete. An older pack
    /// built at another size (or a partial one) lacks the last full-resolution tile that this
    /// version's size calls for, and drawing it would leave most of the image blank.
    private func missingFile(of image: RomanImage, locate: TilePyramid.Locator) -> String? {
        let tile = 512.0
        let lastColumn = Int((image.width / tile).rounded(.up)) - 1
        let lastRow = Int((image.height / tile).rounded(.up)) - 1
        for name in ["\(image.id)_overview.jpg", "\(image.id)_L0_\(lastColumn)_\(lastRow).jpg"] where locate(name) == nil {
            return name
        }
        return nil
    }

    /// A tile pyramid for the image, or nil if it isn't on this device.
    func pyramid(for image: RomanImage) -> TilePyramid? {
        guard let locate: TilePyramid.Locator = locator(for: image) else { return nil }
        return TilePyramid(imageID: image.id, imageSize: CGSize(width: image.width, height: image.height), locate: locate)
    }

    /// Downloads the image's asset pack, reporting progress through `statuses`. Returns whether
    /// the image is now available.
    @discardableResult
    func download(_ image: RomanImage) async -> Bool {
        guard !image.isBuiltIn, status(of: image) != .available else { return true }
        if case .downloading = status(of: image) { return false }
        let wasOutdated = status(of: image) == .outdated
        statuses[image.id] = .downloading(0)

        // Follow the download's progress while it runs.
        let watcher = Task { [weak self] in
            for await update in AssetPackManager.shared.statusUpdates(forAssetPackWithID: image.id) {
                guard case .downloading(_, let progress) = update else { continue }
                self?.progressByID[image.id] = progress
                while !Task.isCancelled, !progress.isFinished, !progress.isCancelled {
                    if case .downloading = self?.statuses[image.id] {
                        self?.statuses[image.id] = .downloading(progress.fractionCompleted)
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }
        defer {
            watcher.cancel()
            progressByID[image.id] = nil
        }

        do {
            if wasOutdated {
                // An outdated pack is unusable, and asking for "the latest version" while it is
                // present can return at once with the old copy still in place. Remove it so the
                // download below has to fetch the current version.
                try? await AssetPackManager.shared.remove(assetPackWithID: image.id)
            }
            // The phone caches its list of packs, and a stale list hands back an old version.
            // Refresh it from Apple's servers first.
            _ = try? await AssetPackManager.shared.checkForUpdates()
            guard let pack = try await AssetPackManager.shared.manifest.assetPack(withID: image.id) else {
                throw ManagedBackgroundAssetsError.assetPackNotFound(withID: image.id)
            }
            // Require the latest version, so an outdated pack is replaced rather than kept.
            try await AssetPackManager.shared.ensureLocalAvailability(of: pack, requireLatestVersion: true)
            if locator(for: image) == nil {
                let version = (try? AssetPackManager.shared.localVersion(ofAssetPackWithID: image.id)) ?? pack.version
                let missing = missingFile(of: image, locate: Self.packLocator(for: image.id)) ?? "?"
                statuses[image.id] = .failed(String(localized: "The download was an older version of this image (version \(version)).")
                                             + " [missing \(missing)]")
            } else {
                statuses[image.id] = .available
            }
        } catch {
            let wasCancelled = progressByID[image.id]?.isCancelled == true || error is CancellationError
            statuses[image.id] = wasCancelled ? .notDownloaded : .failed(error.localizedDescription)
        }
        return status(of: image) == .available
    }

    /// Stops a download in progress.
    func cancelDownload(of image: RomanImage) {
        progressByID[image.id]?.cancel()
    }

    /// Deletes a downloaded image to free space. It can be downloaded again later.
    func remove(_ image: RomanImage) async {
        guard !image.isBuiltIn else { return }
        try? await AssetPackManager.shared.remove(assetPackWithID: image.id)
        statuses[image.id] = currentStatus(of: image)
    }
}
