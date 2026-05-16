import CoreAudioKit
import CoreMIDI
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var midi = MIDIKeyboardMonitor()
    @State private var currentIndex = Self.initialCurrentIndex()
    @State private var lastPressedPitch: Pitch?
    @State private var wrongPitch: Pitch?
    @State private var isShowingBluetoothMIDI = false
    @State private var drivingCars: [CarFlight] = []
    @State private var lessonRunID = UUID()
    @State private var isDarkMode = Self.initialDarkMode()
    @State private var isSingleKeyModeEnabled = true
    @State private var pendingAttemptPitches: [Pitch] = []
    @State private var pendingAttemptID: UUID?

    private let song = HappyBirthdaySong.notes
    private let singleKeyAttemptWindow = 0.11

    private static func initialCurrentIndex() -> Int {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments

        guard
            let progressArgumentIndex = arguments.firstIndex(of: "-pianocarsDemoProgress"),
            arguments.indices.contains(progressArgumentIndex + 1),
            let progress = Int(arguments[progressArgumentIndex + 1])
        else {
            return 0
        }

        return max(0, min(progress, HappyBirthdaySong.notes.count))
        #else
        return 0
        #endif
    }

    private static func initialDarkMode() -> Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments

        guard
            let themeArgumentIndex = arguments.firstIndex(of: "-pianocarsDemoTheme"),
            arguments.indices.contains(themeArgumentIndex + 1)
        else {
            return true
        }

        return arguments[themeArgumentIndex + 1].lowercased() != "light"
        #else
        return true
        #endif
    }

    private var expectedPitch: Pitch? {
        guard currentIndex < song.count else {
            return nil
        }

        return song[currentIndex].pitch
    }

    private var isComplete: Bool {
        currentIndex >= song.count
    }

    private var completedParkedNoteIndices: [Int] {
        let drivingNoteIndices = Set(drivingCars.map(\.noteIndex))

        return song.indices.filter { noteIndex in
            noteIndex < currentIndex && !drivingNoteIndices.contains(noteIndex)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let isLandscape = geometry.size.width > geometry.size.height
            let outerPadding = isLandscape ? 18.0 : 30.0
            let verticalPadding = isLandscape ? 14.0 : 24.0
            let keyboardHeight = isLandscape ? 148.0 : 165.0
            let availableHeight = max(
                1.0,
                geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom - (verticalPadding * 2)
            )
            let lessonFrameHeight = availableHeight
            let pianoDockHeight = keyboardHeight + 36.0
            let scoreHeight = max(260.0, lessonFrameHeight - 48 - 42 - pianoDockHeight)

            lessonFrame(scoreHeight: scoreHeight, keyboardHeight: keyboardHeight)
                .frame(height: lessonFrameHeight)
            .padding(.horizontal, outerPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(
                    colors: appBackgroundColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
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

    private func lessonFrame(scoreHeight: CGFloat, keyboardHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            titleBar
            lessonPrompt

            NotebookScoreView(notes: song, currentIndex: currentIndex, isDarkMode: isDarkMode)
                .frame(maxWidth: .infinity)
                .frame(height: scoreHeight)

            pianoDock(keyboardHeight: keyboardHeight)
        }
        .overlay(alignment: .topLeading) {
            ForEach(completedParkedNoteIndices, id: \.self) { noteIndex in
                ParkedCarView(
                    pitch: song[noteIndex].pitch,
                    noteIndex: noteIndex,
                    notes: song,
                    scoreHeight: scoreHeight
                )
                .allowsHitTesting(false)
                .zIndex(30)
            }

            ForEach(drivingCars) { carFlight in
                FlyingCarView(
                    flight: carFlight,
                    notes: song,
                    scoreHeight: scoreHeight,
                    keyboardHeight: keyboardHeight
                )
                .id(carFlight.id)
                .allowsHitTesting(false)
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: 1180)
        .background(frameBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(frameStroke, lineWidth: 1.4)
        )
        .shadow(color: .black.opacity(isDarkMode ? 0.42 : 0.22), radius: 22, y: 12)
    }

    private var titleBar: some View {
        HStack(spacing: 16) {
            Text("Happy Birthday to You")
                .font(.headline.weight(.heavy))
                .foregroundStyle(titleForeground)

            Spacer()

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    isDarkMode.toggle()
                }
            } label: {
                Label(isDarkMode ? "Dark" : "Light", systemImage: isDarkMode ? "moon.fill" : "sun.max.fill")
            }
            .buttonStyle(ChromePillButtonStyle(tint: themeButtonTint))

            Button {
                cancelPendingAttempt()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    isSingleKeyModeEnabled.toggle()
                }
            } label: {
                Label("One Key", systemImage: isSingleKeyModeEnabled ? "checkmark.shield.fill" : "shield.slash.fill")
            }
            .buttonStyle(ChromePillButtonStyle(tint: singleKeyButtonTint))

            Button {
                advanceWithExpectedPitch()
            } label: {
                Label(isComplete ? "Start Again" : "Move Notes", systemImage: isComplete ? "arrow.counterclockwise" : "arrow.right.circle.fill")
            }
            .buttonStyle(ChromePillButtonStyle(tint: Color(red: 0.96, green: 0.53, blue: 0.16)))

            Button {
                resetSong()
            } label: {
                Image(systemName: "backward.end.fill")
            }
            .buttonStyle(ChromeIconButtonStyle())

            PianoConnectionMenu(
                status: midi.status,
                isConnected: midi.isConnected,
                sources: midi.sources,
                onReconnect: midi.refreshAndConnect,
                onBluetooth: {
                    isShowingBluetoothMIDI = true
                }
            )
        }
        .padding(.horizontal, 18)
        .frame(height: 48)
        .background(titleBackground)
    }

    private var lessonPrompt: some View {
        HStack(spacing: 12) {
            Text(isComplete ? "Song complete" : "Find this note")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(promptPrimary)

            Text(expectedPitch?.shortName ?? "--")
                .font(.headline.monospaced().weight(.black))
                .foregroundStyle(expectedPitch?.stickerTextColor ?? .white)
                .frame(width: 38, height: 28)
                .background(isComplete ? Color.green : expectedPitch?.stickerColor ?? .blue)
                .clipShape(Capsule())

            Text(isComplete ? "Press Start Again" : "Finger 5    Play the glowing key")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(promptSecondary)

            Spacer()
        }
        .padding(.horizontal, 20)
        .frame(height: 42)
        .background(promptBackground)
    }

    private func pianoDock(keyboardHeight: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text("PIANO")
                .font(.caption2.weight(.black))
                .tracking(1.2)
                .foregroundStyle(pianoLabelColor)

            PianoKeyboardView(
                activePitch: expectedPitch,
                playedPitch: lastPressedPitch,
                wrongPitch: wrongPitch,
                onTap: handleKeyboardTap
            )
            .frame(height: keyboardHeight)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(pianoDockBackground)
    }

    private var appBackgroundColors: [Color] {
        if isDarkMode {
            return [
                Color(red: 0.08, green: 0.08, blue: 0.08),
                Color(red: 0.16, green: 0.15, blue: 0.13)
            ]
        }

        return [
            Color(red: 0.82, green: 0.82, blue: 0.76),
            Color(red: 0.66, green: 0.65, blue: 0.58)
        ]
    }

    private var frameBackground: Color {
        isDarkMode ? Color(red: 0.10, green: 0.13, blue: 0.11) : Color(red: 0.95, green: 0.95, blue: 0.89)
    }

    private var frameStroke: Color {
        isDarkMode ? Color(red: 0.20, green: 0.42, blue: 0.72).opacity(0.62) : Color(red: 0.40, green: 0.43, blue: 0.39).opacity(0.44)
    }

    private var titleBackground: Color {
        isDarkMode ? Color(red: 0.17, green: 0.19, blue: 0.20) : Color(red: 0.93, green: 0.92, blue: 0.84)
    }

    private var titleForeground: Color {
        isDarkMode ? .white : Color(red: 0.18, green: 0.19, blue: 0.17)
    }

    private var promptBackground: Color {
        isDarkMode ? Color(red: 0.12, green: 0.15, blue: 0.13) : Color(red: 0.98, green: 0.96, blue: 0.90)
    }

    private var promptPrimary: Color {
        isDarkMode ? Color.white.opacity(0.62) : Color(red: 0.46, green: 0.43, blue: 0.50)
    }

    private var promptSecondary: Color {
        isDarkMode ? Color.white.opacity(0.54) : Color(red: 0.55, green: 0.52, blue: 0.58)
    }

    private var pianoDockBackground: Color {
        isDarkMode ? Color(red: 0.12, green: 0.12, blue: 0.12) : Color(red: 0.16, green: 0.16, blue: 0.14)
    }

    private var pianoLabelColor: Color {
        isDarkMode ? Color(red: 0.58, green: 0.55, blue: 0.48) : Color(red: 0.74, green: 0.71, blue: 0.62)
    }

    private var themeButtonTint: Color {
        isDarkMode ? Color(red: 0.32, green: 0.35, blue: 0.40) : Color(red: 0.82, green: 0.62, blue: 0.24)
    }

    private var singleKeyButtonTint: Color {
        isSingleKeyModeEnabled
            ? Color(red: 0.25, green: 0.58, blue: 0.36)
            : Color(red: 0.42, green: 0.42, blue: 0.46)
    }

    private func advanceWithExpectedPitch() {
        if isComplete {
            resetSong()
            return
        }

        guard let expectedPitch else {
            return
        }

        cancelPendingAttempt()
        advance(playedPitch: expectedPitch)
    }

    private func handleKeyboardTap(_ pitch: Pitch) {
        guard !isComplete else {
            resetSong()
            return
        }

        guard isSingleKeyModeEnabled else {
            resolveSinglePitchAttempt(pitch)
            return
        }

        queueSingleKeyAttempt(pitch)
    }

    private func queueSingleKeyAttempt(_ pitch: Pitch) {
        if !pendingAttemptPitches.contains(pitch) {
            pendingAttemptPitches.append(pitch)
        }

        guard pendingAttemptID == nil else {
            return
        }

        let attemptID = UUID()
        pendingAttemptID = attemptID

        DispatchQueue.main.asyncAfter(deadline: .now() + singleKeyAttemptWindow) {
            finalizeSingleKeyAttempt(attemptID)
        }
    }

    private func finalizeSingleKeyAttempt(_ attemptID: UUID) {
        guard pendingAttemptID == attemptID else {
            return
        }

        let pitches = pendingAttemptPitches
        cancelPendingAttempt()

        guard pitches.count == 1, let pitch = pitches.first else {
            showGroupedPitchAttempt(pitches)
            return
        }

        resolveSinglePitchAttempt(pitch)
    }

    private func resolveSinglePitchAttempt(_ pitch: Pitch) {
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
        let departingIndex = currentIndex
        wrongPitch = nil
        launchCar(pitch: playedPitch, noteIndex: departingIndex)

        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            lastPressedPitch = playedPitch
            currentIndex += 1
        }
    }

    private func launchCar(pitch: Pitch, noteIndex: Int) {
        let flight = CarFlight(pitch: pitch, noteIndex: noteIndex)
        let runID = lessonRunID
        drivingCars.append(flight)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            guard lessonRunID == runID else {
                return
            }

            withAnimation(.easeOut(duration: 0.08)) {
                drivingCars.removeAll { $0.id == flight.id }
            }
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

    private func showGroupedPitchAttempt(_ pitches: [Pitch]) {
        let expected = expectedPitch
        let rejectedPitch = pitches.first { pitch in
            guard let expected else {
                return true
            }

            return pitch != expected
        } ?? pitches.first ?? expected

        wrongPitch = rejectedPitch

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            if wrongPitch == rejectedPitch {
                wrongPitch = nil
            }
        }
    }

    private func cancelPendingAttempt() {
        pendingAttemptID = nil
        pendingAttemptPitches = []
    }

    private func resetSong() {
        cancelPendingAttempt()

        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            currentIndex = 0
            lastPressedPitch = nil
            wrongPitch = nil
            drivingCars = []
            lessonRunID = UUID()
        }
    }
}

