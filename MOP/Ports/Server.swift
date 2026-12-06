import Foundation

/// A command and every port it listens on: one row in the panel.
nonisolated struct Server: Identifiable, Equatable, Sendable {
    /// Lowest first. A click opens the first.
    let ports: [UInt16]
    let pids: [pid_t]
    /// The project folder a dev server works in. An other port has none.
    let project: URL?
    /// The process as the row names it, lowercase for a dev server: "node", "Docker", "macOS".
    let process: String
    /// When its oldest process started.
    let start: Date

    var id: UInt16 { ports[0] }
    var port: UInt16 { ports[0] }
    var isDev: Bool { project != nil }
    /// A dev server's project, or an other port's process.
    var name: String { project?.lastPathComponent ?? process }

    /// One server per command: processes sharing a port (a reloader and its worker) and ports
    /// sharing a process (a debugger port, IPv4 and IPv6) are one. Dev servers come first, by
    /// project, then port; other ports after, by name, then port.
    static func servers(from listeners: [Listener], home: String) -> [Server] {
        var groups: [[Listener]] = []
        for listener in listeners {
            let touches = { (group: [Listener]) in group.contains { $0.pid == listener.pid || $0.port == listener.port } }
            let joined = groups.filter(touches).flatMap { $0 }
            groups.removeAll(where: touches)
            groups.append(joined + [listener])
        }
        return groups.map { group in
            let oldest = group.min { ($0.start, $0.pid) < ($1.start, $1.pid) }!
            let ports = Set(group.map(\.port)).sorted()
            let project = project(cwd: oldest.cwd, port: ports[0], home: home)
            return Server(ports: ports, pids: Set(group.map(\.pid)).sorted(), project: project,
                          process: project == nil ? otherName(oldest) : oldest.name.lowercased(), start: oldest.start)
        }
        .sorted { a, b in
            if a.isDev != b.isDev { return a.isDev }
            let order = a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.port < b.port : order == .orderedAscending
        }
    }

    /// A dev server works in a folder inside the home folder (not the home folder itself) and listens
    /// on 1024 to 49151: below are system ports, above are the ones macOS hands apps for their own
    /// use. Its project is the nearest folder, going up, that holds a `.git` (a repository or a
    /// worktree), or else the working folder.
    private static func project(cwd: String, port: UInt16, home: String) -> URL? {
        guard (1024...49151).contains(port), cwd.hasPrefix(home + "/") else { return nil }
        var folder = cwd
        while folder != home {
            if FileManager.default.fileExists(atPath: folder + "/.git") { return URL(filePath: folder) }
            folder = (folder as NSString).deletingLastPathComponent
        }
        return URL(filePath: cwd)
    }

    /// "macOS" for macOS's own, the app for anything inside one, or else the process.
    private static func otherName(_ listener: Listener) -> String {
        let path = listener.path
        let system = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]
        if system.contains(where: path.hasPrefix), !path.hasPrefix("/usr/local/") { return "macOS" }
        if let app = path.split(separator: "/").first(where: { $0.hasSuffix(".app") }) {
            return String(app.dropLast(4))
        }
        return listener.name
    }

    /// What Stop signals: the server's processes, what runs them, and everything those started.
    /// From each process it climbs to the parent while the parent is in the same process group and
    /// runs nothing else. That takes a watcher like nodemon or a package manager like pnpm, which
    /// would bring the server back or outlive it, and never the shell a terminal runs it from (each
    /// job has its own group), an agent running other things, or a sibling server under turbo.
    func stopTargets(in processes: [Proc]) -> Set<pid_t> {
        let byPID = Dictionary(processes.map { ($0.pid, $0) }) { first, _ in first }
        let children = Dictionary(grouping: processes, by: \.parent)
        // ponytail: an agent that runs a server in its own process group, and runs nothing else,
        // would be stopped with it. Claude Code gives each command its own session; guard by name
        // if an agent that doesn't turns up.
        var queue = pids.map { pid in
            var top = pid
            while let process = byPID[top], let parent = byPID[process.parent], parent.pid != top,
                  parent.group == process.group,
                  children[parent.pid, default: []].allSatisfy({ $0.pid == top || pids.contains($0.pid) }) {
                top = parent.pid
            }
            return top
        }
        var targets = Set<pid_t>()
        while let pid = queue.popLast() {
            if targets.insert(pid).inserted { queue += children[pid, default: []].map(\.pid) }
        }
        return targets
    }
}
