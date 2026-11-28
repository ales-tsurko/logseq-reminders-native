import Foundation
import Network

struct HTTPRequest {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data

    var json: [String: Any]? {
        guard !body.isEmpty else { return nil }
        return try? JSONSerialization.jsonObject(with: body) as? [String: Any]
    }
}

final class HTTPServer {
    private let port: NWEndpoint.Port
    private let handler: (HTTPRequest) -> HTTPResponse
    private let logger: AgentLogger
    private let queue = DispatchQueue(label: "com.alextsurko.logseq-reminders-native.http")
    private var listener: NWListener?

    init(port: UInt16, logger: AgentLogger, handler: @escaping (HTTPRequest) -> HTTPResponse) {
        self.port = NWEndpoint.Port(rawValue: port) ?? 47823
        self.logger = logger
        self.handler = handler
    }

    func start() throws {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.logger.log("HTTP API listening on 127.0.0.1:\(self?.port.rawValue ?? 0)")
            case .failed(let error):
                self?.logger.log("HTTP listener failed: \(error.localizedDescription)")
            default:
                break
            }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 128 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var accumulated = buffer
            if let data { accumulated.append(data) }

            if let response = self.parseIfComplete(accumulated, connection: connection) {
                self.send(response, on: connection)
                return
            }

            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: accumulated)
        }
    }

    private func parseIfComplete(_ data: Data, connection: NWConnection) -> HTTPResponse? {
        let separator = Data("\r\n\r\n".utf8)
        guard let range = data.range(of: separator) else { return nil }

        let headerData = data[..<range.lowerBound]
        let bodyStart = range.upperBound
        guard let headerText = String(data: headerData, encoding: .utf8) else {
            return .error("Invalid HTTP headers", status: 400)
        }

        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return .error("Missing request line", status: 400) }
        let parts = requestLine.split(separator: " ", maxSplits: 2).map(String.init)
        guard parts.count >= 2 else { return .error("Invalid request line", status: 400) }
        let method = parts[0].uppercased()
        let rawTarget = parts[1]

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let body = data.subdata(in: bodyStart..<data.endIndex)
        if body.count < contentLength { return nil }

        let targetBody = body.prefix(contentLength)
        let targetParts = rawTarget.split(separator: "?", maxSplits: 1).map(String.init)
        let path = targetParts.first ?? rawTarget
        var query: [String: String] = [:]
        if targetParts.count > 1,
           let components = URLComponents(string: "http://localhost\(path)?\(targetParts[1])") {
            for item in components.queryItems ?? [] {
                if let value = item.value { query[item.name] = value }
            }
        }

        if method == "OPTIONS" {
            return HTTPResponse(status: 204, headers: [:], body: Data())
        }

        let request = HTTPRequest(
            method: method,
            path: path,
            query: query,
            headers: headers,
            body: Data(targetBody)
        )
        return handler(request)
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        var headers = response.headers
        headers["Content-Length"] = "\(response.body.count)"
        headers["Connection"] = "close"
        headers["Access-Control-Allow-Origin"] = "*"
        headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
        headers["Access-Control-Allow-Headers"] = "Content-Type"
        headers["Cache-Control"] = "no-store"

        var head = "HTTP/1.1 \(response.status) \(statusText(response.status))\r\n"
        for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
            head += "\(key): \(value)\r\n"
        }
        head += "\r\n"

        var payload = Data(head.utf8)
        payload.append(response.body)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func statusText(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 204: return "No Content"
        case 400: return "Bad Request"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 500: return "Internal Server Error"
        default: return "OK"
        }
    }
}
