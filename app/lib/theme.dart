import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'models.dart';

const Palette fallbackDark = Palette(
  background: Color(0xFF111114),
  surface: Color(0xFF1C1C22),
  primary: Color(0xFFE23B3B),
  onPrimary: Colors.white,
  accent: Color(0xFFF2D24B),
  text: Color(0xFFF3F1EC),
  muted: Color(0xFFA7A6AD),
  border: Color(0xFF2E2E36),
);

const Palette fallbackLight = Palette(
  background: Color(0xFFF7F2E6),
  surface: Colors.white,
  primary: Color(0xFFC8102E),
  onPrimary: Colors.white,
  accent: Color(0xFFFFD23F),
  text: Color(0xFF15151A),
  muted: Color(0xFF4A4A52),
  border: Color(0xFF15151A),
);

/// Tavolozza del tema attivo, letta dai widget con `Ink616.of(context)`.
class Ink616 extends InheritedWidget {
  const Ink616({super.key, required this.palette, required this.theme, required super.child});

  final Palette palette;
  final EventTheme? theme;

  static Ink616 of(BuildContext context) {
    final found = context.dependOnInheritedWidgetOfExactType<Ink616>();
    assert(found != null, 'Ink616 mancante sopra questo widget');
    return found!;
  }

  @override
  bool updateShouldNotify(Ink616 oldWidget) =>
      oldWidget.palette != palette || oldWidget.theme != theme;
}

TextStyle headline(double size, Color color) =>
    GoogleFonts.anton(fontSize: size, color: color, letterSpacing: 0.5, height: 1.05);

ThemeData buildTheme(Palette p, Brightness brightness) {
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: p.text,
    displayColor: p.text,
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      secondary: p.accent,
      onSecondary: p.onAccent,
      error: const Color(0xFFD93A3A),
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.text,
    ),
    textTheme: text,
    dividerColor: p.border,
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: headline(26, p.text),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: brightness == Brightness.dark ? p.background : p.text,
      indicatorColor: p.primary.withValues(alpha: 0.28),
      labelTextStyle: WidgetStatePropertyAll(
        GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: brightness == Brightness.dark ? p.text : p.background,
        ),
      ),
      iconTheme: WidgetStatePropertyAll(
        IconThemeData(color: brightness == Brightness.dark ? p.text : p.background),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: p.border, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: p.border, width: 2),
      ),
    ),
  );
}

/// Logo testuale: EXCELSIOR con il punto esclamativo nel colore del tema.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('EXCELSIOR', style: headline(size, p.text)),
        Transform.rotate(
          angle: 0.18,
          child: Text('!', style: headline(size, p.primary)),
        ),
      ],
    );
  }
}

/// Didascalia narrativa da fumetto ("Nel frattempo...").
class Caption extends StatelessWidget {
  const Caption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Transform.rotate(
      angle: -0.025,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: p.accent,
          boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(3, 3))],
        ),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: p.onAccent,
          ),
        ),
      ),
    );
  }
}

/// Vignetta: bordo spesso e, nel tema chiaro, ombra piena.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.color, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final light = Theme.of(context).brightness == Brightness.light;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.surface,
        border: Border.all(color: p.border, width: light ? 2.5 : 1.5),
        boxShadow: light ? [BoxShadow(color: p.border, offset: const Offset(4, 4))] : null,
      ),
      child: child,
    );
  }
}

/// Puntini neri "krackle" per i momenti epici.
class KracklePainter extends CustomPainter {
  const KracklePainter(this.color);

  final Color color;

  static const _dots = <List<double>>[
    [0.08, 0.30, 6], [0.16, 0.72, 3.5], [0.24, 0.18, 2.5], [0.62, 0.62, 2.5],
    [0.78, 0.24, 8], [0.88, 0.76, 4.5], [0.70, 0.86, 2], [0.36, 0.86, 2],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final scale = math.min(size.height / 90, 1.4);
    for (final d in _dots) {
      canvas.drawCircle(Offset(d[0] * size.width, d[1] * size.height), d[2] * scale, paint);
    }
  }

  @override
  bool shouldRepaint(KracklePainter oldDelegate) => oldDelegate.color != color;
}

/// Immagine di TMDB con riquadro segnaposto se manca o non si carica.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.label = ''});

  final String? url;
  final BoxFit fit;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final placeholder = Container(
      color: p.surface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: p.muted, fontSize: 12),
      ),
    );
    final u = url;
    if (u == null) return placeholder;
    return Image.network(
      u,
      fit: fit,
      errorBuilder: (context, error, stack) => placeholder,
      loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
    );
  }
}

const _months = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String monthShort(DateTime d) => _months[d.month - 1].toUpperCase();
