import 'package:porelo_frontend/src/app/settings.dart';

import 'host_organization.dart' show hostKey;

/// The kept setup of a given server.
const signedSetup = HostUpRecord(
  host: 'orchard',
  hostName: 'orchard',
  givenAddress: '203.0.113.7',
  givenHostKey: hostKey,
  publicKey: '/keys/person.pub',
);
