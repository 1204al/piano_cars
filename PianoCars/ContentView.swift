import CoreAudioKit
import CoreMIDI
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var midi = MIDIKeyboardMonitor()
    @State private var isShowingBluetoothMIDI = false

    var body: some View {
        VStack(spacing: 24) {
            header
            dashboard
            sourceList
            controls
            installInfo
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.07, blue: 0.08),
                    Color(red: 0.10, green: 0.13, blue: 0.15)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .onAppear {
            midi.start()
        }
        .sheet(isPresented: $isShowingBluetoothMIDI, onDismiss: {
            midi.refreshAndConnect()
        }) {
            BluetoothMIDIConnectionView()
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text("Piano Cars")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)

            Text(midi.status)
                .font(.headline)
                .foregroundStyle(midi.isConnected ? .green : .secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var dashboard: some View {
        HStack(spacing: 20) {
            noteDisplay
            RaceTrackView(cars: midi.cars)
        }
        .frame(maxWidth: 880)
    }

    private var noteDisplay: some View {
        VStack(spacing: 16) {
            Text(midi.lastNoteName)
                .font(.system(size: 88, weight: .black, design: .rounded))
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .foregroundStyle(.white)

            Text(midi.lastNoteDetails)
                .font(.title3.monospaced())
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                StatPill(title: "Lane", value: midi.lastLane)
                StatPill(title: "Cars", value: "\(midi.carCount)")
            }
        }
        .padding(24)
        .frame(width: 300)
        .frame(minHeight: 290)
        .background(PanelBackground())
    }

    private var sourceList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connected MIDI Sources")
                .font(.headline)
                .foregroundStyle(.white)

            if midi.sources.isEmpty {
                Text("No MIDI keyboard found. Connect a USB or Bluetooth MIDI keyboard, then tap Refresh.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(midi.sources, id: \.self) { source in
                    HStack {
                        Image(systemName: "pianokeys")
                        Text(source)
                        Spacer()
                    }
                    .font(.body)
                    .foregroundStyle(.white)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 880, alignment: .leading)
        .background(PanelBackground())
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Button {
                midi.refreshAndConnect()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)

            Button {
                midi.clearLastNote()
            } label: {
                Label("Clear", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)

            Button {
                midi.simulateNote()
            } label: {
                Label("Test Drive", systemImage: "car.fill")
            }
            .buttonStyle(.bordered)

            Button {
                isShowingBluetoothMIDI = true
            } label: {
                Label("Bluetooth MIDI", systemImage: "dot.radiowaves.left.and.right")
            }
            .buttonStyle(.bordered)
        }
        .font(.title3)
    }

    private var installInfo: some View {
        Text("Installed: \(AppBuildInfo.installDate)")
            .font(.footnote.monospaced())
            .foregroundStyle(.secondary)
    }
}

private struct PanelBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color(red: 0.11, green: 0.14, blue: 0.16))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

private struct StatPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.bold())
                .foregroundStyle(.secondary)

            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(width: 96, height: 56)
        .background(Color.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct RaceTrackView: View {
    let cars: [PianoCar]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("Live track", systemImage: "flag.checkered")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
            }

            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.07, green: 0.09, blue: 0.09))

                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { lane in
                        LaneView(lane: lane, cars: cars.filter { $0.lane == lane })
                    }
                }
                .padding(.vertical, 10)
            }
            .frame(height: 236)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 290)
        .background(PanelBackground())
    }
}

private struct LaneView: View {
    let lane: Int
    let cars: [PianoCar]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                laneStripe

                ForEach(cars) { car in
                    CarView(car: car)
                        .frame(width: 62, height: 34)
                        .offset(x: carXPosition(car, width: geometry.size.width), y: laneYOffset(for: car))
                }
            }
        }
        .frame(height: 54)
    }

    private var laneStripe: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
            Spacer()
            Rectangle()
                .fill(Color.white.opacity(0.05))
                .frame(height: 1)
        }
        .padding(.horizontal, 8)
    }

    private func carXPosition(_ car: PianoCar, width: CGFloat) -> CGFloat {
        guard width > 70 else {
            return 8
        }

        let normalized = CGFloat((car.note % 24)) / 23.0
        return 8 + normalized * (width - 78)
    }

    private func laneYOffset(for car: PianoCar) -> CGFloat {
        CGFloat((car.note + lane) % 3 - 1) * 4
    }
}

