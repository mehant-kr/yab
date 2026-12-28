import AppKit
import JavaScriptCore
import SwiftUI

// Code in an answer, colored by its language's own rules: Prism's grammars
// (Resources/Syntax), run here in JavaScriptCore, off the main thread. Only
// the color of a letter changes, never its size, so a block colored a moment
// after it is drawn moves nothing.

/// What a block's fence says it is written in.
struct CodeLanguage: Equatable {
    /// Prism's grammar for it; empty when it is read as plain text.
    let grammar: String
    /// The name shown: "Swift", or the fence's own word when nobody knows it.
    let title: String

    static let plain = CodeLanguage(grammar: "", title: "Text")

    /// From the words after a fence's marks: "swift", "ts title=a.ts",
    /// "{.python}", "swift:Sources/App.swift", "diff-js".
    init(fence: String) {
        let word = fence.trimmingCharacters(in: CharacterSet(charactersIn: " \t{}."))
            .prefix { !$0.isWhitespace && !",;:{}".contains($0) }
        let name = word.lowercased()
        let guesses = [name, name.split(separator: ".").last.map(String.init) ?? "", String(name.prefix { $0 != "-" })]
        if name.isEmpty || name.contains("=") {
            self = .plain
        } else if let known = guesses.lazy.compactMap({ Self.names[$0] }).first, known.count == 2 {
            self.init(grammar: known[0], title: known[1])
        } else {
            self.init(grammar: "", title: String(word))
        }
    }

    private init(grammar: String, title: String) {
        self.grammar = grammar
        self.title = title
    }

    /// Every name a fence may use: its grammar and its title.
    static let names: [String: [String]] = {
        guard let data = CodeInk.file("languages.json") else { return [:] }
        return (try? JSONDecoder().decode([String: [String]].self, from: data)) ?? [:]
    }()
}

enum CodeInk {
    /// As ink.js numbers them.
    enum Ink: Int, CaseIterable {
        case plain, comment, keyword, string, value, call, type, tag, added, removed

        /// Each reads at 4.5 to 1 or better on a block's ground.
        var color: Color? {
            switch self {
            case .plain: nil
            case .comment: Self.pair(0x59636E, 0x9198A1)
            case .keyword: Self.pair(0xCF222E, 0xFF7B72)
            case .string: Self.pair(0x0A3069, 0xA5D6FF)
            case .value: Self.pair(0x0550AE, 0x79C0FF)
            case .call: Self.pair(0x6639BA, 0xD2A8FF)
            case .type: Self.pair(0x953800, 0xFFA657)
            case .tag, .added: Self.pair(0x116329, 0x7EE787)
            case .removed: Self.pair(0xA40E26, 0xFF7B72)
            }
        }

        private static func pair(_ light: Int, _ dark: Int) -> Color {
            func color(_ hex: Int) -> NSColor {
                NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
            }
            let (light, dark) = (color(light), color(dark))
            return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
        }

        static let colors: [Color?] = allCases.map(\.color)
    }

    /// Letters in a row of one ink, counted in UTF-16.
    struct Run: Equatable, Sendable {
        let length: Int
        let ink: Ink
    }

    /// Longer code stays plain: nobody reads it here, and it would hold up the rest.
    static let longest = 60_000

    @MainActor private static var memo: [String: [Run]] = [:]
    private static let queue = DispatchQueue(label: "yab.code-ink", qos: .userInitiated)
    /// Made and used on `queue` only: reading every grammar takes a moment.
    nonisolated(unsafe) private static var reader: JSValue?

