// User settings, persisted in UserDefaults and read live by the driver.
import AppKit
import Combine
import ServiceManagement

enum ButtonAction: String, CaseIterable, Identifiable {
    case rightClick, middleClick, doubleClick, scroll, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rightClick: "Right click"
        case .middleClick: "Middle click"
        case .doubleClick: "Double click"
        case .scroll: "Scroll"
        case .none: "Disabled"
        }
    }
}

enum EraserAction: String, CaseIterable, Identifiable {
    case eraser, leftClick, rightClick, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .eraser: "Eraser"
        case .leftClick: "Left click"
        case .rightClick: "Right click"
        case .none: "Disabled"
        }
    }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    @Published var upperButton: ButtonAction { didSet { defaults.set(upperButton.rawValue, forKey: "upperButton") } }
    @Published var lowerButton: ButtonAction { didSet { defaults.set(lowerButton.rawValue, forKey: "lowerButton") } }
    @Published var eraser: EraserAction { didSet { defaults.set(eraser.rawValue, forKey: "eraser") } }
    /// 0 = soft, 1 = firm.
    @Published var tipFeel: Double { didSet { defaults.set(tipFeel, forKey: "tipFeel") } }
    /// 0 = off, 1 = strong.
    @Published var tapStability: Double { didSet { defaults.set(tapStability, forKey: "tapStability") } }
    @Published var scrollOnlyWhileTouching: Bool { didSet { defaults.set(scrollOnlyWhileTouching, forKey: "scrollOnlyWhileTouching") } }
    /// 0 = slow, 1 = fast.
    @Published var scrollSpeed: Double { didSet { defaults.set(scrollSpeed, forKey: "scrollSpeed") } }
    /// "main", "all" or a screen's localized name.
    @Published var display: String { didSet { defaults.set(display, forKey: "display") } }
    @Published var keepProportions: Bool { didSet { defaults.set(keepProportions, forKey: "keepProportions") } }
    /// ExpressKeys on the right means the tablet lies rotated 180° (left-handed use).
    @Published var keysOnRight: Bool { didSet { defaults.set(keysOnRight, forKey: "keysOnRight") } }
    @Published var penEnabled: Bool { didSet { defaults.set(penEnabled, forKey: "penEnabled") } }
    @Published var openAtLogin: Bool {
        didSet {
            guard openAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if openAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                log("open at login failed: \(error)")
                DispatchQueue.main.async { self.openAtLogin = SMAppService.mainApp.status == .enabled }
            }
        }
    }

    private init() {
        defaults.register(defaults: [
            "upperButton": ButtonAction.scroll.rawValue,
            "lowerButton": ButtonAction.rightClick.rawValue,
            "eraser": EraserAction.eraser.rawValue,
            "tipFeel": 0.1,
            "tapStability": 0.35,
            "scrollOnlyWhileTouching": true,
            "scrollSpeed": 0.3,
            "display": "main",
            "keepProportions": true,
            "keysOnRight": false,
            "penEnabled": true,
        ])
        upperButton = ButtonAction(rawValue: defaults.string(forKey: "upperButton")!) ?? .scroll
        lowerButton = ButtonAction(rawValue: defaults.string(forKey: "lowerButton")!) ?? .rightClick
        eraser = EraserAction(rawValue: defaults.string(forKey: "eraser")!) ?? .eraser
        tipFeel = defaults.double(forKey: "tipFeel")
        tapStability = defaults.double(forKey: "tapStability")
        scrollOnlyWhileTouching = defaults.bool(forKey: "scrollOnlyWhileTouching")
        scrollSpeed = defaults.double(forKey: "scrollSpeed")
        display = defaults.string(forKey: "display")!
        keepProportions = defaults.bool(forKey: "keepProportions")
        keysOnRight = defaults.bool(forKey: "keysOnRight")
        penEnabled = defaults.bool(forKey: "penEnabled")
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    // Derived values used by the driver.
    var clickThreshold: Double { 0.01 + tipFeel * 0.3 }      // normalized pressure
    var tapStabilityPx: Double { tapStability * 12 }
    var scrollMultiplier: Double { 0.25 * pow(16, scrollSpeed) } // 0.25x … 4x

    /// Screen rectangle (global, top-left origin) the tablet maps to.
    var targetBounds: CGRect {
        let screens = NSScreen.screens
        func id(_ s: NSScreen) -> CGDirectDisplayID { s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0 }
        if display == "all" {
            return screens.map { CGDisplayBounds(id($0)) }.reduce(CGRect.null) { $0.union($1) }
        }
        if display != "main", let s = screens.first(where: { $0.localizedName == display }) {
            return CGDisplayBounds(id(s))
        }
        return CGDisplayBounds(CGMainDisplayID())
    }

    /// Part of the tablet (0…1 in each axis) that maps to the screen.
    var activeArea: CGRect {
        guard keepProportions else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let screen = targetBounds
        let tabletAspect = Tablet.maxX / Tablet.maxY, screenAspect = screen.width / screen.height
        // Trim the tablet's far edge (right or bottom), like Wacom's "force proportions".
        if tabletAspect > screenAspect { return CGRect(x: 0, y: 0, width: screenAspect / tabletAspect, height: 1) }
        return CGRect(x: 0, y: 0, width: 1, height: tabletAspect / screenAspect)
    }
}
