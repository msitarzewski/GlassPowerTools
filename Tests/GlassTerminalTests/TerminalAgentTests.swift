//
//  TerminalAgentTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  Which AI agent a terminal runs (the owner, 2026-10-14: "detect when an AI agent is running
//  (like Claude, codex, opencode, etc.) and put a monochrome logo in the center of the window in
//  expose mode"): by the foreground program, an interpreter's script, or Claude Code's own title.
//

import Foundation
import Testing
@testable import GlassTerminal
#if os(macOS)
import AppKit
import GlassTerminalEmulator
#endif

@Suite("Which AI agent a terminal runs")
struct TerminalAgentTests {
    @Test("by the program's own name, as tmux or the process table says it")
    func byName() {
        let cases: [(String, TerminalAgent)] = [
            ("claude", .claudeCode), ("codex", .codex), ("opencode", .openCode), ("gemini", .geminiCLI),
            ("cursor-agent", .cursor), ("copilot", .copilot), ("qwen", .qwen), ("kimi", .kimi),
        ]
        for (program, agent) in cases {
            #expect(TerminalAgent.identify(program: program, arguments: nil) == agent, "\(program)")
        }
        #expect(TerminalAgent.identify(program: nil, arguments: "/Users/ann/.local/bin/claude --resume") == .claudeCode)
        // Claude Code's installer runs it from a file named for its version: tmux says that, and
        // the command line says `claude` (seen on the owner's Mac, 2026-10-14).
        #expect(TerminalAgent.identify(program: "2.1.296", arguments: TerminalAgent.identifyingWords("claude -c")) == .claudeCode)
        #expect(TerminalAgent.identify(program: "2.1.296", arguments: nil, title: "✳ Claude Code") == .claudeCode)
        #expect(TerminalAgent.identify(program: "2.1.296", arguments: nil) == nil)
        #expect(TerminalAgent.needsCommandLine("2.1.296") && TerminalAgent.needsCommandLine("node"))
        #expect(!TerminalAgent.needsCommandLine("vim") && !TerminalAgent.needsCommandLine("1password"))
        for program in ["zsh", "-zsh", "vim", "htop", "ssh", "tmux"] {
            #expect(TerminalAgent.identify(program: program, arguments: nil) == nil, "\(program)")
        }
    }

