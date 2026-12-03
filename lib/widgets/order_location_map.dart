import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/services/open_street_map_service.dart';

class OrderLocationMap extends StatefulWidget {
  const OrderLocationMap({
    required this.location,
    this.showOpenInMaps = false,
    this.storeAddress = const String.fromEnvironment('AQUAQUEUE_STORE_ADDRESS'),
    this.mapService,
    super.key,
  });

  final DeliveryLocation location;
  final bool showOpenInMaps;
  final String storeAddress;
  final OpenStreetMapService? mapService;

  @override
  State<OrderLocationMap> createState() => _OrderLocationMapState();
}

class _OrderLocationMapState extends State<OrderLocationMap> {
  final _mapController = MapController();
  late final OpenStreetMapService _mapService;
  late final bool _ownsMapService;
  DrivingRoute? _route;
  LatLng? _routeStart;
  bool _mapReady = false;
  bool _isLoadingRoute = false;
  bool _mapUnavailable = false;

  @override
  void initState() {
    super.initState();
    _ownsMapService = widget.mapService == null;
    _mapService = widget.mapService ?? OpenStreetMapService();
  }

  @override
  void dispose() {
    if (_ownsMapService) _mapService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.location.isValid
        ? LatLng(widget.location.latitude, widget.location.longitude)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 190,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
                color: AppColors.background,
              ),
              child: point == null || _mapUnavailable
                  ? _MapFallback(
                      point: point,
                      onOpenInMaps: widget.showOpenInMaps && point != null
                          ? () => _openInMaps(context, point)
                          : null,
                    )
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: point,
                        initialZoom: 15,
                        onMapReady: () => _mapReady = true,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.aquaqueue.app',
                          errorTileCallback: (_, _, _) {
                            if (!mounted) return;
                            setState(() {
                              _mapUnavailable = true;
                              _mapReady = false;
                            });
                          },
                        ),
                        if (_route case final route?)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: route.points,
                                strokeWidth: 5,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        if (_routeStart case final start?)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: start,
                                width: 40,
                                height: 48,
                                child: const Icon(
                                  Icons.store,
                                  color: AppColors.darkBlue,
                                  size: 36,
                                ),
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: point,
                              width: 44,
                              height: 52,
                              child: const Icon(
                                Icons.location_pin,
                                color: AppColors.primary,
                                size: 44,
                              ),
                            ),
                          ],
                        ),
                        const RichAttributionWidget(
                          attributions: [
                            TextSourceAttribution(
                              '© OpenStreetMap contributors',
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (point != null && widget.storeAddress.trim().isNotEmpty) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _isLoadingRoute
                  ? null
                  : () => _showDrivingRoute(point),
              icon: _isLoadingRoute
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.directions_car_outlined),
              label: Text(
                _isLoadingRoute
                    ? 'Finding driving route...'
                    : 'Show driving route from shop',
              ),
            ),
          ),
          Text(
            'Route lookup sends the shop address and delivery pin to the public routing service.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (_route != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xSmall),
            child: Text(
              'Approx. ${(_route!.distanceMeters / 1000).toStringAsFixed(1)} km · '
              '${(_route!.durationSeconds / 60).round()} min driving',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        if (widget.showOpenInMaps && point != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _openInMaps(context, point),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Open in Maps'),
            ),
          ),
      ],
    );
  }

  Future<void> _showDrivingRoute(LatLng destination) async {
    setState(() {
      _isLoadingRoute = true;
      _route = null;
      _routeStart = null;
    });
    try {
      final shop = await _mapService.searchAddress(widget.storeAddress);
      final route = await _mapService.getDrivingRoute(
        start: shop.point,
        destination: destination,
      );
      if (!mounted) return;
      setState(() {
        _route = route;
        _routeStart = shop.point;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_mapReady || route.points.isEmpty) return;
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(route.points),
            padding: const EdgeInsets.all(AppSpacing.medium),
          ),
        );
      });
    } on OpenStreetMapServiceFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isLoadingRoute = false);
    }
  }

  Future<void> _openInMaps(BuildContext context, LatLng point) async {
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${point.latitude},${point.longitude}',
    });
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a maps app.')),
        );
      }
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a maps app.')),
        );
      }
    }
  }
}

class _MapFallback extends StatelessWidget {
  const _MapFallback({required this.point, this.onOpenInMaps});

  final LatLng? point;
  final VoidCallback? onOpenInMaps;

  @override
  Widget build(BuildContext context) {
    final coordinates = point == null
        ? 'Location unavailable'
        : '${point!.latitude.toStringAsFixed(4)}, ${point!.longitude.toStringAsFixed(4)}';

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.medium),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.map_outlined, size: 40, color: AppColors.primary),
          const SizedBox(height: AppSpacing.small),
          Text(
            'Map preview unavailable',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primaryText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xSmall),
          Text(
            coordinates,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.secondaryText),
          ),
          if (onOpenInMaps != null) ...[
            const SizedBox(height: AppSpacing.small),
            TextButton.icon(
              onPressed: onOpenInMaps,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open in Maps'),
            ),
          ],
        ],
      ),
    );
  }
}
