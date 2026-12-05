// WAV-PRG pour Mac : interface graphique pour prg2wav (WAV-PRG de Fabrizio
// Gennari, GPL). Convertit des programmes .prg en fichiers .wav (ou .tap) à
// jouer dans l'interface cassette d'un Commodore, et peut jouer le WAV
// directement sur la sortie audio du Mac.
// (c) 2026 LABBEJ27 - GPL 2 ou ultérieure, comme WAV-PRG.

import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct Machine: Identifiable, Hashable {
    let id: String
    let label: String
}

let machines = [
    Machine(id: "", label: "Commodore 64 PAL"),
    Machine(id: "c64ntsc", label: "Commodore 64 NTSC"),
    Machine(id: "vicpal", label: "VIC-20 PAL"),
    Machine(id: "vicntsc", label: "VIC-20 NTSC"),
    Machine(id: "c16pal", label: "C16 / Plus/4 PAL"),
    Machine(id: "c16ntsc", label: "C16 / Plus/4 NTSC"),
]

final class Model: ObservableObject {
    @Published var files: [URL] = []
    @Published var turbo = true
    @Published var useName = true
    @Published var volume = 255.0
    @Published var inverted = false
    @Published var machine = machines[0]
    @Published var tap = false
    @Published var log = ""
    @Published var lastOutput: URL?
    @Published var playing = false
    @Published var dropping = false
    private var player: AVAudioPlayer?

    var binDir: URL { Bundle.main.resourceURL!.appendingPathComponent("bin") }

    func add(_ urls: [URL]) {
        for u in urls where u.pathExtension.lowercased() == "prg" && !files.contains(u) {
            files.append(u)
        }
    }

    func convert() {
        guard let first = files.first else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: tap ? "tap" : "wav")!]
        panel.nameFieldStringValue = first.deletingPathExtension().lastPathComponent + (tap ? ".tap" : ".wav")
        panel.directoryURL = first.deletingLastPathComponent()
        guard panel.runModal() == .OK, let out = panel.url else { return }

        var args: [String] = []
        if useName { args.append("--use-filename") }
        if !turbo { args.append("--slow") }
        if !machine.id.isEmpty { args += ["--machine", machine.id] }
        if tap {
            args += ["--tap", out.path]
        } else {
            args += ["--volume", String(Int(volume)), "--wav", out.path]
            if inverted { args.append("--inverted") }
        }
        args += files.map { $0.path }

        let p = Process()
        p.executableURL = binDir.appendingPathComponent("prg2wav")
        p.arguments = args
        p.environment = ["DYLD_LIBRARY_PATH": binDir.path]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        log = "Conversion…\n"
        do {
            try p.run()
            p.waitUntilExit()
            let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            if p.terminationStatus == 0 && FileManager.default.fileExists(atPath: out.path) {
                let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0
                log = text + "\nTerminé : \(out.lastPathComponent) (\(size / 1024) Ko)"
                lastOutput = out
            } else {
                log = text + "\nÉchec de la conversion."
            }
        } catch {
            log = "Impossible de lancer prg2wav : \(error.localizedDescription)"
        }
    }

    func play() {
        guard let url = lastOutput, url.pathExtension.lowercased() == "wav" else { return }
        if playing { stop(); return }
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.volume = 1
            player?.play()
            playing = true
            let duration = player?.duration ?? 0
            log += "\nLecture sur la sortie audio du Mac : \(Int(duration / 60)) min \(Int(duration) % 60) s."
            DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.5) { [weak self] in
                if self?.player?.isPlaying == false { self?.playing = false }
            }
        } catch {
            log += "\nLecture impossible : \(error.localizedDescription)"
        }
    }

    func stop() {
        player?.stop()
        playing = false
    }
}

struct ContentView: View {
    @StateObject private var m = Model()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Programmes à mettre sur cassette").font(.headline)
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(m.dropping ? Color.accentColor : Color.secondary.opacity(0.5),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                if m.files.isEmpty {
                    Text("Déposez ici un ou plusieurs fichiers .prg")
                        .foregroundStyle(.secondary)
                } else {
                    List {
                        ForEach(m.files, id: \.self) { Text($0.lastPathComponent) }
                            .onDelete { m.files.remove(atOffsets: $0) }
                    }
                    .listStyle(.plain)
                    .padding(4)
                }
            }
            .frame(minHeight: 110)
            .onDrop(of: [.fileURL], isTargeted: $m.dropping) { providers in
                for p in providers {
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        if let url { DispatchQueue.main.async { m.add([url]) } }
                    }
                }
                return true
            }
            HStack {
                Button("Ajouter…") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = true
                    panel.allowedContentTypes = [UTType(filenameExtension: "prg") ?? .data]
                    if panel.runModal() == .OK { m.add(panel.urls) }
                }
                Button("Vider la liste") { m.files.removeAll() }.disabled(m.files.isEmpty)
            }

            Form {
                Picker("Machine", selection: $m.machine) {
                    ForEach(machines) { Text($0.label).tag($0) }
                }
                Picker("Chargement", selection: $m.turbo) {
                    Text("Turbo (Turbo Tape 64, rapide)").tag(true)
                    Text("Lent (format du KERNAL)").tag(false)
                }
                Toggle("Afficher le nom du fichier au « FOUND »", isOn: $m.useName)
                Picker("Sortie", selection: $m.tap) {
                    Text("WAV (à jouer)").tag(false)
                    Text("TAP (émulateurs)").tag(true)
                }
                .pickerStyle(.segmented)
                if !m.tap {
                    HStack {
                        Text("Volume")
                        Slider(value: $m.volume, in: 1...255, step: 1)
                        Text("\(Int(m.volume))").monospacedDigit().frame(width: 34, alignment: .trailing)
                    }
                    Toggle("Signal inversé (si le C64 ne trouve rien)", isOn: $m.inverted)
                }
            }

            HStack {
                Button(m.tap ? "Créer le fichier TAP…" : "Créer le fichier WAV…") { m.convert() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(m.files.isEmpty)
                Button(m.playing ? "Arrêter" : "Jouer sur la sortie audio") { m.play() }
                    .disabled(m.lastOutput?.pathExtension.lowercased() != "wav")
            }

            ScrollView {
                Text(m.log.isEmpty ? "Sur le C64 : tapez LOAD puis RETURN, puis lancez la lecture, volume au maximum." : m.log)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(m.log.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(minHeight: 90)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))

            Text("Basé sur WAV-PRG de Fabrizio Gennari (licence GPL).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(minWidth: 480, minHeight: 600)
    }
}

@main
struct WavPrgApp: App {
    var body: some Scene {
        WindowGroup("WAV-PRG") { ContentView() }
            .windowResizability(.contentSize)
    }
}