private struct ChromePillButtonStyle: ButtonStyle {
    let tint: Color
    var foreground: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.black))
            .lineLimit(1)
            .minimumScaleFactor(0.74)
            .foregroundStyle(foreground)
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.98), tint.opacity(0.72)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: tint.opacity(configuration.isPressed ? 0.18 : 0.34), radius: 8, y: 3)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private struct ChromeIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.black))
            .foregroundStyle(.white)
            .frame(width: 40, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.22),
                                Color.white.opacity(0.11)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.16), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private struct CarFlight: Identifiable, Equatable {
    let id = UUID()
    let pitch: Pitch
    let noteIndex: Int
}

private struct ParkedCarView: View {
    let pitch: Pitch
    let noteIndex: Int
    let notes: [SongNote]
    let scoreHeight: CGFloat

    private let titleHeight = 48.0
    private let promptHeight = 42.0
    private let scoreRows = 4
    private let rowStarts = [0, 6, 12, 20]
    private let rowLengths = [6, 6, 8, 6]

    var body: some View {
        GeometryReader { geometry in
            let finish = targetPoint(width: geometry.size.width)
            let size = max(104.0, min(166.0, geometry.size.width / 7.30))

            Image(pitch.carAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.24), radius: 7, y: 4)
                .position(finish)
        }
    }

    private func targetPoint(width: CGFloat) -> CGPoint {
        let row = rowIndex(for: noteIndex)
        let localIndex = max(0, noteIndex - rowStarts[row])
        let notesInRow = rowLengths[row]
        let rowHeight = scoreHeight / CGFloat(scoreRows)
        let scale = noteScale(width: width, rowHeight: rowHeight)
        let staffTop = rowHeight * 0.33
        let usableWidth = width - 160
        let step = usableWidth / CGFloat(max(notesInRow - 1, 1))
        let slotX = 88 + CGFloat(localIndex) * step
        let note = notes.indices.contains(noteIndex) ? notes[noteIndex] : nil
        let noteYOffset = note.map { noteY($0, scale: scale) } ?? 0
        let x = slotX + 17 * scale
        let y = titleHeight + promptHeight + CGFloat(row) * rowHeight + staffTop + noteYOffset - 10 * scale

        return CGPoint(x: x, y: y)
    }

    private func rowIndex(for noteIndex: Int) -> Int {
        for row in rowStarts.indices.reversed() where noteIndex >= rowStarts[row] {
            return row
        }

        return 0
    }

    private func noteScale(width: CGFloat, rowHeight: CGFloat) -> CGFloat {
        min(1.34, max(1.08, min(width / 930, rowHeight / 105)))
    }

    private func noteY(_ note: SongNote, scale: CGFloat) -> CGFloat {
        let highest = 79.0
        let lowest = 67.0
        let normalized = (Double(note.pitch.midi) - lowest) / (highest - lowest)
        return CGFloat(33 - normalized * 66) * scale
    }
}

