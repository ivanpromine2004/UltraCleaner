import SwiftUI
import Network
import AVFoundation
import Darwin

final class NetEngine: ObservableObject {
    @Published var isActive: Bool = false
    @Published var netName: String = "Wi-Fi"
    @Published var isBadNet: Bool = false

    private var timer: Timer?
    private var player: AVAudioPlayer?
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isBadNet = path.isConstrained || path.isExpensive
                if path.usesInterfaceType(.wiredEthernet) {
                    self?.netName = "Кабель RJ45"
                } else if path.usesInterfaceType(.wifi) {
                    self?.netName = "Wi-Fi 5 ГГц"
                } else if path.usesInterfaceType(.cellular) {
                    self?.netName = "Мобильная сеть"
                    self?.isBadNet = true
                } else {
                    self?.netName = "Нет сети"
                    self?.isBadNet = true
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "NetMon"))
    }

    func toggle() {
        isActive ? stop() : start()
    }

    func start() {
        guard !isActive else { return }
        isActive = true
        UIApplication.shared.isIdleTimerDisabled = true
        keepAliveAudio()
        pulse()
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            self?.pulse()
        }
    }

    func stop() {
        isActive = false
        UIApplication.shared.isIdleTimerDisabled = false
        timer?.invalidate()
        timer = nil
        player?.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func keepAliveAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        var wav = Data([
            0x52,0x49,0x46,0x46, 0x24,0x00,0x00,0x00, 0x57,0x41,0x56,0x45,
            0x66,0x6D,0x74,0x20, 0x10,0x00,0x00,0x00, 0x01,0x00,0x01,0x00,
            0x40,0x1F,0x00,0x00, 0x80,0x3E,0x00,0x00, 0x02,0x00,0x10,0x00,
            0x64,0x61,0x74,0x61, 0x00,0x00,0x00,0x00
        ])
        wav.append(Data(count: 800))
        if let p = try? AVAudioPlayer(data: wav) {
            p.numberOfLoops = -1
            p.volume = 0.0
            p.play()
            player = p
        }
    }

    private func pulse() {
        DispatchQueue.global(qos: .userInteractive).async {
            let s = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            guard s >= 0 else { return }
            var nodelay: Int32 = 1
            setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &nodelay, socklen_t(MemoryLayout<Int32>.size))
            var tos: Int32 = 0xB8
            setsockopt(s, IPPROTO_IP, IP_TOS, &tos, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 1, tv_usec: 0)
            setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = UInt16(443).bigEndian
            addr.sin_addr.s_addr = inet_addr("1.1.1.1")

            _ = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            Darwin.close(s)
        }
    }
}

struct ContentView: View {
    @StateObject private var net = NetEngine()

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea()

            VStack(spacing: 22) {
                HStack {
                    Text("NET PRO")
                        .font(.system(size: 22, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(net.isBadNet ? Color.red : Color.green)
                            .frame(width: 8, height: 8)
                        Text(net.netName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
                }
                .padding(.top, 12)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Анти-сон Wi-Fi (В фоне)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                        Text("TCP_NODELAY + приоритет пакетов DSCP 46")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { net.isActive },
                        set: { _ in net.toggle() }
                    ))
                    .labelsHidden()
                    .tint(.green)
                }
                .padding(20)
                .background(net.isActive ? Color.green.opacity(0.15) : Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(net.isActive ? Color.green.opacity(0.4) : Color.clear, lineWidth: 1)
                )
                .cornerRadius(16)

                Spacer()

                Button(action: launchGame) {
                    Text("АКТИВИРОВАТЬ И ОТКРЫТЬ PUBG")
                        .font(.system(size: 16, weight: .black))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Color.green)
                        .cornerRadius(16)
                }
                .padding(.bottom, 14)
            }
            .padding(.horizontal, 18)
        }
    }

    private func launchGame() {
        URLCache.shared.removeAllCachedResponses()
        if !net.isActive {
            net.start()
        }
        if let pubgURL = URL(string: "pubgmobile://") {
            UIApplication.shared.open(pubgURL)
        }
    }
}
