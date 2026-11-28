import 'package:flutter/material.dart';

/// Çocuğunu saydamdan görünüre ve biraz aşağıdan yerine getirir (250 ms).
/// [index] sıradaki yerini verir: her sıra 40 ms sonra başlar. Gecikme
/// zamanlayıcıyla değil aynı animasyonun içinde (`Interval`) yapılır, böylece
/// testlerde bekleyen zamanlayıcı kalmaz. "Animasyonları kaldır" açıkken
/// çocuk ilk karede yerindedir. Tembel listede ([ListView]) öğesini canlı
/// tutar; aşağı kaydırıp dönünce animasyon yeniden oynamaz.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  static const duration = Duration(milliseconds: 250);
  static const step = Duration(milliseconds: 40);

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  // Tembel listede kaydırıp dönünce yeniden oynamasın: öğe canlı tutulur.
  @override
  bool get wantKeepAlive => true;

  late final AnimationController _c;
  late final Animation<double> _t;
  late final Animation<Offset> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final delay = FadeSlideIn.step * widget.index;
    final total = delay + FadeSlideIn.duration;
    _c = AnimationController(vsync: this, duration: total);
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: Curves.easeOutCubic,
      ),
    );
    // Kart yüksekliğinin %5'i: tipik kartta 8–12 dp.
    _slide = Tween(begin: const Offset(0, 0.05), end: Offset.zero).animate(_t);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FadeTransition(
      opacity: _t,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