private struct FlyingCarView: View {
    let flight: CarFlight
    let notes: [SongNote]
    let scoreHeight: CGFloat
    let keyboardHeight: CGFloat

    @State private var travel = 0.0
    @State private var smoke = true

    private let titleHeight = 48.0
    private let promptHeight = 42.0
    private let pianoHorizontalPadding = 14.0
    private let pianoTopPadding = 8.0
    private let pianoLabelHeight = 10.0
    private let pianoLabelSpacing = 6.0
    private let scoreRows = 4
    private let rowStarts = [0, 6, 12, 20]
    private let rowLengths = [6, 6, 8, 6]
    private let whitePitches = ["C4", "D4", "E4", "F4", "G4", "A4", "B4", "C5", "D5", "E5", "F5", "G5"]

    var body: some View {
        GeometryReader { geometry in
            let start = startPoint(width: geometry.size.width)
            let finish = targetPoint(width: geometry.size.width)
            let size = max(126.0, min(203.0, geometry.size.width / 5.99))
            let carPosition = interpolatedPoint(from: start, to: finish, progress: CGFloat(travel))

            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Color.white.opacity(smoke ? 0.52 : 0.0))
                        .frame(width: size * (0.18 + CGFloat(index) * 0.08))
                        .position(
                            x: start.x - CGFloat(index + 1) * 17,
                            y: start.y + CGFloat(index - 1) * 7
                        )
                }

