import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'models.dart';
import 'theme.dart';

/// Titoli grandi e pieni, come nelle schermate di riferimento.
TextStyle display(double size, Color color) => GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: color,
      letterSpacing: -size * 0.03,
      height: 1.08,
    );

/// Sfondo sfumato: un alone del colore del tema in alto che sfuma nel fondo.
class AtlasBackground extends StatelessWidget {
  const AtlasBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.45, 1],
          colors: [
            Color.alphaBlend(p.primary.withValues(alpha: dark ? 0.16 : 0.10), p.background),
            p.background,
            dark ? Color.alphaBlend(Colors.black.withValues(alpha: 0.35), p.background) : p.background,
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Colore delle superfici "vetro" (barra di ricerca, pulsanti tondi, barra in basso).
Color glass(Palette p, BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06);
}

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Barra di navigazione arrotondata che galleggia sopra il contenuto.
class FloatingNav extends StatelessWidget {
  const FloatingNav({super.key, required this.items, required this.index, required this.onTap});

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          height: 74,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1E1E22).withValues(alpha: 0.97) : Colors.white.withValues(alpha: 0.97),
            borderRadius: BorderRadius.circular(34),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: i == index ? 22 : 0,
                          height: 3,
                          margin: const EdgeInsets.only(bottom: 7),
                          decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(2)),
                        ),
                        Icon(i == index ? items[i].selectedIcon : items[i].icon,
                            color: i == index ? p.text : p.muted, size: 25),
                        const SizedBox(height: 4),
                        Text(items[i].label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: i == index ? FontWeight.w800 : FontWeight.w500,
                              color: i == index ? p.text : p.muted,
                            )),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Intestazione di pagina: titolo grande, sottotitolo e pulsante a destra.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: display(40, p.text)),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: TextStyle(fontSize: 15, color: p.muted, height: 1.3)),
              ],
            ]),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Pulsante tondo "vetro" (ricerca, frecce del carosello).
class GlassButton extends StatelessWidget {
  const GlassButton({super.key, required this.icon, required this.onTap, this.size = 52, this.label});

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Material(
      color: glass(p, context),
      borderRadius: BorderRadius.circular(size / 2.2),
      child: InkWell(
        borderRadius: BorderRadius.circular(size / 2.2),
        onTap: onTap,
        child: SizedBox(
          height: size,
          width: label == null ? size : null,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 20),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: p.text, size: size * 0.44),
              if (label != null) ...[
                const SizedBox(width: 10),
                Text(label!, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: p.text)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Barra di ricerca a pillola; se [onTap] c'e' funziona da pulsante che apre la ricerca.
class PillSearch extends StatelessWidget {
  const PillSearch({super.key, required this.hint, this.onTap, this.onChanged});

  final String hint;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final box = BoxDecoration(color: glass(p, context), borderRadius: BorderRadius.circular(30));
    if (onTap != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onTap,
          child: Container(
            height: 58,
            decoration: box,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(children: [
              Icon(Icons.search, color: p.muted),
              const SizedBox(width: 16),
              Expanded(child: Text(hint, style: TextStyle(fontSize: 16, color: p.muted))),
            ]),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: TextField(
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 18, right: 8),
            child: Icon(Icons.search, color: p.muted),
          ),
        ),
      ),
    );
  }
}

