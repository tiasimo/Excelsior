import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final current = state.currentTheme;
    final day = today();
    final seenCount = state.seen.length;
    final mcuTotal = state.works.where((w) => w.mcu && w.date != null && !w.date!.isAfter(day)).length;
    final mcuSeen = state.works.where((w) => w.mcu && state.isSeen(w.id)).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 120),
      children: [
        Text('Profilo', style: display(40, p.text)),
        const SizedBox(height: 12),
        Panel(
          child: Row(
            children: [
              Expanded(child: _Stat(value: '$seenCount', label: 'Opere viste')),
              Expanded(child: _Stat(value: '$mcuSeen/$mcuTotal', label: 'MCU uscito')),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const UpdateCard(),
        if (state.progress != null) ...[
          const SizedBox(height: 24),
          _ProgressPanel(info: state.progress!),
        ],
        const SizedBox(height: 24),
        Text('ICONA DELL\'APP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in AppState.iconChoices.entries)
            ChoiceChip(
              label: Text(e.value),
              selected: state.iconChoice == e.key,
              onSelected: (_) => state.setIconChoice(e.key),
            ),
        ]),
        const SizedBox(height: 6),
        Text('Con "Segue l\'evento" l\'icona sul telefono prende i colori del tema in corso.',
            style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 24),
        Text('MODALITÀ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.light, label: Text('Giorno')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Notte')),
            ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
          ],
          selected: {state.themeMode},
          onSelectionChanged: (s) => state.setThemeMode(s.first),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tema evento automatico', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('All\'uscita di un grande film l\'app cambia veste per 30 giorni',
              style: TextStyle(color: p.muted, fontSize: 12.5)),
          value: state.autoEvent,
          onChanged: state.setAutoEvent,
        ),
        const SizedBox(height: 12),
        Text('TEMI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
        const SizedBox(height: 8),
        for (final t in state.themes)
          _ThemeTile(
            theme: t,
            active: current?.id == t.id,
            locked: t.isLockedOn(day),
            onUse: () => state.useTheme(t.id),
          ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: state.loading ? null : state.refresh,
          icon: const Icon(Icons.refresh),
          label: const Text('Aggiorna i dati'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: headline(30, p.primary)),
        Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
      ],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.theme, required this.active, required this.locked, required this.onUse});

  final EventTheme theme;
  final bool active;
  final bool locked;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final swatch = isDark ? theme.dark : theme.light;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: active ? p.primary : p.border, width: active ? 2 : 1.5),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 47,
              height: 47,
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 3,
                crossAxisSpacing: 3,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  ColoredBox(color: swatch.background),
                  ColoredBox(color: swatch.primary),
                  ColoredBox(color: swatch.surface),
                  ColoredBox(color: swatch.accent),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(theme.name.toUpperCase(), style: headline(18, p.text)),
                  Text(
                    locked && theme.start != null ? 'Si sblocca il ${shortDate(theme.start!)}' : theme.description,
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ],
              ),
            ),
            if (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                color: p.primary,
                child: Text('ATTIVO', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: p.onPrimary)),
              )
            else if (!locked)
              OutlinedButton(onPressed: onUse, child: const Text('Usa')),
          ],
        ),
      ),
    );
  }
}

class _ProgressPanel extends StatelessWidget {
  const _ProgressPanel({required this.info});

  final ProgressInfo info;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final updated = info.updated;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AVANZAMENTO', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${info.percent.toStringAsFixed(1)}%', style: headline(40, p.primary)),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('tradotto in italiano\n${info.translated} schede su ${info.total}',
                      style: TextStyle(fontSize: 12.5, color: p.muted)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Bar(ratio: info.total == 0 ? 0 : info.translated / info.total, height: 12),
          const SizedBox(height: 14),
          for (final r in info.byType) _RowBar(row: r),
          if (info.imports.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('IMPORTAZIONE DALLA WIKI',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
            const SizedBox(height: 8),
            for (final r in info.imports) _RowBar(row: r),
          ],
          if (updated != null) ...[
            const SizedBox(height: 8),
            Text('Aggiornato il ${shortDate(updated)} alle ${updated.hour.toString().padLeft(2, '0')}:${updated.minute.toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 11.5, color: p.muted)),
          ],
        ],
      ),
    );
  }
}

class _RowBar extends StatelessWidget {
  const _RowBar({required this.row});

  final ProgressRow row;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(row.label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
              Text('${(row.ratio * 100).toStringAsFixed(0)}% · ${row.done}/${row.total}',
                  style: TextStyle(fontSize: 11.5, color: p.muted)),
            ],
          ),
          const SizedBox(height: 4),
          _Bar(ratio: row.ratio, height: 6),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.height});

  final double ratio;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Container(
      height: height,
      decoration: BoxDecoration(color: p.border.withValues(alpha: 0.35)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: ratio.clamp(0.0, 1.0),
        child: Container(color: p.primary),
      ),
    );
  }
}

Future<void> openApkDownload(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Non riesco ad aprire il browser')));
  }
}

/// Versione installata e pulsante "Cerca aggiornamenti".
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final release = state.latestRelease;
    final version = state.installedVersion.isEmpty ? '' : '${state.installedVersion} (${state.installedBuild})';
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AGGIORNAMENTI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
          const SizedBox(height: 6),
          if (version.isNotEmpty) Text('Versione installata: $version', style: const TextStyle(fontSize: 13.5)),
          const SizedBox(height: 6),
          if (state.updateAvailable && release != null) ...[
            Text('Nuova versione disponibile: ${release.name} (${release.build})',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.primary)),
            if (release.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(release.notes, maxLines: 4, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: p.muted)),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: const RoundedRectangleBorder()),
              onPressed: () => openApkDownload(context, release.apkUrl),
              icon: const Icon(Icons.download),
              label: const Text('Scarica e installa', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ] else if (state.updateError != null)
            Text(state.updateError!, style: TextStyle(fontSize: 12.5, color: p.muted))
          else if (release != null)
            Text('Hai già l\'ultima versione.', style: TextStyle(fontSize: 12.5, color: p.muted)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: state.checkingUpdate ? null : state.checkForUpdate,
            icon: state.checkingUpdate
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.system_update),
            label: const Text('Cerca aggiornamenti'),
          ),
        ],
      ),
    );
  }
}