                Image(flight.pitch.carAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.34), radius: 10, y: 6)
                    .position(carPosition)
                    .scaleEffect(travel >= 0.98 ? 0.82 : 1.0)
            }
            .onAppear {
                travel = 0
                smoke = true

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    withAnimation(.linear(duration: 0.34)) {
                        travel = 1
                    }

                    withAnimation(.easeOut(duration: 0.22)) {
                        smoke = false
                    }
                }
            }
        }
    }

    private func targetPoint(width: CGFloat) -> CGPoint {
        let row = rowIndex(for: flight.noteIndex)
        let localIndex = max(0, flight.noteIndex - rowStarts[row])
        let notesInRow = rowLengths[row]
        let rowHeight = scoreHeight / CGFloat(scoreRows)
        let scale = noteScale(width: width, rowHeight: rowHeight)
        let staffTop = rowHeight * 0.33
        let usableWidth = width - 160
        let step = usableWidth / CGFloat(max(notesInRow - 1, 1))
        let slotX = 88 + CGFloat(localIndex) * step
        let note = notes.indices.contains(flight.noteIndex) ? notes[flight.noteIndex] : nil
        let noteYOffset = note.map { noteY($0, scale: scale) } ?? 0
        let x = slotX + 17 * scale
        let y = titleHeight + promptHeight + CGFloat(row) * rowHeight + staffTop + noteYOffset - 10 * scale

        return CGPoint(x: x, y: y)
    }

    private func startPoint(width: CGFloat) -> CGPoint {
        let keyIndex = whitePitches.firstIndex(of: flight.pitch.name) ?? 0
        let keyboardWidth = max(1, width - pianoHorizontalPadding * 2)
        let whiteWidth = keyboardWidth / CGFloat(whitePitches.count)
        let x = pianoHorizontalPadding + CGFloat(keyIndex) * whiteWidth + whiteWidth / 2
        let keyboardTop = titleHeight + promptHeight + scoreHeight + pianoTopPadding + pianoLabelHeight + pianoLabelSpacing
        let y = keyboardTop - 13

        return CGPoint(x: x, y: y)
    }

    private func interpolatedPoint(from start: CGPoint, to finish: CGPoint, progress: CGFloat) -> CGPoint {
        let control = CGPoint(x: start.x, y: (start.y + finish.y) * 0.5)
        let inverse = 1 - progress
        let x = inverse * inverse * start.x + 2 * inverse * progress * control.x + progress * progress * finish.x
        let y = inverse * inverse * start.y + 2 * inverse * progress * control.y + progress * progress * finish.y

        return CGPoint(x: x, y: y)
    }

    private func rowIndex(for noteIndex: Int) -> Int {
        for row in rowStarts.indices.reversed() where noteIndex >= rowStarts[row] {
            return row
        }

        return 0
    }

    private func noteScale(width: CGFloat, rowHeight: CGFloat) -> CGFloat {
        min(1.34, max(1.08, min(width / 930, rowHeight / 105)))
    }

    private func noteY(_ note: SongNote, scale: CGFloat) -> CGFloat {
        let highest = 79.0
        let lowest = 67.0
        let normalized = (Double(note.pitch.midi) - lowest) / (highest - lowest)
        return CGFloat(33 - normalized * 66) * scale
    }
}

