// Render a land's MIDI to a preview WAV with macOS's built-in General MIDI
// sounds (gs_instruments.dls), offline and faster than real time.
// For checking an arrangement by ear only: the game's sound comes from the
// instruments chosen in GarageBand.
//
//   swift render_preview.swift <in.mid> <out.wav> <loops> <program|drum> ...
//
// One program per instrument track, in order; "drum" for a percussion track.
import AVFoundation

let a = CommandLine.arguments
let midURL = URL(fileURLWithPath: a[1]), outURL = URL(fileURLWithPath: a[2])
let loops = Int(a[3])!
let programs = Array(a.dropFirst(4))
let bank = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")

let engine = AVAudioEngine()
let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
var samplers: [AVAudioUnitSampler] = []
for p in programs {
    let s = AVAudioUnitSampler()
    engine.attach(s)
    engine.connect(s, to: engine.mainMixerNode, format: nil)
    if p == "drum" {
        try s.loadSoundBankInstrument(at: bank, program: 0, bankMSB: UInt8(kAUSampler_DefaultPercussionBankMSB), bankLSB: 0)
    } else {
        try s.loadSoundBankInstrument(at: bank, program: UInt8(p)!, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
    }
    samplers.append(s)
}
engine.mainMixerNode.outputVolume = 0.8
try engine.start()

let seq = AVAudioSequencer(audioEngine: engine)
try seq.load(from: midURL, options: [])
for (i, t) in seq.tracks.enumerated() where i < samplers.count {
    t.destinationAudioUnit = samplers[i]
    if loops > 1 {
        t.loopRange = AVBeatRange(start: 0, length: 48)  // 16 bars of 3 beats
        t.numberOfLoops = loops - 1
        t.isLoopingEnabled = true
    }
}
seq.prepareToPlay()
try seq.start()

let seconds = Double(loops) * 48 * 60 / 84 + 3
let file = try AVAudioFile(forWriting: outURL, settings: format.settings)
let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: engine.manualRenderingMaximumFrameCount)!
let total = AVAudioFramePosition(seconds * 48000)
while engine.manualRenderingSampleTime < total {
    let n = min(AVAudioFrameCount(total - engine.manualRenderingSampleTime), buffer.frameCapacity)
    if try engine.renderOffline(n, to: buffer) == .success { try file.write(from: buffer) }
}
seq.stop(); engine.stop()
print(outURL.lastPathComponent, String(format: "%.1f s", seconds))
