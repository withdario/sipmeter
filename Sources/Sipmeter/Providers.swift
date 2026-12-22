import Foundation
import CommonCrypto

/// Fetches the remaining plan limits straight from each provider, with the logins already on this Mac.
/// Endpoints follow CodexBar's open source (github.com/steipete/CodexBar), see README.md.
enum Providers {
    static func fetch(_ kind: ProviderKind) async -> AccountState {
        do {
            switch kind {
            case .claude: return try await claude()
            case .codex: return try await codex()
            case .cursor: return try await cursor()
            case .antigravity: return try await antigravity()
            case .opencodego: return try await openCodeGo()
            case .kie: return try await kie()
            }
        } catch let p as Problem {
            switch p.kind {
            case .notSetUp: return .notSetUp
            case .signedOut: return .signedOut(p.text)
            case .temporary: return .problem(p.text)
            }
        } catch {
            return .problem("No connection. Try again in a moment.")
        }
    }

    struct Problem: Error {
        enum Kind { case temporary, signedOut, notSetUp }
        let text: String
        var kind: Kind = .temporary
    }
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    /// A value from ~/.config/sipmeter/keys.env (lines of NAME=value), for services without a login on the Mac.
    static func configValue(_ name: String) -> String? {
        guard let text = try? String(contentsOfFile: home + "/.config/sipmeter/keys.env", encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") where line.hasPrefix(name + "=") {
            let v = line.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
            if !v.isEmpty { return v }
        }
        return nil
    }

    // MARK: Claude

    static let claudeService = "Claude Code-credentials"

    static func claude() async throws -> AccountState {
        guard let raw = await Shell.keychainRead(service: claudeService),
              var root = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any],
              var oauth = root["claudeAiOauth"] as? [String: Any],
              var token = oauth["accessToken"] as? String
        else { throw Problem(text: "Run \"claude\" in the terminal once and sign in.", kind: .notSetUp) }

        let expires = (oauth["expiresAt"] as? Double ?? 0) / 1000
        if expires < Date().timeIntervalSince1970 + 300, let refresh = oauth["refreshToken"] as? String {
            var req = URLRequest(url: URL(string: "https://platform.claude.com/v1/oauth/token")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let body = "grant_type=refresh_token&refresh_token=\(refresh)&client_id=9d1c250a-e61b-44d9-88ed-5944d1962f5e"
            req.httpBody = Data(body.utf8)
            let (code, obj) = try await HTTP.json(req)
            guard code == 200, let access = obj["access_token"] as? String else {
                throw Problem(text: "Claude sign-in expired. Run \"claude\" once.", kind: .signedOut)
            }
            token = access
            oauth["accessToken"] = access
            if let r = obj["refresh_token"] as? String { oauth["refreshToken"] = r }
            if let s = obj["expires_in"] as? Double { oauth["expiresAt"] = (Date().timeIntervalSince1970 + s) * 1000 }
            root["claudeAiOauth"] = oauth
            // Write back, so Claude Code keeps working with the rotated login.
            if let account = await Shell.keychainAccount(service: claudeService),
               let data = try? JSONSerialization.data(withJSONObject: root),
               let json = String(data: data, encoding: .utf8) {
                _ = await Shell.keychainWrite(service: claudeService, account: account, value: json)
            }
        }

        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("claude-code/2.1.0", forHTTPHeaderField: "User-Agent")
        let (code, obj) = try await HTTP.json(req)
        if code == 401 { throw Problem(text: "Claude sign-in expired. Run \"claude\" once.", kind: .signedOut) }
        guard code == 200 else { throw Problem(text: "Claude is not answering right now (\(code)).") }

        var windows: [LimitWindow] = []
        for (key, label) in [("five_hour", "5 h"), ("seven_day", "Week")] {
            if let w = obj[key] as? [String: Any], let used = w["utilization"] as? Double {
                windows.append(LimitWindow(label: label, remaining: max(0, min(1, 1 - used / 100)),
                                           resetsAt: Date.iso(w["resets_at"] as? String)))
            }
        }
        return .ok(plan: nil, windows: windows)
    }

    // MARK: Codex

