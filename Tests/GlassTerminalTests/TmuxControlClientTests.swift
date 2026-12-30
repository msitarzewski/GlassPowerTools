import Foundation
import Testing
import SwiftTerm
@testable import GlassTerminalEmulator

/// The control-mode client, step by step (D83, 2026-10-19): what tmux sends in, what the client draws
/// and what it sends back. tmux's side is written out as tmux writes it — `%begin`/`%end` guards,
/// `\r\n` line ends, octal escapes — so each step is the exchange a real attach has, without tmux.
@Suite("tmux control mode, step by step")
struct TmuxControlClientTests {
    private struct Exchange {
        var client: TmuxControlClient
        var drawn = Data()
        var sent = ""
        var live = 0
        var exited: String??
        var grids: [String] = []
        var renamed: [String] = []
        var changed: [String] = []

        init(colors: TerminalColors? = nil) {
            client = TmuxControlClient(columns: 80, rows: 24, historyLines: 500, colors: colors)
        }

        mutating func receive(_ text: String) { apply(client.receive(Data(text.utf8))) }
        mutating func setColors(_ colors: TerminalColors) { apply(client.setColors(colors)) }
        mutating func type(_ text: String) { apply(client.input(Data(text.utf8))) }
        mutating func watch(_ option: String?) { apply(client.watch(option)) }

        mutating func apply(_ actions: [TmuxControlAction]) {
            for action in actions {
                switch action {
                case .terminal(let data): drawn += data
                case .transport(let data): sent += String(decoding: data, as: UTF8.self)
                case .live: live += 1
                case .exited(let reason): exited = .some(reason)
                case .showGrid(let columns, let rows, let own): grids.append("\(columns)x\(rows)\(own ? " own" : "")")
                case .renamed(let name): renamed.append(name)
                case .optionChanged(let session, let value): changed.append(session + " " + value)
                }
            }
        }

        /// What was sent since last asked, a command line each.
        mutating func takeSent() -> [String] {
            defer { sent = "" }
            return sent.split(separator: "\n").map(String.init)
        }

        mutating func takeDrawn() -> String {
            defer { drawn = Data() }
            return String(decoding: drawn, as: UTF8.self)
        }
    }

    // MARK: An option watched, and the app's own commands (D129)

