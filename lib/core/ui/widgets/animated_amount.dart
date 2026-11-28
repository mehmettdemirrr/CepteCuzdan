import 'package:flutter/material.dart';

import '../../format/money.dart';
import '../../models/enums.dart';
import 'amount_text.dart';

/// [AmountText] gibi yazar ama tutar sayarak yükselir (600 ms). Değer
/// değişince eski değerden yenisine gider. Ekran okuyucu her zaman son
/// değeri duyar; "Animasyonları kaldır" açıkken doğrudan son değer görünür.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(this.kurus, {super.key, this.type, this.style});

  final int kurus;
  final TxType? type;
  final TextStyle? style;

  static const duration = Duration(milliseconds: 600);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: spokenAmount(kurus, type: type),
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<int>(
          // begin yalnızca ilk çizimde kullanılır; sonraki değişikliklerde
          // animasyon o anki değerden başlar.
          tween: IntTween(begin: still ? kurus : 0, end: kurus),
          duration: still ? Duration.zero : duration,
          curve: Curves.easeOutCubic,
          builder: (_, value, _) => AmountText(value, type: type, style: style),
        ),
      ),
    );
  }
}
