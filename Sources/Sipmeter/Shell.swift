import Foundation

enum Shell {
    struct Result { let status: Int32; let out: String; let err: String }

    /// Runs a program without a shell and returns its output. Kills it after `timeout` seconds.
    static func run(_ path: String, _ args: [String], stdin: String? = nil, cwd: String? = nil,
                    env: [String: String] = [:], timeout: TimeInterval = 30) async -> Result {
        await withCheckedContinuation { cont in
            DispatchQueue.global().async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: path)
                p.arguments = args
                if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
                var e = ProcessInfo.processInfo.environment
                env.forEach { e[$0.key] = $0.value }
                p.environment = e
                let out = Pipe(), err = Pipe(), inp = Pipe()
                p.standardOutput = out; p.standardError = err; p.standardInput = inp
                do { try p.run() } catch {
                    cont.resume(returning: Result(status: -1, out: "", err: "\(error)")); return
                }
                if let stdin { inp.fileHandleForWriting.write(Data(stdin.utf8)) }
                try? inp.fileHandleForWriting.close()
                let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
                let o = out.fileHandleForReading.readDataToEndOfFile()
                let r = err.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                timer.cancel()
                cont.resume(returning: Result(status: p.terminationStatus,
                                              out: String(decoding: o, as: UTF8.self),
                                              err: String(decoding: r, as: UTF8.self)))
            }
        }
    }

    // MARK: Keychain through /usr/bin/security, so "Always Allow" survives app rebuilds.

    static func keychainRead(service: String, account: String? = nil) async -> String? {
        var args = ["find-generic-password", "-s", service]
        if let account { args += ["-a", account] }
        args.append("-w")
        let r = await run("/usr/bin/security", args, timeout: 60)
        guard r.status == 0 else { return nil }
        let v = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }

    static func keychainAccount(service: String) async -> String? {
        let r = await run("/usr/bin/security", ["find-generic-password", "-s", service], timeout: 60)
        guard r.status == 0 else { return nil }
        for line in r.out.split(separator: "\n") where line.contains("\"acct\"") {
            if let start = line.range(of: "=\""), let end = line.range(of: "\"", options: .backwards),
               start.upperBound < end.lowerBound {
                return String(line[start.upperBound..<end.lowerBound])
            }
        }
        return nil
    }

    static func keychainWrite(service: String, account: String, value: String) async -> Bool {
        let r = await run("/usr/bin/security",
                          ["add-generic-password", "-U", "-s", service, "-a", account, "-w", value], timeout: 60)
        return r.status == 0
    }
}

enum JWT {
    static func payload(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var s = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        guard let d = Data(base64Encoded: s) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }
}

enum HTTP {
    static func json(_ req: URLRequest) async throws -> (Int, [String: Any]) {
        var r = req
        r.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return (code, obj)
    }
}

extension Date {
    static func iso(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}
