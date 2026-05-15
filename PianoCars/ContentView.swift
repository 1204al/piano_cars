import CoreAudioKit
import CoreMIDI
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var midi = MIDIKeyboardMonitor()
    @State private var currentIndex = 0
    @State private var lastPressedPitch: Pitch?
    @State private var wrongPitch: Pitch?
    @State private var isShowingBluetoothMIDI = false

    private let song = HappyBirthdaySong.notes

    private var expectedPitch: Pitch? {
        guard currentIndex < song.count else {
            return nil
        }

        return song[currentIndex].pitch
    }

    private var isComplete: Bool {
        currentIndex >= song.count
    }

    var body: some View {
        VStack(spacing: 22) {
            header

            NoteTimelineView(notes: song, currentIndex: currentIndex)
                .frame(maxWidth: 940)
                .frame(height: 255)

            PianoKeyboardView(
                activePitch: expectedPitch,
                playedPitch: lastPressedPitch,
                wrongPitch: wrongPitch,
                onTap: handleKeyboardTap
            )
            .frame(maxWidth: 940)
            .frame(height: 190)

            controls
            midiStatus
            installInfo
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.10),
                    Color(red: 0.10, green: 0.08, blue: 0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .onAppear {
            midi.start()
        }
        .onChange(of: midi.noteTrigger) { _, _ in
            guard let midiNote = midi.lastMIDINote else {
                return
            }

            handleMIDI(note: midiNote)
        }
        .sheet(isPresented: $isShowingBluetoothMIDI, onDismiss: {
            midi.refreshAndConnect()
        }) {
            BluetoothMIDIConnectionView()
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text("Happy Birthday")
                .font(.system(size: 42, weight: .black, design: .rounded))
                .foregroundStyle(.white)

            Text(isComplete ? "Song complete" : "Next note: \(expectedPitch?.name ?? "--")")
                .font(.title3.bold())
                .foregroundStyle(isComplete ? .green : .orange)
        }
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button {
                advanceWithExpectedPitch()
            } label: {
                Label(isComplete ? "Start Again" : "Move Notes", systemImage: isComplete ? "arrow.counterclockwise" : "arrow.right.circle.fill")
                    .frame(minWidth: 150)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button {
                resetSong()
            } label: {
                Label("Reset", systemImage: "backward.end.fill")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button {
                midi.refreshAndConnect()
            } label: {
                Label("Refresh MIDI", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button {
                isShowingBluetoothMIDI = true
            } label: {
                Label("Bluetooth", systemImage: "dot.radiowaves.left.and.right")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .font(.headline)
    }

    private var midiStatus: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(midi.isConnected ? .green : .gray)
                .frame(width: 9, height: 9)

            Text(midi.status)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.subheadline)
    }

    private var installInfo: some View {
        Text("Installed: \(AppBuildInfo.installDate)")
            .font(.footnote.monospaced())
            .foregroundStyle(.secondary)
    }

    private func advanceWithExpectedPitch() {
        if isComplete {
            resetSong()
            return
        }

        guard let expectedPitch else {
            return
        }

        advance(playedPitch: expectedPitch)
    }

    private func handleKeyboardTap(_ pitch: Pitch) {
        guard !isComplete else {
            resetSong()
            return
        }

        guard pitch == expectedPitch else {
            showWrongPitch(pitch)
            return
        }

        advance(playedPitch: pitch)
    }

    private func handleMIDI(note: Int) {
        guard let pitch = Pitch(midi: note) else {
            return
        }

        handleKeyboardTap(pitch)
    }

    private func advance(playedPitch: Pitch) {
        wrongPitch = nil

        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            lastPressedPitch = playedPitch
            currentIndex += 1
        }
    }

    private func showWrongPitch(_ pitch: Pitch) {
        wrongPitch = pitch

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            if wrongPitch == pitch {
                wrongPitch = nil
            }
        }
    }

    private func resetSong() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            currentIndex = 0
            lastPressedPitch = nil
            wrongPitch = nil
        }
    }
}

