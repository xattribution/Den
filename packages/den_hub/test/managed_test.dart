import 'package:den_hub/src/managed.dart';
import 'package:test/test.dart';

void main() {
  test('managed capabilities include connectors and cross-family sync but leave basic access and disconnect intact', () {
    for (final path in ['mcp', 'api/v1/actions', 'api/v1/events', 'api/v1/actions/add_items', 'api/v1/families/peer/abc/sync']) {
      expect(Managed.gated(path.split('/')), isTrue, reason: path);
    }
    for (final path in ['ws', 'api/v1/invites', 'api/v1/families/peer/abc/end', 'api/v1/hub/setup', 'api/v1/assistant']) {
      expect(Managed.gated(path.split('/')), isFalse, reason: path);
    }
  });
}
