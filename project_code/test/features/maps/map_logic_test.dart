import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/data/models/upcoming_trip.dart';
import 'package:unievent_360/data/services/geocoding_service.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';
import 'package:unievent_360/features/maps/widgets/venue_info_panel.dart';

void main() {
  const campus = MapDefaults.iubCampus;
  const city = LatLng(29.3956, 71.6836); // Bahawalpur city

  group('GeoMath.haversineKm', () {
    test('same point = 0', () {
      expect(GeoMath.haversineKm(campus, campus), 0);
    });

    test('1 degree of latitude ≈ 111 km', () {
      final d = GeoMath.haversineKm(const LatLng(29, 71), const LatLng(30, 71));
      expect(d, closeTo(111.2, 0.3));
    });

    test('Bahawalpur → Lahore ≈ 340 km (straight line)', () {
      final d = GeoMath.haversineKm(campus, const LatLng(31.5204, 74.3587));
      expect(d, closeTo(343, 10));
    });

    test('symmetric', () {
      expect(
        GeoMath.haversineKm(campus, city),
        closeTo(GeoMath.haversineKm(city, campus), 1e-9),
      );
    });
  });

  group('TravelEstimate.fallback', () {
    test('× 1.3 road factor at 25 km/h, marked approximate', () {
      final e = TravelEstimate.fallback(campus, city);
      final straight = GeoMath.haversineKm(campus, city);
      expect(e.distanceKm, closeTo(straight * 1.3, 1e-9));
      expect(e.duration.inSeconds, closeTo(straight * 1.3 / 25 * 3600, 1));
      expect(e.approximate, isTrue);
    });

    test('minutes never below 1', () {
      expect(TravelEstimate.fallback(campus, campus).minutes, 1);
    });
  });

  group('LeaveNowLogic', () {
    final start = DateTime(2026, 10, 20, 15);
    const eta = Duration(minutes: 25);

    test('leaveAt = start − eta − 10 min', () {
      expect(LeaveNowLogic.leaveAt(start, eta), DateTime(2026, 10, 20, 14, 25));
    });

    test('shouldAlert: not before leave time', () {
      expect(
        LeaveNowLogic.shouldAlert(
          now: DateTime(2026, 10, 20, 14, 24),
          startAt: start,
          eta: eta,
          alreadyAlerted: false,
        ),
        isFalse,
      );
    });

    test('shouldAlert: at leave time and until the start', () {
      for (final now in [
        DateTime(2026, 10, 20, 14, 25),
        DateTime(2026, 10, 20, 14, 59),
      ]) {
        expect(
          LeaveNowLogic.shouldAlert(
            now: now,
            startAt: start,
            eta: eta,
            alreadyAlerted: false,
          ),
          isTrue,
        );
      }
    });

    test('shouldAlert: never once started, twice, or out of town', () {
      expect(
        LeaveNowLogic.shouldAlert(
          now: start,
          startAt: start,
          eta: eta,
          alreadyAlerted: false,
        ),
        isFalse,
      );
      expect(
        LeaveNowLogic.shouldAlert(
          now: DateTime(2026, 10, 20, 14, 40),
          startAt: start,
          eta: eta,
          alreadyAlerted: true,
        ),
        isFalse,
      );
      expect(
        LeaveNowLogic.shouldAlert(
          now: DateTime(2026, 10, 20, 14, 40),
          startAt: start,
          eta: const Duration(hours: 4),
          alreadyAlerted: false,
        ),
        isFalse,
      );
    });

    test('banner window = next 3 hours only', () {
      expect(
        LeaveNowLogic.inBannerWindow(DateTime(2026, 10, 20, 12), start),
        isTrue,
      );
      expect(
        LeaveNowLogic.inBannerWindow(DateTime(2026, 10, 20, 11, 59), start),
        isFalse,
      );
      expect(LeaveNowLogic.inBannerWindow(start, start), isFalse);
    });
  });

  group('MapFormat', () {
    test('duration', () {
      expect(MapFormat.duration(const Duration(seconds: 10)), '1 min');
      expect(MapFormat.duration(const Duration(minutes: 15)), '15 min');
      expect(MapFormat.duration(const Duration(minutes: 60)), '1 hr');
      expect(MapFormat.duration(const Duration(minutes: 105)), '1 hr 45 min');
    });

    test('distance', () {
      expect(MapFormat.distance(0.65), '650 m away');
      expect(MapFormat.distance(2.34), '2.3 km away');
      expect(MapFormat.distance(343.4), '343 km away');
    });

    test('travel shows approx. for fallback', () {
      const exact = TravelEstimate(
        distanceKm: 6.4,
        duration: Duration(minutes: 15),
      );
      expect(MapFormat.travel(exact), '~15 min by car');
      const approx = TravelEstimate(
        distanceKm: 6.4,
        duration: Duration(minutes: 15),
        approximate: true,
      );
      expect(MapFormat.travel(approx), '~15 min by car (approx.)');
    });

    test('startsIn', () {
      expect(MapFormat.startsIn(const Duration(hours: 1)), 'Event in 1 hr');
      expect(
        MapFormat.startsIn(const Duration(seconds: 30)),
        'Event starting now',
      );
    });
  });

  group('MapLinks', () {
    const to = LatLng(29.3779, 71.7631);

    test('Google directions URL', () {
      final u = MapLinks.googleDirections(to);
      expect(u.host, 'www.google.com');
      expect(u.path, '/maps/dir/');
      expect(u.queryParameters, {
        'api': '1',
        'destination': '29.377900,71.763100',
        'travelmode': 'driving',
      });
    });

    test('iOS tries Google Maps app, then Apple Maps, then the web', () {
      final list = MapLinks.directionCandidates(to, ios: true);
      expect(list.map((u) => u.scheme), ['comgooglemaps', 'https', 'https']);
      expect(list[0].toString(), startsWith('comgooglemaps://?daddr='));
      expect(list[1].host, 'maps.apple.com');
      expect(list[1].queryParameters['dirflg'], 'd');
      expect(list[2].host, 'www.google.com');
    });

    test('Android / web use the universal Google URL', () {
      final list = MapLinks.directionCandidates(to, ios: false);
      expect(list, hasLength(1));
      expect(list.single.host, 'www.google.com');
    });

    test('share text has name, address and a maps link', () {
      final t = MapLinks.shareText('IUB Main Auditorium', to, address: 'IUB');
      expect(t.split('\n'), [
        '📍 IUB Main Auditorium',
        'IUB',
        'https://www.google.com/maps/search/?api=1&query=29.377900%2C71.763100',
      ]);
      expect(MapLinks.shareText('X', to).split('\n'), hasLength(2));
    });

    test('tel keeps only digits and +', () {
      expect(MapLinks.tel('+92 (62) 925-0235').path, '+92629250235');
    });
  });

  test('MapStyle parse / toggle', () {
    expect(MapStyle.parse(null), MapStyle.street);
    expect(MapStyle.parse('satellite'), MapStyle.satellite);
    expect(MapStyle.street.toggled, MapStyle.satellite);
    expect(MapStyle.satellite.toggled, MapStyle.street);
  });

  test('UpcomingTrip JSON round trip', () {
    final t = UpcomingTrip(
      eventId: 'e1',
      title: 'AI Workshop',
      startAt: DateTime(2026, 10, 20, 15),
      venueLat: 29.37,
      venueLng: 71.76,
      venueName: 'Hall',
    );
    expect(UpcomingTrip.fromJson(t.toJson()), t);
    expect(t.hasLocation, isTrue);
    expect(UpcomingTrip.fromJson(const {}).hasLocation, isFalse);
  });

  group('GeocodingService.shortAddress', () {
    test('place, road, area, city without duplicates', () {
      expect(
        GeocodingService.shortAddress({
          'amenity': 'The Islamia University of Bahawalpur',
          'road': 'Chistian-Bahawalpur Road',
          'suburb': 'Baghdad-ul-Jadeed',
          'city': 'Bahawalpur',
        }, null),
        'The Islamia University of Bahawalpur, Chistian-Bahawalpur Road, '
        'Baghdad-ul-Jadeed, Bahawalpur',
      );
      expect(
        GeocodingService.shortAddress({
          'town': 'Bahawalpur',
          'city': 'Bahawalpur',
        }, null),
        'Bahawalpur',
      );
    });

    test('falls back to the first 3 parts of display_name', () {
      expect(GeocodingService.shortAddress({}, 'A, B , C, D, E'), 'A, B, C');
      expect(GeocodingService.shortAddress({}, null), '');
    });
  });

  test('facilityIcon maps common facilities', () {
    expect(facilityIcon('Wi-Fi'), Icons.wifi_rounded);
    expect(facilityIcon('AC'), Icons.ac_unit_rounded);
    expect(facilityIcon('Parking'), Icons.local_parking_rounded);
    expect(facilityIcon('Projector'), Icons.present_to_all_rounded);
    expect(facilityIcon('Something'), Icons.check_circle_outline_rounded);
  });
}
