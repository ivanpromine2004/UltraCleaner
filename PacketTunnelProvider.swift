import NetworkExtension
import Network
import os.log

class PacketTunnelProvider: NEPacketTunnelProvider {

    private let log = OSLog(subsystem: "com.yourname.NetworkBoost", category: "Tunnel")
    private let queue = DispatchQueue(label: "com.yourname.NetworkBoost.tunnel", qos: .userInitiated)

    private var keepAliveTimer: DispatchSourceTimer?
    private var pathMonitor: NWPathMonitor?
    private var isTunnelReady = false
    private var consecutiveFailures = 0

    // MARK: - Life Cycle

    override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        os_log("Starting tunnel...", log: log, type: .info)

        let settings = makeOptimizedSettings()

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self = self else { return }

            if let error = error {
                os_log("Failed to set settings: %{public}@", log: self.log, type: .error, error.localizedDescription)
                completionHandler(error)
                return
            }

            self.isTunnelReady = true
            self.startPacketHandling()
            self.startPathMonitor()
            self.startAdaptiveKeepAlive()

            os_log("Tunnel successfully started", log: self.log, type: .info)
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        os_log("Stopping tunnel, reason: %d", log: log, type: .info, reason.rawValue)

        isTunnelReady = false
        keepAliveTimer?.cancel()
        keepAliveTimer = nil
        pathMonitor?.cancel()
        pathMonitor = nil

        completionHandler()
    }

    // MARK: - Optimized Settings

    private func makeOptimizedSettings() -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")

        // Самые быстрые и стабильные DNS
        let dns = NEDNSSettings(servers: [
            "1.1.1.1",      // Cloudflare
            "1.0.0.1",
            "8.8.8.8",      // Google
            "8.8.4.4",
            "9.9.9.9"       // Quad9
        ])
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        // IPv4
        let ipv4 = NEIPv4Settings(addresses: ["10.8.0.2"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        // Полностью отключаем IPv6 (очень часто даёт стабильность)
        settings.ipv6Settings = NEIPv6Settings(addresses: [], networkPrefixLengths: [])

        // MTU — проверенный диапазон для мобильных сетей и Wi-Fi
        settings.mtu = 1280

        return settings
    }

    // MARK: - Packet Handling (максимально лёгкий)

    private func startPacketHandling() {
        packetFlow.readPackets { [weak self] packets, protocols in
            guard let self = self, self.isTunnelReady else { return }

            // Никакой обработки — только запись обратно.
            // Любая логика здесь = дополнительный пинг.
            self.packetFlow.writePackets(packets, withProtocols: protocols)
            self.startPacketHandling()
        }
    }

    // MARK: - Adaptive Keep-Alive

    private func startAdaptiveKeepAlive() {
        keepAliveTimer?.cancel()

        let timer = DispatchSource.makeTimerSource(queue: queue)
        // Начинаем с 12 секунд, потом адаптируемся
        timer.schedule(deadline: .now() + 8, repeating: 12)
        timer.setEventHandler { [weak self] in
            self?.performKeepAlive()
        }
        timer.resume()
        keepAliveTimer = timer
    }

    private func performKeepAlive() {
        guard isTunnelReady else { return }

        let targets: [(String, UInt16)] = [
            ("1.1.1.1", 53),
            ("8.8.8.8", 53),
            ("1.0.0.1", 53)
        ]

        let target = targets[consecutiveFailures % targets.count]

        let connection = NWConnection(host: NWEndpoint.Host(target.0), port: NWEndpoint.Port(rawValue: target.1)!, using: .udp)

        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }

            switch state {
            case .ready:
                let payload = Data([0x00, 0x00])
                connection.send(content: payload, completion: .contentProcessed { error in
                    if error == nil {
                        self.consecutiveFailures = 0
                    } else {
                        self.consecutiveFailures += 1
                    }
                    connection.cancel()
                })
            case .failed(_), .cancelled:
                self.consecutiveFailures += 1
                connection.cancel()
            default:
                break
            }
        }

        connection.start(queue: queue)
    }

    // MARK: - Path Monitor + Auto Recovery

    private func startPathMonitor() {
        pathMonitor = NWPathMonitor()
        pathMonitor?.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }

            if path.status == .satisfied {
                os_log("Path satisfied", log: self.log, type: .info)
                // При возврате сети можно чуть форсировать keep-alive
                self.consecutiveFailures = 0
            } else {
                os_log("Path unsatisfied", log: self.log, type: .info)
            }
        }
        pathMonitor?.start(queue: queue)
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        // Можно потом добавить команды (например "forceKeepAlive")
        completionHandler?(nil)
    }
}
