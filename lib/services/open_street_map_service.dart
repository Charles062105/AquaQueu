import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class OpenStreetMapServiceFailure implements Exception {
  const OpenStreetMapServiceFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class MapSearchResult {
  const MapSearchResult({required this.label, required this.point});

  final String label;
  final LatLng point;
}

class DrivingRoute {
  DrivingRoute({
    required List<LatLng> points,
    required this.distanceMeters,
    required this.durationSeconds,
  }) : points = List.unmodifiable(points);

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
}

class OpenStreetMapService {
  OpenStreetMapService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const _userAgent = 'AquaQueue/1.0 (com.aquaqueue.app)';
  static const _requestTimeout = Duration(seconds: 15);
  static const _minimumGeocodingInterval = Duration(seconds: 1);
  static Future<void> _geocodingQueue = Future<void>.value();
  static DateTime? _lastGeocodingRequest;

  final http.Client _client;
  final bool _ownsClient;

  Future<MapSearchResult> searchAddress(String address) async {
    final query = address.trim();
    if (query.isEmpty) {
      throw const OpenStreetMapServiceFailure(
        'Enter an address to search for.',
      );
    }

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'format': 'jsonv2',
      'limit': '1',
      'q': query,
    });
    await _waitForGeocodingTurn();
    final response = await _get(uri);
    final decoded = _decodeJson(response.body);
    if (decoded is! List || decoded.isEmpty) {
      throw const OpenStreetMapServiceFailure(
        'No matching address was found. Adjust the address or place the pin manually.',
      );
    }

    final first = decoded.first;
    if (first is! Map<String, dynamic>) {
      throw const OpenStreetMapServiceFailure(
        'The address search returned an invalid result.',
      );
    }
    final latitude = double.tryParse(first['lat']?.toString() ?? '');
    final longitude = double.tryParse(first['lon']?.toString() ?? '');
    final label = first['display_name'];
    if (latitude == null ||
        longitude == null ||
        label is! String ||
        !_isValidCoordinates(latitude, longitude)) {
      throw const OpenStreetMapServiceFailure(
        'The address search returned invalid coordinates.',
      );
    }
    return MapSearchResult(label: label, point: LatLng(latitude, longitude));
  }

  Future<DrivingRoute> getDrivingRoute({
    required LatLng start,
    required LatLng destination,
  }) async {
    if (!_isValidPoint(start) || !_isValidPoint(destination)) {
      throw const OpenStreetMapServiceFailure(
        'A valid shop and delivery location are required to calculate a route.',
      );
    }

    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/'
          '${start.longitude},${start.latitude};'
          '${destination.longitude},${destination.latitude}',
      {'overview': 'full', 'geometries': 'geojson', 'steps': 'false'},
    );
    final response = await _get(uri);
    final decoded = _decodeJson(response.body);
    if (decoded is! Map<String, dynamic> || decoded['code'] != 'Ok') {
      throw const OpenStreetMapServiceFailure(
        'No driving route is available for these locations.',
      );
    }
    final routes = decoded['routes'];
    if (routes is! List || routes.isEmpty || routes.first is! Map) {
      throw const OpenStreetMapServiceFailure(
        'The routing service returned no route.',
      );
    }
    final route = routes.first as Map<String, dynamic>;
    final geometry = route['geometry'];
    final coordinates = geometry is Map ? geometry['coordinates'] : null;
    final distance = route['distance'];
    final duration = route['duration'];
    if (coordinates is! List ||
        coordinates.length < 2 ||
        distance is! num ||
        duration is! num ||
        !distance.isFinite ||
        !duration.isFinite) {
      throw const OpenStreetMapServiceFailure(
        'The routing service returned an invalid route.',
      );
    }

    final points = <LatLng>[];
    for (final coordinate in coordinates) {
      if (coordinate is! List ||
          coordinate.length < 2 ||
          coordinate[0] is! num ||
          coordinate[1] is! num) {
        throw const OpenStreetMapServiceFailure(
          'The routing service returned invalid route coordinates.',
        );
      }
      final point = LatLng(
        (coordinate[1] as num).toDouble(),
        (coordinate[0] as num).toDouble(),
      );
      if (!_isValidPoint(point)) {
        throw const OpenStreetMapServiceFailure(
          'The routing service returned invalid route coordinates.',
        );
      }
      points.add(point);
    }

    return DrivingRoute(
      points: points,
      distanceMeters: distance.toDouble(),
      durationSeconds: duration.toDouble(),
    );
  }

  Future<http.Response> _get(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(_requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw OpenStreetMapServiceFailure(
          response.statusCode == 429
              ? 'The map service is busy. Wait a moment and try again.'
              : 'The map service is temporarily unavailable (${response.statusCode}).',
        );
      }

      return response;
    } on http.ClientException {
      throw const OpenStreetMapServiceFailure(
        'Could not reach the map service. Check your connection and try again.',
      );
    } on TimeoutException {
      throw const OpenStreetMapServiceFailure(
        'The map service took too long to respond. Try again.',
      );
    }
  }

  Future<void> _waitForGeocodingTurn() async {
    final previous = _geocodingQueue;
    final turn = Completer<void>();
    _geocodingQueue = turn.future;
    await previous;
    final lastRequest = _lastGeocodingRequest;
    if (lastRequest != null) {
      final elapsed = DateTime.now().difference(lastRequest);
      final remaining = _minimumGeocodingInterval - elapsed;
      if (remaining > Duration.zero) await Future<void>.delayed(remaining);
    }
    _lastGeocodingRequest = DateTime.now();
    turn.complete();
  }

  Object? _decodeJson(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      throw const OpenStreetMapServiceFailure(
        'The map service returned an unreadable response.',
      );
    }
  }

  bool _isValidPoint(LatLng point) =>
      _isValidCoordinates(point.latitude, point.longitude);

  bool _isValidCoordinates(double latitude, double longitude) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  void close() {
    if (_ownsClient) _client.close();
  }
}