    @Test("an option of its own session is told as it changes: asked once live, never another's, and not once let go")
    func watchesAnOption() {
        var exchange = Exchange()
        exchange.watch("@glass-request")
        #expect(exchange.sent.isEmpty, "tmux isn't there yet")
        exchange.receive("\u{1B}P1000p%begin 1 1 0\r\n%end 1 1 0\r\n%session-changed $1 alpha\r\n")
        exchange.receive(startReplies())
        #expect(!exchange.takeSent().contains { $0.contains(" -B ") })
        exchange.receive(reply(4) + reply(5, ["$ "]) + reply(6, ["$ "]) + reply(7)
            + reply(8, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(9))
        #expect(exchange.live == 1)
        #expect(exchange.takeSent().filter { $0.contains(" -B ") } == ["refresh-client -B 'glass::#{@glass-request}'"])
        exchange.receive(reply(10))
        exchange.receive("%subscription-changed glass $1 @0 0 %0 : 1-22-33\r\n%subscription-changed glass $1 - - - : a : b\r\n")
        #expect(exchange.changed == ["$1 1-22-33", "$1 a : b"])
        exchange.receive("%subscription-changed other $1 - - - : x\r\n%subscription-changed glass $2 - - - : y\r\n%subscription-changed glass $1\r\n")
        #expect(exchange.changed.count == 2, "another name, another session, half a line")
        exchange.watch("@glass-request")
        #expect(exchange.takeSent().isEmpty, "asked once")
        exchange.watch(nil)
        #expect(exchange.takeSent() == ["refresh-client -B glass"])
        exchange.receive("%subscription-changed glass $1 - - - : late\r\n")
        #expect(exchange.changed.count == 2)
    }

    @Test("a command of the app's own goes through the client once it is on its session, one line whatever it holds")
    func runsACommand() throws {
        var early = TmuxControlClient(columns: 80, rows: 24, historyLines: 500)
        let typed = early.run("set-option -q @a b")
        #expect(typed == nil, "typed at a shell, it would run there")
        var exchange = attached()
        _ = exchange.takeSent()
        let two = exchange.client.run("a\nkill-server")
        #expect(two == nil)
        let actions = exchange.client.run("set-buffer -b x " + TmuxControlClient.quoted("a \"b\"\n$HOME \\ ; #{x} \u{E9}"))
        exchange.apply(try #require(actions))
        #expect(exchange.takeSent() == [#"set-buffer -b x "a \042b\042\012\044HOME \134 \073 \043\173x\175 \303\251""#])
    }

    private var counter = 100
    /// A reply as tmux writes it, `lines` between its guards.
    private func reply(_ number: Int, _ lines: [String] = [], error: Bool = false) -> String {
        (["%begin 1700000000 \(number) 1"] + lines + ["\(error ? "%error" : "%end") 1700000000 \(number) 1"])
            .map { $0 + "\r\n" }.joined()
    }

    /// tmux's answers to the start, in the order it was sent: the size, the pausing, the clear kept out
    /// of history (20), then the pane and window asked for.
    private func startReplies() -> String { reply(1) + reply(2) + reply(20) + reply(3, ["%3 @1 4242"]) }

    /// Attached and drawn: tmux started, the pane asked for and read.
    private func attached(screen: [String] = ["$ "], state: String = "0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0")
    -> Exchange {
        var exchange = Exchange()
        exchange.receive("Last login: today\r\n\u{1B}P1000p%begin 1 1 0\r\n%end 1 1 0\r\n%session-changed $1 alpha\r\n")
        _ = exchange.takeSent()
        exchange.receive(startReplies())
        _ = exchange.takeSent()
        exchange.receive(reply(4) + reply(5, screen) + reply(6, screen) + reply(7) + reply(8, [state]) + reply(9))
        return exchange
    }

    @Test("the shell's bytes are drawn until tmux starts; then it is sized, told to pause and to keep clears out of history, and asked for the pane")
    func start() {
        var exchange = Exchange()
        exchange.receive("Last login: today\r\n$ exec tmux -CC new-session\r\n\u{1B}P10")
        #expect(exchange.takeDrawn() == "Last login: today\r\n$ exec tmux -CC new-session\r\n", "the marker, cut, is held")
        exchange.receive("00p%begin 1700000000 278 0\r\n%end 1700000000 278 0\r\n")
        #expect(exchange.client.phase == .starting)
        #expect(exchange.takeSent() == ["refresh-client -C 80,24", "refresh-client -f pause-after=30",
                                        "set-option -wq scroll-on-clear off",
                                        "display-message -p '#{pane_id} #{window_id} #{pane_pid}'"],
                "once the attach is answered, and nothing typed before it")
        exchange.receive("%session-changed $1 alpha\r\n")
        #expect(exchange.takeSent().isEmpty, "asked once")
    }

