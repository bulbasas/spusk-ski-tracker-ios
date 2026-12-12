import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }

    static let speed = Color(hex: 0x62E3E0)
    static let vertical = Color(hex: 0x9BE870)
    static let blueAccent = Color(hex: 0x5EB1FF)
    static let turns = Color(hex: 0xFF9D5C)
    static let time = Color(hex: 0xFFE155)
    static let stop = Color(hex: 0xFF6B5C)
    static let dim = Color(hex: 0x9A9EA6)
    static let panel = Color(hex: 0x15181D)
}
