import AppKit

// ThreeDo: drei Todos am Tag. Kein Dock-Symbol, kein Netzwerk.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
