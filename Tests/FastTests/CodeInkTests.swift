import AppKit
import SwiftUI
import Testing
@testable import Fast

/// Code in an answer: colored by its own language's rules, named under it,
/// and copied by its button.
@Suite(.serialized) @MainActor
struct CodeInkTests {
    typealias Desk = AnswerSelectionTests.Desk

    /// The inks of `code`, each stretch with its letters.
    static func inked(_ code: String, _ fence: String) async -> [(String, CodeInk.Ink)] {
        var at = 0
        return await CodeInk.runs(code, CodeLanguage(fence: fence).grammar).map { run in
            defer { at += run.length }
            return ((code as NSString).substring(with: NSRange(location: at, length: run.length)), run.ink)
        }
    }

    @Test func fencesNameTheirLanguage() {
        for (fence, title) in [("swift", "Swift"), ("Swift", "Swift"), ("js", "JavaScript"), ("ts title=\"a.ts\"", "TypeScript"), ("{.python}", "Python"),
                               ("{python}", "Python"), ("c++", "C++"), ("C#", "C#"), ("swift:Sources/App.swift", "Swift"), ("html", "HTML"), ("sh", "Shell"),
                               ("diff-js", "Diff"), ("main.rs", "Rust"), ("objective-c", "Objective-C"), ("jsonc", "JSON with Comments"),
                               ("dockerfile", "Dockerfile"), ("", "Text"), ("text", "Text"), ("title=\"a\"", "Text"), ("Brainrot", "Brainrot")] {
            #expect(CodeLanguage(fence: fence).title == title, "\(fence)")
        }
        #expect(ChatWords.blocks("```swift\nlet a = 1\n```") == [.code("let a = 1", language: "swift")])
        #expect(ChatWords.blocks("```py\na = 1", streaming: true) == [.code("a = 1", language: "py")])
        #expect(ChatWords.blocks("```\na\n```") == [.code("a", language: "")])
    }

