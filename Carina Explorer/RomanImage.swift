import Foundation

/// One of NASA's Roman Space Telescope images that Carina Glide can show. Carina is built into
/// the app; the others are Apple-hosted asset packs downloaded on request (see `ImageLibrary`).
/// Facts and credits come from NASA's release and image pages for the first images
/// (December 7, 2026).
nonisolated struct RomanImage: Identifiable, Equatable, Sendable {
    /// A NASA page or file about the image.
    struct Link: Identifiable, Sendable {
        let title: LocalizedStringResource
        let detail: LocalizedStringResource
        let icon: String
        let address: String
        var id: String { address }
    }

    /// Also the tile file prefix, the asset pack ID, and the `i` value in shared links.
    let id: String
    /// Full-resolution size in pixels.
    let width: Double
    let height: Double
    let name: LocalizedStringResource
    /// A one-line summary for the image picker.
    let facts: LocalizedStringResource
    let introduction: LocalizedStringResource
    let details: [LocalizedStringResource]
    let credit: LocalizedStringResource
    let processing: LocalizedStringResource
    let links: [Link]
    /// Approximate download size; zero for the built-in image.
    let downloadBytes: Int64

    var isBuiltIn: Bool { downloadBytes == 0 }
    /// Name of the small preview in the asset catalog, available before downloading.
    var thumbnailName: String { "Thumbnail-\(id)" }

    static func == (lhs: RomanImage, rhs: RomanImage) -> Bool { lhs.id == rhs.id }

    static func with(id: String) -> RomanImage? {
        all.first { $0.id == id }
    }

    static let all = [carina, largeMagellanicCloud, fornaxA, abell3128, orionNebula, milkyWayCore]

    static let carina = RomanImage(
        id: "carina",
        width: 45_680, height: 28_406,
        name: "Carina Nebula Complex",
        facts: "1.3 billion pixels · built in",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "Roman captured this 1.3-billion-pixel mosaic in about 9 hours of observing. It holds over 2 million stars across roughly 19,000 square light-years, about 7,500 light-years from Earth. Roman's infrared vision sees through dust that hides much of this region from visible-light telescopes.",
            "The great bubble near the center is Gum 31, carved out by intense radiation from the young stars of the open cluster NGC 3324.",
        ],
        credit: "Image: NASA, STScI, Caltech/IPAC",
        processing: "Image Processing: Joseph DePasquale (STScI), Alyssa Pagan (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "NASA's Roman Sees Stellar Melting Pot in Carina Nebula Complex",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-sees-stellar-melting-pot-in-carina-nebula-complex/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/carina-nebula-complex/"),
            Link(title: "Narrated Tour", detail: "Video tour of the Carina Nebula Complex",
                 icon: "play.rectangle",
                 address: "https://science.nasa.gov/asset/roman/narrated-tour-of-carina-nebula-complex/"),
            Link(title: "Expanding Our View", detail: "Interactive: star-forming regions seen by Roman",
                 icon: "sparkle.magnifyingglass",
                 address: "https://science.nasa.gov/asset/roman/expanding-our-view-of-star-forming-regions/"),
            Link(title: "Full-Resolution Image", detail: "JPEG, 45,680 × 28,406 pixels, about 1.3 GB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M9127D0NP9VQR3GVYXKY7AYM.jpg/jcr:content/renditions/100.jpg"),
        ],
        downloadBytes: 0)

    static let largeMagellanicCloud = RomanImage(
        id: "lmc",
        width: 52_205, height: 31_171,
        name: "Large Magellanic Cloud",
        facts: "1.6 billion pixels · 10 million stars",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "Roman's view of the dense bar of the Large Magellanic Cloud, the largest of the Milky Way's satellite galaxies, holds more than 10 million stars. Roman returned to it again and again, catching variable stars, mostly eclipsing binaries, as they blinked. Stars like these anchor how astronomers measure distances across the universe.",
            "The S-shaped nebula at lower right is LHA 120-N 119, where new stars are forming, with the star cluster NGC 1916 just to its left. Look through the bar to find distant background galaxies.",
        ],
        credit: "Image: NASA, STScI, Caltech/IPAC",
        processing: "Image Processing: Alyssa Pagan (STScI), Joseph DePasquale (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "NASA's Roman Captures Oddball Stars Blinking in Large Magellanic Cloud",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-captures-oddball-stars-blinking-in-large-magellanic-cloud/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/large-magellanic-cloud/"),
            Link(title: "Interactive", detail: "Mapping the dynamic heart of the Large Magellanic Cloud",
                 icon: "sparkle.magnifyingglass",
                 address: "https://science.nasa.gov/asset/roman/mapping-the-dynamic-heart-of-the-large-magellanic-cloud/"),
            Link(title: "Full-Resolution Image", detail: "JPEG, 52,205 × 31,171 pixels, about 1.9 GB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M912A0QA0JKBN3A99GAVHWZQ.jpg/jcr:content/renditions/100.jpg"),
        ],
        downloadBytes: 1_316_000_000)

    static let fornaxA = RomanImage(
        id: "fornax",
        width: 30_237, height: 19_976,
        name: "Fornax A",
        facts: "604 million pixels · merging galaxies",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "Roman caught the galaxy Fornax A, about 65 million light-years away, roughly 3 billion years into a merger that is still underway. Faint shells and streams of stars surround it, and gas flows into its dusty core toward an active supermassive black hole. Roman took this in a single 9-hour snapshot; other telescopes would need more than a hundred images.",
            "The spiral with a bright ring of young stars is NGC 1317. A torn-apart dwarf galaxy loops out from Fornax A, and distant galaxies, some merging and one bent by gravitational lensing, fill the background.",
        ],
        credit: "Image: NASA, STScI, Caltech/IPAC",
        processing: "Image Processing: Alyssa Pagan (STScI), Joseph DePasquale (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "In Single New Image, NASA's Roman Captures Galaxy in Flux",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/in-single-new-image-nasas-roman-captures-galaxy-in-flux/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/fornax-a/"),
            Link(title: "Narrated Tour", detail: "Video tour of Fornax A",
                 icon: "play.rectangle",
                 address: "https://science.nasa.gov/asset/roman/narrated-tour-of-fornax-a/"),
            Link(title: "Interactive", detail: "Portrait of a galaxy in flux",
                 icon: "sparkle.magnifyingglass",
                 address: "https://science.nasa.gov/asset/roman/portrait-of-a-galaxy-in-flux/"),
            Link(title: "Full-Resolution Image", detail: "JPEG, 30,237 × 19,976 pixels, about 600 MB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M90ZZTSTZEH4SZN6SVCJZVN4.jpg/jcr:content/renditions/100.jpg"),
        ],
        downloadBytes: 243_000_000)

    static let abell3128 = RomanImage(
        id: "abell",
        width: 31_000, height: 21_000,
        name: "Abell 3128",
        facts: "651 million pixels · galaxy cluster",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "Abell 3128 is a cluster of a few hundred galaxies about 800 million light-years away. Roman took this view in a single snapshot with its 300-megapixel infrared camera, covering more sky than the full Moon, and it is crowded with thousands of other galaxies far beyond the cluster.",
            "Look for a jellyfish galaxy trailing streamers of stripped gas, blue arcs of a distant galaxy bent by gravitational lensing, merging pairs, and a supermassive black hole that looks like a star.",
        ],
        credit: "Image: NASA, Caltech/IPAC, STScI",
        processing: "Image Processing: Robert Hurt (Caltech/IPAC), Alyssa Pagan (STScI), Joseph DePasquale (STScI), Dario Fadda (STScI), Vihang Mehta (Caltech/IPAC), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "NASA's Roman Reveals Cosmic Confetti Sprinkled in Distant Galaxy Cluster",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-reveals-cosmic-confetti-sprinkled-in-distant-galaxy-cluster/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/abell-3128/"),
            Link(title: "Narrated Tour", detail: "Video tour of Abell 3128",
                 icon: "play.rectangle",
                 address: "https://science.nasa.gov/asset/roman/narrated-tour-of-abell-3128/"),
            Link(title: "Interactive", detail: "Searching for dark matter in galaxy cluster Abell 3128",
                 icon: "sparkle.magnifyingglass",
                 address: "https://science.nasa.gov/asset/roman/searching-for-dark-matter-in-galaxy-cluster-abell-3128/"),
            Link(title: "Full-Resolution Image", detail: "JPEG, 31,000 × 21,000 pixels, about 650 MB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M8YEM6DKGDVYNZAXYC0F3DBX.jpg/jcr:content/renditions/100.jpg"),
        ],
        downloadBytes: 274_000_000)

    static let orionNebula = RomanImage(
        id: "orion",
        width: 55_320, height: 57_844,
        name: "Orion Nebula",
        facts: "3.2 billion pixels · star nursery",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "Roman stitched eight fields of view into this portrait of the Orion Nebula, the nearest large stellar nursery, about 1,500 light-years away. It spans roughly 1,800 square light-years where stars and planets are forming among glowing gas and dust. Roman took it as a bonus while it was being commissioned; earlier telescopes would have needed up to a few weeks to reach this resolution and depth.",
            "Look for the protostar HOPS 99 firing jets at upper right, the bowl of the Main Chasm and a smaller chasm carved out by the winds and radiation of young stars, and a spiral galaxy shining through the dust.",
        ],
        credit: "Image: NASA, STScI, Caltech/IPAC",
        processing: "Image Processing: Joseph DePasquale (STScI), Robert Hurt (Caltech/IPAC), Alyssa Pagan (STScI), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "NASA's Roman Image of Orion Nebula Showcases Widespread Star Birth",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-image-of-orion-nebula-showcases-widespread-star-birth/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/orion-nebula/"),
            Link(title: "Narrated Tour", detail: "Video tour of the Orion Nebula",
                 icon: "play.rectangle",
                 address: "https://science.nasa.gov/asset/roman/narrated-tour-of-orion/"),
            Link(title: "Full-Resolution Image", detail: "TIFF, 55,320 × 57,844 pixels, about 5 GB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M912197P56F57W76FA1F75HH.jpg/jcr:content/renditions/Full-Res-For-Print.tif"),
        ],
        downloadBytes: 941_000_000)

    static let milkyWayCore = RomanImage(
        id: "milkyway",
        width: 97_501, height: 107_819,
        name: "Milky Way Core",
        facts: "10.5 billion pixels · 300 million stars",
        introduction: "One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.",
        details: [
            "In under a day, Roman captured 28 fields of view of the heart of our galaxy, a 10-gigapixel mosaic holding more than 300 million stars. Carina Glide shows every pixel of it, rebuilt from STScI's full-resolution zoomable image. The fiery orange region left of center surrounds the Milky Way's central supermassive black hole.",
            "Look for a planetary nebula in the upper-left corner and a ghostly blue-white one along the upper-left edge, star-forming regions at upper right and in a dusty strand near the middle, and a quill-like jet from a newborn star at lower right.",
        ],
        credit: "Image: NASA, STScI, Caltech/IPAC",
        processing: "Image Processing: Alyssa Pagan (STScI), Joseph DePasquale (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)",
        links: [
            Link(title: "News Release", detail: "NASA's Roman Reveals Milky Way Heart, Home of Monster Black Hole",
                 icon: "newspaper",
                 address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-reveals-milky-way-heart-home-of-monster-black-hole/"),
            Link(title: "Image Page", detail: "Zoomable image, description, and downloads",
                 icon: "photo",
                 address: "https://science.nasa.gov/asset/roman/galactic-center/"),
            Link(title: "Narrated Tour", detail: "Video tour of the Milky Way's core",
                 icon: "play.rectangle",
                 address: "https://science.nasa.gov/asset/roman/narrated-tour-of-galactic-center/"),
            Link(title: "Half-Scale Image", detail: "TIFF, 48,751 × 53,910 pixels, about 6.4 GB",
                 icon: "arrow.down.circle",
                 address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M91239P2E7R443PXVB8R7Y3H.jpg/jcr:content/renditions/50-Full-Res-For-Print.tif"),
        ],
        downloadBytes: 3_139_000_000)
}
