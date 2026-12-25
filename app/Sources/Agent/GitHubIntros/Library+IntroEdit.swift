import Foundation
import Shared

// 用户自己改介绍和标签、AI 重写的先看再换（GitHub这条线第 13 张）：
// - 改过哪几样跟着介绍一起存（ProjectIntro.edited），以后谁来写都照它留住（keeping，saveIntro 那一处用）。
// - 重写好的存成草稿（GitHubIntro.draftFile），原来那份一个字不动；用户说换才换，说不要就删掉草稿。
extension ProjectIntro {
    /// 用户改过的几样照 mine 的放回来，别的用这一份的
    func keeping(_ mine: ProjectIntro?) -> ProjectIntro {
        var kept = self
        kept.edited = mine?.edited
        guard let mine else { return kept }
        for part in mine.edited ?? [] { kept.take(part, from: mine) }
        return kept
    }

    private mutating func take(_ part: Part, from other: ProjectIntro) {
        switch part {
        case .line: line = other.line
        case .about: about = other.about
        case .abilities: abilities = other.abilities
        case .scenes: scenes = other.scenes
        case .tags: tags = other.tags
        case .tech: tech = other.tech
        }
    }

    func same(_ part: Part, as other: ProjectIntro) -> Bool {
        var copy = self
        copy.take(part, from: other)
        return copy == self
    }

    /// 只有用户自己写的几样，AI 还没写过
    var onlyMine: Bool {
        let blank = ProjectIntro(line: "", about: "")
        return usage == nil && aliases.isEmpty && Part.allCases.allSatisfy { edited?.contains($0) == true || same($0, as: blank) }
    }
}

extension Library {
    /// 用户最多写多少：比 AI 的松，一处装得下就行
    private enum EditLimits {
        static let line = 80, about = 600, points = 8, point = 120, tags = 4, tag = 20
    }

    /// 存上用户改的。以前没有介绍的也能自己写
    func editIntro(_ edit: ProjectIntroAPI.Edit) throws {
        let now = try draftFolder(edit.id).map { GitHubIntro.read(in: $0) } ?? nil
        let current = now ?? ProjectIntro(line: "", about: "")
        var next = current
        next.line = try Self.text(edit.line, "一句话介绍", EditLimits.line)
        guard !next.line.isEmpty else { throw Rejection.badRequest("请填写一句话介绍") }
        next.about = try Self.text(edit.about, "「是什么」", EditLimits.about)
        next.abilities = try Self.lines(edit.abilities, "「能做什么」", EditLimits.points, each: EditLimits.point)
        next.scenes = try Self.lines(edit.scenes, "「什么时候用得上」", EditLimits.points, each: EditLimits.point)
        next.tags = try Self.lines(edit.tags, "用途标签", EditLimits.tags, each: EditLimits.tag)
        next.tech = try Self.lines(edit.tech, "技术标签", EditLimits.tags, each: EditLimits.tag)
        let edited = ProjectIntro.Part.allCases.filter { part in
            !next.same(part, as: current) || (current.edited?.contains(part) == true && edit.release?.contains(part) != true)
        }
        next.edited = edited.isEmpty ? nil : edited
        guard try saveIntro(next, item: edit.id, mine: true) else { throw Rejection(status: 404, message: "找不到这个项目，可能已被删除") }
    }

    /// 重写好的那一份，用户改过的几样已经照现在的放好；没有是 nil
    func introDraft(in folder: URL, now: ProjectIntro?) -> ProjectIntro? {
        GitHubIntro.read(in: folder, file: GitHubIntro.draftFile)?.keeping(now)
    }

    func keepDraft(_ intro: ProjectIntro, item: Int64) throws {
        guard let folder = try draftFolder(item) else { return }
        try GitHubIntro.write(intro, to: folder, file: GitHubIntro.draftFile)
        changes.record([item], content: false)
    }

    /// 换不换。先换上再删草稿：中间断了，草稿还在，再点一次就行
    func decideDraft(_ item: Int64, _ action: ProjectIntroAPI.Decide.Action) throws {
        guard let folder = try draftFolder(item) else { throw Rejection(status: 404, message: "找不到这个项目，可能已被删除") }
        let file = folder.appending(path: GitHubIntro.draftFile)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        if action == .accept, let draft = GitHubIntro.read(in: folder, file: GitHubIntro.draftFile) {
            guard try saveIntro(draft, item: item) else { throw Rejection(status: 404, message: "找不到这个项目的原始数据，无法替换介绍") }
        }
        try FileManager.default.removeItem(at: file)
        changes.record([item], content: false)
    }

    private func draftFolder(_ item: Int64) throws -> URL? {
        guard let found = try database.detailItem(item), found.source == Source.github.id else { return nil }
        return root.appending(path: found.folder, directoryHint: .isDirectory)
    }

    private static func text(_ typed: String, _ name: String, _ most: Int) throws -> String {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= most else { throw Rejection.badRequest("\(name)最多 \(most) 个字，现在有 \(text.count) 个") }
        return text
    }

    /// 空的、不分大小写重复的不要
    private static func lines(_ typed: [String], _ name: String, _ count: Int, each most: Int) throws -> [String] {
        var seen: Set<String> = []
        let lines = try typed.map { try text($0, "\(name)每条", most) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        guard lines.count <= count else { throw Rejection.badRequest("\(name)最多 \(count) 条，现在有 \(lines.count) 条") }
        return lines
    }
}
