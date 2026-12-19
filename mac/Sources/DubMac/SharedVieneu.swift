import Foundation

/// Runtime & HTTP server shared by all local DAT applications. Never install or load weights here.
enum SharedVieneu {
    static var home: URL {
        if let path = ProcessInfo.processInfo.environment["DAT_VIENEU_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/DAT-AI/VieNeu")
    }
    static var python: URL { home.appendingPathComponent("venv/bin/python") }
    static var port: Int {
        let value = Int(ProcessInfo.processInfo.environment["DAT_VIENEU_PORT"] ?? "") ?? 18766
        return (1024...65535).contains(value) ? value : 18766
    }
    static func warmUp() {
        Task {
            var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/audio/speech")!)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: [
                "model": "v3turbo", "input": "Xin chào.", "response_format": "pcm",
                "speed": 1, "priority": "batch"
            ])
            req.timeoutInterval = 60
            _ = try? await URLSession.shared.data(for: req)
        }
    }
    static func healthy() async -> Bool {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/health")!)
        req.timeoutInterval = 2
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        return json["service"] as? String == "dat-vieneu" && json["ready"] as? Bool == true
    }
}
