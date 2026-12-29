import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/voice_message_service.dart';

class VoiceMessageBubble extends StatefulWidget {
  final String url;
  final int durationSeconds;
  final bool isMe;
  final Color primaryColor;
  final Color textColor;
  final Color subColor;
  final String label;
  final bool expand;

  const VoiceMessageBubble({
    super.key,
    required this.url,
    required this.durationSeconds,
    required this.isMe,
    required this.primaryColor,
    required this.textColor,
    required this.subColor,
    this.label = 'Tin nhắn thoại',
    this.expand = false,
  });

  @override
  State<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<VoiceMessageBubble> {
  final AudioPlayer _player = AudioPlayer();

  bool _isPlaying = false;
  bool _isLoading = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    _duration = Duration(seconds: widget.durationSeconds);

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state == PlayerState.playing;
        if (state == PlayerState.completed) {
          _position = Duration.zero;
          _isPlaying = false;
        }
      });
    });

    _posSub = _player.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
    });

    _durSub = _player.onDurationChanged.listen((dur) {
      if (!mounted || dur.inMilliseconds <= 0) return;
      setState(() => _duration = dur);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    try {
      if (_isPlaying) {
        await _player.pause();
        return;
      }

      setState(() => _isLoading = true);
      if (_position > Duration.zero && _position < _duration) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(widget.url));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể phát ghi âm: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : (widget.durationSeconds * 1000).clamp(1000, 600000);
    final progress = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    final fgColor = widget.isMe ? Colors.white : widget.primaryColor;
    final trackBg = widget.isMe
        ? Colors.white.withValues(alpha: 0.28)
        : widget.primaryColor.withValues(alpha: 0.16);
    final timeColor = widget.isMe ? Colors.white70 : widget.subColor;

    final shownSeconds = _isPlaying || _position.inSeconds > 0
        ? _position.inSeconds
        : widget.durationSeconds;

    final content = Row(
        children: [
          InkWell(
            onTap: _isLoading ? null : _togglePlay,
            customBorder: const CircleBorder(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: widget.isMe
                    ? Colors.white.withValues(alpha: 0.22)
                    : widget.primaryColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: _isLoading
                  ? Padding(
                      padding: const EdgeInsets.all(9),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fgColor,
                      ),
                    )
                  : Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: fgColor,
                      size: 22,
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: trackBg,
                    valueColor: AlwaysStoppedAnimation<Color>(fgColor),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: timeColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      VoiceMessageService.formatDuration(shownSeconds),
                      style: TextStyle(
                        fontSize: 11,
                        color: timeColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );

    return widget.expand ? content : SizedBox(width: 210, child: content);
  }
}
