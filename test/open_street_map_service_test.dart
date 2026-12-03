import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:aquaqueu/services/open_street_map_service.dart';

void main() {
  test('address search returns the first matching point', () async {
    final service = OpenStreetMapService(
      client: MockClient((request) async {
        expect(request.url.host, 'nominatim.openstreetmap.org');
        expect(request.url.queryParameters['q'], 'Davao City');
        expect(request.headers['User-Agent'], contains('AquaQueue'));
        return http.Response(
          jsonEncode([
            {
              'display_name': 'Davao City, Philippines',
              'lat': '7.0731',
              'lon': '125.6128',
            },
          ]),
          200,
        );
      }),
    );

    final result = await service.searchAddress(' Davao City ');

    expect(result.label, 'Davao City, Philippines');
    expect(result.point, const LatLng(7.0731, 125.6128));
  });

  test('address search reports an empty result clearly', () async {
    final service = OpenStreetMapService(
      client: MockClient((_) async => http.Response('[]', 200)),
    );

    await expectLater(
      service.searchAddress('unknown place'),
      throwsA(
        isA<OpenStreetMapServiceFailure>().having(
          (error) => error.message,
          'message',
          contains('No matching address'),
        ),
      ),
    );
  });

  test(
    'driving route decodes coordinates in latitude-longitude order',
    () async {
      final service = OpenStreetMapService(
        client: MockClient((request) async {
          expect(request.url.host, 'router.project-osrm.org');
          expect(request.url.path, contains('125.5,7.0;125.6,7.1'));
          return http.Response(
            jsonEncode({
              'code': 'Ok',
              'routes': [
                {
                  'distance': 1500,
                  'duration': 240,
                  'geometry': {
                    'coordinates': [
                      [125.5, 7.0],
                      [125.55, 7.05],
                      [125.6, 7.1],
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
      );

      final route = await service.getDrivingRoute(
        start: const LatLng(7.0, 125.5),
        destination: const LatLng(7.1, 125.6),
      );

      expect(route.points, const [
        LatLng(7.0, 125.5),
        LatLng(7.05, 125.55),
        LatLng(7.1, 125.6),
      ]);
      expect(route.distanceMeters, 1500);
      expect(route.durationSeconds, 240);
    },
  );

  test('driving route rejects invalid coordinates before making a request', () {
    final service = OpenStreetMapService(
      client: MockClient((_) async => throw StateError('Unexpected request')),
    );

    expect(
      service.getDrivingRoute(
        start: const LatLng(91, 125.5),
        destination: const LatLng(7.1, 125.6),
      ),
      throwsA(isA<OpenStreetMapServiceFailure>()),
    );
  });
}
