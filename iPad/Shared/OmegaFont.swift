import CoreText
import SwiftUI

/// The display typeface for the title and the measured numbers: the first font file in the bundle's Fonts folder.
/// With no file there, they fall back to the system font.
enum OmegaFont {
    /// PostScript name of the loaded font, nil when the folder holds none.
    static let name: String? = {
        guard let folder = Bundle.main.url(forResource: "Fonts", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return nil }
        let fonts = files
            .filter { ["otf", "ttf"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for url in fonts {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            // Ask the file for its name; vendors spell Eurostile's styles differently.
            if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
               let first = descriptors.first,
               let name = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String {
                return name
            }
        }
        return nil
    }()
}

extension Font {
    /// `weight` only matters for the system-font fallback; the bundled font has one weight.
    static func omega(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let name = OmegaFont.name { return .custom(name, size: size) }
        return .system(size: size, weight: weight)
    }
}
