import Foundation

enum ShortcutActionType: String, Codable, CaseIterable {
    case text
    case function

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = (try? container.decode(String.self)) ?? ShortcutActionType.text.rawValue
        self = ShortcutActionType(rawValue: rawValue) ?? .text
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum TextTransformFunction: String, Codable, CaseIterable {
    case camelCase
    case snakeCase
    case kebabCase
    case onlyWords

    var title: String {
        switch self {
        case .camelCase:
            return "Camel case"
        case .snakeCase:
            return "Snake case"
        case .kebabCase:
            return "Kebab case"
        case .onlyWords:
            return "Only words"
        }
    }
}

struct ShortcutItem: Codable, Equatable {
    var id: UUID
    var enabled: Bool
    var hotkey: Hotkey?
    var folderID: UUID?
    var comment: String
    var actionType: ShortcutActionType
    var snippet: String
    var function: TextTransformFunction?

    var hasPayload: Bool {
        switch actionType {
        case .text:
            return !snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .function:
            return function != nil
        }
    }

    init(
        id: UUID = UUID(),
        enabled: Bool = true,
        hotkey: Hotkey? = nil,
        folderID: UUID? = nil,
        comment: String = "",
        actionType: ShortcutActionType = .text,
        snippet: String = "",
        function: TextTransformFunction? = nil
    ) {
        self.id = id
        self.enabled = enabled
        self.hotkey = hotkey
        self.folderID = folderID
        self.comment = comment
        self.actionType = actionType
        self.snippet = snippet
        self.function = function
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case enabled
        case hotkey
        case folderID
        case comment
        case actionType
        case snippet
        case function
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hotkey = try container.decodeIfPresent(Hotkey.self, forKey: .hotkey)
        folderID = try container.decodeIfPresent(UUID.self, forKey: .folderID)
        comment = try container.decodeIfPresent(String.self, forKey: .comment) ?? ""
        actionType = try container.decodeIfPresent(ShortcutActionType.self, forKey: .actionType) ?? .text
        snippet = try container.decodeIfPresent(String.self, forKey: .snippet) ?? ""
        function = try container.decodeIfPresent(TextTransformFunction.self, forKey: .function)
        if actionType == .function && function == nil {
            function = .camelCase
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(enabled, forKey: .enabled)
        try container.encodeIfPresent(hotkey, forKey: .hotkey)
        try container.encodeIfPresent(folderID, forKey: .folderID)
        try container.encode(comment, forKey: .comment)
        try container.encode(actionType, forKey: .actionType)
        try container.encode(snippet, forKey: .snippet)
        try container.encodeIfPresent(function, forKey: .function)
    }
}
