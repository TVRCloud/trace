import 'package:flutter/material.dart';

import '../core/legal.dart';

/// Opens a legal page, or tells the person it could not be opened.
Future<void> showLegal(BuildContext context, LegalPage page) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await openLegal(page);
  if (!ok) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text("Couldn't open the ${page.title.toLowerCase()}. Check your connection.")));
  }
}

/// "By creating an account you agree to the Terms of use and Privacy policy", the two names being links. One short
/// wrapping line, so it fits the sign-up card on a small phone.
class LegalAgreement extends StatelessWidget {
  const LegalAgreement({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final link = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      textStyle: t.bodySmall,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('You agree to the ', style: t.bodySmall),
        TextButton(style: link, onPressed: () => showLegal(context, LegalPage.terms), child: const Text('Terms')),
        Text(' and ', style: t.bodySmall),
        TextButton(style: link, onPressed: () => showLegal(context, LegalPage.privacy), child: const Text('Privacy policy')),
      ],
    );
  }
}
