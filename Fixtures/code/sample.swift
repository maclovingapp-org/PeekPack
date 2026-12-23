import Foundation

/// A tiny type-specimen catalogue, for testing previews.
struct Specimen: Identifiable, Sendable {
    let id: UUID
    var name: String
    var weights: [Int] = [400, 700]
    var isVariable = false

    func describe() -> String {
        let list = weights.map(String.init).joined(separator: ", ")
        return "\(name) in \(list)"
    }
}

@MainActor
final class Catalogue {
    private(set) var specimens: [Specimen] = []

    func add(_ name: String) async throws {
        guard !name.isEmpty else { throw CatalogueError.emptyName }
        specimens.append(Specimen(id: UUID(), name: name))
    }
}

enum CatalogueError: Error { case emptyName }

let sizes = [9, 10, 12, 14, 18, 24, 0x30]
#if DEBUG
print(sizes.reduce(0, +))
#endif