private struct NoteTimelineView: View {
    let notes: [SongNote]
    let currentIndex: Int

    private let noteWidth: CGFloat = 78
    private let noteSpacing: CGFloat = 14

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.11, green: 0.10, blue: 0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )

                staffLines

                HStack(spacing: noteSpacing) {
                    ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                        NoteGlyphView(
                            note: note,
                            state: state(for: index)
                        )
                        .frame(width: noteWidth, height: 185)
                    }
                }
                .offset(x: timelineOffset(width: geometry.size.width))

                playhead
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var staffLines: some View {
        VStack(spacing: 18) {
            ForEach(0..<5, id: \.self) { _ in
                Rectangle()
                    .fill(Color.white.opacity(0.16))
                    .frame(height: 1)
            }
        }
        .padding(.horizontal, 24)
    }

    private var playhead: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.orange)
                .frame(width: 6, height: 18)
            Rectangle()
                .fill(Color.orange.opacity(0.72))
                .frame(width: 2)
            Capsule()
                .fill(Color.orange)
                .frame(width: 10, height: 10)
        }
        .padding(.vertical, 28)
        .shadow(color: .orange.opacity(0.6), radius: 10)
    }

    private func state(for index: Int) -> NoteGlyphState {
        if index < currentIndex {
            return .played
        }

        if index == currentIndex {
            return .active
        }

        return .waiting
    }

    private func timelineOffset(width: CGFloat) -> CGFloat {
        let center = width / 2 - noteWidth / 2
        let step = noteWidth + noteSpacing
        return center - CGFloat(currentIndex) * step
    }
}

private enum NoteGlyphState {
    case waiting
    case active
    case played
}

private struct NoteGlyphView: View {
    let note: SongNote
    let state: NoteGlyphState

    var body: some View {
        ZStack {
            noteStem
            noteHead
            noteName
        }
        .opacity(state == .waiting ? 0.58 : 1)
        .scaleEffect(state == .active ? 1.08 : 1)
    }

    private var noteStem: some View {
        Rectangle()
            .fill(color.opacity(state == .waiting ? 0.6 : 1))
            .frame(width: 4, height: stemHeight)
            .offset(x: 17, y: noteY - stemHeight / 2 + 4)
    }

    private var noteHead: some View {
        Ellipse()
            .fill(headFill)
            .overlay(
                Ellipse()
                    .stroke(color, lineWidth: note.duration == .whole ? 5 : 0)
            )
            .frame(width: 42, height: 31)
            .rotationEffect(.degrees(-18))
            .offset(y: noteY)
            .shadow(color: state == .active ? color.opacity(0.75) : .clear, radius: 14)
    }

    private var noteName: some View {
        Text(note.pitch.name)
            .font(.headline.monospaced())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(state == .active ? 0.95 : 0.28))
            .clipShape(Capsule())
            .offset(y: 83)
    }

    private var noteY: CGFloat {
        let highest = 79.0
        let lowest = 67.0
        let normalized = (Double(note.pitch.midi) - lowest) / (highest - lowest)
        return CGFloat(52 - normalized * 94)
    }

    private var stemHeight: CGFloat {
        switch note.duration {
        case .quarter:
            return 70
        case .half:
            return 62
        case .whole:
            return 0
        }
    }

    private var headFill: Color {
        note.duration == .whole ? Color(red: 0.11, green: 0.10, blue: 0.18) : color
    }

    private var color: Color {
        switch state {
        case .waiting:
            return Color.white.opacity(0.55)
        case .active:
            return .orange
        case .played:
            return .green
        }
    }
}

private struct PianoKeyboardView: View {
    let activePitch: Pitch?
    let playedPitch: Pitch?
    let wrongPitch: Pitch?
    let onTap: (Pitch) -> Void

