import BackgroundAssets
import ExtensionFoundation
import StoreKit

/// Lets the system download and update Carina Glide's extra images (Apple-hosted asset packs)
/// while the app isn't running. Every pack is on demand, so the default behavior is all it needs.
@main
struct DownloaderExtension: StoreDownloaderExtension {}
