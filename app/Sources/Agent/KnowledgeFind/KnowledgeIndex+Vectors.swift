import Foundation

// 知识库索引里的向量：一小段一个，半精度存（SemanticIndex.encode），比的时候整块放进内存（SemanticMatrix：
// items 是哪样东西、seqs 是它的第几小段；「评论」那一位在这里记的是「这一小段是主题页的正文段落」，拿说法找归处时不比它）。
extension KnowledgeIndex {
    /// 一样东西的几小段换成新的：字一样的那段向量照用
    func replacePieces(_ thing: Int64, _ pieces: [Piece]) throws {
        var kept: [String: Data] = [:]
        for row in try database.rows("SELECT text, vector FROM pieces WHERE thing = ? AND vector IS NOT NULL", [.integer(thing)]) {
            if let text = row[0].text, let vector = row[1].blob { kept[text] = vector }
        }
        try database.execute("DELETE FROM pieces WHERE thing = ?", [.integer(thing)])
        for (seq, piece) in pieces.enumerated() {
            try database.execute("INSERT INTO pieces (thing, seq, paragraph, text, vector) VALUES (?, ?, ?, ?, ?)",
                                 [.integer(thing), .integer(Int64(seq)), .integer(piece.paragraph ? 1 : 0), .text(piece.text),
                                  kept[piece.text].map(SQLite.Value.blob) ?? .null])
        }
    }

    struct Waiting: Sendable {
        var thing: Int64
        var seq: Int64
        var text: String
    }

    /// 还没算向量的几小段；except 这几样东西的不要
    func waiting(_ limit: Int, except: [Int64] = []) throws -> [Waiting] {
        try healing([Waiting]()) {
            try database.rows("""
                SELECT thing, seq, text FROM pieces WHERE vector IS NULL AND thing NOT IN (SELECT value FROM json_each(?)) ORDER BY thing, seq LIMIT ?
                """, [.text("\(except)"), .integer(Int64(limit))])
                .compactMap { row -> Waiting? in
                    guard let thing = row[0].integer, let seq = row[1].integer, let text = row[2].text else { return nil }
                    return Waiting(thing: thing, seq: seq, text: text)
                }
        }
    }

    /// 算好的存回去；算的时候那一小段的字又换过的不存
    func store(_ computed: [(piece: Waiting, vector: Data)]) throws {
        try database.transaction {
            for (piece, vector) in computed {
                try database.execute("UPDATE pieces SET vector = ? WHERE thing = ? AND seq = ? AND text = ?",
                                     [.blob(vector), .integer(piece.thing), .integer(piece.seq), .text(piece.text)])
            }
        }
        for thing in Set(computed.map(\.piece.thing)) { changed(thing) }
    }

    /// 要算的字一共多少个
    func letters() throws -> Int {
        try healing(0) { Int(try database.rows("SELECT SUM(length(text)) FROM pieces")[0][0].integer ?? 0) }
    }

    func anyVector() throws -> Bool {
        try healing(false) { try !database.rows("SELECT 1 FROM pieces WHERE vector IS NOT NULL LIMIT 1").isEmpty }
    }

    /// 换过模型（一段几个数不一样了）的那些不要了，重新算；bytes 是 nil 时全不要（关掉语义搜索时选了删掉）
    func dropVectors(otherThan bytes: Int?) throws {
        if let bytes {
            try database.execute("UPDATE pieces SET vector = NULL WHERE vector IS NOT NULL AND length(vector) != ?", [.integer(Int64(bytes))])
        } else {
            try database.execute("UPDATE pieces SET vector = NULL WHERE vector IS NOT NULL")
            try database.execute("VACUUM")  // 选了删掉是为了腾地方
        }
        forgetChanges()
    }

