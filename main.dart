import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const ScoreApp());

class ScoreApp extends StatelessWidget {
  const ScoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Korttipeli – Pisteet',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      home: const NewGameScreen(),
    );
  }
}

/// ---------------------------
/// DATA MODELS
/// ---------------------------

class Player {
  final String name;
  int score;
  bool eliminated;
  bool winner;

  Player({
    required this.name,
    this.score = 16,
    this.eliminated = false,
    this.winner = false,
  });

  Player copy() => Player(
        name: name,
        score: score,
        eliminated: eliminated,
        winner: winner,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'score': score,
        'eliminated': eliminated,
        'winner': winner,
      };

  static Player fromJson(Map<String, dynamic> json) => Player(
        name: json['name'] as String,
        score: (json['score'] as num).toInt(),
        eliminated: json['eliminated'] as bool,
        winner: json['winner'] as bool,
      );
}

class RoundEntry {
  final List<int> deltas; // one per player
  RoundEntry(this.deltas);

  Map<String, dynamic> toJson() => {'deltas': deltas};

  static RoundEntry fromJson(Map<String, dynamic> json) {
    final list = (json['deltas'] as List).map((e) => (e as num).toInt()).toList();
    return RoundEntry(list);
  }
}

/// Tallennettava pelitila
class GameState {
  final List<Player> players;
  final List<RoundEntry> history;
  final bool gameFinished;
  final String? winnerName;
  final int lastSavedEpochMs;

  GameState({
    required this.players,
    required this.history,
    required this.gameFinished,
    required this.winnerName,
    required this.lastSavedEpochMs,
  });

  Map<String, dynamic> toJson() => {
        'players': players.map((p) => p.toJson()).toList(),
        'history': history.map((h) => h.toJson()).toList(),
        'gameFinished': gameFinished,
        'winnerName': winnerName,
        'lastSavedEpochMs': lastSavedEpochMs,
      };

  static GameState fromJson(Map<String, dynamic> json) {
    final playersJson = (json['players'] as List)
        .map((p) => Player.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList();

    final historyJson = (json['history'] as List)
        .map((h) => RoundEntry.fromJson(Map<String, dynamic>.from(h as Map)))
        .toList();

    return GameState(
      players: playersJson,
      history: historyJson,
      gameFinished: json['gameFinished'] as bool,
      winnerName: json['winnerName'] as String?,
      lastSavedEpochMs: (json['lastSavedEpochMs'] as num).toInt(),
    );
  }
}

/// ---------------------------
/// STORAGE (SharedPreferences)
/// ---------------------------

class GameStorage {
  static const _key = 'korttipeli_game_state_v1';

  static Future<void> save(GameState state) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(state.toJson());
    await prefs.setString(_key, jsonStr);
  }

  static Future<GameState?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_key);
    if (jsonStr == null) return null;

    try {
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return GameState.fromJson(map);
    } catch (_) {
      // Jos tallennus vioittuu, ei kaadeta sovellusta
      return null;
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}

/// ---------------------------
/// SCREEN: NEW GAME / CONTINUE
/// ---------------------------

