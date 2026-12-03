import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart' hide IosAudioCategory;

/// Microphone: 16-bit mono PCM at 16 kHz, with echo cancellation so the
/// assistant's voice from the speaker doesn't count as the caller talking.
abstract class VoiceMic {
  /// Base constructor for microphones.
  const VoiceMic();

  /// Asks for the microphone permission. False if refused.
  Future<bool> requestPermission();

  /// Starts streaming chunks to [onChunk].
  Future<void> start(void Function(Uint8List pcm16k) onChunk);

  /// Mutes (chunks stop) or unmutes.
  Future<void> setMuted(bool muted);

  /// Stops and releases the mic.
  Future<void> stop();
}

/// Speaker: plays 16-bit mono PCM at 24 kHz as it arrives.
abstract class VoicePlayer {
  /// Base constructor for players.
  const VoicePlayer();

  /// Prepares playback (call before the mic on iOS: see [RecordVoiceMic]).
  Future<void> setup();

  /// Queues audio.
  void play(Uint8List pcm24k);

  /// Drops queued audio (the caller talked over the assistant).
  Future<void> interrupt();

  /// Releases audio resources.
  Future<void> close();
}

/// [VoiceMic] on the `record` plugin.
class RecordVoiceMic implements VoiceMic {
  /// Creates the microphone.
  RecordVoiceMic();

  final _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  bool _muted = false;

  @override
  Future<bool> requestPermission() => _rec.hasPermission();

  @override
  Future<void> start(void Function(Uint8List pcm16k) onChunk) async {
    final stream = await _rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      echoCancel: true,
      noiseSuppress: true,
      autoGain: true,
      // The voice-call input path turns on the phone's own echo canceller.
      androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceCommunication,
          speakerphone: true),
      // Default options include defaultToSpeaker, so the call isn't on the earpiece.
      iosConfig: IosRecordConfig(),
    ));
    _sub = stream.listen((chunk) {
      if (!_muted && chunk.isNotEmpty) onChunk(chunk);
    });
  }

  @override
  Future<void> setMuted(bool muted) async => _muted = muted;

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _rec.stop();
    } catch (_) {}
    await _rec.dispose();
  }
}

/// [VoicePlayer] on the `flutter_pcm_sound` plugin.
class PcmVoicePlayer implements VoicePlayer {
  /// Creates the player.
  PcmVoicePlayer();

  bool _ready = false;

  @override
  Future<void> setup() async {
    await FlutterPcmSound.setup(
        sampleRate: 24000,
        channelCount: 1,
        iosAudioCategory: IosAudioCategory.playAndRecord);
    await FlutterPcmSound.setFeedThreshold(24000 ~/ 10);
    _ready = true;
  }

  @override
  void play(Uint8List pcm24k) {
    if (!_ready || pcm24k.isEmpty) return;
    FlutterPcmSound.feed(PcmArrayInt16(bytes: ByteData.sublistView(pcm24k)));
  }

  @override
  Future<void> interrupt() async {
    // Releasing drops everything queued; set up again for the next reply.
    _ready = false;
    await FlutterPcmSound.release();
    await setup();
  }

  @override
  Future<void> close() async {
    _ready = false;
    await FlutterPcmSound.release();
  }
}

/// Loudness 0…1 of 16-bit PCM (for the call screen's pulse).
double pcmLevel(Uint8List pcm) {
  if (pcm.lengthInBytes < 2) return 0;
  final s = pcm.buffer.asInt16List(pcm.offsetInBytes, pcm.lengthInBytes ~/ 2);
  var sum = 0.0;
  for (var i = 0; i < s.length; i += 4) {
    final v = s[i] / 32768;
    sum += v * v;
  }
  return math.min(1, math.sqrt(sum / (s.length / 4)) * 4);
}