    /// 这几个条目各和一个主题多像：主题拿名称和那一句话，条目拿最前面那一段。没算好的不在里面。
    /// 主题那一句空着时，第二段是头一个方面，不算；刚改过、只算好一段的先拿那一段比
    func likeness(of topic: String, facets: [String], to entries: [String], dimensions: Int) throws -> [String: Float] {
        try healing([:]) {
            guard !entries.isEmpty, let gist = try gist(of: topic, facets: facets, dimensions: dimensions) else { return [:] }
            var found: [String: Float] = [:]
            for chunk in KnowledgeStore.chunks(entries) {
                try database.each(Self.entryHeads(chunk.count), chunk.map(SQLite.Value.text)) { row in
                    guard let id = row[0].text, let data = row[1].blob else { return }
                    let vector = SemanticIndex.decode(data)
                    guard vector.count == dimensions else { return }
                    found[id] = zip(gist, vector).reduce(0) { $0 + $1.0 * $1.1 }
                }
            }
            return found
        }
    }

    /// 一个主题讲的是什么，合成一段：名称和那一句话。facets 是它的几个方面叫什么（那一句空着时，第二段是头一个方面，不算）
    func gist(of topic: String, facets: [String], dimensions: Int) throws -> [Float]? {
        try healing(nil) {
            guard let thing = try number(of: Key(kind: .topic, id: topic)) else { return nil }
            var gist = [Float](repeating: 0, count: dimensions)
            for row in try database.rows("SELECT seq, text, vector FROM pieces WHERE thing = ? AND seq < 2 AND paragraph = 0 AND vector IS NOT NULL",
                                         [.integer(thing)]) {
                guard let text = row[1].text, let data = row[2].blob, row[0].integer == 0 || !facets.contains(text) else { continue }
                let vector = SemanticIndex.decode(data)
                guard vector.count == dimensions else { continue }
                for index in gist.indices { gist[index] += vector[index] }
            }
            let length = gist.reduce(0) { $0 + $1 * $1 }.squareRoot()
            guard length > 0 else { return nil }
            for index in gist.indices { gist[index] /= length }
            return gist
        }
    }

    /// 几个条目各自最前面那一段
    static func entryHeads(_ count: Int) -> String {
        """
        SELECT t.id, p.vector FROM things t JOIN pieces p ON p.thing = t.n AND p.seq = 0
        WHERE t.kind = \(Kind.entry.rawValue) AND t.id IN (\(KnowledgeStore.marks(count))) AND p.vector IS NOT NULL
        """
    }

    /// 算好的几小段读进内存；things 给了只读这几样的
    func matrix(of things: Set<Int64>? = nil, dimensions: Int) throws -> SemanticMatrix {
        try healing(.empty) {
            var items: [Int64] = [], seqs: [Int32] = [], paragraphs: [Bool] = [], vectors: [Float16] = []
            let width = dimensions * MemoryLayout<Float16>.size
            let read: ([SQLite.Value]) throws -> Void = { row in
                guard let thing = row[0].integer, let seq = row[1].integer, let data = row[3].blob, data.count == width else { return }
                items.append(thing)
                seqs.append(Int32(clamping: seq))
                paragraphs.append(row[2].integer == 1)
                // 照字节拷过去：库里读出来的字节不一定按半精度对齐
                let start = vectors.count
                vectors.append(contentsOf: repeatElement(Float16(0), count: dimensions))
                vectors.withUnsafeMutableBufferPointer { buffer in _ = data.copyBytes(to: UnsafeMutableBufferPointer(rebasing: buffer[start...])) }
            }
            let select = "SELECT thing, seq, paragraph, vector FROM pieces WHERE vector IS NOT NULL"
            if let things {
                for chunk in KnowledgeStore.chunks(Array(things)) {
                    try database.each("\(select) AND thing IN (\(KnowledgeStore.marks(chunk.count)))", chunk.map(SQLite.Value.integer), read)
                }
            } else {
                try database.each(select, [], read)
            }
            return SemanticMatrix(dimensions: dimensions, items: items, seqs: seqs, comments: paragraphs, vectors: vectors, generation: generation)
        }
    }
}
