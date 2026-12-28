import Darwin
import Foundation

/// A preview owns a snapshot of the original encrypted attachment bytes.
/// All access to the index, memory budget and file descriptor is serialized.
public final class KakaLegacyImageBuffer: @unchecked Sendable {
    private enum Entry {
        case memory(Data)
        case file(offset: off_t, count: Int)
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private var remaining = 16 * 1024 * 1024
    private var descriptor: Int32 = -1
    private var end: off_t = 0

    public init() {}

    deinit {
        if descriptor >= 0 { Darwin.close(descriptor) }
    }

    public var ids: Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(entries.keys)
    }

    public func contains(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return entries[id] != nil
    }

    public func insert(_ data: Data, for id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        guard entries[id] == nil else { throw KakaVaultError.duplicate }
        guard !id.isEmpty, !data.isEmpty else { throw KakaVaultError.invalidFile }
        if data.count <= remaining {
            // A small slice can otherwise retain an entire backing allocation.
            entries[id] = .memory(data.withUnsafeBytes { Data($0) })
            remaining -= data.count
            return
        }

        let (next, overflow) = end.addingReportingOverflow(off_t(data.count))
        guard !overflow else { throw KakaVaultError.tooLarge }
        if descriptor < 0 { descriptor = try Self.openTemporaryFile() }
        try data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { throw KakaVaultError.invalidFile }
            try transfer(count: bytes.count, offset: end) { position, count, offset in
                Darwin.pwrite(descriptor, start.advanced(by: position), count, offset)
            }
        }
        // A failed write cannot publish a partial entry or move the next offset.
        entries[id] = .file(offset: end, count: data.count)
        end = next
    }

    public func read(_ id: String) throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[id] else { throw KakaVaultError.invalidFile }
        switch entry {
        case .memory(let data):
            return data
        case let .file(offset, count):
            var data = Data(count: count)
            try data.withUnsafeMutableBytes { bytes in
                guard let start = bytes.baseAddress else { throw KakaVaultError.unavailable }
                try transfer(count: count, offset: offset) { position, size, location in
                    Darwin.pread(descriptor, start.advanced(by: position), size, location)
                }
            }
            return data
        }
    }

    private func transfer(count: Int, offset: off_t, operation: (Int, Int, off_t) -> Int) throws {
        var position = 0
        while position < count {
            try Task.checkCancellation()
            let size = min(count - position, 1024 * 1024)
            let moved = operation(position, size, offset + off_t(position))
            if moved < 0, errno == EINTR { continue }
            guard moved > 0 else { throw KakaVaultError.unavailable }
            position += moved
        }
    }

    private static func openTemporaryFile() throws -> Int32 {
        // mkstemp creates a private file. Remove its name before writing any
        // bytes so the OS reclaims it even if the app is killed mid-import.
        var template = FileManager.default.temporaryDirectory
            .appendingPathComponent("PassLock-import-XXXXXX").path.utf8CString
        return try template.withUnsafeMutableBufferPointer { path in
            guard let name = path.baseAddress else { throw KakaVaultError.unavailable }
            let fd = mkstemp(name)
            guard fd >= 0 else { throw KakaVaultError.unavailable }
            while unlink(name) != 0 {
                if errno == EINTR { continue }
                Darwin.close(fd)
                throw KakaVaultError.unavailable
            }
            guard fcntl(fd, F_SETFD, FD_CLOEXEC) != -1 else {
                Darwin.close(fd)
                throw KakaVaultError.unavailable
            }
            return fd
        }
    }
}
