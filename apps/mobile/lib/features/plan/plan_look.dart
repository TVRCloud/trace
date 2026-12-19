import 'package:flutter/widgets.dart';

import '../../core/api/plan_api.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../theme/tokens.dart';

/// A bucket's colour (graphite palette): needs ink (the bulk), wants violet (its own colour, audit H1), savings income
/// green, not sorted a quiet ink step. Always drawn with the bucket's words beside it, never colour alone.
Color bucketColor(AppColors c, Bucket? b) => switch (b) {
  Bucket.need => c.ink,
  Bucket.want => c.want,
  Bucket.savings => c.income,
  null => c.ink3,
};

/// A whole-rupee plan figure, or dots under Hide balance.
String planMoney(int paise, bool hidden) => hidden ? hiddenMoney() : formatWhole(paise);

/// [planMoney] for TalkBack: whole rupees in words, or "hidden".
String planSpoken(int paise, bool hidden) => hidden ? 'hidden' : spokenWhole(paise);