private struct PianoConnectionMenu: View {
    let status: String
    let isConnected: Bool
    let sources: [String]
    let onReconnect: () -> Void
    let onBluetooth: () -> Void

    var body: some View {
        Menu {
            Button {
                onReconnect()
            } label: {
                Label("Refresh MIDI", systemImage: "arrow.clockwise")
            }

            Button {
                onBluetooth()
            } label: {
                Label("Bluetooth", systemImage: "dot.radiowaves.left.and.right")
            }

            Section("Status") {
                Label(status, systemImage: isConnected ? "checkmark.circle.fill" : "circle")
            }

            Section("Sources") {
                if sources.isEmpty {
                    Text("No piano connected")
                } else {
                    ForEach(sources, id: \.self) { source in
                        Label(source, systemImage: "pianokeys")
                    }
                }
            }
        } label: {
            let tint = isConnected ? Color(red: 0.36, green: 0.78, blue: 0.30) : Color(red: 0.34, green: 0.35, blue: 0.39)

            HStack(spacing: 7) {
                Circle()
                    .fill(isConnected ? Color.white.opacity(0.95) : Color.white.opacity(0.42))
                    .frame(width: 8, height: 8)

                Text(isConnected ? "Piano Connected" : "Connect Piano")
                    .font(.subheadline.weight(.black))
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)

                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.heavy))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.98), tint.opacity(0.74)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: tint.opacity(0.32), radius: 8, y: 3)
            .accessibilityLabel(status)
        }
    }
}

