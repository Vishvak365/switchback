import Foundation
import GroupRide

// Usage: switchback-relay [port]
let port = CommandLine.arguments.dropFirst().first.flatMap(UInt16.init) ?? 4871
let server = RelayServer()
Task {
    do { print("Relay listening on port \(try await server.start(port: port))") }
    catch { FileHandle.standardError.write(Data("Could not start: \(error.localizedDescription)\n".utf8)); exit(1) }
}
dispatchMain()