class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key});

  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  int playerCount = 4;

  final List<TextEditingController> controllers = List.generate(
    10,
    (i) => TextEditingController(text: 'Pelaaja ${i + 1}'),
  );

  Future<GameState?>? _savedFuture;

  @override
  void initState() {
    super.initState();
    _savedFuture = GameStorage.load();
  }

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void startNewGame() async {
    // Aloitettaessa uusi peli voidaan tyhjentää vanha tallennus
    await GameStorage.clear();

    final players = List.generate(playerCount, (i) {
      final name = controllers[i].text.trim().isEmpty
          ? 'Pelaaja ${i + 1}'
          : controllers[i].text.trim();
      return Player(name: name, score: 16);
    });

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GameScreen(players: players)),
    ).then((_) {
      // Päivitä "Jatka" -kortti palatessa
      setState(() => _savedFuture = GameStorage.load());
    });
  }

  void continueSaved(GameState state) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GameScreen.fromState(state)),
    ).then((_) {
      setState(() => _savedFuture = GameStorage.load());
    });
  }

  String _formatSavedTime(int epochMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm.${dt.year} $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Uusi peli')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            FutureBuilder<GameState?>(
              future: _savedFuture,
              builder: (context, snapshot) {
                final state = snapshot.data;
                if (state == null) return const SizedBox.shrink();

                final when = _formatSavedTime(state.lastSavedEpochMs);

                return Card(
                  color: Colors.amber.withOpacity(0.12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(Icons.save, color: Colors.orange),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tallennettu peli löytyy',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${state.players.length} pelaajaa • tallennettu $when',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => continueSaved(state),
                          child: const Text('Jatka'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Pelaajia:', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: playerCount,
                  items: List.generate(10, (i) => i + 1)
                      .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                      .toList(),
                  onChanged: (v) => setState(() => playerCount = v ?? 4),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: playerCount,
                itemBuilder: (context, i) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: TextField(
                      controller: controllers[i],
                      decoration: InputDecoration(
                        labelText: 'Pelaaja ${i + 1} nimi',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: startNewGame,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Aloita uusi peli (16 pistettä)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ---------------------------
/// SCREEN: GAME
/// ---------------------------

class GameScreen extends StatefulWidget {
  final List<Player> players;
  final List<RoundEntry>? initialHistory;
  final bool? initialGameFinished;
  final String? initialWinnerName;

  const GameScreen({
    super.key,
    required this.players,
    this.initialHistory,
    this.initialGameFinished,
    this.initialWinnerName,
  });

  factory GameScreen.fromState(GameState state) => GameScreen(
        players: state.players.map((p) => p.copy()).toList(),
        initialHistory: state.history,
        initialGameFinished: state.gameFinished,
        initialWinnerName: state.winnerName,
      );

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late List<Player> players;
  late List<TextEditingController> deltaControllers;
  late List<RoundEntry> history;

  bool gameFinished = false;
  String? winnerName;

  bool _skipSaveOnPop = false; // estää tallennuksen kun poistutaan "Poista tallennus" -toiminnolla

  @override
  void initState() {
    super.initState();

    players = widget.players.map((p) => p.copy()).toList();
    history = (widget.initialHistory ?? [])
        .map((h) => RoundEntry(List<int>.from(h.deltas)))
        .toList();

    gameFinished = widget.initialGameFinished ?? false;
    winnerName = widget.initialWinnerName;

    deltaControllers =
        List.generate(players.length, (_) => TextEditingController(text: '0'));

    // Kuuntele elinkaaritapahtumia (taustalle siirtyminen)
    WidgetsBinding.instance.addObserver(this);

    // Varmista että tallennus on olemassa heti kun peli avataan
    _persist();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    for (final c in deltaControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _persist() async {
    final state = GameState(
      players: players.map((p) => p.copy()).toList(),
      history:
          history.map((h) => RoundEntry(List<int>.from(h.deltas))).toList(),
      gameFinished: gameFinished,
      winnerName: winnerName,
      lastSavedEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    await GameStorage.save(state);
  }

  /// Tallennus taustalle siirtyessä
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_skipSaveOnPop) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _persist();
    }
  }

  /// Säännöt:
  /// - Voitto: score == 0, peli loppuu heti (ei tasapelejä)
  /// - Ulos: score >= 32
  void applyRound() {
    if (gameFinished) return;

    final deltas = <int>[];
    for (final c in deltaControllers) {
      deltas.add(int.tryParse(c.text.trim()) ?? 0);
    }

    history.add(RoundEntry(deltas));

    setState(() {
      // Käydään pelaajat järjestyksessä läpi.
      // Jos joku osuu 0:aan, peli loppuu heti eikä myöhempiä muutoksia sovelleta.
      for (int i = 0; i < players.length; i++) {
        if (gameFinished) break;

        final p = players[i];
        if (p.eliminated || p.winner) continue;

        p.score += deltas[i];

        // Ulos: 32 tai yli
        if (p.score >= 32) {
          p.eliminated = true;
          p.winner = false;
          continue;
        }

        // Voitto: tasan 0
        if (p.score == 0) {
          p.winner = true;
          p.eliminated = false;
          gameFinished = true;
          winnerName = p.name;
          break;
        }
      }

      // Nollaa syötöt seuraavaa kierrosta varten
      for (final c in deltaControllers) {
        c.text = '0';
      }
    });

    _persist();
  }

  void undoRound() {
    if (history.isEmpty) return;

    history.removeLast();

    setState(() {
      final originalNames = players.map((p) => p.name).toList();

      // Palauta alkutilaan
      players = List.generate(
          originalNames.length, (i) => Player(name: originalNames[i], score: 16));

      gameFinished = false;
      winnerName = null;

      // Aja historia uudelleen läpi samoilla säännöillä
      for (final round in history) {
        if (gameFinished) break;

        for (int i = 0; i < players.length; i++) {
          if (gameFinished) break;

          final p = players[i];
          if (p.eliminated || p.winner) continue;

          p.score += round.deltas[i];

          if (p.score >= 32) {
            p.eliminated = true;
            p.winner = false;
            continue;
          }

          if (p.score == 0) {
            p.winner = true;
            p.eliminated = false;
            gameFinished = true;
            winnerName = p.name;
            break;
          }
        }
      }

      for (final c in deltaControllers) {
        c.text = '0';
      }
    });

    _persist();
  }

  Future<void> clearSavedAndExit() async {
    _skipSaveOnPop = true; // estää back/tausta-tallennuksen heti perään
    await GameStorage.clear();
    if (mounted) Navigator.pop(context);
  }

  Color statusColor(Player p, BuildContext context) {
    if (p.winner) return Colors.green;
    if (p.eliminated) return Colors.red;
    return Theme.of(context).colorScheme.primary;
  }

  String statusText(Player p) {
    if (p.winner) return 'VOITTI';
    if (p.eliminated) return 'ULOS';
    return 'Mukana';
  }

  bool inputEnabledFor(Player p) {
    if (gameFinished) return false;
    if (p.eliminated || p.winner) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (!_skipSaveOnPop) {
          await _persist(); // tallennus takaisin-napille
        }
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pisteet'),
          actions: [
            IconButton(
              tooltip: 'Historia',
              icon: const Icon(Icons.history),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        HistoryScreen(players: players, history: history),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Peru viimeisin kierros',
              icon: const Icon(Icons.undo),
              onPressed: history.isEmpty ? null : undoRound,
            ),
            IconButton(
              tooltip: 'Poista tallennus ja poistu',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Poistetaanko peli?'),
                    content: const Text('Tämä poistaa tallennuksen puhelimesta.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Peru'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Poista'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await clearSavedAndExit();
                }
              },
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              if (gameFinished && winnerName != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.withOpacity(0.4)),
                  ),
                  child: Text(
                    '🏆 Voittaja: $winnerName\nPeli päättynyt.',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: players.length,
                  itemBuilder: (context, i) {
                    final p = players[i];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Pisteet: ${p.score}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: statusColor(p, context),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    statusText(p),
                                    style: TextStyle(
                                      color: statusColor(p, context),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: TextField(
                                controller: deltaControllers[i],
                                enabled: inputEnabledFor(p),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  signed: true,
                                  decimal: false,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Muutos',
                                  hintText: 'esim. -2',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: gameFinished ? null : applyRound,
                      icon: const Icon(Icons.check),
                      label: const Text('Vahvista kierros'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: history.isEmpty ? null : undoRound,
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Aloitus 16 • Ulos ≥ 32 • Voitto = 0 (peli loppuu heti)',
                style: TextStyle(color: Theme.of(context).hintColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ---------------------------
/// SCREEN: HISTORY (vaihtoehto 1)
/// - Näyttää vain muutokset per kierros
/// - Näyttää myös kierroksen muutosten summan
/// ---------------------------

class HistoryScreen extends StatelessWidget {
  final List<Player> players;
  final List<RoundEntry> history;

  const HistoryScreen({
    super.key,
    required this.players,
    required this.history,
  });

  @override
  Widget build(BuildContext context) {
    final playerNames = players.map((p) => p.name).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Kierroshistoria')),
      body: history.isEmpty
          ? const Center(child: Text('Ei kierroksia vielä.'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: history.length,
              itemBuilder: (context, roundIndex) {
                final round = history[roundIndex];
                final roundNumber = roundIndex + 1;

                final roundSum =
                    round.deltas.fold<int>(0, (sum, v) => sum + v);
                final sumSign = roundSum > 0 ? '+' : '';
                final sumColor = roundSum > 0
                    ? Colors.red
                    : (roundSum < 0 ? Colors.green : null);

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kierros $roundNumber',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        ...List.generate(playerNames.length, (i) {
                          final delta = round.deltas[i];
                          final sign = delta > 0 ? '+' : '';
                          final color = delta > 0
                              ? Colors.red
                              : (delta < 0 ? Colors.green : null);

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    playerNames[i],
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                ),
                                Text(
                                  '$sign$delta',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Vihreä = miinus, Punainen = plus',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              'Yhteensä: $sumSign$roundSum',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: sumColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
