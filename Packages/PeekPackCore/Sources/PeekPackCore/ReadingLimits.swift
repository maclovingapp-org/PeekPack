import Foundation

/// Quick Look reads whatever file is selected, so a small file must not be able to stand for an
/// enormous document, or be nested so deeply that reading it overflows the stack.
public enum ReadingLimits {
    /// Values in a tree. A larger document is shown as text only.
    public static let maxNodes = 1_000_000
    /// Levels of nesting in a tree.
    public static let maxDepth = 160

    static var tooManyValues: ParseFailure {
        ParseFailure(message: "It holds more than \(maxNodes.formatted()) values, too many for a tree.", isLimit: true)
    }

    /// Runs `work` on a thread with a 64 MB stack and waits for it. Background work gets 512 KB,
    /// which parsers that call themselves for each level can use up.
    public static func withLargeStack<T>(_ work: () -> T) -> T {
        withoutActuallyEscaping(work) { work in
            let box = Box<T>(work)
            let thread = Thread { box.run() }
            thread.stackSize = 64 << 20
            thread.qualityOfService = Thread.current.qualityOfService
            thread.start()
            box.done.wait()
            return box.result!
        }
    }

    /// Carries the work to the thread and its result back; the semaphore orders the two sides.
    private final class Box<T>: @unchecked Sendable {
        private var work: (() -> T)?
        var result: T?
        let done = DispatchSemaphore(value: 0)
        init(_ work: @escaping () -> T) { self.work = work }
        func run() {
            result = work?()
            work = nil
            done.signal()
        }
    }
}

/// Counts the values made while converting a document, and the text in them.
final class NodeBudget {
    private(set) var nodes = 0
    private(set) var textBytes = 0

    func take(textBytes bytes: Int = 0) throws {
        nodes += 1
        textBytes += bytes
        if nodes > ReadingLimits.maxNodes { throw ReadingLimits.tooManyValues }
    }
}
