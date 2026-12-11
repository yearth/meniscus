import Darwin
import Foundation
import MeniscusCore

struct SocketControlCommand: Codable, Sendable {
    let action: String
    let value: String?
}

/// Local-only Unix Domain Socket server (`0600` permissions) accepting newline-delimited JSON `NoticePayload`
/// or `SocketControlCommand` (`meniscus-notify ctl ...`).
/// Serves Codex/Antigravity hooks, `meniscus-notify`, and external automation scripts.
final class SocketBridge: @unchecked Sendable {
    private let socketPath: String
    private let onPayload: @Sendable (NoticePayload) -> Void
    private let onControl: (@Sendable (SocketControlCommand) -> Void)?
    private var serverFD: Int32 = -1
    private var running = false
    private let queue = DispatchQueue(label: "meniscus.socket.bridge", qos: .utility)

    init(
        socketPath: String = MeniscusPaths.socketPath,
        onPayload: @escaping @Sendable (NoticePayload) -> Void,
        onControl: (@Sendable (SocketControlCommand) -> Void)? = nil
    ) {
        self.socketPath = socketPath
        self.onPayload = onPayload
        self.onControl = onControl
    }

    deinit {
        stop()
    }

    func start() {
        guard !running else { return }
        running = true
        queue.async { [weak self] in
            self?.runServer()
        }
    }

    func stop() {
        running = false
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
        unlink(socketPath)
    }

    private func runServer() {
        unlink(socketPath)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        serverFD = fd

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = socketPath.utf8CString
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxLen else {
            close(fd)
            serverFD = -1
            return
        }

        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dest in
                for i in 0..<pathBytes.count {
                    dest[i] = pathBytes[i]
                }
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            close(fd)
            serverFD = -1
            return
        }

        // Restrict socket strictly to current user (owner read/write only)
        chmod(socketPath, 0o600)

        guard listen(fd, 16) == 0 else {
            close(fd)
            serverFD = -1
            return
        }

        while running {
            let clientFD = accept(fd, nil, nil)
            if clientFD < 0 {
                if !running { break }
                continue
            }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                self?.handleClient(clientFD)
            }
        }
    }

    private func handleClient(_ clientFD: Int32) {
        defer { close(clientFD) }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count < 65_536 {
            let n = read(clientFD, &buffer, buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        guard !data.isEmpty else { return }

        let decoder = JSONDecoder()
        let lines = data.split(separator: UInt8(ascii: "\n"))
        for line in lines where !line.isEmpty {
            let lineData = Data(line)
            if let cmd = try? decoder.decode(SocketControlCommand.self, from: lineData) {
                onControl?(cmd)
            } else if let payload = try? decoder.decode(NoticePayload.self, from: lineData) {
                onPayload(payload)
            }
        }
    }
}
