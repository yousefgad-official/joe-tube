import 'dart:io';

import '../../data/platform/network_status.dart';

/// The three facts that decide whether yt-dlp can reach the network on a given
/// phone: what the app sees as the transport, whether DNS gives an IPv4 answer,
/// and whether it gives an IPv6 answer the phone may not be able to route.
///
/// It goes into the details panel next to the raw yt-dlp text, so a screenshot
/// is enough to stop guessing.
class Diagnostics {
  const Diagnostics._();

  static Future<String> network() async {
    final String transport = await const NetworkStatus().transport();
    String v4 = 'no';
    String v6 = 'no';
    String note = '';
    try {
      final List<InternetAddress> addresses =
          await InternetAddress.lookup('www.youtube.com').timeout(const Duration(seconds: 8));
      v4 = addresses.any((InternetAddress a) => a.type == InternetAddressType.IPv4) ? 'yes' : 'no';
      v6 = addresses.any((InternetAddress a) => a.type == InternetAddressType.IPv6) ? 'yes' : 'no';
    } catch (error) {
      note = ' (DNS: $error)';
    }
    return 'transport=$transport ipv4_resolves=$v4 ipv6_resolves=$v6$note';
  }
}