    /// The same word means what its language says it means.
    @Test func eachLanguageHasItsOwnRules() async {
        let samples: [(fence: String, code: String, word: String, ink: CodeInk.Ink)] = [
            ("swift", "guard let a = b else { return } // done", "guard", .keyword),
            ("swift", "guard let a = b else { return } // done", "// done", .comment),
            ("python", "def f(x):  # guard\n    return \"guard\"", "# guard", .comment),
            ("python", "def f(x):  # guard\n    return \"guard\"", "def", .keyword),
            ("python", "a = 7 // 2", "2", .value),
            ("bash", "echo \"hi\" # guard", "# guard", .comment),
            ("sql", "SELECT name FROM people -- all", "SELECT", .keyword),
            ("sql", "SELECT name FROM people -- all", "-- all", .comment),
            ("lua", "local a = 1 -- one", "local", .keyword),
            ("haskell", "main = putStrLn \"hi\" -- say", "-- say", .comment),
            ("rust", "fn main() { let x = 5; }", "fn", .keyword),
            ("go", "func main() { defer f() }", "defer", .keyword),
            ("java", "public class A {}", "public", .keyword),
            ("ruby", "def a; :b; end", "def", .keyword),
            ("html", "<p class=\"a\">let it be</p>", "class", .value),
            ("css", "a { color: red; }", "color", .value),
            ("json", "{\"a\": true}", "\"a\"", .value),
            ("yaml", "a: 1 # one", "# one", .comment),
            ("tsx", "const a: string = <b>hi</b>", "const", .keyword),
            ("zig", "const a = 1; // one", "const", .keyword),
            ("solidity", "contract A {}", "contract", .keyword),
            ("diff", "-old\n+new", "+new", .added),
            ("latex", "% note\n\\begin{a}", "% note", .comment),
        ]
        for sample in samples {
            let runs = await Self.inked(sample.code, sample.fence)
            #expect(runs.contains { $0.0.trimmingCharacters(in: .whitespacesAndNewlines) == sample.word && $0.1 == sample.ink },
                    "\(sample.fence): \(sample.word) in \(runs)")
        }
        #expect(await Self.inked("let it be", "text").isEmpty)
    }

    /// Every grammar there is reads code through, no letter lost.
    @Test func everyGrammarReads() async {
        let code = "/* a */ // b\n# c\n-- d\n\"text 👨‍👩‍👧\" 'x' 42 if (true) return function name() { a.b = <c d=\"e\">f</c>; }\nBEGIN x := 1; END.\n"
        let grammars = Set(CodeLanguage.names.values.map { $0[0] }).subtracting([""])
        #expect(grammars.count > 290)
        for grammar in grammars.sorted() {
            let runs = await CodeInk.runs(code, grammar)
            #expect(runs.map(\.length).reduce(0, +) == code.utf16.count, "\(grammar)")
            #expect(String(CodeInk.text(code, runs).characters) == code, "\(grammar)")
        }
    }

    @Test func moreCodeKeepsItsInks() async {
        let runs = await CodeInk.runs("let a = 1", "swift")
        #expect(String(CodeInk.text("let a = 1\nlet é = \"👍\"", runs).characters) == "let a = 1\nlet é = \"👍\"")
        #expect(await CodeInk.runs(String(repeating: "a ", count: CodeInk.longest), "swift").isEmpty)
    }

    static let shown = """
    A Swift view model:

    ```swift
    /// Loads the user's name.
    @MainActor final class Profile: ObservableObject {
        @Published var name = "Ada"
        func load(id: Int) async throws {
            guard id > 0 else { return }
            name = "User \\(id)"
        }
    }
    ```

    ```python
    @cache
    def fib(n: int) -> int:  # slow without it
        return n if n < 2 else fib(n - 1) + fib(n - 2)
    ```

    ```html
    <a class="link" href="/about">About</a>
    <style>a { color: #0a84ff; }</style>
    ```

    ```diff
    - let old = 1
    + let new = 2
    ```

    ```
    No language here
    ```
    """

    @Test func pictures() async throws {
        for dark in [false, true] {
            let desk = try Desk(Self.shown, dark: dark)
            defer { desk.close() }
            try await Task.sleep(for: .milliseconds(500))
            try desk.picture("code-\(dark ? "dark" : "light")")
        }
        let long = String(repeating: "func load(id: Int) async throws { let name = \"User \\(id)\" } // note\n", count: 300)
        let start = Date()
        _ = await CodeInk.runs(long, "swift")
        print("code ink: \(long.utf16.count) letters in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
}

/// With the other selections, one at a time: there is one in the app.
extension AnswerSelectionTests {
    static let two = "First:\n\n```swift\nlet a = 1\n```\n\nThen:\n\n```python\nif b:\n    print(b)\n```\n\nDone."

    /// A press where the button is drawn, through the window as a real one.
    @Test func copyTakesItsOwnBlock() throws {
        let desk = try Desk(Self.two)
        defer { desk.close() }
        let board = NSPasteboard.general, was = board.string(forType: .string)
        defer {
            board.clearContents()
            if let was { board.setString(was, forType: .string) }
        }
        for (first, code) in [("let a", "let a = 1"), ("if b", "if b:\n    print(b)")] {
            let piece = try #require(desk.layer.found().first { $0.copy.laid.hasPrefix(first) })
            #expect(piece.copy.laid == code)
            // The bottom right corner, under the code.
            let at = desk.layer.convert(CGPoint(x: piece.frame.maxX - 24, y: piece.frame.maxY + 12), to: nil)
            #expect(desk.host.hitTest(desk.host.superview!.convert(at, from: nil)) !== desk.layer)
            board.clearContents()
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                desk.window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: desk.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
                Desk.settle()
            }
            #expect(board.string(forType: .string) == code)
        }
    }

    /// The language and the button are no words of the answer.
    @Test func selectingTakesOnlyTheCode() async throws {
        let desk = try Desk(Self.two)
        defer { desk.close() }
        let before = desk.layer.found().map(\.frame)
        try await Task.sleep(for: .milliseconds(400))
        Desk.settle()
        // Colored by now, and nothing moved.
        #expect(CodeInk.known("let a = 1", "swift")?.isEmpty == false)
        #expect(desk.layer.found().map(\.frame) == before)
        desk.layer.selectAll(nil)
        #expect(desk.layer.words == "First:\n\nlet a = 1\n\nThen:\n\nif b:\n    print(b)\n\nDone.")
        desk.layer.clear()
        try desk.drag(try desk.place("a = 1"), try desk.place("if b", end: true))
        #expect(desk.layer.words == "a = 1\n\nThen:\n\nif b")
    }
}