private struct NotebookScoreView: View {
    let notes: [SongNote]
    let currentIndex: Int
    let isDarkMode: Bool

    private let rows = 4

    var body: some View {
        GeometryReader { geometry in
            let groupedNotes = chunkedNotes()
            let rowHeight = geometry.size.height / CGFloat(rows)
            let noteScale = min(
                1.34,
                max(1.08, min(geometry.size.width / 930, rowHeight / 105))
            )

            ZStack(alignment: .topLeading) {
                paperBackground

                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { row in
                        ScoreStaffRowView(
                            notes: groupedNotes.indices.contains(row) ? groupedNotes[row] : [],
                            globalStartIndex: startIndex(for: row),
                            currentIndex: currentIndex,
                            scale: noteScale,
                            isDarkMode: isDarkMode
                        )
                        .frame(height: rowHeight)
                    }
                }
            }
        }
    }

    private var paperBackground: some View {
        scoreBackground
            .overlay(
                VStack(spacing: 30) {
                    ForEach(0..<14, id: \.self) { _ in
                        Rectangle()
                            .fill(pageRuleColor)
                            .frame(height: 1)
                    }
                }
            )
    }

    private var scoreBackground: Color {
        isDarkMode ? Color(red: 0.10, green: 0.13, blue: 0.10) : Color(red: 0.95, green: 0.95, blue: 0.89)
    }

    private var pageRuleColor: Color {
        isDarkMode ? Color(red: 0.34, green: 0.42, blue: 0.35).opacity(0.16) : Color(red: 0.76, green: 0.78, blue: 0.72).opacity(0.24)
    }

    private func chunkedNotes() -> [[SongNote]] {
        let rowLengths = [6, 6, 8, 6]
        var cursor = 0

        return rowLengths.map { length in
            let end = min(cursor + length, notes.count)
            defer { cursor = end }
            return Array(notes[cursor..<end])
        }
    }

    private func startIndex(for row: Int) -> Int {
        [0, 6, 12, 20][row]
    }
}

private struct ScoreStaffRowView: View {
    let notes: [SongNote]
    let globalStartIndex: Int
    let currentIndex: Int
    let scale: CGFloat
    let isDarkMode: Bool

    var body: some View {
        GeometryReader { geometry in
            let staffTop = geometry.size.height * 0.33
            let noteSlots = noteSlots(width: geometry.size.width)

            ZStack(alignment: .topLeading) {
                StaffLinesView(scale: scale, isDarkMode: isDarkMode)
                    .frame(height: 68 * scale)
                    .offset(x: 70, y: staffTop)
                    .frame(width: geometry.size.width - 104, alignment: .leading)

                TrebleClefView(scale: scale, isDarkMode: isDarkMode)
                    .frame(width: 46 * scale, height: 90 * scale)
                    .offset(x: 22, y: staffTop - 15 * scale)

                ForEach(Array(notes.enumerated()), id: \.element.id) { localIndex, note in
                    let globalIndex = globalStartIndex + localIndex

                    ScoreNoteGlyphView(note: note, state: state(for: globalIndex), scale: scale, isDarkMode: isDarkMode)
                        .frame(width: 52 * scale, height: 104 * scale)
                        .offset(x: noteSlots[localIndex], y: staffTop + noteY(note) - 27 * scale)
                        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: currentIndex)
                }
            }
        }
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

