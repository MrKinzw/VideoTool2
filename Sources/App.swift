import SwiftUI
import PhotosUI
import Photos

@main struct VideoToolApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct Movie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("input." + file.file.pathExtension)
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: file.file, to: copy)
            return Movie(url: copy)
        }
    }
}

struct ContentView: View {
    @State private var item: PhotosPickerItem?
    @State private var fps = 0
    @State private var status = "اختر فيديو"
    @State private var busy = false
    @State private var result: URL?

    var body: some View {
        VStack(spacing: 24) {
            Picker("FPS", selection: $fps) {
                Text("same").tag(0); Text("30").tag(30); Text("60").tag(60); Text("120").tag(120)
            }.pickerStyle(.segmented)
            PhotosPicker("اختر الفيديو وابدأ", selection: $item, matching: .videos)
                .buttonStyle(.borderedProminent).disabled(busy)
            if busy { ProgressView() }
            Text(status).multilineTextAlignment(.center)
            if let result { ShareLink("حفظ / مشاركة الملف", item: result) }
        }
        .padding()
        .onChange(of: item) { picked in
            guard let picked else { return }
            Task { await run(picked) }
        }
    }

    @MainActor func run(_ picked: PhotosPickerItem) async {
        busy = true; result = nil; status = "جاري المعالجة... خل التطبيق مفتوح"
        defer { busy = false; item = nil }
        do {
            guard let movie = try await picked.loadTransferable(type: Movie.self) else {
                throw ToolError("ما قدرت أقرأ الفيديو")
            }
            let rate = fps
            let out = try await Task.detached { () throws -> URL in
                let tmp = FileManager.default.temporaryDirectory
                let mid = tmp.appendingPathComponent("encoded.mp4")
                let out = tmp.appendingPathComponent("video_ready.mp4")
                try Encoder.encode(movie.url, to: mid, fps: rate)
                try Patcher.patch(mid, to: out)
                return out
            }.value
            result = out
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: out, options: nil)
                }
                status = "تم وانحفظ في الصور"
            } catch { status = "تم، بس ما انحفظ في الصور. استخدم زر المشاركة" }
        } catch { status = "فشلت المعالجة: \(error.localizedDescription)" }
    }
}

struct ToolError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
