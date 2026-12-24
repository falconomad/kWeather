import CoreGraphics

/// Made together with the pictures. Everything is measured in parts of a square stage.
enum Stagebox {
    /// The part of the stage that each character needs.
    static let of: [String: CGRect] = [
        "cloud": CGRect(x: 0.1045, y: 0.2523, width: 0.8295, height: 0.3818),
        "dial": CGRect(x: 0.1568, y: 0.1500, width: 0.6886, height: 0.6864),
        "drizzle": CGRect(x: 0.1409, y: 0.1205, width: 0.7545, height: 0.5750),
        "drop": CGRect(x: 0.2705, y: 0.2477, width: 0.4591, height: 0.6114),
        "dry": CGRect(x: 0.2705, y: 0.2477, width: 0.4591, height: 0.6114),
        "fog": CGRect(x: 0.0000, y: 0.2182, width: 0.9341, height: 0.6523),
        "moon": CGRect(x: 0.2091, y: 0.0818, width: 0.6591, height: 0.7091),
        "mooncloud": CGRect(x: 0.1182, y: 0.0432, width: 0.8023, height: 0.6659),
        "rain": CGRect(x: 0.1409, y: 0.1205, width: 0.7545, height: 0.5750),
        "snow": CGRect(x: 0.2273, y: 0.1227, width: 0.5455, height: 0.7500),
        "storm": CGRect(x: 0.1409, y: 0.1227, width: 0.7545, height: 0.5750),
        "sun": CGRect(x: 0.1841, y: 0.2182, width: 0.6409, height: 0.5841),
        "suncloud": CGRect(x: 0.1432, y: 0.1568, width: 0.7455, height: 0.5432),
        "sunhot": CGRect(x: 0.1068, y: 0.1159, width: 0.7750, height: 0.7250),
        "wind": CGRect(x: 0.1864, y: 0.0932, width: 0.6341, height: 0.8614),
    ]
    /// Where its eyes are.
    static let eyes: [String: CGRect] = [
        "cloud": CGRect(x: 0.4045, y: 0.4648, width: 0.2068, height: 0.0920),
        "dial": CGRect(x: 0.4602, y: 0.4807, width: 0.0989, height: 0.0568),
        "drizzle": CGRect(x: 0.4125, y: 0.3284, width: 0.1886, height: 0.0932),
        "drop": CGRect(x: 0.3864, y: 0.5602, width: 0.2295, height: 0.1102),
        "dry": CGRect(x: 0.3875, y: 0.5739, width: 0.2284, height: 0.0966),
        "fog": CGRect(x: 0.4386, y: 0.3625, width: 0.1557, height: 0.0568),
        "moon": CGRect(x: 0.4023, y: 0.4409, width: 0.2398, height: 0.1091),
        "mooncloud": CGRect(x: 0.5602, y: 0.2841, width: 0.1489, height: 0.0682),
        "rain": CGRect(x: 0.4125, y: 0.3398, width: 0.1886, height: 0.0818),
        "snow": CGRect(x: 0.4386, y: 0.3614, width: 0.1318, height: 0.0659),
        "storm": CGRect(x: 0.4136, y: 0.3307, width: 0.1875, height: 0.0773),
        "sun": CGRect(x: 0.4398, y: 0.4432, width: 0.1511, height: 0.0773),
        "suncloud": CGRect(x: 0.5807, y: 0.2886, width: 0.1261, height: 0.0636),
        "sunhot": CGRect(x: 0.4398, y: 0.4557, width: 0.1511, height: 0.0648),
        "wind": CGRect(x: 0.4477, y: 0.4295, width: 0.0841, height: 0.0500),
    ]
}
