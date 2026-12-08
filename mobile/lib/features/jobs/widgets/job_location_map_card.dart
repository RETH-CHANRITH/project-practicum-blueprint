import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../services/location_geocoder.dart';

/// Real-time interactive Location card backed by live OpenStreetMap tiles and
/// real-time Nominatim geocoding for the job's posted address & company.
/// Tapping `Open Map` or the map bar launches Google Maps directly at the exact pin.
class JobLocationMapCard extends StatefulWidget {
  final String address;
  final String companyName;

  const JobLocationMapCard({
    super.key,
    required this.address,
    required this.companyName,
  });

  @override
  State<JobLocationMapCard> createState() => _JobLocationMapCardState();
}

class _JobLocationMapCardState extends State<JobLocationMapCard> {
  final MapController _mapController = MapController();
  late ResolvedGeoLocation _geo;
  bool _isGeocoding = true;

  @override
  void initState() {
    super.initState();
    _geo = LocationGeocoder.initialEstimate(widget.address);
    _resolveLocation();
  }

  @override
  void didUpdateWidget(covariant JobLocationMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.address != widget.address ||
        oldWidget.companyName != widget.companyName) {
      _geo = LocationGeocoder.initialEstimate(widget.address);
      _resolveLocation();
    }
  }

  Future<void> _resolveLocation() async {
    setState(() => _isGeocoding = true);
    final resolved = await LocationGeocoder.resolveRealtime(
      address: widget.address,
      companyName: widget.companyName,
    );
    if (!mounted) return;
    setState(() {
      _geo = resolved;
      _isGeocoding = false;
    });
    try {
      _mapController.move(resolved.point, resolved.zoom);
    } catch (_) {
      // MapController not yet attached on initial test frame
    }
  }

  Future<void> _openInGoogleMaps() async {
    final trimmedCompany = widget.companyName.trim();
    final isGenericCompany = trimmedCompany.isEmpty ||
        trimmedCompany.toLowerCase() == 'confidential' ||
        trimmedCompany.toLowerCase() == 'cambodia hiring organization';

    final String query;
    if (_geo.isExact) {
      query = '${_geo.point.latitude},${_geo.point.longitude}';
    } else if (!isGenericCompany && widget.address.split(',').length <= 2) {
      query = '$trimmedCompany, ${widget.address}';
    } else {
      query = widget.address;
    }

    final googleMapsUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}',
    );

    if (await canLaunchUrl(googleMapsUri)) {
      await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 18,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.l10n.location,
                  style: AppTextStyles.h3.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
              PressScale(
                onTap: _openInGoogleMaps,
                pressedScale: 0.94,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.openMap,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.north_east_rounded,
                        size: 13,
                        color: p.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.address,
            style: AppTextStyles.body.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 176,
              width: double.infinity,
              color: p.surfaceElevated,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _geo.point,
                      initialZoom: _geo.zoom,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                      ),
                      onTap: (_, _) => _openInGoogleMaps(),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.jobmatch.cambodia',
                        maxNativeZoom: 19,
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _geo.point,
                            width: 48,
                            height: 48,
                            child: Container(
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.18),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: p.accent.withValues(alpha: 0.35),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.location_on_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Top-right live coordinate status badge
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _isGeocoding
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _isGeocoding
                                ? 'Locating...'
                                : (_geo.isExact ? 'Exact Pin' : 'Area Map'),
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Bottom tap-to-open Google Maps bar
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: PressScale(
                      onTap: _openInGoogleMaps,
                      pressedScale: 0.98,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.border),
                          boxShadow: [
                            BoxShadow(
                              color: p.shadowColor,
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.directions_rounded,
                              size: 17,
                              color: p.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.l10n.openDirections,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: p.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
