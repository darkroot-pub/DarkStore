import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/supabase/sb.dart';

/// Is the banner auction switched ON by the admin? Used only to decide whether the "Promote your app" card is
/// shown. One tiny read per app session (the provider is kept alive), never a poll. When the answer cannot be
/// read, or the admin never saved the auction settings, the card is shown: the auction page itself explains a
/// closed auction in words.
final auctionOpenProvider = FutureProvider<bool>((ref) async {
  try {
    final r = Sb.rows(await Sb.c.from('app_config').select('value').eq('key', 'auctionConfig').limit(1));
    if (r.isEmpty) return true;
    final v = r.first['value'];
    return !(v is Map && v['enabled'] == false);
  } catch (_) {
    return true;
  }
});