    private func noteSlots(width: CGFloat) -> [CGFloat] {
        guard !notes.isEmpty else {
            return []
        }

        let usableWidth = width - 160
        let step = usableWidth / CGFloat(max(notes.count - 1, 1))

        return notes.indices.map { index in
            88 + CGFloat(index) * step
        }
    }

    private func noteY(_ note: SongNote) -> CGFloat {
        let highest = 79.0
        let lowest = 67.0
        let normalized = (Double(note.pitch.midi) - lowest) / (highest - lowest)
        return CGFloat(33 - normalized * 66) * scale
    }
}

private struct StaffLinesView: View {
    let scale: CGFloat
    let isDarkMode: Bool

    var body: some View {
        VStack(spacing: 11 * scale) {
            ForEach(0..<5, id: \.self) { _ in
                Rectangle()
                    .fill(isDarkMode ? Color.white.opacity(0.58) : Color(red: 0.46, green: 0.52, blue: 0.49).opacity(0.60))
                    .frame(height: 1.25)
            }
        }
    }
}

private struct TrebleClefView: View {
    let scale: CGFloat
    let isDarkMode: Bool

    var body: some View {
        Text("𝄞")
            .font(.system(size: 72 * scale, weight: .regular, design: .serif))
            .foregroundStyle(isDarkMode ? Color(red: 0.75, green: 0.69, blue: 0.92).opacity(0.92) : Color(red: 0.55, green: 0.47, blue: 0.67).opacity(0.72))
    }
}

private struct ScoreNoteGlyphView: View {
    let note: SongNote
    let state: NoteGlyphState
    let scale: CGFloat
    let isDarkMode: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if note.duration != .whole {
                Rectangle()
                    .fill(noteInk.opacity(state == .waiting ? 0.74 : 0.96))
                    .frame(width: 2.8 * scale, height: stemHeight)
                    .offset(x: 32 * scale, y: -stemHeight + 22 * scale)
            }

            Ellipse()
                .fill(headFill)
                .overlay(
                    Ellipse()
                        .stroke(noteInk.opacity(0.98), lineWidth: note.duration == .whole ? 4.4 * scale : 0)
                )
                .overlay(
                    Ellipse()
                        .stroke(activeContrastStroke, lineWidth: state == .active ? 2.2 * scale : 0)
                )
                .frame(width: 33 * scale, height: 21 * scale)
                .rotationEffect(.degrees(-16))
                .shadow(color: state == .active ? noteInk.opacity(0.42) : .clear, radius: 8)

