import 'package:flutter/widgets.dart';

import '../../core/api/plan_api.dart';
import '../../core/money.dart';
import '../../theme/tokens.dart';

/// A bucket's colour (the web's row colour keys): needs indigo, wants amber, savings green, not sorted graphite.
/// Always drawn with the bucket's words beside it, never colour alone.
Color bucketColor(Bucket? b) => switch (b) {
  Bucket.need => RowColors.indigo,
  Bucket.want => RowColors.amber,
  Bucket.savings => RowColors.green,
  null => RowColors.graphite,
};

/// A whole-rupee plan figure, or dots under Hide balance.
String planMoney(int paise, bool hidden) => hidden ? hiddenMoney() : formatRupees(paise);

/// [planMoney] for TalkBack: whole rupees in words, or "hidden".
String planSpoken(int paise, bool hidden) => hidden ? 'hidden' : spokenPaise(roundHalfAway(paise, 100) * 100);