    @Test("a script run by node is told by its name or its package, never by a project folder's name")
    func byScript() {
        #expect(TerminalAgent.identify(program: "node", arguments: "node /opt/homebrew/lib/node_modules/@openai/codex/bin/codex.js") == .codex)
        #expect(TerminalAgent.identify(program: "node", arguments: "node /usr/local/lib/node_modules/@google/gemini-cli/dist/index.js") == .geminiCLI)
        #expect(TerminalAgent.identify(program: "node", arguments: "node /home/ann/.npm/_npx/1a/node_modules/@qwen-code/qwen-code/cli.js") == .qwen)
        #expect(TerminalAgent.identify(program: "bun", arguments: "bun /home/ann/.bun/install/global/node_modules/opencode-ai/bin/opencode") == .openCode)
        #expect(TerminalAgent.identify(program: "node", arguments: "node /home/ann/src/codex/server.js") == nil,
                "a project called codex is not Codex")
        #expect(TerminalAgent.identify(program: "node", arguments: "node server.js") == nil)
    }

    /// npm's `npx` is a node script, so what is in front is `node …/bin/npx @openai/codex`: the agent is
    /// the tool after the runner, not the runner (2026-11-13). Every agent started with npx went unmarked.
    @Test("a runner run as a script (npx, npm exec) runs the tool after it; only up to the tool is kept")
    func byRunnerScript() {
        let npx = "/Users/someone/.nvm/versions/node/v22.17.0/bin/npx"
        func told(_ line: String) -> TerminalAgent? {
            TerminalAgent.identify(program: nil, arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(told("node \(npx) @openai/codex") == .codex)
        #expect(told("node \(npx) -y @anthropic-ai/claude-code@latest") == .claudeCode)
        #expect(told("node /x/lib/node_modules/npm/bin/npx-cli.js @openai/codex") == .codex)
        #expect(told("node /x/lib/node_modules/npm/bin/npm-cli.js exec @openai/codex") == .codex)
        #expect(told("npm exec @openai/codex") == .codex)
        #expect(told("npm install @openai/codex") == nil, "npm installing is not running it")
        #expect(told("node \(npx) prettier") == nil, "npx running something else")
        #expect(TerminalAgent.identifyingWords("node \(npx) @openai/codex --api-key k") == "node \(npx) @openai/codex",
                "up to the tool; nothing after it, where a secret can be")
        #expect(TerminalAgent.identifyingWords("node \(npx)") == "node \(npx)")
    }

    /// Homebrew's Codex is `codex-aarch64-apple-darwin`, linked as `codex`; tmux names the file (2026-11-13).
    @Test("a build named for its platform is that agent; another program with such a name is not")
    func byPlatformName() {
        #expect(TerminalAgent.identify(program: "codex-aarch64-apple-darwin", arguments: nil) == .codex)
        #expect(TerminalAgent.identify(program: "codex-x86_64-apple-darwin", arguments: nil) == .codex)
        #expect(TerminalAgent.identify(program: "node-aarch64-apple-darwin", arguments: nil) == nil)
        #expect(TerminalAgent.identify(program: "codexify", arguments: nil) == nil)
    }

    /// Claude Code installed through npm: the package names its program `bin/claude.exe` on every
    /// platform (`npm view @anthropic-ai/claude-code bin`), and run by its path it went unmarked
    /// (2026-11-12).
    @Test("a program called name.exe, or sitting in an agent's package, is that agent; a project folder is not")
    func byProgramPath() {
        let npm = "/Users/someone/.nvm/versions/node/v22.17.0/lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe"
        #expect(TerminalAgent.identify(program: nil, arguments: TerminalAgent.identifyingWords("\(npm) -c")) == .claudeCode)
        #expect(TerminalAgent.identifyingWords("\(npm) -c --api-key k") == npm, "the program alone is kept")
        #expect(TerminalAgent.identify(program: "claude.exe", arguments: nil) == .claudeCode, "as tmux names it")
        #expect(TerminalAgent.identify(program: nil, arguments: "/opt/x/lib/node_modules/@anthropic-ai/claude-code/bin/claude-native")
                == .claudeCode, "by its package, whatever the program is called")
        #expect(TerminalAgent.identify(program: nil, arguments: "/Users/someone/src/claude-code/bin/build") == nil,
                "a project folder called claude-code is not the package")
        #expect(TerminalAgent.identify(program: "notclaude.exe", arguments: nil) == nil)
        #expect(TerminalAgent.identify(program: "setup.exe", arguments: nil) == nil)
        #expect(TerminalAgent.identify(program: nil, arguments: "/usr/local/bin/setup.exe") == nil)
        #expect(TerminalAgent.identify(program: nil, arguments: "/x/node_modules/@anthropic-ai/claude-code/node_modules/.bin/node")
                == nil, "an interpreter's own path says nothing of what it runs")
    }

    @Test("Claude Code's own title answers only where no other program is known")
    func byTitle() {
        #expect(TerminalAgent.identify(program: nil, arguments: nil, title: "✳ Claude Code") == .claudeCode)
        #expect(TerminalAgent.identify(program: "vim", arguments: nil, title: "notes about Claude Code") == nil,
                "vim editing a file that names it is vim")
        #expect(TerminalAgent.identify(program: nil, arguments: nil, title: "build") == nil)
    }

    /// The owner (2026-10-14): "we need to detect hermes, openclaw, and as many as we can".
    @Test("the agents the agency-agents installer lists, and others, by their commands and packages")
    func moreAgents() {
        #expect(TerminalAgent.identify(program: "hermes", arguments: nil) == .hermes)
        #expect(TerminalAgent.identify(program: "node", arguments: "node /opt/homebrew/lib/node_modules/openclaw/dist/index.js") == .openClaw)
        #expect(TerminalAgent.identify(program: "python3.12", arguments: "python3.12 /Users/a/.local/bin/vibe") == .mistralVibe)
        #expect(TerminalAgent.identify(program: "zcode", arguments: nil) == .zCode)
        #expect(TerminalAgent.identify(program: "aider", arguments: nil) == .aider)
        #expect(TerminalAgent.identify(program: "kiro-cli", arguments: nil) == .kiro)
        #expect(TerminalAgent.identify(program: "node", arguments: "node /usr/lib/node_modules/@kilocode/cli/dist/index.js") == .kiloCode)
        // DeepSeek Harness by its package; `dsh` alone is the distributed shell.
        #expect(TerminalAgent.identify(program: "node", arguments: "node /x/node_modules/@deepseek-ai/dsh/bin/dsh.js") == .deepSeekHarness)
        #expect(TerminalAgent.identify(program: "dsh", arguments: nil) == nil)
        // A scope alone says nothing: `@kilocode/other` is not Kilo Code's CLI.
        #expect(TerminalAgent.identify(program: "node", arguments: "node /x/node_modules/@kilocode/other/index.js") == nil)
    }

    /// The owner (2026-11-21): "We need to add agy to the agnt detector... it's Google's Antigravity command line".
    /// Google's installer copies the program to `~/.local/bin/agy`; Homebrew's cask keeps it as `antigravity` and
    /// `exec`s it from an `agy` wrapper (`formulae.brew.sh/api/cask/antigravity-cli.json`); Windows has `agy.exe`.
    @Test("Antigravity CLI by each install's program; the Antigravity editor's launcher and Python's module are not it")
    func antigravity() {
        func told(_ line: String, program: String? = nil) -> TerminalAgent? {
            TerminalAgent.identify(program: program, arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(TerminalAgent.identify(program: "agy", arguments: nil) == .antigravity, "as tmux names Google's install")
        #expect(TerminalAgent.identify(program: "antigravity", arguments: nil) == .antigravity, "as tmux names Homebrew's")
        #expect(TerminalAgent.identify(program: "agy.exe", arguments: nil) == .antigravity)
        #expect(told("/Users/someone/.local/bin/agy -p fix") == .antigravity, "a local terminal, Google's install")
        #expect(told("/opt/homebrew/Caskroom/antigravity-cli/1.5.14,5302690847260672/antigravity") == .antigravity,
                "a local terminal, Homebrew's")
        #expect(told("/bin/bash /opt/homebrew/bin/agy", program: "bash") == .antigravity, "the wrapper, before its exec")
        #expect(TerminalAgent.identifyingWords("/Users/someone/.local/bin/agy -p 'key sk-1'") == "/Users/someone/.local/bin/agy",
                "the program alone is kept")
        #expect(told("/bin/bash /Applications/Antigravity.app/Contents/Resources/app/bin/antigravity --wait notes.md",
                     program: "bash") == nil, "the editor's launcher, a shell script, is not the CLI")
        #expect(told("python3 -m antigravity", program: "python3") == nil, "Python's own joke")
        #expect(told("node /x/node_modules/antigravity/index.js", program: "node") == nil, "nor a package of that name")
        #expect(TerminalAgent.identify(program: "agyx", arguments: nil) == nil)
    }

    /// The owner (2026-11-24), a terminal running Pi with no mark. Pi 1.6.0 on his Mac: `~/.local/bin/pi` links to
    /// the installer's launcher, a shell script that `exec`s the package's `cli.js`, which renames its process `pi`;
    /// tmux says `node`, and the command line reads `pi`.
    @Test("Pi by its renamed process, its package and its install folder; npm's pi package and pi.py are not it")
    @MainActor func pi() {
        func told(_ line: String, program: String? = nil) -> TerminalAgent? {
            TerminalAgent.identify(program: program, arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(told("pi ", program: "node") == .pi, "as the owner's Mac has it: tmux's node, the command line pi")
        #expect(TerminalAgent.identify(program: "pi", arguments: nil) == .pi, "a host whose tmux names it by its title")
        #expect(told("/bin/sh /Users/someone/.pi/agent/bin/pi", program: "sh") == .pi, "the launcher, before its exec")
        #expect(told("node /Users/someone/.pi/agent/install/releases/1.6.0/node_modules/.bin/pi", program: "node") == .pi,
                "before it renames itself: its install folder")
        #expect(told("node /usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js", program: "node") == .pi)
        #expect(told("node /usr/lib/node_modules/@mariozechner/pi-coding-agent/dist/cli.js", program: "node") == .pi,
                "its name before Earendil")
        #expect(told("npx -y @earendil-works/pi-coding-agent", program: "npx") == .pi)
        #expect(told("python3 pi.py", program: "python3") == nil, "a script about the number")
        #expect(told("npx pi", program: "npx") == nil, "npm's pi, a package about the number")
        #expect(told("node /x/node_modules/pi/index.js", program: "node") == nil)
        #expect(told("python3 -m pi", program: "python3") == nil)
        #expect(told("python3 /Users/a/Projects/pi/app.py", program: "python3") == nil, "a project folder is not Pi")
        #expect(TerminalAgent.identify(program: "pip", arguments: nil) == nil)
        #expect(TerminalAgent.pi.accent != nil && TerminalAgent.pi.logoSVG != nil)
    }

    /// The owner (2026-12-26): "let's add perplexity to the detectable agents". On his Mac `~/.local/bin/perplexity`
    /// links to a native program in `~/.local/share/perplexity/cli/versions/<version>/`; tmux says `perplexity`.
    @Test("Perplexity by its program; its search tool, and scripts that measure a model's perplexity, are not it")
    @MainActor func perplexity() {
        func told(_ line: String, program: String? = nil) -> TerminalAgent? {
            TerminalAgent.identify(program: program, arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(TerminalAgent.identify(program: "perplexity", arguments: nil) == .perplexity, "as tmux names it")
        #expect(told("perplexity") == .perplexity, "a local terminal")
        #expect(told("/Users/someone/.local/share/perplexity/cli/versions/2026.12.25.1+a0/perplexity computer") == .perplexity)
        #expect(TerminalAgent.identify(program: "pplx", arguments: nil) == nil, "the search API's command, no agent")
        #expect(TerminalAgent.identify(program: "llama-perplexity", arguments: nil) == nil, "llama.cpp's measure")
        #expect(told("python3 perplexity.py --model m", program: "python3") == nil)
        #expect(told("python3 -m perplexity", program: "python3") == nil)
        #expect(told("node /x/node_modules/perplexity/index.js", program: "node") == nil)
        #expect(TerminalAgent.perplexity.accent != nil && TerminalAgent.perplexity.logoSVG != nil)
    }

    /// Hermes Agent, on another machine, went unmarked (the owner, 2026-10-14, with a picture):
    /// a Python agent can be launched by a shell script, as a module, or by a runner.
    @Test("an agent launched as a Python module, by a runner, or by a shell script is told, and inline code never kept")
    func launchers() {
        func told(_ line: String, program: String? = nil) -> TerminalAgent? {
            TerminalAgent.identify(program: program ?? String(line.split(separator: " ")[0]),
                                   arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(told("python3.12 -I -B -m hermes_cli.main --token x") == .hermes)
        #expect(told("bash /home/u/.local/bin/hermes --resume") == .hermes)
        #expect(told("uv run hermes --key s") == .hermes)
        #expect(told("uv tool run --from aider-chat aider") == .aider)
        #expect(told("uvx aider-chat --api-key k") == .aider)
        #expect(told("npx -y @deepseek-ai/dsh@0.1.0 web") == .deepSeekHarness)
        #expect(told("pnpm dlx @kilocode/cli") == .kiloCode)
        #expect(told("node --no-warnings /x/node_modules/openclaw/dist/index.js") == .openClaw)
        #expect(TerminalAgent.identifyingWords("python3 -m hermes_cli.main --token x") == "python3 -m hermes_cli.main")
        #expect(TerminalAgent.identifyingWords("uvx aider-chat --api-key k") == "uvx aider-chat")
        #expect(TerminalAgent.identifyingWords("bash -c 'curl -H \"Authorization: x\" …'") == "bash")
        #expect(TerminalAgent.identifyingWords("python3 -c 'import os'") == "python3")
        #expect(told("bash -c hermes") == nil, "inline code is not a script")
        #expect(TerminalAgent.needsCommandLine("uv") && TerminalAgent.needsCommandLine("bash"))
    }

    /// The owner's machine: tmux said `python3` for Hermes Agent (2026-10-14).
    @Test("an agent's own hidden install folder tells it, whatever its program and script are called")
    func installFolder() {
        func told(_ line: String) -> TerminalAgent? {
            TerminalAgent.identify(program: "python3", arguments: TerminalAgent.identifyingWords(line))
        }
        #expect(told("/home/u/.hermes/hermes-agent/.venv/bin/python3 /home/u/.hermes/hermes-agent/hermes_cli/main.py") == .hermes)
        #expect(told("python3 /home/u/.hermes/hermes-agent/run.py --profile x") == .hermes)
        #expect(told("python3 /Users/a/Projects/hermes/app.py") == nil, "a project folder is not an install")
    }

    @Test("only an interpreter's script is kept from a command line: a program's arguments can hold a secret")
    func identifyingWords() {
        #expect(TerminalAgent.identifyingWords("node /x/codex.js --api-key sk-1") == "node /x/codex.js")
        #expect(TerminalAgent.identifyingWords("mysql -psecret db") == "mysql")
        #expect(TerminalAgent.identifyingWords("   ") == nil)
    }

    #if os(macOS)
    @Test("every logo draws, as a template that takes the colour it is given")
    @MainActor func logos() throws {
        for agent in TerminalAgent.allCases {
            let logo = try #require(agent.logo, "\(agent) did not draw")
            #expect(logo.isTemplate)
            // Its own SVG where Lobe Icons has one; the quiet fallback symbol where it has none.
            #expect(logo.representations.contains { String(describing: type(of: $0)).contains("SVG") } == (agent.logoSVG != nil))
        }
    }

    /// The owner, 2026-10-14: "the logo for codex appears to be incorrect". It was Lobe Icons'
    /// mark, but CoreSVG — what `NSImage` reads SVG with — misread one run of its compact arcs
    /// ("A/a command was given the wrong number of floats") and drew a lump with a bite out of
    /// its side. Each mark must draw the same as its path written out number by number.
    @Test("every logo draws its whole path, as the path written out in full draws")
    @MainActor func logosDrawTheirWholePath() throws {
        let pathData = try Regex(#"d="([^"]*)""#)
        for agent in TerminalAgent.allCases {
            guard let svg = agent.logoSVG else { continue }
            let shipped = try Self.coverage(svg)
            let spaced = try Self.coverage(svg.replacing(pathData) { match in
                "d=\"\(Self.writtenOut(match.output[1].substring.map(String.init) ?? ""))\""
            })
            #expect(shipped.contains { $0 > 128 }, "\(agent) drew nothing")
            let differing = zip(shipped, spaced).filter { abs(Int($0) - Int($1)) > 8 }.count
            #expect(differing == 0, "\(agent): \(differing) of \(shipped.count) pixels differ from its path in full")
        }
    }

    /// The iPhone, iPad and Vision Pro draw the marks from the asset catalog (All Windows,
    /// 2026-10-14); the Mac from `logoSVG`. One drawing: each asset is that SVG, byte for byte,
    /// and each is in the compiled catalog under the name the code asks for.
    @Test("every mark is in the asset catalog, the same SVG the Mac draws")
    @MainActor func marksInTheAssetCatalog() throws {
        let catalog = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/GlassTerminal/Resources/AgentMarks.xcassets")
        for agent in TerminalAgent.allCases {
            guard agent.logoSVG != nil else { continue }
            let file = catalog.appendingPathComponent("\(agent.markName).imageset/\(agent.markName).svg")
            #expect(try String(contentsOf: file, encoding: .utf8) == agent.logoSVG, "\(agent): the asset differs from logoSVG")
            #expect(TerminalAgent.markBundle.image(forResource: agent.markName) != nil, "\(agent): not in the compiled catalog")
        }
    }

    /// The alpha of `svg` drawn 96 points square.
    @MainActor private static func coverage(_ svg: String) throws -> [UInt8] {
        let image = try #require(NSImage(data: Data(svg.utf8)))
        let side = 96
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let bytes = try #require(bitmap.bitmapData)
        return (0..<side * side).map { bytes[$0 * 4 + 3] }
    }

    /// SVG path data with every command written out and every number on its own (SVG 1.1 §8.3.9),
    /// so nothing is left to a reader's handling of `0 01.5` or of a command's repeats.
    private static func writtenOut(_ path: String) -> String {
        let arguments: [Character: Int] = ["m": 2, "l": 2, "h": 1, "v": 1, "c": 6, "s": 4, "q": 4, "t": 2, "a": 7]
        let number = try! Regex(#"^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?"#)
        var tokens: [String] = []
        var rest = Substring(path)
        while let first = rest.first {
            if first == " " || first == "," || first.isNewline { rest = rest.dropFirst(); continue }
            if first.isLetter { tokens.append(String(first)); rest = rest.dropFirst(); continue }
            guard let match = try? number.prefixMatch(in: rest) else { return path }
            tokens.append(String(match.output[0].substring ?? ""))
            rest = rest[match.range.upperBound...]
        }
        var out = "", command: Character = "M", index = 0
        while index < tokens.count {
            if let letter = tokens[index].first, letter.isLetter {
                command = letter
                index += 1
                if letter == "z" || letter == "Z" { out.append(letter); continue }
            }
            guard let count = arguments[Character(command.lowercased())] else { return path }
            var values: [String] = []
            while values.count < count, index < tokens.count {
                if command.lowercased() == "a", values.count == 3 || values.count == 4 {
                    // An arc's flag is one character, and may run into the number after it.
                    values.append(String(tokens[index].prefix(1)))
                    if tokens[index].count > 1 { tokens[index].removeFirst() } else { index += 1 }
                } else {
                    values.append(tokens[index])
                    index += 1
                }
            }
            out += "\(command)" + values.joined(separator: " ")
            if command == "m" { command = "l" } else if command == "M" { command = "L" }
        }
        return out
    }

    @Test("this Mac's process table gives a process's command line")
    func processTable() throws {
        let line = try #require(TerminalProcessTable.commandLine(of: getpid()))
        #expect(line.contains(ProcessInfo.processInfo.arguments[0]))
        #expect(TerminalProcessTable.commandLine(of: 0) == nil)
    }

    @Test("Show All Windows marks a tmux session no window shows with its agent")
    @MainActor func exposeTile() throws {
        let sessions = [TerminalTmux.Session(name: "glass-3", attachedClients: 0, windows: 1, lastActivity: nil, command: "claude"),
                        TerminalTmux.Session(name: "glass-4", attachedClients: 0, windows: 1, lastActivity: nil, command: "zsh")]
        let group = try #require(MacTerminalExposeModel.notInAWindowGroup(sessions))
        #expect(group.tiles.map(\.agent) == [.claudeCode, nil])
    }
    #endif
}
