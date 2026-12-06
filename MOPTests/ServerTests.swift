import Foundation
import Testing
@testable import MOP

/// Which servers are dev servers, how they're named, one row per server, and their order.
final class ServerTests {
    let home = FileManager.default.temporaryDirectory.appending(path: "home-\(UUID().uuidString)").path

    deinit { try? FileManager.default.removeItem(atPath: home) }

    /// Makes a folder in the home folder, with a `.git` folder, or a `.git` file as a worktree has.
    @discardableResult
    func folder(_ path: String, git: Bool = false, worktree: Bool = false) throws -> String {
        let folder = home + "/" + path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        if git { try FileManager.default.createDirectory(atPath: folder + "/.git", withIntermediateDirectories: true) }
        if worktree { FileManager.default.createFile(atPath: folder + "/.git", contents: Data("gitdir: x".utf8)) }
        return folder
    }

    func servers(_ listeners: Listener...) -> [Server] {
        Server.servers(from: listeners, home: home)
    }

    @Test func aDevServerIsNamedByItsRepository() throws {
        let shop = try folder("dev/shop", git: true)
        let web = try folder("dev/shop/apps/web")
        let server = try #require(servers(listener(name: "Python", cwd: web)).first)
        #expect(server.isDev)
        #expect(server.name == "shop")
        #expect(server.process == "python")
        #expect(server.project == URL(filePath: shop))
    }

    @Test func aWorktreeIsItsOwnProject() throws {
        try folder("dev/shop", git: true)
        let fix = try folder("dev/shop-fix", worktree: true)
        #expect(servers(listener(cwd: fix)).first?.name == "shop-fix")
    }

    @Test func withoutARepositoryTheWorkingFolderNamesIt() throws {
        let site = try folder("scratch/site")
        #expect(servers(listener(cwd: site)).first?.name == "site")
    }

    @Test func aRepositoryInTheHomeFolderIsNoProject() throws {
        try folder("", git: true)
        let notes = try folder("notes")
        #expect(servers(listener(cwd: notes)).first?.name == "notes")
    }

    @Test func aDevServerWorksInAProjectAndListensOn1024To49151() throws {
        let app = try folder("dev/app", git: true)
        #expect(servers(listener(port: 1024, cwd: app)).first?.isDev == true)
        #expect(servers(listener(port: 49151, cwd: app)).first?.isDev == true)
        #expect(servers(listener(port: 53, cwd: app)).first?.isDev == false)
        #expect(servers(listener(port: 49152, cwd: app)).first?.isDev == false)
        #expect(servers(listener(cwd: home)).first?.isDev == false)
        #expect(servers(listener(cwd: "/")).first?.isDev == false)
        #expect(servers(listener(cwd: home + "-other/app")).first?.isDev == false)
    }

    @Test func oneRowPerServer() throws {
        let app = try folder("dev/app", git: true)
        let api = try folder("dev/api", git: true)
        let all = servers(
            // IPv4 and IPv6, and a debugger port.
            listener(pid: 10, port: 3000, cwd: app), listener(pid: 10, port: 3000, cwd: app),
            listener(pid: 10, port: 9229, cwd: app),
            // A reloader and the worker it hands its socket to.
            listener(pid: 21, port: 8000, cwd: api, start: 5), listener(pid: 20, port: 8000, cwd: api, start: 1),
            // A second server in the same project.
            listener(pid: 30, port: 4000, cwd: app))
        #expect(all.map(\.ports) == [[8000], [3000, 9229], [4000]])
        #expect(all.map(\.name) == ["api", "app", "app"])
        #expect(all[0].pids == [20, 21])
        #expect(all[0].start == Date(timeIntervalSince1970: 1))
    }

    @Test func devServersByProjectThenPortThenOtherPorts() throws {
        let shop = try folder("dev/shop", git: true)
        let blog = try folder("dev/Blog", git: true)
        let all = servers(
            listener(pid: 1, port: 5000, path: "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", cwd: "/"),
            listener(pid: 2, port: 4000, cwd: shop),
            listener(pid: 3, port: 6379, name: "redis-server", path: "/opt/homebrew/bin/redis-server", cwd: "/"),
            listener(pid: 4, port: 3000, cwd: shop),
            listener(pid: 5, port: 8080, cwd: blog))
        #expect(all.map(\.name) == ["Blog", "shop", "shop", "macOS", "redis-server"])
        #expect(all.map(\.port) == [8080, 3000, 4000, 5000, 6379])
    }

    @Test func anOtherPortIsNamedByItsApp() {
        let discord = "/Applications/Discord.app/Contents/Frameworks/Discord Helper (Renderer).app/Contents/MacOS/Discord Helper (Renderer)"
        let names = servers(
            listener(pid: 1, port: 6463, path: discord, cwd: "/"),
            listener(pid: 2, port: 7000, path: "/usr/libexec/rapportd", cwd: "/"),
            listener(pid: 3, port: 5432, name: "postgres", path: "/opt/homebrew/opt/postgresql@17/bin/postgres", cwd: "/"),
            listener(pid: 4, port: 3001, name: "node", path: "/usr/local/bin/node", cwd: "/"))
            .map(\.name)
        #expect(names == ["Discord", "macOS", "node", "postgres"])
    }
}

func listener(pid: pid_t = 1, port: UInt16 = 3000, name: String = "node",
              path: String = "/opt/homebrew/bin/node", cwd: String, start: TimeInterval = 0) -> Listener {
    Listener(pid: pid, port: port, name: name, path: path, cwd: cwd, start: Date(timeIntervalSince1970: start))
}
