import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';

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
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        Text('PROFILO', style: headline(32, p.text)),
        const SizedBox(height: 12),
        Panel(
          child: Row(
            children: [
              Expanded(child: _Stat(value: '$seenCount', label: 'Opere viste')),
              Expanded(child: _Stat(value: '$mcuSeen/$mcuTotal', label: 'MCU uscito')),
            ],
          ),
        ),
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
