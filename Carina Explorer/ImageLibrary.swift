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
        /// The system's description of what went wrong (not shown to people).
        case failed(String)
    }

    private(set) var statuses: [String: Status] = [:]
    @ObservationIgnored private var progressByID: [String: Progress] = [:]

    init() {
        for image in RomanImage.all {
            statuses[image.id] = directory(for: image) == nil ? .notDownloaded : .available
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

    /// The folder holding the image's tiles, or nil if it isn't on this device.
    func directory(for image: RomanImage) -> URL? {
        if image.isBuiltIn { return TilePyramid.builtInDirectory }
        let overview = "Images/\(image.id)/\(image.id)_overview.jpg"
        if AssetPackManager.shared.assetPackIsAvailableLocally(withID: image.id),
           let url = try? AssetPackManager.shared.url(for: FilePath(overview)),
           FileManager.default.fileExists(atPath: url.path) {
            return url.deletingLastPathComponent()
        }
        #if DEBUG
        // For trying images in the simulator without a download server: copy a tile folder to
        // the app's Documents/Images/<id>.
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let folder = documents.appendingPathComponent("Images/\(image.id)", isDirectory: true)
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(image.id)_overview.jpg").path) {
                return folder
            }
        }
        #endif
        return nil
    }

    /// A tile pyramid for the image, or nil if it isn't on this device.
    func pyramid(for image: RomanImage) -> TilePyramid? {
        directory(for: image).map {
            TilePyramid(imageID: image.id, imageSize: CGSize(width: image.width, height: image.height), directory: $0)
        }
    }

    /// Downloads the image's asset pack, reporting progress through `statuses`. Returns whether
    /// the image is now available.
    @discardableResult
    func download(_ image: RomanImage) async -> Bool {
        guard !image.isBuiltIn, status(of: image) != .available else { return true }
        if case .downloading = status(of: image) { return false }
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
            guard let pack = try await AssetPackManager.shared.manifest.assetPack(withID: image.id) else {
                throw ManagedBackgroundAssetsError.assetPackNotFound(withID: image.id)
            }
            try await AssetPackManager.shared.ensureLocalAvailability(of: pack)
            statuses[image.id] = directory(for: image) == nil ? .failed("Downloaded tiles not found") : .available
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
        statuses[image.id] = directory(for: image) == nil ? .notDownloaded : .available
    }
}
