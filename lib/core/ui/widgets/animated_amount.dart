import 'package:flutter/material.dart';

import '../../format/money.dart';
import '../../models/enums.dart';
import 'amount_text.dart';

/// [AmountText] gibi yazar ama tutar sayarak yükselir (600 ms). Değer
/// değişince eski değerden yenisine gider. Ekran okuyucu her zaman son
/// değeri duyar; "Animasyonları kaldır" açıkken doğrudan son değer görünür.
/// Tembel listede öğesini canlı tutar: kaydırıp dönünce 0'dan yeniden saymaz.
class AnimatedAmount extends StatefulWidget {
  const AnimatedAmount(this.kurus, {super.key, this.type, this.style});

  final int kurus;
  final TxType? type;
  final TextStyle? style;

  static const duration = Duration(milliseconds: 600);

  @override
  State<AnimatedAmount> createState() => _AnimatedAmountState();
}

class _AnimatedAmountState extends State<AnimatedAmount>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final kurus = widget.kurus;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: spokenAmount(kurus, type: widget.type),
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<int>(
          // begin yalnızca ilk çizimde kullanılır; sonraki değişikliklerde
          // animasyon o anki değerden başlar.
          tween: IntTween(begin: still ? kurus : 0, end: kurus),
          duration: still ? Duration.zero : AnimatedAmount.duration,
          curve: Curves.easeOutCubic,
          builder: (_, value, _) =>
              AmountText(value, type: widget.type, style: widget.style),
        ),
      ),
    );
  }
}
