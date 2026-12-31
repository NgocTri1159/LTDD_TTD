import 'dart:math';
import '../models/game_mode_model.dart';
import '../models/question_model.dart';

class TeamStanding {
  final String teamId;
  final String teamName;
  int score;
  int memberCount;

  TeamStanding({
    required this.teamId,
    required this.teamName,
    this.score = 0,
    this.memberCount = 1,
  });
}

class GameModeEngine {
  final GameModeConfig config;
  late final List<QuestionModel> questions;

  int currentIndex = 0;
  int score = 0;
  int correctCount = 0;
  bool isGameOver = false;
  String? endReason;

  // --- 2. Chinh Phục Mốc Điểm (Ai Là Triệu Phú) ---
  static const List<int> milestoneLadder = [
    100, 200, 300, 500, 1000, // Mốc bảo toàn 1 (câu 5)
    2000, 4000, 8000, 16000, 32000, // Mốc bảo toàn 2 (câu 10)
    64000, 125000, 250000, 500000, 1000000, // Mốc đỉnh (câu 15)
  ];
  bool usedFiftyFifty = false;
  bool usedAudiencePoll = false;
  bool usedSkipQuestion = false;
  Set<int> hiddenAnswerIndices = {};
  Map<int, int>? audiencePercentages;

  // --- 3. Đấu Trường 1vs1 ---
  final String playerName;
  final String opponentName;
  int opponentScore = 0;
  String? lastRoundDuelNote;

  /// false khi thi trong phòng: không sinh đối thủ hay đồng đội giả
  final bool simulateOpponents;

  // --- 4. Sinh Tồn ---
  int lives = 3;
  final int maxLives = 3;

  // --- 5. Đấu Đội ---
  final String myTeamId;
  late final List<TeamStanding> teams;

  // --- 6. Xếp Hạng ---
  int streak = 0;
  int rankPoints = 0;

  final Random _random = Random();

  GameModeEngine({
    required this.config,
    required List<QuestionModel> rawQuestions,
    this.playerName = 'Bạn',
    this.opponentName = 'Đối thủ',
    this.myTeamId = 'team_a',
    this.simulateOpponents = true,
    List<TeamStanding>? initialTeams,
  }) {
    if (config.type == GameModeType.trieuPhu) {
      // Sắp xếp câu hỏi tăng dần độ khó: Dễ -> Trung bình -> Khó
      final sorted = List<QuestionModel>.from(rawQuestions);
      sorted.sort(
        (a, b) => _difficultyRank(a.mucDo).compareTo(_difficultyRank(b.mucDo)),
      );
      questions = sorted.take(15).toList();
    } else {
      questions = List<QuestionModel>.from(rawQuestions);
    }

    if (questions.isEmpty) {
      isGameOver = true;
      endReason = 'Không có câu hỏi nào để bắt đầu.';
    }

    teams =
        initialTeams ??
        [
          TeamStanding(
            teamId: 'team_a',
            teamName: 'Đội Xanh (Bạn)',
            memberCount: 3,
          ),
          TeamStanding(teamId: 'team_b', teamName: 'Đội Đỏ', memberCount: 3),
          TeamStanding(teamId: 'team_c', teamName: 'Đội Vàng', memberCount: 3),
        ];
  }

  int _difficultyRank(String mucDo) {
    switch (mucDo) {
      case 'de':
        return 1;
      case 'kho':
        return 3;
      default:
        return 2;
    }
  }

  QuestionModel get currentQuestion => questions[currentIndex];

  int get secondsForCurrentQuestion {
    if (!config.hasTimeLimit) return 0;
    if (questions.isEmpty) return config.defaultSecondsPerQuestion;

    if (config.type == GameModeType.chopNhoang) {
      // Giới hạn chặt trong khoảng 5 - 10 giây
      final raw =
          currentQuestion.thoiGianGiay ?? config.defaultSecondsPerQuestion;
      return raw.clamp(5, 10);
    }
    return currentQuestion.thoiGianGiay ?? config.defaultSecondsPerQuestion;
  }

  /// Tính điểm bảo toàn hiện tại cho chế độ Ai Là Triệu Phú
  int get safeMilestoneScore {
    if (config.type != GameModeType.trieuPhu) return score;
    // Mốc bảo toàn tại câu số 5 (index >= 5) và câu số 10 (index >= 10)
    if (currentIndex >= 10) return milestoneLadder[9];
    if (currentIndex >= 5) return milestoneLadder[4];
    return 0;
  }