    @Test("the pane is read on one line, its output dropped until the last answer, then drawn as it comes")
    func restore() {
        var exchange = Exchange()
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n")
        _ = exchange.takeSent()
        exchange.receive(startReplies())
        let restore = exchange.takeSent()
        #expect(restore.count == 1, "one line, so no output falls between its commands")
        #expect(restore.first?.hasPrefix("capture-pane -p -e -q -J -S -500 -E -1 -t %3 ; ") == true)
        #expect(restore.first?.contains("display-message -p -t %3 '#{alternate_on},") == true)
        #expect(exchange.client.phase == .restoring)

        // Output already in the capture, queued before it: dropped.
        exchange.receive("%output %3 old\\015\\012\r\n")
        exchange.receive(reply(4, ["one", "two"]) + reply(5, ["$ ls"]) + reply(6, ["$ ls"]) + reply(7))
        #expect(exchange.takeDrawn().isEmpty, "nothing until the last answer")
        exchange.receive(reply(8, ["0,0,0,4,1,0,23,1,0,0,0,1,0,0,0,0,0,1,80,24,2"]) + reply(9))
        let drawn = exchange.takeDrawn()
        #expect(drawn.contains("one\r\ntwo\r\n$ ls"), "the history, then the screen")
        // Counted from the screen's last line drawn ("$ ls"), not the top: tmux has it on row 2, column 5.
        #expect(drawn.contains("\u{1B}[1B\u{1B}[5G"), "the cursor where tmux has it")
        #expect(drawn.contains("\u{1B}[?2004h"), "bracketed paste, as the program asked")
        #expect(!drawn.contains("old"))
        #expect(exchange.live == 1 && exchange.client.phase == .live)

        exchange.receive("%output %3 new\\015\\012\r\n%output %4 another-pane\r\n")
        #expect(exchange.takeDrawn() == "new\r\n", "this pane's output, escapes undone; no other pane's")
    }

    @Test("with no history, the capture's one line isn't drawn twice")
    func noHistory() {
        var exchange = Exchange()
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n" + startReplies())
        exchange.receive(reply(4, ["$ "]) + reply(5, ["$ "]) + reply(6, ["$ "]) + reply(7)
                         + reply(8, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(9))
        #expect(exchange.takeDrawn().components(separatedBy: "$ ").count == 2)
    }

    @Test("inside a reply every line is the reply's, even one reading %exit or another reply's %end")
    func replyLinesAreData() {
        var exchange = attached()
        _ = exchange.takeDrawn()
        exchange.type("x")
        _ = exchange.takeSent()
        exchange.receive("%begin 1700000000 50 1\r\n%exit\r\n%end 1700000000 49 1\r\n%end 1700000000 50 1\r\n")
        #expect(exchange.exited == nil && exchange.client.phase == .live)
        exchange.receive("%output %3 still\r\n")
        #expect(exchange.takeDrawn() == "still")
    }

    @Test("an error part-way along a line: the rest of it never answers, and the pane is drawn with what came")
    func errorMidLine() {
        var exchange = Exchange()
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n" + startReplies())
        // The history capture fails: tmux runs nothing more of that line.
        exchange.receive(reply(4, ["parse error"], error: true))
        #expect(exchange.client.phase == .live, "drawn with what there was")
        #expect(exchange.live == 1)
        exchange.receive("%output %3 after\r\n")
        #expect(exchange.takeDrawn().hasSuffix("after"))
    }

    @Test("keystrokes before the pane is known are held, then sent to it")
    func heldInput() {
        var exchange = Exchange()
        exchange.type("ls\r")
        #expect(exchange.takeSent().isEmpty, "not typed at the shell tmux is replacing")
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n" + startReplies())
        _ = exchange.takeSent()
        exchange.receive(reply(4) + reply(5, ["$ "]) + reply(6, ["$ "]) + reply(7)
                         + reply(8, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(9))
        #expect(exchange.takeSent() == ["send-keys -l -t %3 -- 'ls'", "send-keys -H -t %3 0d"])
    }

    @Test("what is typed reaches the program exactly: quotes, backslashes, semicolons, UTF-8, escapes")
    func encoding() {
        let pane = "%3"
        #expect(TmuxSendKeys.commands(for: Array("echo 'hi'; ~\\".utf8), pane: pane)
                == ["send-keys -l -t %3 -- 'echo '", "send-keys -H -t %3 27", "send-keys -l -t %3 -- 'hi'",
                    "send-keys -H -t %3 27", "send-keys -l -t %3 -- '; ~\\'"])
        #expect(TmuxSendKeys.commands(for: Array("é\u{1B}[A".utf8), pane: pane)
                == ["send-keys -H -t %3 c3 a9 1b", "send-keys -l -t %3 -- '[A'"])
        let long = Array(String(repeating: "a", count: 2_500).utf8)
        let commands = TmuxSendKeys.commands(for: long, pane: pane)
        #expect(commands.allSatisfy { $0.count <= TmuxSendKeys.commandLimit })
        #expect(commands.map { $0.split(separator: "'")[1].count }.reduce(0, +) == 2_500, "all of it, in pieces")
        let binary = Array(repeating: UInt8(0x01), count: 700)
        #expect(TmuxSendKeys.commands(for: binary, pane: pane).allSatisfy { $0.count <= TmuxSendKeys.commandLimit })
    }