    static func file(_ name: String) -> Data? {
        let app = Bundle.main.bundleURL.pathExtension == "app"
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = app ? Bundle.main.resourceURL : repo.appendingPathComponent("Resources")
        return folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent("Syntax/" + name)) }
    }

    /// The runs of code read before.
    @MainActor static func known(_ code: String, _ grammar: String) -> [Run]? { memo[grammar + "\n" + code] }

    /// The runs of `code`, read off the main thread; none when it stays plain.
    @MainActor static func runs(_ code: String, _ grammar: String) async -> [Run] {
        guard !grammar.isEmpty, code.utf16.count <= longest else { return [] }
        if let known = known(code, grammar) { return known }
        let runs = await withCheckedContinuation { done in
            queue.async { done.resume(returning: read(code, grammar)) }
        }
        if memo.count > 200 { memo.removeAll() }
        memo[grammar + "\n" + code] = runs
        return runs
    }

    private static func read(_ code: String, _ grammar: String) -> [Run] {
        if reader == nil, let context = JSContext() {
            for name in ["prism.js", "ink.js"] {
                guard let data = file(name) else { return [] }
                context.evaluateScript(String(decoding: data, as: UTF8.self))
            }
            reader = context.objectForKeyedSubscript("yabInk")
        }
        guard let reader, let flat = reader.call(withArguments: [code, grammar])?.toArray() as? [Int] else { return [] }
        reader.context.exception = nil
        let runs = stride(from: 0, to: flat.count - 1, by: 2).map { Run(length: flat[$0], ink: Ink(rawValue: flat[$0 + 1]) ?? .plain) }
        // Every letter once, or it isn't this code.
        return runs.map(\.length).reduce(0, +) == code.utf16.count ? runs : []
    }

    /// `code` in its inks. Code that grew since it was read has the rest plain.
    static func text(_ code: String, _ runs: [Run]) -> AttributedString {
        let words = code as NSString
        var out = AttributedString(), at = 0
        for run in runs where at + run.length <= words.length {
            var part = AttributedString(words.substring(with: NSRange(location: at, length: run.length)))
            part.foregroundColor = Ink.colors[run.ink.rawValue]
            out += part
            at += run.length
        }
        return out + AttributedString(words.substring(from: at))
    }
}

/// Code on a ground of its own: the code, and under it its language at the
/// left and Copy at the right.
struct CodeBlock: View {
    let code: String
    let language: CodeLanguage
    /// Still being written: Copy comes once it is all there.
    var writing = false
    /// What was last read, colored until more of it is.
    @State private var last: (code: String, runs: [CodeInk.Run])?

    /// Where Copy stands: as wide as its longer word.
    static let copy = CGSize(width: 60, height: ButtonSize.small.height)

    private struct Reading: Equatable {
        let code: String
        let grammar: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CodeInk.text(code, runs))
                .font(.system(size: 12, design: .monospaced))
                .lineSpacing(3)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .answerSpan { AnswerCopy(code) }
            HStack(spacing: 8) {
                Text(language.title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Color.clear
                    .frame(width: Self.copy.width, height: Self.copy.height)
                    .anchorPreference(key: AnswerCodes.self, value: .bounds) { writing ? [] : [AnswerCode(code: code, place: $0)] }
            }
            .padding(.leading, 12)
            .padding([.trailing, .bottom], 4)
        }
        .background(Palette.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .task(id: Reading(code: code, grammar: language.grammar)) {
            let runs = await CodeInk.runs(code, language.grammar)
            if !Task.isCancelled { last = (code, runs) }
        }
    }

    private var runs: [CodeInk.Run] {
        if let known = CodeInk.known(code, language.grammar) { return known }
        guard let last, code.hasPrefix(last.code) else { return [] }
        return last.runs
    }
}

/// A code block's Copy: an answer's words take no clicks (AnswerSelection),
/// so its buttons stand over them, where each block kept the room.
struct AnswerCode {
    let code: String
    let place: Anchor<CGRect>
}

struct AnswerCodes: PreferenceKey {
    static var defaultValue: [AnswerCode] { [] }
    static func reduce(value: inout [AnswerCode], nextValue: () -> [AnswerCode]) { value += nextValue() }
}

/// Copy, and "Copied" a moment after, in the same room.
struct CodeCopy: View {
    let code: String
    @State private var copied: Date?

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            copied = Date()
        } label: {
            Text(copied == nil ? "Copy" : "Copied")
        }
        .buttonStyle(.yab(.quiet, .small))
        .focusable(false)
        .pointerStyle(.default)
        .accessibilityLabel(copied == nil ? "Copy Code" : "Copied")
        .task(id: copied) {
            guard copied != nil, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            copied = nil
        }
    }
}
