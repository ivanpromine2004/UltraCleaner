import SwiftUI
import Darwin

struct ContentView: View {
    @State private var freeSysRAM: Double = 0
    @State private var totalRAM: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1073741824.0
    @State private var freeDiskGB: Double = 0
    @State private var thermalStatus: String = "Норма"
    @State private var thermalColor: Color = .green
    
    @AppStorage("optAirplane") private var optAirplane: Bool = true
    @AppStorage("optKeepBluetooth") private var optKeepBluetooth: Bool = true
    @AppStorage("optDeepDiskCache") private var optDeepDiskCache: Bool = false
    @AppStorage("optAutoLaunchPUBG") private var optAutoLaunchPUBG: Bool = true
    
    @State private var statusText: String = "Настрой профиль и нажми старт"
    @State private var progressValue: Double = 0
    @State private var isWorking: Bool = false
    @State private var lastFreedMB: Int = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Text("ULTRA CLEANER v4.0").font(.system(size: 24, weight: .black, design: .monospaced)).foregroundColor(.green)
                        Text("ОЗУ • СИСТЕМНЫЙ КЭШ • ТУРБО-СТАРТ PUBG").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.gray)
                    }.padding(.top, 10)

                    VStack(spacing: 10) {
                        HStack {
                            Text("Свободно ОЗУ:").foregroundColor(.gray)
                            Spacer()
                            Text(String(format: "%.2f / %.2f ГБ", freeSysRAM, totalRAM)).font(.headline).foregroundColor(.white)
                        }
                        ProgressView(value: min(totalRAM, max(0, totalRAM - freeSysRAM)), total: totalRAM).accentColor(.green)

                        HStack {
                            Text("Свободно на диске:").foregroundColor(.gray)
                            Spacer()
                            Text(String(format: "%.1f ГБ", freeDiskGB)).font(.subheadline).foregroundColor(.white)
                        }

                        HStack {
                            Text("Температура ЦП:").foregroundColor(.gray)
                            Spacer()
                            Text(thermalStatus).font(.subheadline).bold().foregroundColor(thermalColor)
                        }
                        
                        if lastFreedMB > 0 {
                            HStack {
                                Text("Освобождено ОЗУ:").foregroundColor(.gray)
                                Spacer()
                                Text("+\(lastFreedMB) МБ").font(.subheadline).bold().foregroundColor(.green)
                            }
                        }
                    }.padding(16).background(Color.white.opacity(0.07)).cornerRadius(16)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("ПАРАМЕТРЫ ПЕРЕД ИГРОЙ").font(.caption).bold().foregroundColor(.green)

                        Toggle(isOn: $optDeepDiskCache) {
                            VStack(alignment: .leading) {
                                Text("Тотальная очистка кэша iOS").foregroundColor(.white).font(.subheadline)
                                Text("Заполняет буфер диска, заставляя iOS чистить кэш игр").foregroundColor(.gray).font(.caption2)
                            }
                        }.tint(.green)

                        Divider().background(Color.white.opacity(0.1))

                        Toggle(isOn: $optAirplane) {
                            VStack(alignment: .leading) {
                                Text("Игровой режим сети (Авиа + Wi-Fi)").foregroundColor(.white).font(.subheadline)
                                Text("Через триггер Команд iOS (UltraGameTrigger)").foregroundColor(.gray).font(.caption2)
                            }
                        }.tint(.green)

                        Divider().background(Color.white.opacity(0.1))

                        Toggle(isOn: $optKeepBluetooth) {
                            VStack(alignment: .leading) {
                                Text("Сохранить Bluetooth (для наушников)").foregroundColor(.white).font(.subheadline)
                                Text("Не отключать беспроводные наушники при очистке").foregroundColor(.gray).font(.caption2)
                            }
                        }.tint(.green)

                        Divider().background(Color.white.opacity(0.1))

                        Toggle("Сразу открыть PUBG Mobile", isOn: $optAutoLaunchPUBG).foregroundColor(.white).font(.subheadline).tint(.green)
                    }.padding(16).background(Color.white.opacity(0.07)).cornerRadius(16)
                    VStack(spacing: 8) {
                        if isWorking { ProgressView(value: progressValue, total: 1.0).accentColor(.yellow) }
                        Text(statusText).font(.caption).bold().foregroundColor(isWorking ? .yellow : .green).multilineTextAlignment(.center)
                    }

                    Button(action: startUltimateClean) {
                        HStack {
                            Image(systemName: "flame.fill")
                            Text(isWorking ? "ВЫПОЛНЯЕТСЯ ОЧИСТКА..." : "ОЧИСТИТЬ И ЗАПУСТИТЬ").font(.headline).bold()
                        }
                        .foregroundColor(.black).frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(isWorking ? Color.yellow : Color.green).cornerRadius(14)
                    }.disabled(isWorking)
                }.padding(.horizontal, 20).padding(.bottom, 30)
            }
        }.onAppear { refreshSystemInfo() }
    }

    func refreshSystemInfo() {
        freeSysRAM = Double(os_proc_available_memory()) / 1073741824.0
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let freeSize = attrs[.systemFreeSize] as? Int64 {
            freeDiskGB = Double(freeSize) / 1073741824.0
        }
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermalStatus = "Холодный (100% FPS)"; thermalColor = .green
        case .fair: thermalStatus = "Тёплый (Норма)"; thermalColor = .yellow
        case .serious: thermalStatus = "Нагрев (Снизь яркость)"; thermalColor = .orange
        case .critical: thermalStatus = "ПЕРЕГРЕВ (Сброс FPS!)"; thermalColor = .red
        @unknown default: thermalStatus = "Норма"; thermalColor = .green
        }
    }

    func startUltimateClean() {
        isWorking = true
        progressValue = 0.05
        let beforeRAM = os_proc_available_memory()
        UIPasteboard.general.items = []
        URLCache.shared.removeAllCachedResponses()

        DispatchQueue.global(qos: .userInitiated).async {
            if optDeepDiskCache {
                DispatchQueue.main.async { statusText = "Этап 1/2: Вытеснение системного кэша с диска..." }
                triggerSystemStorageClean()
            }
            DispatchQueue.main.async { statusText = "Этап 2/2: Выгрузка фоновых процессов из ОЗУ..." }

            var buffers: [UnsafeMutableRawPointer] = []
            let chunkSize = 32 * 1024 * 1024
            let safeThreshold: UInt64 = 360 * 1024 * 1024
            let startAvail = os_proc_available_memory()

            while os_proc_available_memory() > safeThreshold {
                if let ptr = malloc(chunkSize) {
                    memset(ptr, 0, chunkSize)
                    buffers.append(ptr)
                    let cur = os_proc_available_memory()
                    let p = min(0.95, Double(max(0, Int64(startAvail) - Int64(cur))) / max(1.0, Double(Int64(startAvail) - Int64(safeThreshold))))
                    DispatchQueue.main.async { progressValue = p }
                    usleep(18000)
                } else { break }
            }
            for ptr in buffers { free(ptr) }
            buffers.removeAll()
            usleep(200000)

            DispatchQueue.main.async {
                let afterRAM = os_proc_available_memory()
                let diff = Int((Int64(afterRAM) - Int64(beforeRAM)) / 1048576)
                lastFreedMB = max(0, diff)
                progressValue = 1.0
                refreshSystemInfo()
                isWorking = false
                statusText = "Готово! Очищено +\(lastFreedMB) МБ ОЗУ"
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                handlePostCleanActions()
            }
        }
    }

    func triggerSystemStorageClean() {
        let dummyFile = FileManager.default.temporaryDirectory.appendingPathComponent("sys_cache_trigger.tmp")
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
              let freeBytes = attrs[.systemFreeSize] as? Int64 else { return }
        let targetBytes = freeBytes - (600 * 1024 * 1024)
        if targetBytes <= 100 * 1024 * 1024 { return }

        FileManager.default.createFile(atPath: dummyFile.path, contents: nil)
        if let handle = try? FileHandle(forWritingTo: dummyFile) {
            let block = Data(count: 50 * 1024 * 1024)
            var written: Int64 = 0
            while written < targetBytes {
                handle.write(block)
                written += Int64(block.count)
                let p = min(0.5, Double(written) / Double(targetBytes) * 0.5)
                DispatchQueue.main.async { progressValue = p }
            }
            try? handle.close()
        }
        sleep(1)
        try? FileManager.default.removeItem(at: dummyFile)
    }

    func handlePostCleanActions() {
        let configParam = "air\(optAirplane ? 1 : 0)_bt\(optKeepBluetooth ? 1 : 0)_pubg\(optAutoLaunchPUBG ? 1 : 0)"
        if let encoded = configParam.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let shortcutURL = URL(string: "shortcuts://run-shortcut?name=UltraGameTrigger&input=text&text=\(encoded)"),
           UIApplication.shared.canOpenURL(shortcutURL) {
            UIApplication.shared.open(shortcutURL)
            return
        }
        if optAutoLaunchPUBG, let pubgURL = URL(string: "pubgmobile://"), UIApplication.shared.canOpenURL(pubgURL) {
            UIApplication.shared.open(pubgURL)
        }
    }
}
