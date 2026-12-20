import 'dart:async';

import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../services/places_service.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';

import 'package:geolocator/geolocator.dart';

class LocationAutocompleteField extends StatefulWidget {
  const LocationAutocompleteField({
    super.key,
    required this.label,
    required this.icon,
    required this.onSelected,
    this.selectedLocation,
    this.currentLatitude,
    this.currentLongitude,
    this.enabled = true,
    this.onPinTap,
    this.placesService,
    this.locationFilter,
    this.onChanged,
    this.searchLatitude,
    this.searchLongitude,
    this.showCurrentLocation = true,
  });

  final String label;
  final IconData icon;
  final ValueChanged<SelectedLocation> onSelected;
  final SelectedLocation? selectedLocation;
  final double? currentLatitude;
  final double? currentLongitude;
  final bool enabled;
  final VoidCallback? onPinTap;
  final PlacesService? placesService;
  final bool Function(SelectedLocation)? locationFilter;
  final VoidCallback? onChanged;
  final double? searchLatitude, searchLongitude;
  final bool showCurrentLocation;

  @override
  State<LocationAutocompleteField> createState() =>
      _LocationAutocompleteFieldState();
}

class _LocationAutocompleteFieldState extends State<LocationAutocompleteField> {
  final _controller = TextEditingController();
  late final PlacesService _places = widget.placesService ?? PlacesService();
  Timer? _debounce;
  late String _sessionToken;
  Position? _cachedPosition;
  Future<Position?>? _positionFuture;
  List<PlaceSuggestion> _suggestions = [];
  bool _isLoading = false;
  String? _error;
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _sessionToken = _places.createSessionToken();
    _controller.text = widget.selectedLocation?.name ?? '';
  }

  void _showSuggestionsOverlay() {
    _removeSuggestionsOverlay();

    if (_suggestions.isEmpty) return;

    final fieldWidth = (context.findRenderObject() as RenderBox).size.width;
    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          width: fieldWidth,
          child: CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            offset: const Offset(0, 58),
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 240),
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.smallRadius,
                  boxShadow: KhidmaLayout.cardShadow,
                ),
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final suggestion = _suggestions[index];

                    return Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        leading: Icon(
                          Icons.location_on_outlined,
                          color: context.khidma.primary,
                        ),
                        title: Text(
                          suggestion.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          suggestion.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          _select(suggestion);
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _removeSuggestionsOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  void didUpdateWidget(covariant LocationAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedLocation != oldWidget.selectedLocation && !_isLoading) {
      if (widget.selectedLocation != null) {
        _controller.text = widget.selectedLocation!.name;
      }
    }
  }

  void _onChanged(String input) {
    _debounce?.cancel();
    _searchSeq++;
    widget.onChanged?.call();
    _removeSuggestionsOverlay();
    setState(() {
      _suggestions = [];
      _isLoading = false;
    });
    if (input.trim().length < 2) {
      setState(() {
        _suggestions = [];
        _error = null;
      });
      _removeSuggestionsOverlay();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(input));
  }

  Future<void> _search(String input) async {
    final seq = ++_searchSeq;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      double? latitude = widget.searchLatitude ?? widget.currentLatitude;
      double? longitude = widget.searchLongitude ?? widget.currentLongitude;

      // Jika parent belum membekalkan koordinat, dapatkan GPS sendiri.
      if (latitude == null || longitude == null) {
        final position = await _getPosition();

        if (!mounted || seq != _searchSeq) return;

        latitude = position?.latitude ?? widget.currentLatitude;
        longitude = position?.longitude ?? widget.currentLongitude;
      }

      if (latitude == null || longitude == null) {
        throw const PlacesException(
          'Current location unavailable. Please check your location permission and try again.',
        );
      }

      var suggestions = await _places.autocomplete(
        input: input,
        sessionToken: _sessionToken,
        latitude: latitude,
        longitude: longitude,
      );

      if (!mounted || seq != _searchSeq) return;

      if (widget.locationFilter != null) {
        final checked = await Future.wait(
          suggestions.take(5).map((suggestion) async {
            final location = await _places.getPlaceDetails(suggestion.placeId);
            return widget.locationFilter!(location) ? suggestion : null;
          }),
        );
        if (!mounted || seq != _searchSeq) return;
        suggestions = checked.whereType<PlaceSuggestion>().toList();
      }
      setState(() {
        _suggestions = suggestions;
        _error = suggestions.isEmpty
            ? 'No matching locations. Try another search.'
            : null;
      });
      _showSuggestionsOverlay();
    } on PlacesException catch (error) {
      if (!mounted || seq != _searchSeq) return;

      setState(() {
        _suggestions = [];
        _error = error.message;
      });
    } catch (error) {
      if (!mounted || seq != _searchSeq) return;

      setState(() {
        _suggestions = [];
        _error = 'Unable to search locations. Try again.';
      });
    } finally {
      if (mounted && seq == _searchSeq) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    AppOverlay.warning('Location unavailable', m);
  }

  Future<Position?> _getPosition() async {
    // Gunakan lokasi yang sudah diperoleh sebelum ini.
    if (_cachedPosition != null) {
      return _cachedPosition;
    }

    // Jika GPS request sedang berjalan, tunggu request yang sama.
    if (_positionFuture != null) {
      return _positionFuture;
    }

    final request = _fetchPosition();
    _positionFuture = request;

    try {
      final position = await request;

      if (position != null) {
        _cachedPosition = position;
      }

      return position;
    } finally {
      _positionFuture = null;
    }
  }

  Future<Position?> _fetchPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        return null;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        // Jika GPS lambat, cuba lokasi terakhir yang diketahui.
        return await Geolocator.getLastKnownPosition();
      }
    } catch (error) {
      debugPrint('LOCATION AUTOCOMPLETE ERROR: $error');
      return null;
    }
  }

  Future<void> _useCurrentLocation() async {
    _debounce?.cancel();
    final seq = ++_searchSeq;
    widget.onChanged?.call();
    setState(() => _isLoading = true);
    try {
      double? lat = widget.currentLatitude;
      double? lng = widget.currentLongitude;
      if (lat == null || lng == null) {
        final pos = await _getPosition();
        if (pos == null) {
          _toast('Location is not available yet. Please try again.');
          return;
        }
        lat = pos.latitude;
        lng = pos.longitude;
      }
      final address = await _places.reverseGeocode(lat, lng);
      if (!mounted || seq != _searchSeq) return;
      final location = SelectedLocation(
        placeId: 'current_location',
        name: address,
        address: '',
        latitude: lat,
        longitude: lng,
      );
      if (widget.locationFilter?.call(location) == false) {
        setState(
          () => _error = 'Choose a location in the selected pickup area.',
        );
        return;
      }
      _controller.text = location.name;
      setState(() {
        _suggestions = [];
        _error = null;
      });
      _removeSuggestionsOverlay();
      widget.onSelected(location);
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _isLoading = false);
    }
  }

  Future<void> _select(PlaceSuggestion suggestion) async {
    // hentikan apa-apa carian yang tengah menunggu / berjalan
    _debounce?.cancel();
    final seq = ++_searchSeq;
    _removeSuggestionsOverlay();
    FocusScope.of(context).unfocus();

    setState(() {
      _suggestions = [];
      _isLoading = true;
    });
    try {
      final location = await _places.getPlaceDetails(suggestion.placeId);
      if (!mounted || seq != _searchSeq) return;
      if (widget.locationFilter?.call(location) == false) {
        setState(
          () => _error = 'Choose a location in the selected pickup area.',
        );
        return;
      }
      _controller.text = location.name;
      setState(() {
        _suggestions = [];
        _error = null;
        _sessionToken = _places.createSessionToken();
      });
      _removeSuggestionsOverlay();
      widget.onSelected(location);
    } on PlacesException catch (error) {
      if (mounted && seq == _searchSeq) setState(() => _error = error.message);
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeSuggestionsOverlay();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            onChanged: _onChanged,
            enabled: widget.enabled,
            decoration: InputDecoration(
              labelText: widget.label,
              prefixIcon: Icon(widget.icon, color: context.khidma.primary),
              suffixIcon: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (widget.onPinTap != null && widget.enabled
                        ? IconButton(
                            tooltip: 'Pin on map',
                            icon: Icon(
                              Icons.push_pin_outlined,
                              color: context.khidma.primary,
                            ),
                            onPressed: widget.onPinTap,
                          )
                        : null),
              filled: true,
              fillColor: context.khidma.card,
              border: OutlineInputBorder(
                borderRadius: KhidmaLayout.smallRadius,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: KhidmaLayout.smallRadius,
                borderSide: const BorderSide(color: Color(0xFFE6EAE7)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: KhidmaLayout.smallRadius,
                borderSide: BorderSide(
                  color: context.khidma.primary,
                  width: 1.5,
                ),
              ),
            ),
          ),

          if (widget.enabled && widget.showCurrentLocation)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: InkWell(
                onTap: _useCurrentLocation,
                child: Row(
                  children: [
                    Icon(
                      Icons.my_location,
                      size: 16,
                      color: context.khidma.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Use current location',
                        style: TextStyle(
                          color: context.khidma.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
  }
}