    private let whitePitches: [Pitch] = [
        Pitch("C4", midi: 60),
        Pitch("D4", midi: 62),
        Pitch("E4", midi: 64),
        Pitch("F4", midi: 65),
        Pitch("G4", midi: 67),
        Pitch("A4", midi: 69),
        Pitch("B4", midi: 71),
        Pitch("C5", midi: 72),
        Pitch("D5", midi: 74),
        Pitch("E5", midi: 76),
        Pitch("F5", midi: 77),
        Pitch("G5", midi: 79)
    ]

    private let blackKeys: [BlackKey] = [
        BlackKey(pitch: Pitch("C#4", midi: 61), afterWhiteIndex: 0),
        BlackKey(pitch: Pitch("D#4", midi: 63), afterWhiteIndex: 1),
        BlackKey(pitch: Pitch("F#4", midi: 66), afterWhiteIndex: 3),
        BlackKey(pitch: Pitch("G#4", midi: 68), afterWhiteIndex: 4),
        BlackKey(pitch: Pitch("A#4", midi: 70), afterWhiteIndex: 5),
        BlackKey(pitch: Pitch("C#5", midi: 73), afterWhiteIndex: 7),
        BlackKey(pitch: Pitch("D#5", midi: 75), afterWhiteIndex: 8),
        BlackKey(pitch: Pitch("F#5", midi: 78), afterWhiteIndex: 10)
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whitePitches) { pitch in
                        Button {
                            onTap(pitch)
                        } label: {
                            WhiteKeyView(pitch: pitch, state: keyState(for: pitch))
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }

                ForEach(blackKeys) { key in
                    Button {
                        onTap(key.pitch)
                    } label: {
                        BlackKeyView(pitch: key.pitch, state: keyState(for: key.pitch))
                    }
                    .buttonStyle(.plain)
                    .frame(width: blackKeyWidth(in: geometry.size.width), height: geometry.size.height * 0.62)
                    .offset(x: blackKeyX(key, width: geometry.size.width))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
    }

    private func keyState(for pitch: Pitch) -> PianoKeyState {
        if pitch == wrongPitch {
            return .wrong
        }

        if pitch == playedPitch {
            return .played
        }

        if pitch == activePitch {
            return .next
        }

        return .idle
    }

    private func blackKeyWidth(in width: CGFloat) -> CGFloat {
        width / CGFloat(whitePitches.count) * 0.62
    }

    private func blackKeyX(_ key: BlackKey, width: CGFloat) -> CGFloat {
        let whiteWidth = width / CGFloat(whitePitches.count)
        return (CGFloat(key.afterWhiteIndex) + 1) * whiteWidth - blackKeyWidth(in: width) / 2
    }
}

private enum PianoKeyState {
    case idle
    case next
    case played
    case wrong
}

private struct WhiteKeyView: View {
    let pitch: Pitch
    let state: PianoKeyState

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(fill)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(Color(red: 0.72, green: 0.68, blue: 0.60), lineWidth: 1)
                )
                .shadow(color: glow, radius: state == .idle ? 0 : 12)

            Text(pitch.name)
                .font(.caption.bold())
                .foregroundStyle(.black.opacity(0.42))
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(y: state == .played ? 0.97 : 1, anchor: .top)
        .animation(.spring(response: 0.24, dampingFraction: 0.7), value: state)
    }

    private var fill: Color {
        switch state {
        case .idle:
            return Color(red: 0.96, green: 0.93, blue: 0.87)
        case .next:
            return .orange
        case .played:
            return Color(red: 0.76, green: 0.69, blue: 0.99)
        case .wrong:
            return Color(red: 0.99, green: 0.65, blue: 0.65)
        }
    }

    private var glow: Color {
        switch state {
        case .next:
            return .orange.opacity(0.65)
        case .played:
            return .purple.opacity(0.58)
        case .wrong:
            return .red.opacity(0.55)
        case .idle:
            return .clear
        }
    }
}

private struct BlackKeyView: View {
    let pitch: Pitch
    let state: PianoKeyState

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(fill)
                .shadow(color: glow, radius: state == .idle ? 0 : 14)

