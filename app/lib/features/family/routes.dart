import 'package:go_router/go_router.dart';

import 'screens/access_ended_screen.dart';
import 'screens/family_screen.dart';
import 'screens/seating_screen.dart';

/// `/family`, and `/family/member/:id` for one person's page. Adding devices lives in Advanced
/// now: the old `/family/devices/add` links land there, with the [addDevice] pages other
/// features keep under it.
GoRoute familyRoute({List<RouteBase> addDevice = const []}) => GoRoute(
      path: '/family',
      builder: (_, _) => const FamilyScreen(),
      routes: [
        GoRoute(
          path: 'devices/add',
          // The page itself (not one under it), here or under a family (`/l/<log>/family/...`).
          redirect: (_, s) => s.matchedLocation.endsWith('/family/devices/add') ? '/settings/advanced/hub' : null,
          routes: addDevice,
        ),
        GoRoute(path: 'seating', builder: (_, _) => const SeatingScreen()),
        GoRoute(path: 'member/:id', builder: (_, s) => FamilyScreen(selected: s.pathParameters['id'])),
      ],
    );

/// `/ended`: a sitter's device after their last day.
GoRoute accessEndedRoute() => GoRoute(path: '/ended', builder: (_, _) => const AccessEndedScreen());
