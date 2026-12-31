import 'package:multicast_dns/multicast_dns.dart';

class DiscoveredTv {
  final String name;
  final String host;
  final int port;

  const DiscoveredTv({
    required this.name,
    required this.host,
    required this.port,
  });
}

class AndroidTvDiscoveryService {
  static const String serviceType = '_androidtvremote2._tcp.local';

  Future<List<DiscoveredTv>> discover({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final client = MDnsClient();
    final devices = <String, DiscoveredTv>{};

    try {
      await client.start();

      await for (final ptr in client.lookup<PtrResourceRecord>(
        ResourceRecordQuery.serverPointer(serviceType),
        timeout: timeout,
      )) {
        await for (final srv in client.lookup<SrvResourceRecord>(
          ResourceRecordQuery.service(ptr.domainName),
          timeout: timeout,
        )) {
          final name = ptr.domainName.split('.').first;

          String? ipv4Address;

          await for (final record in client.lookup<IPAddressResourceRecord>(
            ResourceRecordQuery.addressIPv4(srv.target),
            timeout: timeout,
          )) {
            ipv4Address = record.address.address;
            break;
          }

          if (ipv4Address == null) {
            continue;
          }

          final key = '$ipv4Address:${srv.port}';

          devices[key] = DiscoveredTv(
            name: name,
            host: ipv4Address,
            port: srv.port,
          );
        }
      }

      return devices.values.toList();
    } finally {
      client.stop();
    }
  }
}