  /// Quyền trợ giúp 1: 50:50 (ẩn tối đa 2 đáp án sai)
  void activateFiftyFifty() {
    if (usedFiftyFifty ||
        isGameOver ||
        questions.isEmpty ||
        config.type != GameModeType.trieuPhu) {
      return;
    }

    final answers = currentQuestion.danhSachDapAn;
    final wrongIndices = <int>[];
    for (int i = 0; i < answers.length; i++) {
      if (!answers[i].laDung) wrongIndices.add(i);
    }
    if (wrongIndices.isEmpty) return;

    usedFiftyFifty = true;
    wrongIndices.shuffle(_random);
    hiddenAnswerIndices = wrongIndices.take(2).toSet();
  }

  /// Quyền trợ giúp 2: Hỏi ý kiến khán giả
  void activateAudiencePoll() {
    if (usedAudiencePoll ||
        isGameOver ||
        questions.isEmpty ||
        config.type != GameModeType.trieuPhu) {
      return;
    }

    final answers = currentQuestion.danhSachDapAn;
    if (answers.isEmpty) return;

    usedAudiencePoll = true;
    final result = <int, int>{};

    final visibleIndices = [
      for (int i = 0; i < answers.length; i++)
        if (!hiddenAnswerIndices.contains(i)) i,
    ];
    final correctIdx = visibleIndices.firstWhere(
      (i) => answers[i].laDung,
      orElse: () => -1,
    );

    final otherIndices = [
      for (final i in visibleIndices)
        if (i != correctIdx) i,
    ];

    if (correctIdx == -1) {
      int remaining = 100;
      for (int i = 0; i < visibleIndices.length; i++) {
        if (i == visibleIndices.length - 1) {
          result[visibleIndices[i]] = remaining;
        } else {
          final share = remaining > 0 ? _random.nextInt(remaining + 1) : 0;
          result[visibleIndices[i]] = share;
          remaining -= share;
        }
      }
      audiencePercentages = result;
      return;
    }

    if (otherIndices.isEmpty) {
      result[correctIdx] = 100;
      audiencePercentages = result;
      return;
    }

    int remaining = 100;
    final correctPct = 52 + _random.nextInt(24);
    result[correctIdx] = correctPct;
    remaining -= correctPct;

    for (int i = 0; i < otherIndices.length; i++) {
      if (i == otherIndices.length - 1) {
        result[otherIndices[i]] = remaining;
      } else {
        final share = remaining > 0 ? _random.nextInt(remaining + 1) : 0;
        result[otherIndices[i]] = share;
        remaining -= share;
      }
    }
    audiencePercentages = result;
  }

  /// Quyền trợ giúp 3: Đổi câu hỏi (bỏ qua câu hiện tại không mất điểm)
  bool activateSkipQuestion() {
    if (usedSkipQuestion ||
        isGameOver ||
        questions.isEmpty ||
        config.type != GameModeType.trieuPhu) {
      return false;
    }
    usedSkipQuestion = true;
    _advanceOrFinish();
    return true;
  }

