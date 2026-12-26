import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OsmService {
  OsmService._();

  static Future<List<LatLng>> fetchRoadRoute(
    LatLng from,
    LatLng to, {
    SupabaseClient? supabaseClient,
    bool mapplsEnabled = false,
  }) async {
    if (mapplsEnabled && supabaseClient != null) {
      try {
        final coords = '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
        final res = await supabaseClient.functions.invoke('mappls-proxy', body: {
          'action': 'route',
          'profile': 'driving',
          'coordinates': coords,
        });
        final m = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
        final routes = m?['data']?['routes'] as List<dynamic>? ?? [];
        if (m?['ok'] == true && routes.isNotEmpty) {
          final coordsList = routes[0]['geometry']?['coordinates'] as List<dynamic>? ?? [];
          if (coordsList.isNotEmpty) {
            return coordsList
                .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
          }
        }
      } catch (_) {}
    }

    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(url, headers: {
        'User-Agent': 'GoTurantCaptainApp/2.1',
      }).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final coords = routes[0]['geometry']['coordinates'] as List<dynamic>;
          return coords
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList();
        }
      }
    } catch (_) {}
    return [from, to];
  }

  static double haversineKm(LatLng from, LatLng to) {
    const double r = 6371.0;
    final double dLat = (to.latitude - from.latitude) * (math.pi / 180.0);
    final double dLon = (to.longitude - from.longitude) * (math.pi / 180.0);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(from.latitude * (math.pi / 180.0)) *
            math.cos(to.latitude * (math.pi / 180.0)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return double.parse((r * c).toStringAsFixed(1));
  }

  /// Reverse-geocodes GPS into structured India region fields (State, District, City, Village, Pincode).
  static Future<Map<String, String>> reverseGeocodeDetails(LatLng point) async {
    final fallback = <String, String>{
      'address': '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
      'state': '',
      'district': '',
      'city': '',
      'villageArea': '',
      'pincode': '',
    };
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2'
        '&lat=${point.latitude}&lon=${point.longitude}&addressdetails=1',
      );
      final res = await http.get(url, headers: {
        'User-Agent': 'GoTurantCaptainApp/2.0.8',
      }).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return fallback;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final addr = data['address'] is Map
          ? Map<String, dynamic>.from(data['address'] as Map)
          : <String, dynamic>{};
      final village = (addr['village'] ??
              addr['hamlet'] ??
              addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['town'] ??
              '')
          .toString()
          .trim();
      final city = (addr['city'] ??
              addr['town'] ??
              addr['municipality'] ??
              addr['state_district'] ??
              addr['county'] ??
              village)
          .toString()
          .trim();
      final district = (addr['state_district'] ?? addr['county'] ?? city)
          .toString()
          .trim();
      final state = (addr['state'] ?? '').toString().trim();
      final pincode = (addr['postcode'] ?? '').toString().trim();
      final displayName = (data['display_name'] ?? fallback['address']).toString();
      return {
        'address': displayName,
        'state': state,
        'district': district,
        'city': city,
        'villageArea': village,
        'pincode': pincode,
      };
    } catch (_) {
      return fallback;
    }
  }
}
