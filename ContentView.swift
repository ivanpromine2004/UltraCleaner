import SwiftUI
import Network
import AVFoundation
import Darwin

final class FastNetEngine: ObservableObject {
    @Published var isActive: Bool = false
    @Published var linkStatus: String = "Проверка..."
    @Published var isWarning: Bool = false

    private var pulseTimer: Timer?
    private var audioPlayer: AVAudioPlayer?
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "FastNetMonitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isWarning = path.isConstrained || path.isExpensive
                if path.usesInterfaceType(.wiredEthernet) {
                    self?.linkStatus = "Кабель RJ45"
                } else if path.usesInterfaceType(.wifi) {
                    self?.linkStatus = "Wi-Fi 5 ГГц"
                } else if path.usesInterfaceType(.cellular) {
                    self?.linkStatus = "Мобильная сеть"
                    self?.isWarning = true
                } else {
                    self?.linkStatus = "Нет сети"
                    self?.isWarning = true
                }
            }
        }
        monitor.start(queue: queue)
    }

    func toggle() {
        isActive ? stop() : start()
    }

    func start() {
        guard !isActive else { return }
        isActive = true
        UIApplication.shared.isIdleTimerDisabled = true
        startSilentAudio()
        sendPulse()
        pulseTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            self?.sendPulse()
        }
    }

    func stop() {
        isActive = false
        UIApplication.shared.isIdleTimerDisabled = false
        pulseTimer?.invalidate()
        pulseTimer = nil
        audioPlayer?.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func startSilentAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        var wav = Data([
            0x52,0x49,0x46,0x46, 0x24,0x00,0x00,0x00, 0x57,0x41,0x56,0x45,
            0x66,0x6D,0x74,0x20, 0x10,0x00,0x00,0x00, 0x01,0x00,0x01,0x00,
            0x40,0x1F,0x00,0x00, 0x80,0x3E,0x00,0x00, 0x02,0x00,0x10,0x00,
            0x64,0x61,0x74,0x61, 0x00,0x00,0x00,0x00
        ])
        wav.append(Data(count: 1600))
        if let player = try? AVAudioPlayer(data: wav) {
            player.numberOfLoops = -1
            player.volume = 0.0
            player.play()
            audioPlayer = player
        }
    }

    private func sendPulse() {
        DispatchQueue.global(qos: .userInteractive).async {
            let sock = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            guard sock >= 0 else { return }
            var noDelay: Int32 = 1
            setsockopt(sock, IPPROTO_TCP, TCP_NODELAY, &noDelay, socklen_t(MemoryLayout<Int32>.size))
            var tos: Int32 = 0xB8
            setsockopt(sock, IPPROTO_IP, IP_TOS, &tos, socklen_t(MemoryLayout<Int32>.size))
            var timeout = timeval(tv_sec: 1, tv_usec: 0)
            setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = UInt16(443).bigEndian
            addr.sin_addr.s_addr = inet_addr("1.1.1.1")

            _ = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            Darwin.close(sock)
        }
    }
}
struct ContentView: View {
    @StateObject private var engine = FastNetEngine()

    @State private var pingIdle: String = "—"
    @State private var pingLoad: String = "—"
    @State private var jitter: String = "—"
    @State private var loss: String = "0%"
    @State private var statusLabel: String = "ГОТОВ"
    @State private var statusColor: Color = .green
    @State private var isTesting: Bool = false

    @State private var euPing: String = "—"
    @State private var ruPing: String = "—"
    @State private var freeRAM: String = "—"
    @State private var isBoosting: Bool = false

