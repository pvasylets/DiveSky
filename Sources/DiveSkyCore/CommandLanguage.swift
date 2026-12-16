import Foundation

/// Normalization applies to command words only. Preserve the original
/// spelling and punctuation of dictated text, labels and search terms.
enum CommandLanguage {
    static func normalize(_ words: String) -> String {
        var result = ""
        result.reserveCapacity(words.utf8.count)
        for c in words {
            switch c {
            case "’": result.append("'")
            case "ё": result.append("е")
            case "ą": result.append("a")
            case "ć": result.append("c")
            case "ę": result.append("e")
            case "ł": result.append("l")
            case "ń": result.append("n")
            case "ó": result.append("o")
            case "ś": result.append("s")
            case "ź", "ż": result.append("z")
            default: result.append(c)
            }
        }
        return result
    }

    static let repetitions = 1...12
    static let numbers: [String: Int] = {
        let groups = [
            "one once один одну jeden jedna", "two twice два две дважды dwa dwie dwukrotnie",
            "three thrice три трижды trzy", "four четыре cztery", "five пять piec", "six шесть szesc",
            "seven семь siedem", "eight восемь osiem", "nine девять dziewiec", "ten десять dziesiec",
            "eleven одиннадцать jedenascie", "twelve двенадцать dwanascie"
        ]
        var table: [String: Int] = [:]
        for (index, group) in groups.enumerated() {
            for word in group.split(separator: " ") { table[String(word)] = index + 1 }
        }
        return table
    }()

    static func number(_ word: String) -> Int? {
        numbers[word] ?? (word.allSatisfy(\.isNumber) ? Int(word) : nil)
    }

    /// Consume exactly one repeat modifier, in either position. A bare
    /// integer is not a repeat count and cannot be detached from a target.
    static func repeats(_ words: inout [String]) -> Int? {
        for i in words.indices {
            let word = words[i]
            if ["once", "twice", "thrice", "дважды", "трижды", "dwukrotnie"].contains(word) {
                words.remove(at: i)
                return numbers[word]
            }
            if i + 1 < words.count, ["times", "time", "раз", "раза", "razy", "raz"].contains(words[i + 1]),
               let count = number(word) {
                guard repetitions.contains(count) else { return nil }
                words.removeSubrange(i...i+1)
                return count
            }
        }
        return 1
    }

    static func aliases<T>(_ groups: [(T, String)]) -> [String: T] {
        var table: [String: T] = [:]
        for (value, variants) in groups {
            for variant in variants.split(separator: "|") {
                let key = normalize(String(variant))
                assert(table[key] == nil, "Duplicate command alias \(key)")
                table[key] = value
            }
        }
        return table
    }
}
