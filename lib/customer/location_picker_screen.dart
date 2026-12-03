import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/services/device_location_service.dart';
import 'package:aquaqueu/services/open_street_map_service.dart';

const _zamboangaCity = LatLng(6.9214, 122.0790);

typedef LocationPickerMapBuilder = Widget Function({
  required LatLng initialCenter,
  required LatLng? selectedPoint,
  required ValueChanged<LatLng> onSelect,
  required ValueChanged<DragUpdateDetails> onDragPin,
});

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    this.initialLocation,
    this.initialAddress,
    this.locationService,
    this.mapService,
    this.mapBuilder,
    super.key,
  });

  final DeliveryLocation? initialLocation;
  final String? initialAddress;
  final DeviceLocationService? locationService;
  final OpenStreetMapService? mapService;
  final LocationPickerMapBuilder? mapBuilder;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _mapKey = GlobalKey();
  final _mapController = MapController();
  late final TextEditingController _addressController;
  late final DeviceLocationService _locationService;
  late final OpenStreetMapService _mapService;
  late final bool _ownsMapService;
  LatLng? _selectedPoint;
  bool _isLocating = false;
  bool _isSearching = false;
  bool _mapReady = false;
  bool _searchFailed = false;
  bool _showSettingsAction = false;
  bool _mapUnavailable = false;
  String? _locationMessage;
  String? _searchMessage;

  @override
  void initState() {
    super.initState();
    _locationService =
        widget.locationService ?? GeolocatorDeviceLocationService();
    _addressController = TextEditingController(text: widget.initialAddress);
    _ownsMapService = widget.mapService == null;
    _mapService = widget.mapService ?? OpenStreetMapService();
    final location = widget.initialLocation;
    if (location != null && location.isValid) {
      _selectedPoint = LatLng(location.latitude, location.longitude);
    }
  }

  void _selectPoint(LatLng point) {
    if (!point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude < -90 ||
        point.latitude > 90 ||
        point.longitude < -180 ||
        point.longitude > 180) {
      return;
    }
    setState(() {
      _selectedPoint = point;
      _locationMessage = null;
      _searchMessage = null;
    });
  }

  Future<void> _searchAddress() async {
    setState(() {
      _isSearching = true;
      _searchFailed = false;
      _searchMessage = null;
    });
    try {
      final result = await _mapService.searchAddress(_addressController.text);
      if (!mounted) return;
      _addressController.text = result.label;
      _selectPoint(result.point);
      if (_mapReady) _mapController.move(result.point, 16);
      setState(() {
        _searchMessage = result.label;
        _searchFailed = false;
      });
    } on OpenStreetMapServiceFailure catch (error) {
      if (mounted) {
        setState(() {
          _searchMessage = error.message;
          _searchFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _dragPin(DragUpdateDetails details) {
    final renderObject = _mapKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox) return;
    final localOffset = renderObject.globalToLocal(details.globalPosition);
    _selectPoint(_mapController.camera.screenOffsetToLatLng(localOffset));
  }

  Future<void> _useCurrentLocation() async {
    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Use your current location?'),
        content: const Text(
          'AquaQueue uses your device location only to place a delivery pin. '
          'Your typed address remains required and you can still move the pin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (shouldContinue != true || !mounted) return;

    setState(() {
      _isLocating = true;
      _locationMessage = null;
      _showSettingsAction = false;
    });
    try {
      final location = await _locationService.getCurrentLocation();
      if (!mounted) return;
      final point = LatLng(location.latitude, location.longitude);
      setState(() {
        _selectedPoint = point;
        _isLocating = false;
      });
      if (_mapReady) _mapController.move(point, 16);
    } on LocationAccessFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isLocating = false;
        _showSettingsAction =
            failure.issue == LocationAccessIssue.permanentlyDenied ||
            failure.issue == LocationAccessIssue.servicesDisabled;
        _locationMessage = switch (failure.issue) {
          LocationAccessIssue.denied => 'Location permission was denied. You can still tap or drag the map pin.',
          LocationAccessIssue.permanentlyDenied => 'Location permission is disabled for AquaQueue. Enable it in app settings, or choose a pin on the map.',
          LocationAccessIssue.servicesDisabled => 'Device location services are off. Enable them or choose a pin on the map.',
        };
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLocating = false;
        _locationMessage = 'Current location is unavailable. You can still choose a pin on the map.';
      });
    }
  }

  Future<void> _openSettings() async {
    final opened = await _locationService.openAppSettings();
    if (!opened && mounted) {
      setState(() {
        _locationMessage = 'App settings could not be opened. You can still choose a pin on the map.';
        _showSettingsAction = false;
      });
    }
  }

  void _confirmSelection() {
    final selected = _selectedPoint;
    if (selected == null) return;
    Navigator.of(context).pop(
      DeliveryLocation(
        latitude: selected.latitude,
        longitude: selected.longitude,
      ),
    );
  }

  @override
  void dispose() {
    _addressController.dispose();
    if (_ownsMapService) _mapService.close();
    super.dispose();
  }

  Widget _buildMap() {
    final mapBuilder = widget.mapBuilder;
    if (mapBuilder != null) {
      return mapBuilder(
        initialCenter: _selectedPoint ?? _zamboangaCity,
        selectedPoint: _selectedPoint,
        onSelect: _selectPoint,
        onDragPin: _dragPin,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
        child: FlutterMap(
          key: _mapKey,
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _selectedPoint ?? _zamboangaCity,
            initialZoom: _selectedPoint == null ? 13 : 16,
            onTap: (_, point) => _selectPoint(point),
            onMapReady: () => _mapReady = true,
          ),
          children: [
            if (!_mapUnavailable)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.aquaqueue.app',
                errorTileCallback: (_, _, _) {
                  if (mounted && !_mapUnavailable) {
                    setState(() {
                      _mapUnavailable = true;
                    });
                  }
                },
              ),
            if (_selectedPoint case final point?)
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 56,
                    height: 64,
                    child: GestureDetector(
                      onPanUpdate: _dragPin,
                      child: const Icon(
                        Icons.location_pin,
                        color: AppColors.primary,
                        size: 54,
                      ),
                    ),
                  ),
                ],
              ),
            if (_mapUnavailable)
              Align(
                alignment: Alignment.topCenter,
                child: Card(
                  margin: const EdgeInsets.all(AppSpacing.small),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.small),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Map tiles are unavailable. You can still tap the '
                          'map area or use its center as your pin.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AppSpacing.small,
                          children: [
                            TextButton(
                              onPressed: () =>
                                  setState(() => _mapUnavailable = false),
                              child: const Text('Retry map'),
                            ),
                            TextButton(
                              onPressed: _mapReady
                                  ? () => _selectPoint(
                                      _mapController.camera.center,
                                    )
                                  : null,
                              child: const Text('Use map center'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            RichAttributionWidget(
              attributions: [
                TextSourceAttribution(
                  '© OpenStreetMap contributors',
                  onTap: () => launchUrl(
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pin delivery location'),
        actions: [
          TextButton(
            onPressed: _selectedPoint == null ? null : _confirmSelection,
            child: const Text('Use pin'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.medium),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _addressController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _searchAddress(),
                        decoration: const InputDecoration(
                          labelText: 'Search delivery address',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.small),
                    IconButton.filled(
                      tooltip: 'Find address',
                      onPressed: _isSearching ? null : _searchAddress,
                      icon: _isSearching
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.search),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xSmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Address search shares the entered address with OpenStreetMap.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_searchMessage != null) ...[
                  const SizedBox(height: AppSpacing.xSmall),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _searchMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _searchFailed
                            ? Theme.of(context).colorScheme.error
                            : AppColors.secondaryText,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.small),
                const Text(
                  'Tap the map or drag the pin to mark your delivery location. '
                  'The typed address is still required.',
                ),
                const SizedBox(height: AppSpacing.small),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isLocating ? null : _useCurrentLocation,
                    icon: _isLocating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      _isLocating
                          ? 'Finding location...'
                          : 'Use current location',
                    ),
                  ),
                ),
                if (_locationMessage != null) ...[
                  const SizedBox(height: AppSpacing.xSmall),
                  Text(
                    _locationMessage!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_showSettingsAction)
                  TextButton(
                    onPressed: _openSettings,
                    child: const Text('Open location settings'),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildMap()),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _selectedPoint == null ? null : _confirmSelection,
                  child: Text(
                    _selectedPoint == null
                        ? 'Tap map to place a pin'
                        : 'Confirm delivery location',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
