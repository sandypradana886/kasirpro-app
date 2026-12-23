import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_theme.dart';
import 'receipt_doc.dart';

/// Desain struk digital. Dipakai untuk pratinjau di aplikasi dan gambar yang
/// dikirim ke WhatsApp. Selalu terang seperti kertas, juga saat mode gelap.
class ReceiptCard extends StatelessWidget {
  const ReceiptCard({super.key, required this.doc, required this.accent, this.logo});

  final ReceiptDoc doc;

  /// Warna jenis usaha.
  final Color accent;

  /// Logo yang sudah siap digambar; bila null, dipakai inisial nama toko.
  final ui.Image? logo;

  static const _ink = Color(0xFF1B2421), _muted = Color(0xFF5B6763), _line = Color(0xFFD5DCD9);

  @override
  Widget build(BuildContext context) {
    final d = doc;
    final tint = Color.alphaBlend(accent.withValues(alpha: 0.08), Colors.white);
    final (stampColor, stampBg) = switch (d.stampTone) {
      StampTone.good => (const Color(0xFF05603A), const Color(0xFFD8F5E5)),
      StampTone.warning => (const Color(0xFF8A4B00), const Color(0xFFFFEBC8)),
      StampTone.bad => (const Color(0xFFB42318), const Color(0xFFFDE3E0)),
    };

    Widget row(String l, String r, {TextStyle? style, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: TextStyle(color: color ?? _muted).merge(style)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(r,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontWeight: FontWeight.w500, color: color ?? _ink).merge(style)),
            ),
          ]),
        );
    const dash = Padding(
        padding: EdgeInsets.symmetric(vertical: 12), child: SizedBox(height: 1, child: CustomPaint(painter: _Dash())));

    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Container(
        color: accent,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(children: [
          if (logo != null)
            Container(
              constraints: const BoxConstraints(maxHeight: 76, maxWidth: 200),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: RawImage(image: logo, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
            )
          else
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Text(
                d.storeName.trim().isEmpty ? 'K' : d.storeName.trim().characters.first.toUpperCase(),
                style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w800, color: accent),
              ),
            ),
          const SizedBox(height: 10),
          Text(d.storeName,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white)),
          for (final s in [d.address, d.contact])
            if (s.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(s, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.white)),
              ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d.title} ${d.number}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                Text(d.date, style: const TextStyle(fontSize: 12.5, color: _muted)),
              ]),
            ),
            if (d.stamp != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: stampBg, borderRadius: BorderRadius.circular(20)),
                child: Text(d.stamp!,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: stampColor)),
              ),
          ]),
          if (d.meta.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final (k, v) in d.meta) row(k, v),
          ],
          dash,
          for (final (n, i) in d.items.indexed) ...[
            if (n > 0) const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(i.detail.replaceAll(' x ', ' × '), style: const TextStyle(color: _muted)),
                  if (i.discount != null)
                    Text('Diskon ${i.discount}', style: const TextStyle(color: Color(0xFF05603A))),
                  for (final s in i.notes) Text(s, style: const TextStyle(fontSize: 12.5, color: _muted)),
                ]),
              ),
              const SizedBox(width: 12),
              Text(i.amount, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          ],
          dash,
          for (final (k, v) in d.sums) row(k, v),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Text('Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(d.total,
                      style: TextStyle(
                        fontSize: 23,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: accent,
                        decoration: d.voided ? TextDecoration.lineThrough : null,
                      )),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          for (final (k, v) in d.payments) row(k, v),
          if (d.highlight case (final k, final v))
            row(k, v,
                color: d.stampTone == StampTone.warning ? stampColor : _ink,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
          if (d.extras.isNotEmpty) ...[
            dash,
            for (final e in d.extras) Text(e, style: const TextStyle(color: _muted)),
          ],
          if (d.savings != null || d.footer.isNotEmpty) dash,
          if (d.savings != null)
            Text('Anda hemat ${d.savings}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF05603A))),
          if (d.footer.isNotEmpty)
            Text(d.footer, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w500)),
        ]),
      ),
    ]);

    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontSize: 13,
          height: 1.45,
          color: _ink,
          decoration: TextDecoration.none,
          fontFeatures: [ui.FontFeature.tabularFigures()],
        ),
        child: PhysicalShape(
          clipper: const _Paper(),
          color: Colors.white,
          elevation: 2,
          shadowColor: const Color(0x55000000),
          clipBehavior: Clip.antiAlias,
          child: body,
        ),
      ),
    );
  }
}