    @Test("tmux's escapes are undone: control bytes and the backslash")
    func unescaping() {
        #expect(TmuxControlLine.unescaped(Array("a\\033[1mb\\134c\\015\\012".utf8)[...])
                == Array("a\u{1B}[1mb\\c\r\n".utf8))
        // A backslash without three octal digits is itself.
        #expect(TmuxControlLine.unescaped(Array("a\\9z".utf8)[...]) == Array("a\\9z".utf8))
    }

    @Test("a character cut between two output lines reaches the terminal whole")
    func splitCharacter() {
        var exchange = attached()
        _ = exchange.takeDrawn()
        // tmux writes bytes above 0x7F as they are, wherever its chunk ends: here, mid-character.
        let bytes = Array("é".utf8)
        exchange.apply(exchange.client.receive(Data("%output %3 ".utf8) + Data([bytes[0]]) + Data("\r\n".utf8)))
        exchange.apply(exchange.client.receive(Data("%output %3 ".utf8) + Data([bytes[1]]) + Data("\r\n".utf8)))
        #expect(exchange.drawn == Data(bytes))
    }

    @Test("paused for falling behind: carried on, and the pane read again")
    func pause() {
        var exchange = attached()
        _ = exchange.takeSent()
        exchange.receive("%pause %3\r\n")
        let sent = exchange.takeSent()
        #expect(sent.first == "refresh-client -A '%3:continue'")
        #expect(sent.count == 2 && sent[1].hasPrefix("capture-pane"))
        #expect(exchange.client.phase == .restoring)
    }

    @Test("the window's active pane changing: followed, and read")
    func paneChange() {
        var exchange = attached()
        _ = exchange.takeSent()
        exchange.receive("%window-pane-changed @2 %9\r\n")
        #expect(exchange.takeSent().isEmpty, "another window's")
        exchange.receive("%window-pane-changed @1 %9\r\n")
        #expect(exchange.client.pane == "%9")
        #expect(exchange.takeSent().first?.contains("-t %9") == true)
    }

    @Test("in front while another client has the window's size: a switch to its own session, once a layout")
    func claim() {
        var exchange = attached()
        _ = exchange.takeSent()
        exchange.apply(exchange.client.claim())
        #expect(exchange.takeSent().isEmpty, "no layout yet: the attach made the window this client's")
        exchange.receive("%layout-change @1 bc7d,127x53,0,0,3 bc7d,127x53,0,0,3 *\r\n")
        exchange.receive("%layout-change @2 bcfd,80x24,0,0,7 bcfd,80x24,0,0,7 *\r\n")
        exchange.apply(exchange.client.claim())
        #expect(exchange.takeSent() == ["switch-client -t %3"], "another window's layout said nothing of this one's")
        exchange.apply(exchange.client.claim())
        #expect(exchange.takeSent().isEmpty, "one claim until tmux answers with a layout")
        exchange.receive("%layout-change @1 bcfd,80x24,0,0,3 bcfd,80x24,0,0,3 *\r\n")
        exchange.apply(exchange.client.claim())
        #expect(exchange.takeSent().isEmpty, "the window is this terminal's size")
    }

    @Test("one device: however its terminal resizes, it is never held at another size (0.4.511 was)")
    func oneDeviceNeverHeld() {
        var exchange = attached()
        exchange.apply(exchange.client.resize(columns: 120, rows: 40))
        exchange.receive("%layout-change @1 bc7d,120x40,0,0,3 bc7d,120x40,0,0,3 *\r\n")
        exchange.apply(exchange.client.resize(columns: 150, rows: 45))
        exchange.receive("%layout-change @1 bc7d,150x45,0,0,3 bc7d,150x45,0,0,3 *\r\n")
        exchange.apply(exchange.client.resize(columns: 150, rows: 45))
        #expect(exchange.grids.isEmpty, "a terminal alone on its session is never told a grid: \(exchange.grids)")
        #expect(exchange.takeSent().contains { $0.hasPrefix("refresh-client -C 150,45") }, "its own size went to tmux")
    }

    @Test("another client has the window: shown at its size, its own size still sent, then its own again")
    func otherClientsSize() {
        var exchange = attached()
        _ = exchange.takeSent()
        exchange.receive("%layout-change @1 bc7d,127x53,0,0,3 bc7d,127x53,0,0,3 *\r\n")
        #expect(exchange.grids == ["127x53"], "shown at the other client's size")
        // The frame changed: SwiftTerm fitted the grid to it and said so; tmux hears the new size,
        // and the grid goes back to the other client's.
        exchange.apply(exchange.client.resize(columns: 100, rows: 30))
        #expect(exchange.takeSent() == ["refresh-client -C 100,30 ; display-message -p '#{window_width}x#{window_height}'"])
        exchange.receive(reply(10) + reply(11, ["127x53"]))
        #expect(exchange.grids.last == "127x53", "read back: still the other client's")
        // Fitted again to the same frame: told again, as SwiftTerm's grid is its own once more.
        let told = exchange.grids.count
        exchange.apply(exchange.client.resize(columns: 100, rows: 30))
        #expect(exchange.grids.count == told + 1 && exchange.grids.last == "127x53")
        #expect(exchange.takeSent().isEmpty, "the same size isn't sent twice")
        // The window is this terminal's again (its claim, or the other gone).
        exchange.receive("%layout-change @1 bcfd,100x30,0,0,3 bcfd,100x30,0,0,3 *\r\n")
        #expect(exchange.grids.last == "100x30 own")
    }

    @Test("a switch to the session the client is on reads nothing again; another session is read")
    func ownSwitch() {
        var exchange = attached()
        _ = exchange.takeSent()
        _ = exchange.takeDrawn()
        exchange.receive("%session-changed $1 alpha\r\n")
        #expect(exchange.takeSent().isEmpty, "its own claim's switch: the pane isn't read again")
        exchange.receive("%session-changed $2 bravo\r\n")
        #expect(exchange.takeSent() == ["set-option -wq scroll-on-clear off", "display-message -p '#{pane_id} #{window_id} #{pane_pid}'"],
                "another session: its window keeps clears out of history too, and its pane is asked for")
    }

    /// Type-ahead in a tab in tmux asks whether the pane's shell is what reads its keys (2026-11-06), from the
    /// process tmux started in it.
    @Test("the pane's process comes with the pane, and follows another session's; none is known from an answer without one")
    func panePID() {
        var exchange = attached()
        #expect(exchange.client.panePID == 4242)
        _ = exchange.takeSent()
        exchange.receive("%session-changed $2 bravo\r\n")
        _ = exchange.takeSent()
        exchange.receive(reply(30) + reply(31, ["%5 @2 777"]))
        #expect(exchange.client.pane == "%5")
        #expect(exchange.client.panePID == 777)

        var older = Exchange()
        older.receive("\u{1B}P1000p%begin 1 1 0\r\n%end 1 1 0\r\n%session-changed $1 alpha\r\n")
        _ = older.takeSent()
        older.receive(reply(1) + reply(2) + reply(20) + reply(3, ["%3 @1"]))
        #expect(older.client.pane == "%3")
        #expect(older.client.panePID == nil)
    }

    /// tmux 3.8 writes the session's id first, as recorded on 2026-10-29 (`%session-renamed $0 renamed`);
    /// its manual writes the name alone. Another session's rename is not this client's.
    @Test("%session-renamed: the client's own session goes by its new name, in either form; another's is ignored")
    func renamed() {
        var exchange = attached()
        _ = exchange.takeSent()
        exchange.receive("%session-renamed $1 work\r\n")
        exchange.receive("%session-renamed $7 elsewhere\r\n")
        exchange.receive("%session-renamed glass-4\r\n")
        #expect(exchange.renamed == ["work", "glass-4"])
        #expect(exchange.takeSent().isEmpty, "nothing to read again: the pane is the same")
    }

    @Test("%exit: the client ends, the ST is passed over, and what follows is the shell's")
    func exit() {
        var exchange = attached()
        _ = exchange.takeDrawn()
        exchange.receive("%exit detached\r\n\u{1B}\\$ ")
        #expect(exchange.exited == .some("detached"))
        #expect(exchange.takeDrawn() == "$ ")
        exchange.type("ls")
        #expect(exchange.takeSent() == ["ls"], "the shell's again")
    }

    @Test("sizes go to tmux only when they change, and only once the pane is followed")
    func resize() {
        var exchange = Exchange()
        exchange.apply(exchange.client.resize(columns: 100, rows: 30))
        #expect(exchange.takeSent().isEmpty, "not yet attached; the start sends the size")
        var live = attached()
        _ = live.takeSent()
        live.apply(live.client.resize(columns: 100, rows: 30))
        live.apply(live.client.resize(columns: 100, rows: 30))
        #expect(live.takeSent() == ["refresh-client -C 100,30"])
    }

    @Test("a size that changes while the pane is being asked for still reaches tmux")
    func resizeWhileStarting() {
        var exchange = Exchange()
        exchange.receive("\u{1B}P1000p%begin 1 1 0\r\n%end 1 1 0\r\n%session-changed $1 alpha\r\n")
        #expect(exchange.takeSent().first == "refresh-client -C 80,24")
        // The tab's real frame, after the placeholder tmux was started at.
        exchange.apply(exchange.client.resize(columns: 120, rows: 40))
        #expect(exchange.takeSent() == ["refresh-client -C 120,40"])
    }

    // MARK: The colours tmux answers a program with (2026-11-24)

    /// A dark theme's: light grey text (#cccccc) on a near-black background (#1a1a1a).
    private static let dark = TerminalColors(foreground: .init(red: 0.8, green: 0.8, blue: 0.8),
                                             background: .init(red: 26 / 255, green: 26 / 255, blue: 26 / 255))
    private static let darkReports = #"refresh-client -r "%3:\033]10;rgb:cccc/cccc/cccc\007" ; "#
        + #"refresh-client -r "%3:\033]11;rgb:1a1a/1a1a/1a1a\007""#

    @Test("the terminal's colours are told to tmux for the pane, on a line of their own, before it is read")
    func colorsToldForThePane() {
        var exchange = Exchange(colors: Self.dark)
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n")
        _ = exchange.takeSent()
        exchange.receive(startReplies())
        let sent = exchange.takeSent()
        #expect(sent.count == 2, "the colours' line, then the pane's read")
        #expect(sent.first == Self.darkReports)
        #expect(sent.last?.hasPrefix("capture-pane -p -e -q -J -S -500 -E -1 -t %3 ; ") == true)
        // Both answered, then the read: drawn as ever.
        exchange.receive(reply(4) + reply(5) + reply(6) + reply(7, ["$ "]) + reply(8, ["$ "]) + reply(9)
                         + reply(10, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(11))
        #expect(exchange.client.phase == .live && exchange.live == 1)
        #expect(exchange.takeDrawn().contains("$ "))
    }

    @Test("a tmux before 3.5 refuses the colours: the pane is still read and drawn")
    func colorsRefused() {
        var exchange = Exchange(colors: Self.dark)
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n" + startReplies())
        _ = exchange.takeSent()
        // tmux 3.4 has no -r: the first fails and the second, on its line, never runs or answers.
        exchange.receive(reply(4, ["unknown flag -r"], error: true))
        #expect(exchange.client.phase == .restoring, "the read is still awaited")
        exchange.receive(reply(5) + reply(6, ["$ "]) + reply(7, ["$ "]) + reply(8)
                         + reply(9, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(10))
        #expect(exchange.client.phase == .live && exchange.live == 1)
        #expect(exchange.takeDrawn().contains("$ "))
    }

    @Test("colours known before the pane are told once it is; a change after is told at once; the same, not again")
    func colorsChanging() {
        var exchange = Exchange()
        exchange.setColors(Self.dark)
        #expect(exchange.takeSent().isEmpty, "no pane yet")
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n")
        _ = exchange.takeSent()
        exchange.receive(startReplies())
        #expect(exchange.takeSent().first == Self.darkReports)
        exchange.receive(reply(4) + reply(5) + reply(6) + reply(7, ["$ "]) + reply(8, ["$ "]) + reply(9)
                         + reply(10, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(11))
        exchange.setColors(Self.dark)
        #expect(exchange.takeSent().isEmpty, "unchanged")
        let light = TerminalColors(foreground: .init(red: 0, green: 0, blue: 0), background: .init(red: 1, green: 1, blue: 1))
        exchange.setColors(light)
        #expect(exchange.takeSent() == [#"refresh-client -r "%3:\033]10;rgb:0000/0000/0000\007" ; "#
                                        + #"refresh-client -r "%3:\033]11;rgb:ffff/ffff/ffff\007""#])
    }

    @Test("another pane followed is told the colours too, before it is read")
    func colorsForANewPane() {
        var exchange = Exchange(colors: Self.dark)
        exchange.receive("\u{1B}P1000p%session-changed $1 alpha\r\n" + startReplies())
        exchange.receive(reply(4) + reply(5) + reply(6) + reply(7, ["$ "]) + reply(8, ["$ "]) + reply(9)
                         + reply(10, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(11))
        _ = exchange.takeSent()
        exchange.receive("%window-pane-changed @1 %9\r\n")
        let sent = exchange.takeSent()
        #expect(sent.first == Self.darkReports.replacingOccurrences(of: "%3:", with: "%9:"))
        #expect(sent.last?.contains("-t %9") == true)
    }

    @Test("a colour as xterm answers it, sixteen bits a part, whatever it is given")
    func colorReportText() {
        #expect(TmuxControlClient.colorReport(pane: "%12", code: 11, .init(red: 0.5, green: 0, blue: 1))
                == #"refresh-client -r "%12:\033]11;rgb:8000/0000/ffff\007""#)
        #expect(TerminalColors.RGB(red: 2, green: -1, blue: .nan).xcolor == "rgb:ffff/0000/0000", "kept to 0...1")
        #expect(TerminalColors.RGB(red: 0x0D / 255.0, green: 0x11 / 255.0, blue: 0x17 / 255.0).xcolor
                == "rgb:0d0d/1111/1717", "an 8-bit colour, exactly")
    }

    @Test("only a pane tmux would name goes inside the quotes")
    func paneIDs() {
        #expect(TmuxControlClient.isPaneID("%3"))
        #expect(TmuxControlClient.isPaneID("%120"))
        #expect(!TmuxControlClient.isPaneID("%"))
        #expect(!TmuxControlClient.isPaneID("3"))
        #expect(!TmuxControlClient.isPaneID("%3\" ; kill-server"))
        #expect(!TmuxControlClient.isPaneID("%３"), "a full-width digit")
    }

    @Test("tmux 3.2 and later, as tmux -V says it")
    func versions() {
        #expect(TmuxControlClient.supports(version: "tmux 3.6\n"))
        #expect(TmuxControlClient.supports(version: "tmux 3.2a"))
        #expect(TmuxControlClient.supports(version: "tmux next-3.9"))
        #expect(TmuxControlClient.supports(version: "tmux openbsd-7.6"))
        #expect(!TmuxControlClient.supports(version: "tmux 3.1c"))
        #expect(!TmuxControlClient.supports(version: "tmux 2.9"))
        #expect(!TmuxControlClient.supports(version: ""))
        #expect(!TmuxControlClient.supports(version: "sh: tmux: not found"))
    }

    @Test("a program's alternate screen comes back over the primary, its cursor saved where it saved it")
    func alternateRestore() throws {
        var draft = TmuxPaneRestore.Draft()
        draft.record(.history, lines: [Array("earlier".utf8)])
        draft.record(.screen, lines: [Array("trimmed".utf8)])
        draft.record(.screenExact, lines: [Array("PROGRAM".utf8), Array("status".utf8)])
        draft.record(.primaryBehind, lines: [Array("$ vim".utf8), []])
        draft.record(.state, lines: [Array("1,5,0,3,1,0,1,1,0,1,0,1,0,0,0,0,0,0,20,2,1".utf8)])
        draft.record(.pending, lines: [])
        let bytes = TmuxPaneRestore.bytes(for: draft, columns: 20, rows: 2)

        final class Delegate: TerminalDelegate { func send(source: Terminal, data: ArraySlice<UInt8>) {} }
        let delegate = Delegate()
        let terminal = Terminal(delegate: delegate, options: TerminalOptions(cols: 20, rows: 2, scrollback: 100))
        terminal.feed(byteArray: Array(bytes))
        #expect(terminal.isCurrentBufferAlternate)
        #expect(terminal.getLine(row: 0)?.translateToString(trimRight: true) == "PROGRAM")
        #expect(terminal.getLine(row: 1)?.translateToString(trimRight: true) == "status")
        #expect(terminal.buffer.x == 3 && terminal.buffer.y == 1, "the cursor where the program has it")
        #expect(terminal.applicationCursor, "the program's cursor keys")
        terminal.feed(byteArray: Array("\u{1B}[?1049l".utf8))
        let primary = (0..<terminal.rows).compactMap { terminal.getLine(row: $0)?.translateToString(trimRight: true) }
        #expect(primary.first == "$ vim", "the shell behind it")
    }

    /// A pane's restore fed to a terminal of `rows`, and the prompt's row: where the cursor should be.
    private func restored(paneRows: Int, history: Int, into rows: Int) throws -> (cursor: (row: Int, column: Int), prompt: (row: Int, column: Int)) {
        let prompt = Array("alpha@host src % ".utf8)
        var draft = TmuxPaneRestore.Draft()
        draft.record(.history, lines: Array(repeating: [UInt8](), count: max(1, history)))
        let screen = [prompt] + Array(repeating: [UInt8](), count: paneRows - 1)
        draft.record(.screen, lines: screen)
        draft.record(.screenExact, lines: screen)
        draft.record(.primaryBehind, lines: [])
        draft.record(.state, lines: [Array("0,0,0,\(prompt.count),0,0,\(paneRows - 1),1,0,0,0,1,0,0,0,0,0,1,80,\(paneRows),\(history)".utf8)])
        draft.record(.pending, lines: [])
        final class Delegate: TerminalDelegate { func send(source: Terminal, data: ArraySlice<UInt8>) {} }
        let delegate = Delegate()   // held: the terminal's is weak
        let terminal = Terminal(delegate: delegate, options: TerminalOptions(cols: 80, rows: rows, scrollback: 100))
        terminal.feed(byteArray: Array(TmuxPaneRestore.bytes(for: draft, columns: 80, rows: rows)))
        let row = try #require((0..<terminal.rows).first {
            terminal.getLine(row: $0)?.translateToString(trimRight: true).hasPrefix("alpha@host") == true
        })
        return withExtendedLifetime(delegate) { ((terminal.buffer.y, terminal.buffer.x), (row, prompt.count)) }
    }

    @Test("a new shell's pane drawn into a terminal taller than it: the cursor on the prompt, not the line above")
    func restoreIntoTallerTerminal() throws {
        // A new zsh pane has one blank line of history (seen with tmux 3.8).
        for (pane, rows, history) in [(25, 40, 1), (24, 25, 1), (25, 25, 1), (24, 24, 0)] {
            let (cursor, prompt) = try restored(paneRows: pane, history: history, into: rows)
            #expect(cursor == prompt, "pane \(pane) rows, terminal \(rows): cursor \(cursor), prompt \(prompt)")
        }
    }
}