  /// Xử lý khi người chơi chọn đáp án hoặc hết giờ (selectedIndex == null)
  bool submitAnswer({
    required int? selectedIndex,
    required double remainingSeconds,
    required int totalSeconds,
    double? opponentAnswerTimeSeconds,
    bool? opponentIsCorrect,
  }) {
    if (isGameOver || questions.isEmpty) return false;

    final answers = currentQuestion.danhSachDapAn;
    final isCorrect =
        selectedIndex != null &&
        selectedIndex >= 0 &&
        selectedIndex < answers.length &&
        answers[selectedIndex].laDung;

    final double timeRatio = totalSeconds > 0
        ? (remainingSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;
    final double playerElapsed = (totalSeconds - remainingSeconds).clamp(
      0.1,
      max(0.1, totalSeconds.toDouble()),
    );
    final int basePoints = currentQuestion.diem > 0
        ? currentQuestion.diem.round()
        : 100;

    switch (config.type) {
      case GameModeType.chopNhoang:
        if (isCorrect) {
          correctCount++;
          final int speedBonus = (basePoints * timeRatio).round();
          score += basePoints + speedBonus;
        }
        break;

      case GameModeType.trieuPhu:
        if (isCorrect) {
          correctCount++;
          final ladderIdx = currentIndex.clamp(0, milestoneLadder.length - 1);
          score = milestoneLadder[ladderIdx];
        } else {
          score = safeMilestoneScore;
          isGameOver = true;
          endReason = 'Trả lời sai! Bạn ra về với mốc điểm bảo toàn.';
          return false;
        }
        break;

      case GameModeType.dauTruong1vs1:
        if (!simulateOpponents) {
          if (isCorrect) {
            correctCount++;
            score += 100 + (50 * timeRatio).round();
          }
          break;
        }
        final oppCorrect = opponentIsCorrect ?? (_random.nextDouble() < 0.65);
        final maxOppWindow = max(0.5, totalSeconds - 1.5);
        final oppElapsed =
            opponentAnswerTimeSeconds ??
            (1.0 + _random.nextDouble() * maxOppWindow);

        if (isCorrect && !oppCorrect) {
          correctCount++;
          score += 100;
          lastRoundDuelNote = 'Bạn đúng, $opponentName sai (+100đ)';
        } else if (!isCorrect && oppCorrect) {
          opponentScore += 100;
          lastRoundDuelNote = '$opponentName trả lời đúng (+100đ)';
        } else if (isCorrect && oppCorrect) {
          correctCount++;
          if (playerElapsed <= oppElapsed) {
            score += 100;
            opponentScore += 50;
            lastRoundDuelNote =
                'Cả hai cùng đúng, bạn nhanh hơn (${playerElapsed.toStringAsFixed(1)}s vs ${oppElapsed.toStringAsFixed(1)}s)!';
          } else {
            opponentScore += 100;
            score += 50;
            lastRoundDuelNote =
                'Cả hai cùng đúng, $opponentName nhanh hơn (${oppElapsed.toStringAsFixed(1)}s vs ${playerElapsed.toStringAsFixed(1)}s)!';
          }
        } else {
          lastRoundDuelNote = 'Cả hai đều chưa chính xác (0đ)';
        }
        break;

      case GameModeType.sinhTon:
        if (isCorrect) {
          correctCount++;
          score += basePoints;
        } else {
          lives = (lives - 1).clamp(0, maxLives);
          if (lives == 0) {
            isGameOver = true;
            endReason = 'Bạn đã hết 3 mạng và bị loại khỏi vòng Sinh Tồn!';
            return false;
          }
        }
        break;

      case GameModeType.dauDoi:
        final earned = isCorrect ? (100 + (50 * timeRatio).round()) : 0;
        if (isCorrect) {
          correctCount++;
          score += earned;
        }
        if (!simulateOpponents) break;
        for (final team in teams) {
          if (team.teamId == myTeamId) {
            final teammatesBonus = (_random.nextInt(2) + 1) * 80;
            team.score += earned + teammatesBonus;
          } else {
            team.score += (_random.nextInt(3) + 1) * 75;
          }
        }
        teams.sort((a, b) => b.score.compareTo(a.score));
        break;

      case GameModeType.xepHang:
        if (isCorrect) {
          correctCount++;
          streak++;
          final int streakBonus = (streak - 1) * 15;
          score += basePoints + streakBonus;
          rankPoints += 20 + (streak >= 3 ? 10 : 0);
        } else {
          streak = 0;
          rankPoints = (rankPoints - 10).clamp(0, 999999);
        }
        break;

      case GameModeType.luyenTap:
        if (isCorrect) {
          correctCount++;
          score += basePoints;
        }
        break;

      case GameModeType.thiThu:
        if (isCorrect) {
          correctCount++;
          score += basePoints;
        }
        break;
    }

    _advanceOrFinish();
    return isCorrect;
  }

  void _advanceOrFinish() {
    hiddenAnswerIndices.clear();
    audiencePercentages = null;

    if (currentIndex + 1 >= questions.length) {
      isGameOver = true;
      endReason = 'Hoàn thành toàn bộ câu hỏi!';
    } else {
      currentIndex++;
    }
  }

  /// Kết quả thắng/thua/hòa cho Đấu Trường 1vs1
  String get duelOutcomeTitle {
    if (score > opponentScore) return 'CHIẾN THẮNG!';
    if (score < opponentScore) return 'THẤT BẠI!';
    return 'HÒA NHAU!';
  }
}
