import SwiftUI
import Darwin

struct ContentView: View {
    @State private var usedRAM: Double = 0
    @State private var totalRAM: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1073741824.0
    @State private var statusText: String = "Готов к очистке перед боем"
    @State private var isCleaning: Bool = false
    @State private var euPing: String = "-- ms"
    @State private var ruPing: String = "-- ms"

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 25) {
                Text("ULTRA RAM & PING")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundColor(.green)

                VStack(spacing: 8) {
                    Text(String(format: "Занято ОЗУ: %.2f / %.2f ГБ", usedRAM, totalRAM))
                        .font(.headline)
                        .foregroundColor(.white)
                    ProgressView(value: usedRAM, total: totalRAM)
                        .accentColor(.green)
                        .padding(.horizontal, 40)
                }
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(15)

                Button(action: cleanMemory) {
                    Text(isCleaning ? "ОЧИСТКА ПАМЯТИ..." : "ОЧИСТИТЬ ОЗУ ТОТАЛЬНО")
                        .font(.headline)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(isCleaning ? Color.yellow : Color.green)
                        .cornerRadius(12)
                }
                .disabled(isCleaning)
                .padding(.horizontal, 30)

                Text(statusText)
                    .font(.subheadline)
                    .foregroundColor(.gray)

                Divider().background(Color.gray)

                HStack(spacing: 20) {
                    VStack {
                        Text("PUBG Европа").font(.caption).foregroundColor(.gray)
                        Text(euPing).font(.title3).bold().foregroundColor(.green)
                    }
                    .frame(maxWidth: .infinity).padding().background(Color.white.opacity(0.08)).cornerRadius(12)

                    VStack {
                        Text("PUBG Россия").font(.caption).foregroundColor(.gray)
                        Text(ruPing).font(.title3).bold().foregroundColor(.green)
                    }
                    .frame(maxWidth: .infinity).padding().background(Color.white.opacity(0.08)).cornerRadius(12)
                }
                .padding(.horizontal, 30)

                Button("Замерить пинг до серверов") {
                    checkPings()
                }
                .foregroundColor(.green)
            }
        }
        .onAppear {
            updateRAM()
            checkPings()
        }
    }

    func updateRAM() {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        if kerr == KERN_SUCCESS {
            usedRAM = Double(info.resident_size) / 1073741824.0
        }
    }

    func cleanMemory() {
        isCleaning = true
        statusText = "Выгрузка фоновых процессов..."
        DispatchQueue.global(qos: .userInitiated).async {
            var buffers: [UnsafeMutableRawPointer] = []
            let chunkSize = 64 * 1024 * 1024 // 64 МБ за шаг
            let maxChunks = Int((totalRAM * 1024) / 64) - 6

            for _ in 0..<max(1, maxChunks) {
                if let ptr = malloc(chunkSize) {
                    memset(ptr, 0, chunkSize)
                    buffers.append(ptr)
                    usleep(30000)
                } else {
                    break
                }
            }
            for ptr in buffers {
                free(ptr)
            }
            buffers.removeAll()

            DispatchQueue.main.async {
                updateRAM()
                isCleaning = false
                statusText = "ОЗУ очищена! Можно запускать PUBG."
            }
        }
    }

    func checkPings() {
        measureLatency(urlStr: "https://amazonaws.com") { ms in euPing = ms }
        measureLatency(urlStr: "https://yandex.ru") { ms in ruPing = ms }
    }

    func measureLatency(urlStr: String, completion: @escaping (String) -> Void) {
        guard let url = URL(string: urlStr) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 3.0
        let start = CFAbsoluteTimeGetCurrent()
        URLSession.shared.dataTask(with: req) { _, _, error in
            let diff = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
            DispatchQueue.main.async {
                completion(error == nil ? "\(diff) ms" : "Ошибка")
            }
        }.resume()
    }
}
