import AppKit

struct Hotkey: Equatable, Codable {
    let keyCode: UInt32
    let modifiers: NSEvent.ModifierFlags

    var isValid: Bool {
        let allowed: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
        return !modifiers.intersection(allowed).isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case keyCode
        case modifiersRawValue
    }

    init(keyCode: UInt32, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try container.decode(UInt32.self, forKey: .keyCode)
        let rawValue = try container.decode(UInt.self, forKey: .modifiersRawValue)
        modifiers = NSEvent.ModifierFlags(rawValue: rawValue)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyCode, forKey: .keyCode)
        try container.encode(modifiers.rawValue, forKey: .modifiersRawValue)
    }
}
