import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'engine.dart';

/// Unlocked levels, stars, best scores and the game in progress.
class Progress {
  static Future<int> unlocked() async => ((await SharedPreferences.getInstance()).getInt('unlocked') ?? 1).clamp(1, kLevelCount);
  static Future<int> bestEndless() async => (await SharedPreferences.getInstance()).getInt('endless') ?? 0;

  static Map<int, int> _map(SharedPreferences p, String key) => {
        for (final s in p.getStringList(key) ?? const <String>[])
          if (s.split(':') case [final a, final b]) int.parse(a): int.parse(b),
      };

  static Future<Map<int, int>> stars() async => _map(await SharedPreferences.getInstance(), 'stars');
  static Future<Map<int, int>> best() async => _map(await SharedPreferences.getInstance(), 'best');

  /// Saves a finished level, keeping the best stars and score. Returns the best score.
  static Future<int> complete(int level, int stars, int score) async {
    final p = await SharedPreferences.getInstance();
    Future<int> keep(String key, int v) async {
      final m = _map(p, key);
      if ((m[level] ?? 0) < v) m[level] = v;
      await p.setStringList(key, [for (final e in m.entries) '${e.key}:${e.value}']);
      return m[level]!;
    }

    await keep('stars', stars);
    final best = await keep('best', score);
    final next = (level + 1).clamp(1, kLevelCount);
    if (next > (p.getInt('unlocked') ?? 1)) await p.setInt('unlocked', next);
    return best;
  }

  /// Returns the best endless score after this game.
  static Future<int> endless(int score) async {
    final p = await SharedPreferences.getInstance();
    final b = p.getInt('endless') ?? 0;
    if (score <= b) return b;
    await p.setInt('endless', score);
    return score;
  }

  static Future<void> saveRun(SavedRun r) async => (await SharedPreferences.getInstance()).setString('run', jsonEncode(r.toJson()));
  static Future<void> clearRun() async => (await SharedPreferences.getInstance()).remove('run');

  static Future<SavedRun?> run() async {
    final raw = (await SharedPreferences.getInstance()).getString('run');
    if (raw == null) return null;
    try {
      final r = SavedRun.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return r.valid ? r : null;
    } catch (_) {
      return null; // unreadable save: start fresh
    }
  }
}

class SavedRun {
  SavedRun({required this.level, required this.seed, required this.signature, required this.floor, required this.score, required this.bounces});

  factory SavedRun.of(Engine e) => SavedRun(level: e.level.number, seed: e.level.seed, signature: e.level.signature, floor: e.next, score: e.score, bounces: e.bounces);

  /// 0 = endless.
  final int level;
  final int seed, floor, score, bounces;
  final String signature;

  LevelSpec get spec => level == 0 ? LevelSpec.endless(seed) : LevelSpec.level(level);
  bool get valid => level >= 0 && level <= kLevelCount && floor >= 0 && spec.signature == signature && (level == 0 || floor < spec.floors);

  Map<String, dynamic> toJson() => {'l': level, 'd': seed, 's': signature, 'f': floor, 'p': score, 'b': bounces};
  factory SavedRun.fromJson(Map<String, dynamic> j) =>
      SavedRun(level: j['l'] as int, seed: j['d'] as int, signature: j['s'] as String, floor: j['f'] as int, score: j['p'] as int, bounces: j['b'] as int);
}
