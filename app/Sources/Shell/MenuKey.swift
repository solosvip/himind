import AppKit

// 菜单项的快捷键（待定第 40 张）：网页那份键表的写法（web/src/shortcuts：「alt+cmd+KeyS」，键认位置）换成菜单项要的字和修饰键。
// 读不懂的（以后的写法）、没有快捷键的（空字）是 nil：菜单项不写快捷键。
struct MenuKey: Equatable {
    var key: String
    var modifiers: NSEvent.ModifierFlags

    init(key: String, modifiers: NSEvent.ModifierFlags) {
        self.key = key
        self.modifiers = modifiers
    }

    init?(_ combo: String) {
        var parts = combo.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let code = parts.popLast(), let key = Self.character(code) else { return nil }
        var modifiers: NSEvent.ModifierFlags = []
        for part in parts {
            guard let flag = Self.flags[part] else { return nil }
            modifiers.insert(flag)
        }
        self.init(key: key, modifiers: modifiers)
    }

    private static let flags: [String: NSEvent.ModifierFlags] = ["ctrl": .control, "alt": .option, "shift": .shift, "cmd": .command]

    private static func character(_ code: String) -> String? {
        if let match = code.wholeMatch(of: /Key([A-Z])/) { return match.1.lowercased() }
        if let match = code.wholeMatch(of: /(?:Digit|Numpad)([0-9])/) { return String(match.1) }
        if let match = code.wholeMatch(of: /F([0-9]{1,2})/), let number = Int(match.1), (1...20).contains(number) {
            return function(NSF1FunctionKey + number - 1)
        }
        return named[code]
    }

    private static func function(_ code: Int) -> String? { UnicodeScalar(code).map { String(Character($0)) } }

    private static let named: [String: String] = [
        "Space": " ", "Enter": "\r", "Backspace": "\u{8}", "Tab": "\t", "Escape": "\u{1b}",
        "Backquote": "`", "Minus": "-", "Equal": "=", "BracketLeft": "[", "BracketRight": "]", "Backslash": "\\",
        "Semicolon": ";", "Quote": "'", "Comma": ",", "Period": ".", "Slash": "/",
        "ArrowUp": function(NSUpArrowFunctionKey)!, "ArrowDown": function(NSDownArrowFunctionKey)!,
        "ArrowLeft": function(NSLeftArrowFunctionKey)!, "ArrowRight": function(NSRightArrowFunctionKey)!,
        "Home": function(NSHomeFunctionKey)!, "End": function(NSEndFunctionKey)!,
        "PageUp": function(NSPageUpFunctionKey)!, "PageDown": function(NSPageDownFunctionKey)!,
    ]
}