private struct CarView: View {
    let car: PianoCar

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(car.color)
                .frame(width: 52, height: 22)
                .overlay(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(.white.opacity(0.35))
                        .frame(width: 20, height: 9)
                        .padding(.top, 4)
                        .padding(.trailing, 10)
                }

            HStack(spacing: 24) {
                Circle()
                    .fill(.black)
                Circle()
                    .fill(.black)
            }
            .frame(width: 48, height: 8)
            .offset(y: 13)
        }
        .shadow(color: car.color.opacity(0.35), radius: 8, y: 3)
        .transition(.scale.combined(with: .opacity))
    }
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

struct PianoCar: Identifiable {
    let id = UUID()
    let note: Int
    let lane: Int
    let color: Color
}

final class MIDIKeyboardMonitor: ObservableObject {
    @Published var sources: [String] = []
    @Published var status = "Tap Refresh after connecting your MIDI keyboard."
    @Published var lastNoteName = "--"
    @Published var lastNoteDetails = "Waiting for Note On"
    @Published var lastLane = "--"
    @Published var isConnected = false
    @Published var cars: [PianoCar] = []

    var carCount: Int {
        cars.count
    }

    private var client = MIDIClientRef()
    private var inputPort = MIDIPortRef()
    private var connectedSources: Set<MIDIUniqueID> = []
    private var simulatedNoteIndex = 0
    private let simulatedNotes = [48, 52, 55, 59, 60, 64, 67, 71, 72]
    private let laneNames = ["Cruise", "Pulse", "Glide", "Boost"]
    private let carColors = [
        Color(red: 0.96, green: 0.33, blue: 0.25),
        Color(red: 0.20, green: 0.68, blue: 0.96),
        Color(red: 0.98, green: 0.72, blue: 0.25),
        Color(red: 0.35, green: 0.84, blue: 0.54)
    ]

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

    func clearLastNote() {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            lastNoteName = "--"
            lastNoteDetails = "Waiting for Note On"
            lastLane = "--"
            cars.removeAll()
        }
    }

    func simulateNote() {
        let note = simulatedNotes[simulatedNoteIndex % simulatedNotes.count]
        simulatedNoteIndex += 1
        publishNoteOn(note: note, velocity: 96, channel: 1)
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
            let channel = Int(statusByte & 0x0F) + 1

            guard index + 2 < bytes.count else {
                return
            }

            let note = Int(bytes[index + 1])
            let velocity = Int(bytes[index + 2])

            if messageType == 0x90, velocity > 0 {
                publishNoteOn(note: note, velocity: velocity, channel: channel)
            } else if messageType == 0x80 || (messageType == 0x90 && velocity == 0) {
                publishNoteOff(note: note, channel: channel)
            }

            index += 3
        }
    }

    private func publishNoteOn(note: Int, velocity: Int, channel: Int) {
        DispatchQueue.main.async {
            let lane = note % 4
            let car = PianoCar(note: note, lane: lane, color: self.carColors[lane])

            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                self.lastNoteName = Self.noteName(for: note)
                self.lastNoteDetails = "Note \(note) | Velocity \(velocity) | Ch \(channel)"
                self.lastLane = self.laneNames[lane]
                self.status = "Car launched from \(self.laneNames[lane])."
                self.cars.append(car)

                if self.cars.count > 16 {
                    self.cars.removeFirst(self.cars.count - 16)
                }
            }
        }
    }

    private func publishNoteOff(note: Int, channel: Int) {
        DispatchQueue.main.async {
            self.lastNoteDetails = "Released \(Self.noteName(for: note)) | Ch \(channel)"
        }
    }

    private static func noteName(for midiNote: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let name = names[midiNote % 12]
        let octave = midiNote / 12 - 1
        return "\(name)\(octave)"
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
