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
        if loader(for: image) != nil { return .available }
        return AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id) ? .outdated : .notDownloaded
    }

    /// Re-checks every image that isn't mid-download. Downloading or removing one pack can
    /// affect what the system reports for the others.
    private func refreshOthers(than id: String) {
        for image in RomanImage.all where image.id != id {
            if case .downloading = status(of: image) { continue }
            statuses[image.id] = currentStatus(of: image)
        }
    }

    /// The image to show: the chosen one if it is on this device, otherwise Carina.
    func shownImage(selectedID: String) -> RomanImage {
        let chosen = RomanImage.with(id: selectedID) ?? .carina
        return status(of: chosen) == .available ? chosen : .carina
    }

    func status(of image: RomanImage) -> Status {
        statuses[image.id] ?? .notDownloaded
    }

    /// Reads the image's files, or nil if it isn't fully on this device.
    func loader(for image: RomanImage) -> TilePyramid.Loader? {
        if image.isBuiltIn {
            let folder = TilePyramid.builtInDirectory
            return { @Sendable name in try? Data(contentsOf: folder.appendingPathComponent(name), options: .mappedIfSafe) }
        }
        if AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id) {
            let load = Self.packLoader(for: image.id)
            if missingFile(of: image, load: load) == nil { return load }
        }
        #if DEBUG
        // For trying images in the simulator without a download server: copy a tile folder to
        // the app's Documents/Images/<id>.
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let folder = documents.appendingPathComponent("Images/\(image.id)", isDirectory: true)
            let load: TilePyramid.Loader = { @Sendable name in
                try? Data(contentsOf: folder.appendingPathComponent(name), options: .mappedIfSafe)
            }
            if missingFile(of: image, load: load) == nil { return load }
        }
        #endif
        return nil
    }

    /// Reads a file from the image's own asset pack only. Searching all downloaded packs together
    /// lost track of the Milky Way core's files once other images were downloaded.
    nonisolated private static func packLoader(for id: String) -> TilePyramid.Loader {
        { @Sendable name in
            try? AssetPackManager.shared.contents(at: FilePath("Images/\(id)/\(name)"),
                                                  searchingInAssetPackWithID: id, options: .mappedIfSafe)
        }
    }

    /// The first expected file that can't be read, or nil if the image is complete. An older pack
    /// built at another size (or a partial one) lacks the last full-resolution tile that this
    /// version's size calls for, and drawing it would leave most of the image blank.
    private func missingFile(of image: RomanImage, load: TilePyramid.Loader) -> String? {
        let tile = 512.0
        let lastColumn = Int((image.width / tile).rounded(.up)) - 1
        let lastRow = Int((image.height / tile).rounded(.up)) - 1
        for name in ["\(image.id)_overview.jpg", "\(image.id)_L0_\(lastColumn)_\(lastRow).jpg"] where load(name) == nil {
            return name
        }
        return nil
    }

    /// A tile pyramid for the image, or nil if it isn't on this device.
    func pyramid(for image: RomanImage) -> TilePyramid? {
        guard let load: TilePyramid.Loader = loader(for: image) else { return nil }
        return TilePyramid(imageID: image.id, imageSize: CGSize(width: image.width, height: image.height), load: load)
    }

    /// Downloads the image's asset pack, reporting progress through `statuses`. Returns whether
    /// the image is now available.
    @discardableResult
    func download(_ image: RomanImage) async -> Bool {
        guard !image.isBuiltIn, status(of: image) != .available else { return true }
        if case .downloading = status(of: image) { return false }
        statuses[image.id] = .downloading(0)

        // Follow the download's progress while it runs. A download that pauses and resumes (as
        // long ones can) reports a new Progress, so keep reading updates and show the latest one.
        let watcher = Task { [weak self] in
            for await update in AssetPackManager.shared.statusUpdates(forAssetPackWithID: image.id) {
                if case .downloading(_, let progress) = update {
                    self?.progressByID[image.id] = progress
                }
            }
        }
        let poller = Task { [weak self] in
            while !Task.isCancelled {
                if let progress = self?.progressByID[image.id], case .downloading = self?.statuses[image.id] {
                    self?.statuses[image.id] = .downloading(progress.fractionCompleted)
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer {
            watcher.cancel()
            poller.cancel()
            progressByID[image.id] = nil
        }

        do {
            if AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id) {
                // The pack is on the device but unusable (outdated or incomplete). Asking for it
                // again would return at once with the same copy, so remove it and fetch it fresh.
                try? await AssetPackManager.shared.remove(assetPackWithID: image.id)
            }
            guard let pack = try await AssetPackManager.shared.manifest.assetPack(withID: image.id) else {
                throw ManagedBackgroundAssetsError.assetPackNotFound(withID: image.id)
            }
            try await AssetPackManager.shared.ensureLocalAvailability(of: pack, requireLatestVersion: true)
            if let missing = missingFile(of: image, load: Self.packLoader(for: image.id)) {
                let version = (try? AssetPackManager.shared.localVersion(ofAssetPackWithID: image.id)) ?? pack.version
                statuses[image.id] = .failed(String(localized: "The download was an older version of this image (version \(version)).")
                                             + " [missing \(missing)]")
            } else {
                statuses[image.id] = .available
            }
        } catch {
            let wasCancelled = progressByID[image.id]?.isCancelled == true || error is CancellationError
            statuses[image.id] = wasCancelled ? .notDownloaded : .failed(error.localizedDescription)
        }
        refreshOthers(than: image.id)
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
        refreshOthers(than: image.id)
    }
}