    static func codex() async throws -> AccountState {
        let path = (ProcessInfo.processInfo.environment["CODEX_HOME"] ?? home + "/.codex") + "/auth.json"
        guard let data = FileManager.default.contents(atPath: path),
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var tokens = root["tokens"] as? [String: Any],
              var access = tokens["access_token"] as? String
        else { throw Problem(text: "Run \"codex\" in the terminal once and sign in.", kind: .notSetUp) }
        let accountId = tokens["account_id"] as? String ?? ""

        func request(_ token: String) async throws -> (Int, [String: Any]) {
            var req = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("Sipmeter", forHTTPHeaderField: "User-Agent")
            if !accountId.isEmpty { req.setValue(accountId, forHTTPHeaderField: "ChatGPT-Account-Id") }
            return try await HTTP.json(req)
        }

        var (code, obj) = try await request(access)
        if code == 401, let refresh = tokens["refresh_token"] as? String {
            var req = URLRequest(url: URL(string: "https://auth.openai.com/oauth/token")!)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "client_id": "app_EMoamEEZ73f0CkXaXp7hrann", "grant_type": "refresh_token",
                "refresh_token": refresh, "scope": "openid profile email"])
            let (rc, r) = try await HTTP.json(req)
            guard rc == 200, let a = r["access_token"] as? String else {
                throw Problem(text: "Codex sign-in expired. Run \"codex\" once.", kind: .signedOut)
            }
            access = a
            tokens["access_token"] = a
            if let v = r["refresh_token"] { tokens["refresh_token"] = v }
            if let v = r["id_token"] { tokens["id_token"] = v }
            root["tokens"] = tokens
            root["last_refresh"] = ISO8601DateFormatter().string(from: Date())
            if let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted]) {
                try? out.write(to: URL(fileURLWithPath: path), options: .atomic)
            }
            (code, obj) = try await request(access)
        }
        guard code == 200 else { throw Problem(text: "Codex is not answering right now (\(code)).") }

        var windows: [LimitWindow] = []
        let rate = obj["rate_limit"] as? [String: Any] ?? [:]
        for key in ["primary_window", "secondary_window"] {
            guard let w = rate[key] as? [String: Any], let used = w["used_percent"] as? Double else { continue }
            let secs = w["limit_window_seconds"] as? Double ?? 0
            let label = secs <= 18000 ? "5 h" : secs >= 604800 ? "Week" : "\(Int(secs / 3600)) h"
            let reset = (w["reset_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
            windows.append(LimitWindow(label: label, remaining: max(0, min(1, 1 - used / 100)), resetsAt: reset))
        }
        windows.sort { $0.label == "5 h" && $1.label != "5 h" }
        let plan = (obj["plan_type"] as? String).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return .ok(plan: plan, windows: windows)
    }

    // MARK: Cursor

    static func cursor() async throws -> AccountState {
        let db = home + "/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
        func value(_ key: String) async -> String? {
            let r = await Shell.run("/usr/bin/sqlite3", ["-readonly", db,
                                    "SELECT value FROM ItemTable WHERE key = '\(key)' LIMIT 1;"])
            let v = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            return r.status == 0 && !v.isEmpty ? v : nil
        }
        let login = "Open Cursor and sign in."
        guard FileManager.default.fileExists(atPath: db) else { throw Problem(text: login, kind: .notSetUp) }
        guard
              let stored = await value("cursorAuth/accessToken"),
              var token = try await decryptCursor(stored)
        else { throw Problem(text: login, kind: .signedOut) }

        let exp = JWT.payload(token)?["exp"] as? Double ?? 0
        if exp < Date().timeIntervalSince1970 + 60 {
            guard let storedRefresh = await value("cursorAuth/refreshToken"),
                  let refresh = try await decryptCursor(storedRefresh) else { throw Problem(text: login, kind: .signedOut) }
            var req = URLRequest(url: URL(string: "https://api2.cursor.sh/oauth/token")!)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "grant_type": "refresh_token", "client_id": "KbZUR41cY7W6zRSdpSUJ7I7mLYBKOCmB",
                "refresh_token": refresh])
            let (_, r) = try await HTTP.json(req)
            guard let a = r["access_token"] as? String, !a.isEmpty else { throw Problem(text: login, kind: .signedOut) }
            token = a
        }
        guard let sub = JWT.payload(token)?["sub"] as? String,
              let user = sub.split(separator: "|").last.map(String.init) else { throw Problem(text: login, kind: .signedOut) }

        var req = URLRequest(url: URL(string: "https://cursor.com/api/usage-summary")!)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("WorkosCursorSessionToken=\(user)%3A%3A\(token)", forHTTPHeaderField: "Cookie")
        let (code, obj) = try await HTTP.json(req)
        if code == 401 || code == 403 { throw Problem(text: login, kind: .signedOut) }
        guard code == 200 else { throw Problem(text: "Cursor is not answering right now (\(code)).") }

        let individual = obj["individualUsage"] as? [String: Any] ?? [:]
        let plan = individual["plan"] as? [String: Any] ?? [:]
        var usedPercent: Double?
        if let t = plan["totalPercentUsed"] as? Double { usedPercent = t }
        else if let a = plan["autoPercentUsed"] as? Double, let b = plan["apiPercentUsed"] as? Double { usedPercent = (a + b) / 2 }
        else if let b = plan["apiPercentUsed"] as? Double { usedPercent = b }
        else if let a = plan["autoPercentUsed"] as? Double { usedPercent = a }
        else if let u = plan["used"] as? Double, let l = plan["limit"] as? Double, l > 0 { usedPercent = u / l * 100 }

        var windows: [LimitWindow] = []
        if obj["isUnlimited"] as? Bool == true {
            windows.append(LimitWindow(label: "Month", remaining: 1, resetsAt: Date.iso(obj["billingCycleEnd"] as? String)))
        } else if let usedPercent {
            let start = Date.iso(obj["billingCycleStart"] as? String), end = Date.iso(obj["billingCycleEnd"] as? String)
            windows.append(LimitWindow(label: "Month", remaining: max(0, min(1, 1 - usedPercent / 100)),
                                       resetsAt: end, length: start.flatMap { s in end.map { $0.timeIntervalSince(s) } }))
        }
        let membership = (obj["membershipType"] as? String).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return .ok(plan: membership, windows: windows)
    }

    /// Newer Cursor versions encrypt their login with Chromium Safe Storage (key in the Keychain).
    static func decryptCursor(_ stored: String) async throws -> String? {
        let prefix = "cursor-safe-storage:v1:"
        guard stored.hasPrefix(prefix) else { return stored }
        guard let raw = Data(base64Encoded: String(stored.dropFirst(prefix.count))),
              raw.count > 3, raw.prefix(3) == Data("v10".utf8) else { return nil }
        var password = await Shell.keychainRead(service: "Cursor Safe Storage", account: "Cursor Key")
        if password == nil { password = await Shell.keychainRead(service: "Cursor Safe Storage", account: "Cursor") }
        guard let password else { return nil }

        var key = [UInt8](repeating: 0, count: 16)
        let salt = Array("saltysalt".utf8)
        let pw = Array(password.utf8)
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, pw.count, salt, salt.count,
                             CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003, &key, key.count)
        let cipher = [UInt8](raw.dropFirst(3))
        let iv = [UInt8](repeating: 0x20, count: 16)
        var out = [UInt8](repeating: 0, count: cipher.count + 16)
        var outLen = 0
        let status = CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES128), CCOptions(kCCOptionPKCS7Padding),
                             key, key.count, iv, cipher, cipher.count, &out, out.count, &outLen)
        guard status == kCCSuccess else { return nil }
        return String(bytes: out.prefix(outLen), encoding: .utf8)
    }

    // MARK: Antigravity

    static func antigravity() async throws -> AccountState {
        let candidates = [home + "/.antigravity/bin/agy", home + "/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        guard let agy = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Problem(text: "Antigravity is not installed.", kind: .notSetUp)
        }
        // agy opens a browser for login even in print mode; a harmless "open" stub prevents that.
        let tmp = NSTemporaryDirectory() + "sipmeter-agy"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        let stub = tmp + "/open"
        if !FileManager.default.fileExists(atPath: stub) {
            FileManager.default.createFile(atPath: stub, contents: Data("#!/bin/sh\nexit 0\n".utf8),
                                           attributes: [.posixPermissions: 0o755])
        }
        let path = tmp + ":/usr/bin:/bin:/usr/sbin:/sbin"
        let r = await Shell.run(agy, ["-p", "/usage", "--output-format", "json", "--print-timeout", "60s"],
                                cwd: tmp, env: ["AGY_CLI_DISABLE_AUTO_UPDATE": "true", "PATH": path], timeout: 90)
        if (r.out + r.err).lowercased().contains("authentication") {
            throw Problem(text: "Run \"agy\" in the terminal once and sign in with Google.", kind: .signedOut)
        }
        guard let line = r.out.split(separator: "\n").last(where: { $0.hasPrefix("{") }),
              let obj = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
              let data = (obj["command"] as? [String: Any])?["data"] as? [String: Any],
              let groups = data["groups"] as? [[String: Any]]
        else { throw Problem(text: "Antigravity is not answering right now.") }

        var windows: [LimitWindow] = []
        for group in groups {
            let name = (group["name"] as? String ?? "").lowercased()
            let isGemini = name.contains("gemini")
            let buckets = group["buckets"] as? [[String: Any]] ?? []
            for b in buckets {
                guard b["disabled"] as? Bool != true, let rem = b["remaining_fraction"] as? Double else { continue }
                let w = (b["window"] as? String ?? b["id"] as? String ?? "").lowercased()
                let base = w.contains("week") ? "Week" : (w.contains("5h") || w.contains("five") || w.contains("session")) ? "5 h" : w
                // Claude/GPT inside Antigravity only shows once it is actually used.
                if !isGemini && rem >= 1 { continue }
                let label = isGemini ? base : "Claude/GPT \(base)"
                let reset = Date.iso(b["reset_time"] as? String).flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
                windows.append(LimitWindow(label: label, remaining: max(0, min(1, rem)), resetsAt: reset))
            }
        }
        windows.sort { a, b in
            let order = ["5 h", "Week"]
            return (order.firstIndex(of: a.label) ?? 9) < (order.firstIndex(of: b.label) ?? 9)
        }
        return .ok(plan: "Gemini", windows: windows)
    }

    // MARK: OpenCode Go

    static func openCodeGo() async throws -> AccountState {
        var key = ProcessInfo.processInfo.environment["OPENCODE_API_KEY"] ?? configValue("OPENCODE_API_KEY")
        if key == nil,
           let data = FileManager.default.contents(atPath: home + "/.local/share/opencode/auth.json"),
           let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            key = (root["opencode-go"] as? [String: Any])?["key"] as? String
        }
        guard let key, !key.isEmpty else { throw Problem(text: "Connect OpenCode Go in OpenCode once.", kind: .notSetUp) }

        var req = URLRequest(url: URL(string: "https://opencode.ai/zen/go/v1/usage")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Sipmeter", forHTTPHeaderField: "User-Agent")
        let (code, obj) = try await HTTP.json(req)
        if code == 401 || code == 403 { throw Problem(text: "OpenCode Go key is invalid. Connect it again in OpenCode.", kind: .signedOut) }
        guard code == 200, let usage = obj["usage"] as? [String: Any] else {
            throw Problem(text: "OpenCode Go is not answering right now (\(code)).")
        }
        var windows: [LimitWindow] = []
        for (k, label) in [("rolling", "5 h"), ("weekly", "Week"), ("monthly", "Month")] {
            guard let w = usage[k] as? [String: Any], let used = w["percent"] as? Double else { continue }
            windows.append(LimitWindow(label: label, remaining: max(0, min(1, 1 - used / 100)),
                                       resetsAt: Date.iso(w["resetsAt"] as? String)))
        }
        return .ok(plan: nil, windows: windows)
    }

    // MARK: Kie.ai

    static func kie() async throws -> AccountState {
        let key = ProcessInfo.processInfo.environment["KIE_API_KEY"] ?? configValue("KIE_API_KEY")
        guard let key, !key.isEmpty else { throw Problem(text: "No Kie.ai key.", kind: .notSetUp) }
        var req = URLRequest(url: URL(string: "https://api.kie.ai/api/v1/chat/credit")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (code, obj) = try await HTTP.json(req)
        guard code == 200, let credits = obj["data"] as? Double else {
            throw Problem(text: "Kie.ai is not answering right now (\(code)).")
        }
        // kie.ai/pricing: 1 credit ≈ $0.005
        return .balance(amount: credits, unit: "Credits", usd: credits * 0.005, low: credits < 200)
    }
}