            Text(pitch.name)
                .font(.caption2.bold())
                .foregroundStyle(.white.opacity(0.72))
                .padding(.bottom, 9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(y: state == .played ? 0.96 : 1, anchor: .top)
        .animation(.spring(response: 0.24, dampingFraction: 0.7), value: state)
    }

    private var fill: LinearGradient {
        let colors: [Color]

        switch state {
        case .idle:
            colors = [
                Color(red: 0.18, green: 0.18, blue: 0.27),
                Color(red: 0.06, green: 0.06, blue: 0.10)
            ]
        case .next:
            colors = [.orange, Color(red: 0.72, green: 0.31, blue: 0.04)]
        case .played:
            colors = [.purple, Color(red: 0.34, green: 0.13, blue: 0.72)]
        case .wrong:
            colors = [.red, Color(red: 0.50, green: 0.06, blue: 0.06)]
        }

        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private var glow: Color {
        switch state {
        case .next:
            return .orange.opacity(0.75)
        case .played:
            return .purple.opacity(0.7)
        case .wrong:
            return .red.opacity(0.65)
        case .idle:
            return .clear
        }
    }
}

private struct BlackKey: Identifiable {
    let pitch: Pitch
    let afterWhiteIndex: Int

    var id: String {
        pitch.name
    }
}

private struct SongNote: Identifiable {
    let id = UUID()
    let pitch: Pitch
    let duration: NoteDuration
}

private enum NoteDuration {
    case quarter
    case half
    case whole
}

private struct Pitch: Identifiable, Equatable {
    let name: String
    let midi: Int

    var id: String {
        name
    }

    init(_ name: String, midi: Int) {
        self.name = name
        self.midi = midi
    }

    init?(midi: Int) {
        guard (0...127).contains(midi) else {
            return nil
        }

        let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let octave = midi / 12 - 1
        self.name = "\(noteNames[midi % 12])\(octave)"
        self.midi = midi
    }
}

private enum HappyBirthdaySong {
    static let notes: [SongNote] = [
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("A4", midi: 69), duration: .half),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .half),
        SongNote(pitch: Pitch("C5", midi: 72), duration: .half),
        SongNote(pitch: Pitch("B4", midi: 71), duration: .whole),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("A4", midi: 69), duration: .half),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .half),
        SongNote(pitch: Pitch("D5", midi: 74), duration: .half),
        SongNote(pitch: Pitch("C5", midi: 72), duration: .whole),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("G4", midi: 67), duration: .quarter),
        SongNote(pitch: Pitch("G5", midi: 79), duration: .half),
        SongNote(pitch: Pitch("E5", midi: 76), duration: .half),
        SongNote(pitch: Pitch("C5", midi: 72), duration: .quarter),
        SongNote(pitch: Pitch("B4", midi: 71), duration: .quarter),
        SongNote(pitch: Pitch("A4", midi: 69), duration: .half),
        SongNote(pitch: Pitch("A4", midi: 69), duration: .half),
        SongNote(pitch: Pitch("F5", midi: 77), duration: .quarter),
        SongNote(pitch: Pitch("F5", midi: 77), duration: .quarter),
        SongNote(pitch: Pitch("E5", midi: 76), duration: .half),
        SongNote(pitch: Pitch("C5", midi: 72), duration: .half),
        SongNote(pitch: Pitch("D5", midi: 74), duration: .half),
        SongNote(pitch: Pitch("C5", midi: 72), duration: .whole)
    ]
}

enum AppBuildInfo {
    static let installDate = GeneratedBuildInfo.installDate
}

struct BluetoothMIDIConnectionView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = CABTMIDICentralViewController()
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
    }
}

final class MIDIKeyboardMonitor: ObservableObject {
    @Published var sources: [String] = []
    @Published var status = "Tap Refresh after connecting your MIDI keyboard."
    @Published var isConnected = false
    @Published var lastMIDINote: Int?
    @Published var noteTrigger = 0

