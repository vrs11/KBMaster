import Foundation

protocol TextTransforming {
    var function: TextTransformFunction { get }
    func transform(_ text: String) -> String
}

enum TextTransformService {
    private static let transformers: [TextTransformFunction: TextTransforming] = [
        .camelCase: CamelCaseTransformer(),
        .snakeCase: SnakeCaseTransformer(),
        .kebabCase: KebabCaseTransformer(),
        .onlyWords: OnlyWordsTransformer()
    ]

    static func apply(function: TextTransformFunction, to text: String) -> String {
        guard let transformer = transformers[function] else { return text }
        return transformer.transform(text)
    }
}

private enum WordExtractor {
    static func words(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }

        let acronymSeparated = text.replacingOccurrences(
            of: "([A-Z]+)([A-Z][a-z])",
            with: "$1 $2",
            options: .regularExpression
        )
        let camelSeparated = acronymSeparated.replacingOccurrences(
            of: "([a-z0-9])([A-Z])",
            with: "$1 $2",
            options: .regularExpression
        )

        return camelSeparated
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { $0.lowercased() }
    }

    static func plainWords(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        return text
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}

private struct CamelCaseTransformer: TextTransforming {
    let function: TextTransformFunction = .camelCase

    func transform(_ text: String) -> String {
        let words = WordExtractor.words(from: text)
        guard let first = words.first else { return "" }
        let tail = words.dropFirst().map(capitalizeFirst)
        return ([first] + tail).joined()
    }
}

private struct SnakeCaseTransformer: TextTransforming {
    let function: TextTransformFunction = .snakeCase

    func transform(_ text: String) -> String {
        WordExtractor.words(from: text).joined(separator: "_")
    }
}

private struct KebabCaseTransformer: TextTransforming {
    let function: TextTransformFunction = .kebabCase

    func transform(_ text: String) -> String {
        WordExtractor.words(from: text).joined(separator: "-")
    }
}

private struct OnlyWordsTransformer: TextTransforming {
    let function: TextTransformFunction = .onlyWords

    func transform(_ text: String) -> String {
        WordExtractor.plainWords(from: text).joined(separator: " ")
    }
}

private func capitalizeFirst(_ word: String) -> String {
    guard let first = word.first else { return "" }
    return String(first).uppercased() + word.dropFirst().lowercased()
}