/// Garis putus-putus.
class _Dash extends CustomPainter {
  const _Dash();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = ReceiptCard._line
      ..strokeWidth = 1.2;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset((x + 4).clamp(0, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash old) => false;
}

/// Kertas dengan sudut atas membulat dan sobekan bergerigi di bawah.
class _Paper extends CustomClipper<Path> {
  const _Paper();
  @override
  Path getClip(Size s) {
    const r = Radius.circular(16);
    const depth = 7.0;
    final teeth = (s.width / 14).round();
    final w = s.width / teeth;
    final p = Path()
      ..moveTo(0, 16)
      ..arcToPoint(const Offset(16, 0), radius: r)
      ..lineTo(s.width - 16, 0)
      ..arcToPoint(Offset(s.width, 16), radius: r)
      ..lineTo(s.width, s.height - depth);
    for (var i = teeth; i > 0; i--) {
      p
        ..lineTo((i - 0.5) * w, s.height)
        ..lineTo((i - 1) * w, s.height - depth);
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Paper old) => false;
}

Future<ui.Image?> decodeReceiptLogo(Uint8List? bytes) async {
  if (bytes == null) return null;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

/// [ReceiptCard] untuk ditaruh di layar; logo dibaca di latar.
class ReceiptPreview extends StatefulWidget {
  const ReceiptPreview({super.key, required this.doc, required this.accent});
  final ReceiptDoc doc;
  final Color accent;

  @override
  State<ReceiptPreview> createState() => _ReceiptPreviewState();
}

class _ReceiptPreviewState extends State<ReceiptPreview> {
  ui.Image? _logo;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ReceiptPreview old) {
    super.didUpdateWidget(old);
    final a = old.doc.logo, b = widget.doc.logo;
    if (a?.length != b?.length || (a != null && a.hashCode != b.hashCode)) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    final image = await decodeReceiptLogo(widget.doc.logo);
    if (!mounted || request != _request) {
      image?.dispose();
      return;
    }
    if (image == null && _logo == null) return;
    setState(() {
      _logo?.dispose();
      _logo = image;
    });
  }

  @override
  void dispose() {
    _logo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ReceiptCard(doc: widget.doc, accent: widget.accent, logo: _logo),
        ),
      );
}

/// Lembar pratinjau struk/nota.
Future<void> showReceiptSheet(BuildContext context, ReceiptDoc doc, Color accent) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: ReceiptPreview(doc: doc, accent: accent),
      ),
    );

/// Menggambar struk menjadi PNG tanpa menampilkannya di layar.
Future<Uint8List> renderReceiptPng(ReceiptDoc doc, Color accent) async {
  const width = 380.0;
  final logo = await decodeReceiptLogo(doc.logo);
  final boundary = RenderRepaintBoundary();
  final view = RenderView(
    view: WidgetsBinding.instance.platformDispatcher.views.first,
    child: boundary,
    configuration: const ViewConfiguration(
      logicalConstraints: BoxConstraints(minWidth: width, maxWidth: width),
      devicePixelRatio: 1,
    ),
  );
  final pipeline = PipelineOwner()..rootNode = view;
  final owner = BuildOwner(focusManager: FocusManager(), onBuildScheduled: () {});
  view.prepareInitialFrame();
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: ColoredBox(
          color: const Color(0xFFE9EDEB),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: ReceiptCard(doc: doc, accent: accent, logo: logo),
          ),
        ),
      ),
    ),
  ).attachToRenderTree(owner);
  try {
    owner
      ..buildScope(root)
      ..finalizeTree();
    pipeline
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
    // Struk sangat panjang diperkecil agar tidak melewati batas tekstur GPU.
    final ratio = (8000 / boundary.size.height).clamp(0.5, 3.0);
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  } finally {
    pipeline.rootNode = null;
    logo?.dispose();
  }
}