    private var client = MIDIClientRef()
    private var inputPort = MIDIPortRef()
    private var connectedSources: Set<MIDIUniqueID> = []

    func start() {
        guard client == 0 else {
            refreshAndConnect()
            return
        }

        let owner = Unmanaged.passUnretained(self).toOpaque()

        let clientStatus = MIDIClientCreateWithBlock("PianoCars MIDI Client" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async {
                self?.refreshAndConnect()
            }
        }

        guard clientStatus == noErr else {
            status = "Could not create MIDI client. Error: \(clientStatus)"
            return
        }

        let portStatus = MIDIInputPortCreate(
            client,
            "PianoCars MIDI Input" as CFString,
            midiReadCallback,
            owner,
            &inputPort
        )

        guard portStatus == noErr else {
            status = "Could not create MIDI input port. Error: \(portStatus)"
            return
        }

        refreshAndConnect()
    }

    func refreshAndConnect() {
        let sourceCount = MIDIGetNumberOfSources()
        var newSources: [String] = []

        for index in 0..<sourceCount {
            let endpoint = MIDIGetSource(index)
            newSources.append(Self.name(for: endpoint))
            connect(to: endpoint)
        }

        sources = newSources
        isConnected = sourceCount > 0
        status = sourceCount == 0
            ? "No MIDI keyboard connected."
            : "Listening to \(sourceCount) MIDI source\(sourceCount == 1 ? "" : "s")."
    }

    fileprivate func handle(packetList: UnsafePointer<MIDIPacketList>) {
        var packet = packetList.pointee.packet

        for _ in 0..<packetList.pointee.numPackets {
            parse(bytes: Self.bytes(from: packet))
            packet = MIDIPacketNext(&packet).pointee
        }
    }

    private func connect(to endpoint: MIDIEndpointRef) {
        let uniqueID = Self.uniqueID(for: endpoint)

        guard !connectedSources.contains(uniqueID) else {
            return
        }

        let connectStatus = MIDIPortConnectSource(inputPort, endpoint, nil)

        if connectStatus == noErr {
            connectedSources.insert(uniqueID)
        } else {
            status = "Could not connect MIDI source. Error: \(connectStatus)"
        }
    }

    private func parse(bytes: [UInt8]) {
        var index = 0

        while index < bytes.count {
            let statusByte = bytes[index]

            guard statusByte >= 0x80 else {
                index += 1
                continue
            }

            let messageType = statusByte & 0xF0

            guard index + 2 < bytes.count else {
                return
            }

            let note = Int(bytes[index + 1])
            let velocity = Int(bytes[index + 2])

            if messageType == 0x90, velocity > 0 {
                publishNoteOn(note: note)
            }

            index += 3
        }
    }

    private func publishNoteOn(note: Int) {
        DispatchQueue.main.async {
            self.lastMIDINote = note
            self.noteTrigger += 1
        }
    }

    private static func name(for endpoint: MIDIEndpointRef) -> String {
        var property: Unmanaged<CFString>?
        let status = MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &property)

        if status == noErr, let value = property?.takeRetainedValue() {
            return value as String
        }

        return "MIDI Source \(endpoint)"
    }

    private static func uniqueID(for endpoint: MIDIEndpointRef) -> MIDIUniqueID {
        var uniqueID = MIDIUniqueID()
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uniqueID)
        return uniqueID
    }

    private static func bytes(from packet: MIDIPacket) -> [UInt8] {
        var packet = packet

        return withUnsafePointer(to: &packet.data) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: Int(packet.length)) { bytes in
                Array(UnsafeBufferPointer(start: bytes, count: Int(packet.length)))
            }
        }
    }
}

private let midiReadCallback: MIDIReadProc = { packetList, readProcRefCon, _ in
    guard let readProcRefCon else {
        return
    }

    let monitor = Unmanaged<MIDIKeyboardMonitor>
        .fromOpaque(readProcRefCon)
        .takeUnretainedValue()

    monitor.handle(packetList: packetList)
}

#Preview {
    ContentView()
}
