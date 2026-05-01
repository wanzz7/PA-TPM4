import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'dart:async';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  _MapPageState createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  GoogleMapController? _mapController;
  final TextEditingController _searchController = TextEditingController();

  final Color primaryColor = const Color(0xFF800000);
  final LatLng _center = const LatLng(-7.8052, 110.3642);

  StreamSubscription<CompassEvent>? _compassSubscription;
  StreamSubscription<Position>? _positionStream;

  double _direction = 0;
  double _lastBearing = 0;

  bool _isCompassAvailable = true;
  bool _isLikelyEmulator = false;
  bool _isAutoRotate = true;

  LatLng? _currentPosition;
  Set<Polyline> _polylines = {};
  Set<Marker> _displayedMarkers = {};

  final List<Marker> _allMarkers = [
    const Marker(
      markerId: MarkerId('sonobudoyo'),
      position: LatLng(-7.8025, 110.3638),
      infoWindow: InfoWindow(title: 'Museum Sonobudoyo'),
    ),
    const Marker(
      markerId: MarkerId('kraton'),
      position: LatLng(-7.8052, 110.3642),
      infoWindow: InfoWindow(title: 'Kraton Yogyakarta'),
    ),
    const Marker(
      markerId: MarkerId('taman_sari'),
      position: LatLng(-7.8098, 110.3592),
      infoWindow: InfoWindow(title: 'Taman Sari'),
    ),
    const Marker(
      markerId: MarkerId('vredeburg'),
      position: LatLng(-7.8001, 110.3663),
      infoWindow: InfoWindow(title: 'Museum Benteng Vredeburg'),
    ),
    const Marker(
      markerId: MarkerId('affandi'),
      position: LatLng(-7.7827, 110.3962),
      infoWindow: InfoWindow(title: 'Museum Affandi'),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _displayedMarkers = _allMarkers.toSet();
    _initSensors();
  }

  void _initSensors() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    // LOCATION
    _positionStream =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen((Position position) {
          if (!mounted) return;

          setState(() {
            _currentPosition = LatLng(position.latitude, position.longitude);
          });

          _updateMapRotation();
        });

    // KOMPAS
    if (FlutterCompass.events == null) {
      _isCompassAvailable = false;
      return;
    }

    _compassSubscription = FlutterCompass.events!.listen((event) {
      if (!mounted) return;

      if (event.heading == null) {
        _isCompassAvailable = false;
        return;
      }

      if (event.heading!.abs() < 1) {
        _isLikelyEmulator = true;
      }

      setState(() {
        _direction = event.heading!;
        _isCompassAvailable = true;
      });

      _updateMapRotation();
    });
  }

  // 🔥 AUTO ROTATE MAP
  void _updateMapRotation() {
    if (_mapController == null || _currentPosition == null) return;
    if (!_isAutoRotate) return;

    if ((_direction - _lastBearing).abs() < 5) return;

    _lastBearing = _direction;

    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: _currentPosition!,
          zoom: 17,
          bearing: _direction,
          tilt: 45,
        ),
      ),
    );
  }

  void _filterLocations(String query) {
    if (_mapController == null) return;

    if (query.isEmpty) {
      setState(() {
        _displayedMarkers = _allMarkers.toSet();
        _polylines.clear();
      });
      _mapController!.animateCamera(CameraUpdate.newLatLngZoom(_center, 14));
      return;
    }

    final matches = _allMarkers
        .where(
          (m) => (m.infoWindow.title?.toLowerCase() ?? "").contains(
            query.toLowerCase(),
          ),
        )
        .toList();

    if (matches.isNotEmpty) {
      setState(() {
        _displayedMarkers = matches.toSet();
      });
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(matches[0].position, 16),
      );
    }
  }

  void _getRouteTo(LatLng destination) async {
    if (_currentPosition == null) return;

    PolylinePoints polylinePoints = PolylinePoints();

    PolylineResult result = await polylinePoints.getRouteBetweenCoordinates(
      googleApiKey: dotenv.get("MAPS_API_KEY"),
      request: PolylineRequest(
        origin: PointLatLng(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
        ),
        destination: PointLatLng(destination.latitude, destination.longitude),
        mode: TravelMode.driving,
      ),
    );

    if (result.status == 'OK') {
      List<LatLng> coords = result.points
          .map((p) => LatLng(p.latitude, p.longitude))
          .toList();

      setState(() {
        _polylines = {
          Polyline(
            polylineId: const PolylineId("route"),
            points: coords,
            color: Colors.blue,
            width: 6,
          ),
        };
      });
    }
  }

  void _showCompassDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Kompas"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: (_direction * (3.14159 / 180) * -1),
              child: const Icon(Icons.explore, size: 100),
            ),
            const SizedBox(height: 10),
            Text(
              !_isCompassAvailable
                  ? "Kompas tidak tersedia"
                  : _isLikelyEmulator
                  ? "Kompas tidak akurat (emulator)"
                  : "Arah: ${_direction.toStringAsFixed(1)}°",
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _compassSubscription?.cancel();
    _positionStream?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Eksplor Budaya"),
        backgroundColor: primaryColor,
      ),
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: (controller) => _mapController = controller,
            initialCameraPosition: CameraPosition(target: _center, zoom: 14),
            markers: _displayedMarkers,
            polylines: _polylines,
            myLocationEnabled: true,
          ),

          // SEARCH
          Positioned(
            top: 15,
            left: 15,
            right: 15,
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: "Cari lokasi...",
                filled: true,
                fillColor: Colors.white,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => _filterLocations(_searchController.text),
                ),
              ),
            ),
          ),

          // KOMPAS BUTTON
          Positioned(
            top: 80,
            right: 15,
            child: FloatingActionButton.small(
              onPressed: _showCompassDialog,
              child: const Icon(Icons.explore),
            ),
          ),

          // AUTO ROTATE TOGGLE
          Positioned(
            top: 140,
            right: 15,
            child: FloatingActionButton.small(
              backgroundColor: _isAutoRotate ? Colors.green : Colors.grey,
              onPressed: () {
                setState(() {
                  _isAutoRotate = !_isAutoRotate;
                });
              },
              child: const Icon(Icons.screen_rotation),
            ),
          ),
        ],
      ),
    );
  }
}