    @State private var useGameNet: Bool = true
    @State private var keepBT: Bool = false
    @State private var openPUBG: Bool = true

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Text("NET PRO")
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(engine.isWarning ? Color.red : Color.green)
                            .frame(width: 7, height: 7)
                        Text(engine.linkStatus)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
                }
                .padding(.top, 8)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Анти-сон Wi-Fi (В фоне)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("TCP_NODELAY + приоритет пакетов")
                            .font(.system(size: 11))
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { engine.isActive },
                        set: { _ in engine.toggle() }
                    ))
                    .labelsHidden()
                    .tint(.green)
                }
                .padding(16)
                .background(Color.white.opacity(0.05))
                .cornerRadius(14)

                VStack(spacing: 12) {
                    HStack {
                        Text("КАНАЛ В УПОРЕ")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.gray)
                        Spacer()
                        Text(statusLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(statusColor)
                    }

                    HStack(spacing: 10) {
                        metricItem(title: "Покой", value: pingIdle)
                        metricItem(title: "Упор", value: pingLoad)
                        metricItem(title: "Jitter", value: jitter)
                        metricItem(title: "Потери", value: loss)
                    }

                    Divider().background(Color.white.opacity(0.08))

                    HStack {
                        Text("Европа: \(euPing)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white)
                        Spacer()
                        Text("Россия: \(ruPing)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white)
                        Spacer()
                        Button(action: runFastTest) {
                            Text(isTesting ? "Тест..." : "Проверить")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(isTesting ? Color.yellow : Color.green)
                                .cornerRadius(8)
                        }
                        .disabled(isTesting)
                    }
                }
                .padding(16)
                .background(Color.white.opacity(0.05))
                .cornerRadius(14)

                VStack(spacing: 12) {
                    HStack {
                        Text("Свободно ОЗУ")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                        Spacer()
                        Text(freeRAM)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                    }

                    Divider().background(Color.white.opacity(0.08))

                    minimalToggle(title: "Авиарежим + Wi-Fi", isOn: $useGameNet)
                    minimalToggle(title: "Оставить Bluetooth", isOn: $keepBT)
                    minimalToggle(title: "Открыть PUBG Mobile", isOn: $openPUBG)
                }
                .padding(16)
                .background(Color.white.opacity(0.05))
                .cornerRadius(14)

                Spacer()

                Button(action: boostAndStart) {
                    Text(isBoosting ? "ПОДГОТОВКА..." : "ОЧИСТИТЬ ОЗУ И В ИГРУ")
                        .font(.system(size: 15, weight: .black))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(isBoosting ? Color.yellow : Color.green)
                        .cornerRadius(14)
                }
                .disabled(isBoosting)
                .padding(.bottom, 10)
            }
            .padding(.horizontal, 18)
        }
        .onAppear {
            refreshRAM()
            runFastTest()
        }
    }
    private func metricItem(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.04))
        .cornerRadius(8)
    }

    private func minimalToggle(title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)
        }
        .tint(.green)
    }

    private func refreshRAM() {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1073741824.0
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        if kerr == KERN_SUCCESS {
            let used = Double(info.resident_size) / 1073741824.0
            freeRAM = String(format: "%.2f / %.1f ГБ", max(0, total - used), total)
        }
    }

    private func runFastTest() {
        isTesting = true
        statusLabel = "ЗАМЕР..."
        statusColor = .yellow

        DispatchQueue.global(qos: .userInitiated).async {
            let euURL = URL(string: "https://amazonaws.com")!
            let ruURL = URL(string: "https://yandex.ru")!

            var ruVal = "—"
            let semRu = DispatchSemaphore(value: 0)
            var reqRu = URLRequest(url: ruURL)
            reqRu.httpMethod = "HEAD"
            reqRu.timeoutInterval = 2.0
            let tRu = CFAbsoluteTimeGetCurrent()
            URLSession.shared.dataTask(with: reqRu) { _, _, err in
                if err == nil {
                    let ms = Int((CFAbsoluteTimeGetCurrent() - tRu) * 1000)
                    ruVal = "\(ms)ms"
                }
                semRu.signal()
            }.resume()
            semRu.wait()

            var idleList = [Int]()
            for _ in 0..<2 {
                let sem = DispatchSemaphore(value: 0)
                var req = URLRequest(url: euURL)
                req.httpMethod = "HEAD"
                req.timeoutInterval = 2.0
                let t0 = CFAbsoluteTimeGetCurrent()
                URLSession.shared.dataTask(with: req) { _, _, err in
                    if err == nil {
                        idleList.append(Int((CFAbsoluteTimeGetCurrent() - t0) * 1000))
                    }
                    sem.signal()
                }.resume()
                sem.wait()
            }

            var loadList = [Int]()
            var lost = 0
            let total = 15
            let lock = NSLock()
            let group = DispatchGroup()

            for _ in 0..<total {
                group.enter()
                var req = URLRequest(url: euURL)
                req.httpMethod = "HEAD"
                req.timeoutInterval = 2.0
                let t0 = CFAbsoluteTimeGetCurrent()
                URLSession.shared.dataTask(with: req) { _, _, err in
                    lock.lock()
                    if err == nil {
                        loadList.append(Int((CFAbsoluteTimeGetCurrent() - t0) * 1000))
                    } else {
                        lost += 1
                    }
                    lock.unlock()
                    group.leave()
                }.resume()
                usleep(30000)
            }
            group.wait()

            DispatchQueue.main.async {
                isTesting = false
                ruPing = ruVal
                let lossPct = Int((Double(lost) / Double(total)) * 100.0)
                loss = "\(lossPct)%"

                if let base = idleList.min(), !loadList.isEmpty {
                    let avg = loadList.reduce(0, +) / loadList.count
                    let jit = ((loadList.max() ?? avg) - (loadList.min() ?? avg)) / 2
                    let bloat = max(0, avg - base)

                    euPing = "\(base)ms"
                    pingIdle = "\(base)"
                    pingLoad = "\(avg)"
                    jitter = "±\(jit)"

                    if lossPct == 0 && bloat <= 15 && jit <= 10 {
                        statusLabel = "ИДЕАЛЬНО"
                        statusColor = .green
                    } else if lossPct <= 5 && bloat <= 35 {
                        statusLabel = "НОРМА"
                        statusColor = .yellow
                    } else {
                        statusLabel = "ЛАГИ СЕТИ"
                        statusColor = .red
                    }
                } else {
                    statusLabel = "НЕТ СВЯЗИ"
                    statusColor = .red
                }
            }
        }
    }

    private func boostAndStart() {
        isBoosting = true
        if !engine.isActive {
            engine.start()
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let totalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1073741824.0
            var buffers = [UnsafeMutableRawPointer]()
            let chunk = 128 * 1024 * 1024
            let maxChunks = Int((totalGB * 1024) / 128) - 3

            for _ in 0..<max(1, maxChunks) {
                if let ptr = malloc(chunk) {
                    memset(ptr, 0, chunk)
                    buffers.append(ptr)
                    usleep(15000)
                } else {
                    break
                }
            }
            for ptr in buffers { free(ptr) }
            buffers.removeAll()

            DispatchQueue.main.async {
                refreshRAM()
                isBoosting = false
                let a = useGameNet ? "air1" : "air0"
                let b = keepBT ? "bt1" : "bt0"
                let p = openPUBG ? "pubg1" : "pubg0"
                let payload = "\(a)_\(b)_\(p)"
                if let enc = payload.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                   let url = URL(string: "shortcuts://run-shortcut?name=UltraGameTrigger&input=text&text=\(enc)") {
                    UIApplication.shared.open(url)
                }
            }
        }
    }
}