            Text(note.pitch.shortName)
                .font(.system(size: 14 * scale, weight: .black))
                .foregroundStyle(noteInk.opacity(state == .waiting ? 0.74 : 1))
                .frame(width: 42 * scale)
                .offset(x: -5 * scale, y: 35 * scale)
        }
        .scaleEffect(state == .active ? 1.04 : 1)
        .opacity(state == .waiting ? 0.78 : 1)
    }

    private var stemHeight: CGFloat {
        switch note.duration {
        case .quarter:
            return 58 * scale
        case .half:
            return 52 * scale
        case .whole:
            return 0
        }
    }

    private var headFill: Color {
        note.duration == .whole ? scoreBackground : noteInk
    }

    private var noteInk: Color {
        switch state {
        case .active:
            return note.pitch.stickerColor
        case .played:
            return isDarkMode ? Color(red: 0.34, green: 0.28, blue: 0.52) : Color(red: 0.21, green: 0.25, blue: 0.24)
        case .waiting:
            return isDarkMode ? Color(red: 0.36, green: 0.31, blue: 0.54) : Color(red: 0.45, green: 0.49, blue: 0.47)
        }
    }

    private var activeContrastStroke: Color {
        guard state == .active else {
            return .clear
        }

        return isDarkMode ? Color.white.opacity(0.62) : Color.black.opacity(0.18)
    }

    private var scoreBackground: Color {
        isDarkMode ? Color(red: 0.10, green: 0.13, blue: 0.10) : Color(red: 0.95, green: 0.95, blue: 0.89)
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

        if pitch == activePitch {
            return .next
        }

        if pitch == playedPitch {
            return .played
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
                        .stroke(borderColor, lineWidth: state == .next ? 3 : 1)
                )
                .shadow(color: glow, radius: state == .idle ? 0 : 12)

            Text(pitch.name)
                .font(.caption.bold())
                .foregroundStyle(textColor)
            .padding(.bottom, 11)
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
            return pitch.stickerColor
        case .played:
            return Color(red: 0.96, green: 0.93, blue: 0.87)
        case .wrong:
            return Color(red: 0.99, green: 0.65, blue: 0.65)
        }
    }

    private var glow: Color {
        switch state {
        case .next:
            return pitch.stickerColor.opacity(0.72)
        case .played:
            return .clear
        case .wrong:
            return .red.opacity(0.55)
        case .idle:
            return .clear
        }
    }

    private var borderColor: Color {
        state == .next ? pitch.stickerColor : Color(red: 0.72, green: 0.68, blue: 0.60)
    }

    private var textColor: Color {
        switch state {
        case .next:
            return pitch.stickerTextColor
        case .wrong:
            return Color(red: 0.30, green: 0.04, blue: 0.04)
        case .idle, .played:
            return .black.opacity(0.46)
        }
    }
}

private struct BlackKeyView: View {
    let pitch: Pitch
    let state: PianoKeyState

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(fill)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.white.opacity(0.16))
                        .frame(height: 6)
                        .padding(.horizontal, 2)
                        .padding(.top, 2)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                )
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
                Color(red: 0.05, green: 0.05, blue: 0.05),
                Color(red: 0.01, green: 0.01, blue: 0.01),
                Color(red: 0.08, green: 0.08, blue: 0.08)
            ]
        case .next:
            colors = [pitch.stickerColor, pitch.stickerColor.opacity(0.72)]
        case .played:
            colors = [
                Color(red: 0.05, green: 0.05, blue: 0.05),
                Color(red: 0.01, green: 0.01, blue: 0.01),
                Color(red: 0.08, green: 0.08, blue: 0.08)
            ]
        case .wrong:
            colors = [.red, Color(red: 0.50, green: 0.06, blue: 0.06)]
        }

        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private var glow: Color {
        switch state {
        case .next:
            return pitch.stickerColor.opacity(0.75)
        case .played:
            return .clear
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

    var shortName: String {
        name.replacingOccurrences(of: "4", with: "")
            .replacingOccurrences(of: "5", with: "")
    }

    var stickerColor: Color {
        if name == "G5" {
            return Color(red: 0.70, green: 0.68, blue: 0.29)
        }

        switch shortName {
        case "C":
            return Color(red: 0.97, green: 0.86, blue: 0.15)
        case "D":
            return Color(red: 0.77, green: 0.82, blue: 0.90)
        case "E":
            return Color(red: 0.83, green: 0.85, blue: 0.73)
        case "F":
            return Color(red: 0.93, green: 0.78, blue: 0.74)
        case "G":
            return Color(red: 0.87, green: 0.32, blue: 0.26)
        case "A":
            return Color(red: 0.26, green: 0.63, blue: 0.49)
        case "B":
            return Color(red: 0.25, green: 0.24, blue: 0.24)
        default:
            return Color(red: 0.16, green: 0.16, blue: 0.16)
        }
    }

    var stickerTextColor: Color {
        switch shortName {
        case "B":
            return .white
        default:
            return .black.opacity(0.82)
        }
    }

    var carAssetName: String {
        if name == "G5" {
            return "CarOlive"
        }

        switch shortName {
        case "C":
            return "CarYellow"
        case "D":
            return "CarLightBlue"
        case "E":
            return "CarLightGreen"
        case "F":
            return "CarPink"
        case "G":
            return "CarRed"
        case "A":
            return "CarGreen"
        case "B":
            return "CarBlack"
        default:
            return "CarBlack"
        }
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
