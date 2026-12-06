import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_version.dart';
import '../../../app/ui/pixel_ui.dart';
import '../../combat/presentation/match_screen.dart';
import '../../input/data/input_hub.dart';
import '../application/replay_driver.dart';
import '../data/replay_store.dart';

/// Lista de replays guardados (docs/specs/replays.md §5): el más nuevo
/// arriba, de a una página; elegir uno lo reproduce.
class ReplaysScreen extends StatefulWidget {
  const ReplaysScreen({super.key, this.store});

  final ReplayStore? store;

  @override
  State<ReplaysScreen> createState() => _ReplaysScreenState();
}

class _ReplaysScreenState extends State<ReplaysScreen> {
  static const int perPage = 8;
  final _menu = GlobalKey<MenuListState>();
  List<ReplayEntry>? _entries;
  int _page = 0;
  String? _message;

  ReplayStore get store => widget.store ?? ReplayStore.instance;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final list = await store.list();
    if (!mounted) return;
    setState(() {
      _entries = list;
      _page = _page.clamp(0, _pages - 1);
    });
  }

  int get _pages {
    final n = _entries?.length ?? 0;
    return n == 0 ? 1 : (n + perPage - 1) ~/ perPage;
  }

  void _play(ReplayEntry e) {
    final r = e.replay;
    if (r == null) {
      setState(() => _message = 'No se puede leer: ${e.error}');
      return;
    }
    if (!r.playable) {
      setState(() => _message =
          'Este replay usa personajes o escenarios que esta versión no tiene.');
      return;
    }
    Navigator.of(context)
        .push(pixelRoute(MatchScreen(driver: ReplayDriver(r))))
        .then((_) => _reload());
  }

  String _when(int seconds) {
    final t = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }

  String _length(int frames) {
    final s = frames ~/ 60;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  MenuItem _item(ReplayEntry e) {
    final r = e.replay;
    if (r == null) {
      return MenuItem(e.file.uri.pathSegments.last,
          value: 'DAÑADO', onSelect: () => _play(e));
    }
    final other = r.gameVersion != appVersion;
    return MenuItem(
        '${_when(r.recordedAt)} ${r.characterName(0)} vs ${r.characterName(1)}',
        value: '${r.mode.label} ${_length(r.frames)}'
            '${other ? ' ! v${r.gameVersion}' : ''}',
        onSelect: () => _play(e));
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final page = entries == null
        ? const <ReplayEntry>[]
        : entries.skip(_page * perPage).take(perPage).toList();
    final items = [
      if (_pages > 1)
        MenuItem('Página', value: '${_page + 1}/$_pages',
            onLeft: () => setState(() => _page = (_page - 1 + _pages) % _pages),
            onRight: () => setState(() => _page = (_page + 1) % _pages)),
      for (final e in page) _item(e),
      MenuItem('Abrir la carpeta', onSelect: _openFolder),
      MenuItem('Volver', onSelect: () => Navigator.of(context).pop()),
    ];
    final hasOld = entries?.any((e) =>
            e.replay != null && e.replay!.gameVersion != appVersion) ??
        false;
    return FixedStepLoop(
      onStep: () {
        InputHub.instance.poll();
        _menu.currentState?.handle(InputHub.instance);
      },
      child: PixelBackdrop(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('REPLAYS', style: Px.t(24, Px.gold)),
            const SizedBox(height: 18),
            if (entries == null)
              Text('Cargando...', style: Px.t(10, Px.dim))
            else if (entries.isEmpty)
              Text('Todavía no hay partidas grabadas.\n'
                  'Se graban solas: versus, contra la CPU y en línea.',
                  textAlign: TextAlign.center, style: Px.t(10, Px.dim)),
            const SizedBox(height: 14),
            PixelPanel(
                child: MenuList(key: _menu, items: items, width: 880,
                    fontSize: 11, onBack: () => Navigator.of(context).pop())),
            const SizedBox(height: 12),
            if (hasOld)
              Text('! = grabado en otra versión: la simulación pudo cambiar '
                  'y verse distinto.', style: Px.t(8, Px.red)),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, style: Px.t(9, Px.red)),
            ],
            const SizedBox(height: 8),
            Text(store.dir.path, style: Px.t(7, Px.dim)),
          ]),
        ),
      ),
    );
  }

  void _openFolder() {
    final d = store.dir;
    try {
      d.createSync(recursive: true);
      Process.run('explorer', [d.path]);
    } on Object {
      setState(() => _message = 'No se pudo abrir ${d.path}');
    }
  }
}
