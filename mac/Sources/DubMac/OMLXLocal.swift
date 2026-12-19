#if canImport(DubCore)
import DubCore
#endif
import Foundation

/// Only the user's loopback oMLX server. No model download or service lifecycle ownership.
enum OMLXLocal {

/// Read the existing oMLX credential only for its fixed local endpoint.
private enum LocalOMLXAuth {
    static func key(for raw: String) -> String? {
        guard let url = URL(string: raw), url.scheme == "http",
              url.host == "127.0.0.1", url.port == 8000,
              url.user == nil, url.password == nil else { return nil }
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".omlx/settings.json")
        guard let data = try? Data(contentsOf: file),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let auth = root["auth"] as? [String: Any],
              let key = auth["api_key"] as? String, !key.isEmpty else { return nil }
        return key
    }
}

    static func baseURL(_ raw: String) throws -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var u = URLComponents(string: s), u.scheme == "http",
              let host = u.host, ["127.0.0.1", "localhost"].contains(host),
              u.user == nil, u.password == nil, u.query == nil, u.fragment == nil,
              let port = u.port, (1...65535).contains(port),
              u.path == "/v1" || u.path == "/v1/" else {
            throw TranslatorError.server("Nhập URL oMLX local dạng http://127.0.0.1:8000/v1.")
        }
        u.path = "/v1"
        guard let base = u.string else { throw TranslatorError.badURL }
        return base
    }

    static func models(url raw: String) async throws -> [String] {
        let base = try baseURL(raw)
        guard let url = URL(string: base + "/models") else { throw TranslatorError.badURL }
        var req = URLRequest(url: url, timeoutInterval: 5)
        if let key = LocalOMLXAuth.key(for: base) { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw TranslatorError.server("oMLX chưa sẵn sàng (kiểm tra địa chỉ/cấu hình xác thực).")
        }
        struct List: Decodable {
            struct Entry: Decodable { let id: String }
            let data: [Entry]
        }
        return try JSONDecoder().decode(List.self, from: data).data.map(\.id)
    }

    static func translator(url: String, model: String) throws -> Translator {
        let base = try baseURL(url)
        let id = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            throw TranslatorError.server("Chọn đúng Gemma 4 E4B 8-bit đã cài trên oMLX.")
        }
        return OpenAICompatibleTranslator(baseURL: base, apiKey: LocalOMLXAuth.key(for: base), model: id, disableReasoning: true)
    }
}
