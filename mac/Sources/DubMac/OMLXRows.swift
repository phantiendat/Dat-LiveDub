#if canImport(DubCore)
import DubCore
#endif
import SwiftUI

struct OMLXRows: View {
    @EnvironmentObject var s: DubSettings
    @State private var models: [String] = []
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        TextField("Địa chỉ oMLX", text: $s.omlxURL)
        TextField("Model ID", text: $s.omlxModel)
        if !models.isEmpty {
            Picker("Model trên oMLX", selection: $s.omlxModel) {
                if !models.contains(s.omlxModel) { Text("Chọn model").tag(s.omlxModel) }
                ForEach(models, id: \.self) { Text($0).tag($0) }
            }
        }
        HStack {
            Button("Lấy danh sách model") { Task { await check() } }.disabled(busy)
            Button("Dịch thử") { Task { await test() } }
                .disabled(busy || s.omlxModel.isEmpty)
        }
        Text(status.isEmpty ? "Chọn Gemma 4 E4B 8-bit trong oMLX đã cài. App không tải model." : status)
            .font(.caption).foregroundStyle(.secondary)
    }

    @MainActor private func check() async {
        busy = true
        defer { busy = false }
        let url = s.omlxURL
        do {
            let list = try await OMLXLocal.models(url: url)
            guard s.omlxURL == url else { return }
            models = list
            status = list.isEmpty ? "oMLX chưa có model." : "Chọn đúng Gemma 4 E4B 8-bit."
        } catch {
            models = []
            status = error.localizedDescription
        }
    }

    @MainActor private func test() async {
        busy = true
        defer { busy = false }
        do {
            let tr = try OMLXLocal.translator(url: s.omlxURL, model: s.omlxModel)
            let answer = try await tr.complete(system: "Translate to Vietnamese. Return only the translation.", user: "Good morning. How are you?", maxTokens: 64, maxSeconds: 20)
            status = "Dịch thử: " + answer
        } catch { status = error.localizedDescription }
    }
}