/// Fila orizzontale di filtri a pillola: quello scelto e' bianco pieno.
class PillChips extends StatelessWidget {
  const PillChips({super.key, required this.labels, required this.selected, required this.onTap});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 64,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (context, i) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final on = i == selected;
          final bg = on ? (dark ? Colors.white : Colors.black) : glass(p, context);
          final fg = on ? (dark ? Colors.black : Colors.white) : p.text;
          return Material(
            color: bg,
            borderRadius: BorderRadius.circular(25),
            child: InkWell(
              borderRadius: BorderRadius.circular(25),
              onTap: () => onTap(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Center(
                  child: Text(labels[i], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: fg)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Un elemento del carosello in evidenza.
class CarouselItem {
  const CarouselItem({
    required this.title,
    required this.image,
    required this.onOpen,
    this.kicker = '',
    this.meta = '',
    this.description = '',
    this.action = 'Vedi',
    this.actionIcon = Icons.arrow_forward,
  });

  final String title;
  final String? image;
  final VoidCallback onOpen;
  final String kicker;
  final String meta;
  final String description;
  final String action;
  final IconData actionIcon;
}

/// Carosello "a ventaglio": copertina grande arrotondata con le successive impilate dietro,
/// poi etichetta colorata, titolo, dettagli, pulsante bianco, frecce e puntini.
class StackedCarousel extends StatefulWidget {
  const StackedCarousel({super.key, required this.items});

  final List<CarouselItem> items;

  @override
  State<StackedCarousel> createState() => _StackedCarouselState();
}

class _StackedCarouselState extends State<StackedCarousel> {
  int _i = 0;
  double _drag = 0;

  void _go(int delta) {
    final n = widget.items.length;
    if (n == 0) return;
    setState(() => _i = (_i + delta + n) % n);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    if (_i >= items.length) _i = 0;
    final item = items[_i];
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth - 40;
      final cardW = w * 0.56;
      final cardH = cardW * 1.5;
      final behind = math.min(3, items.length - 1);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onHorizontalDragUpdate: (d) => _drag += d.delta.dx,
            onHorizontalDragEnd: (_) {
              if (_drag.abs() > 40) _go(_drag < 0 ? 1 : -1);
              _drag = 0;
            },
            onTap: item.onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: SizedBox(
                height: cardH,
                width: w,
                child: Stack(
                  children: [
                    for (var k = behind; k >= 1; k--)
                      Positioned(
                        left: cardW - 36 + k * (w - cardW - 10) / 3.6,
                        top: k * cardH * 0.05,
                        bottom: k * cardH * 0.05,
                        width: cardW * 0.62,
                        child: _cover(items[(_i + k) % items.length].image, k, p),
                      ),
                    Positioned(
                      left: 0,
                      top: 0,
                      width: cardW,
                      height: cardH,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: KeyedSubtree(
                          key: ValueKey(_i),
                          child: _cover(item.image, 0, p, label: item.title),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(_i),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.kicker.isNotEmpty)
                    Text(item.kicker,
                        style: TextStyle(color: p.primary, fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: display(34, p.text)),
                  if (item.meta.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(item.meta,
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 16)),
                  ],
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.text.withValues(alpha: 0.75), fontSize: 15, height: 1.45)),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Row(children: [
              _WhitePill(label: item.action, icon: item.actionIcon, onTap: item.onOpen),
              const SizedBox(width: 12),
              GlassButton(icon: Icons.chevron_left, onTap: () => _go(-1)),
              const SizedBox(width: 8),
              GlassButton(icon: Icons.chevron_right, onTap: () => _go(1)),
              const SizedBox(width: 14),
              Expanded(
                child: Wrap(spacing: 5, children: [
                  for (var k = 0; k < math.min(items.length, 8); k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: k == _i % 8 ? 22 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: k == _i % 8 ? p.primary : p.muted.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ],
      );
    });
  }

  Widget _cover(String? image, int depth, Palette p, {String label = ''}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(depth == 0 ? 30 : 26),
        color: p.surface,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(-6, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: depth == 0
          ? null
          : BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              color: Colors.black.withValues(alpha: 0.12 * depth),
            ),
      child: NetImage(image, label: label),
    );
  }
}

class _WhitePill extends StatelessWidget {
  const _WhitePill({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFFF2F1F5) : Colors.black;
    final fg = dark ? Colors.black : Colors.white;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ),
      ),
    );
  }
}

/// Titolo di sezione ("Continua a leggere", "In arrivo").
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 12, 10),
      child: Row(children: [
        Expanded(child: Text(text, style: display(24, p.text))),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ]),
    );
  }
}

/// Barra delle azioni in modalità selezione: quanti scelti, segna visti / non visti, chiudi.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.onSeen,
    required this.onUnseen,
    required this.onClose,
    this.extraLabel,
    this.onExtra,
  });

  final int count;
  final VoidCallback onSeen;
  final VoidCallback onUnseen;
  final VoidCallback onClose;
  final String? extraLabel;
  final VoidCallback? onExtra;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? const Color(0xFF26262C) : Colors.white,
      elevation: 12,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            IconButton(tooltip: 'Chiudi la selezione', onPressed: onClose, icon: const Icon(Icons.close)),
            Expanded(
              child: Text(count == 0 ? 'Tocca i titoli da scegliere' : '$count scelti',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.text)),
            ),
            if (extraLabel != null && count > 0)
              TextButton(onPressed: onExtra, child: Text(extraLabel!)),
          ]),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: count == 0 ? null : onSeen,
                icon: const Icon(Icons.check),
                label: const Text('Visti'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: count == 0 ? null : onUnseen,
                icon: const Icon(Icons.remove_done),
                label: const Text('Non visti'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
